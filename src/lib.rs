//! Ars Nouveau for Horizon — the source loop as one `impl Hooks` and five
//! block-entity Parts.
//!
//! Migrated from the retired `.hnmod` bundle (pin `1d63e0a`) to the flat native `.hmod` at
//! pin `11cd443`: the agronomic sourcelink samples grown crops in its 15-block sphere every
//! 100 ticks and pushes 20 source per crop into a source jar within Manhattan 5; the jar
//! (10,000) shows its `fill` state; the basic spell turret pays 25 source a cast, drawn
//! from jars within Manhattan 10, and Harm takes 5.0 health from the nearest mob within
//! reach 8. Slice 2 adds the mycelial sourcelink: every 40 ticks it consumes one item
//! from each food item entity in its inflate-1 box (bread = 91 source), then pushes to a
//! jar on the same 100-tick cycle. Slice 3 adds the volcanic sourcelink: every 20 ticks
//! it consumes one fuel item entity in the same box, worth its smelting burn time over
//! 12 (coal = 133 source), and pushes on the same cycle. The pure rules are [`runtime`], unit-tested by
//! `cargo test` alone; this file is only the game glue.
//!
//! Gate at `11cd443` (see `notes.md`, migration section): BE Parts
//! (`block_entity_type`/`block_entity_part`, `block_entity_ticks`/`block_entity_tick`),
//! crop scan via `LevelRef::block`/`block_property("age")`, jar enumeration via
//! `LevelRef::block_entities`, cross-BE read/write via `data`/`merge_data`, `fill` via
//! `set_block_property`, targets via `entities_in` + `living.health/max_health`, cast via
//! `EntityRef::hurt`. Absent upstream surfaces stay recorded deviations (no crop-growth
//! event, no projectile spawn), not new blocks.

pub mod runtime;

use std::sync::LazyLock;

use mod_api::{
    self, BlockEntityEvent, BlockEntityPart, BlockEntityTickEvent, BlockEntityTickReply,
    BlockEntityTicksEvent, BlockPart, Command, CommandArgumentValue, Compound, Flow, Hooks, Host,
    LevelRef, LevelSide, RegisterCommandsEvent, Registrar, RegistrationContext, RunModCommandEvent,
    ServerHost, Tag, Text,
};
use runtime::{
    CAST_COST, CAST_DAMAGE, JAR_CAPACITY, LINK_CAPACITY, LINK_RANGE, Mob, PUSH_RANGE, SOURCE_RANGE,
    Store, cast_target, crop_max_age, field_source, fill_state, food_progress, food_source,
    fuel_progress, fuel_source, intake_due, is_magic_food, is_mature_crop, offsets_within,
    push_due, push_target, saturation_modifier, take_across, transfer, volcanic_intake_due,
    within_manhattan,
};

/// The agronomic sourcelink (`BlockRegistry.AGRONOMIC_SOURCELINK`).
const LINK: &str = "ars_nouveau:agronomic_sourcelink";
/// The mycelial sourcelink (`BlockRegistry.MYCELIAL_BLOCK`).
const MYCELIAL: &str = "ars_nouveau:mycelial_sourcelink";
/// The volcanic sourcelink (`BlockRegistry.VOLCANIC_BLOCK`).
const VOLCANIC: &str = "ars_nouveau:volcanic_sourcelink";
/// The source jar (`BlockRegistry.SOURCE_JAR`).
const JAR: &str = "ars_nouveau:source_jar";
/// The basic spell turret (`BlockRegistry.BASIC_SPELL_TURRET`).
const TURRET: &str = "ars_nouveau:basic_spell_turret";

/// Block entity type names (this mod's namespace, one per block).
const LINK_TYPE: &str = "agronomic_sourcelink";
const MYCELIAL_TYPE: &str = "mycelial_sourcelink";
const VOLCANIC_TYPE: &str = "volcanic_sourcelink";
const JAR_TYPE: &str = "source_jar";
const TURRET_TYPE: &str = "basic_spell_turret";

/// Upstream's saved key (`AbstractSourceMachine.SOURCE_TAG`).
const KEY_SOURCE: &str = "source";
/// This port's turret bookkeeping, for the `/arsnouveau info` readout.
const KEY_CASTS: &str = "casts";
const KEY_SPENT: &str = "spent";
/// The mycelial link's random-action progress (`SourcelinkTile.progress`, saved).
const KEY_PROGRESS: &str = "progress";
/// The item component that makes an item food, and its two read fields.
const FOOD_COMPONENT: &str = "minecraft:food";
const NUTRITION: &str = "nutrition";
const SATURATION: &str = "saturation";
const SATURATION_MODIFIER: &str = "saturation_modifier";
/// The jar's block-state property (`SourceJar.fill`, 0..=11).
const FILL: &str = "fill";

/// The field offsets a link samples (`LINK_RANGE`'s sphere), computed once.
static FIELD: LazyLock<Vec<[i32; 3]>> = LazyLock::new(|| offsets_within(LINK_RANGE));

#[derive(Default)]
struct Mod;

#[mod_api::horizon_mod]
impl Hooks for Mod {
    /// Declare the five block entity types and their Parts.
    fn register(&self, r: &mut dyn Registrar, _: &RegistrationContext) {
        let link = r.block_entity_type(LINK_TYPE).blocks(&[LINK]).build();
        let _ = r.block_entity_part(&link, LinkPart);
        let mycelial = r
            .block_entity_type(MYCELIAL_TYPE)
            .blocks(&[MYCELIAL])
            .build();
        let _ = r.block_entity_part(&mycelial, MycelialPart);
        let volcanic = r
            .block_entity_type(VOLCANIC_TYPE)
            .blocks(&[VOLCANIC])
            .build();
        let _ = r.block_entity_part(&volcanic, VolcanicPart);
        let jar = r.block_entity_type(JAR_TYPE).blocks(&[JAR]).build();
        let _ = r.block_entity_part(&jar, JarPart);
        let turret = r.block_entity_type(TURRET_TYPE).blocks(&[TURRET]).build();
        let _ = r.block_entity_part(&turret, TurretPart);
    }

    /// `/arsnouveau info|source <pos> ...` (slice 1's harness surface, kept verbatim).
    fn register_commands(&self, _: &mut dyn ServerHost, event: &mut RegisterCommandsEvent<'_>) {
        event
            .commands
            .push(Command::op("arsnouveau info <pos:block_pos>", 2));
        event.commands.push(Command::op(
            "arsnouveau source <pos:block_pos> <amount:integer>",
            2,
        ));
    }

    fn run_mod_command(
        &self,
        host: &mut dyn ServerHost,
        event: &mut RunModCommandEvent<'_>,
    ) -> Flow {
        let invocation = event.command;
        let Some(CommandArgumentValue::BlockPos(pos)) = invocation.argument("pos") else {
            feedback(host, "usage: /arsnouveau info|source ...");
            return Flow::Cancel;
        };
        let pos = *pos;
        match invocation.literals.get(1).map(String::as_str) {
            Some("info") => {
                let line = match level_of(host, invocation) {
                    Some(level) => readout(host, level, pos),
                    None => format!("{pos:?} is not a mod block entity."),
                };
                feedback(host, line);
            }
            Some("source") => {
                let Some(CommandArgumentValue::Integer(amount)) = invocation.argument("amount")
                else {
                    feedback(host, "usage: /arsnouveau source <x> <y> <z> <amount>");
                    return Flow::Cancel;
                };
                let amount = (*amount).clamp(0, LINK_CAPACITY);
                let line = match level_of(host, invocation)
                    .and_then(|level| set_source(host, level, pos, amount))
                {
                    Some(block) => format!("Ars machine {block} at {pos:?}: source={amount}."),
                    None => format!("{pos:?} is not a sourcelink or a source jar."),
                };
                feedback(host, line);
            }
            _ => feedback(host, "usage: /arsnouveau info|source ..."),
        }
        Flow::Cancel
    }
}

// ---------------------------------------------------------------------------
// The machines: block entity Parts
// ---------------------------------------------------------------------------

/// The agronomic sourcelink: sample the field and push every 100 ticks.
struct LinkPart;

#[mod_api::horizon_part]
impl BlockPart for LinkPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for LinkPart {
    fn block_entity(&self, _: LevelSide, _: &mut BlockEntityEvent<'_>) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick_link(host, event);
    }
}

/// The mycelial sourcelink: eat dropped food in its inflate-1 box every 40
/// ticks, push to a jar every 100 (upstream `MycelialSourcelinkTile.tick`
/// calling `SourcelinkTile.tick` first).
struct MycelialPart;

#[mod_api::horizon_part]
impl BlockPart for MycelialPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for MycelialPart {
    fn block_entity(&self, _: LevelSide, _: &mut BlockEntityEvent<'_>) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick_mycelial(host, event);
    }
}

/// The volcanic sourcelink: burn one fuel item entity in its inflate-1 box
/// every 20 ticks (worth `burn_time / 12`), push to a jar every 100
/// (upstream `VolcanicSourcelinkTile.tick` calling `SourcelinkTile.tick`
/// first).
struct VolcanicPart;

#[mod_api::horizon_part]
impl BlockPart for VolcanicPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for VolcanicPart {
    fn block_entity(&self, _: LevelSide, _: &mut BlockEntityEvent<'_>) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick_volcanic(host, event);
    }
}

/// The source jar: clamp its store and show its `fill` state.
struct JarPart;

#[mod_api::horizon_part]
impl BlockPart for JarPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for JarPart {
    fn block_entity(&self, _: LevelSide, _: &mut BlockEntityEvent<'_>) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick_jar(host, event);
    }
}

/// The basic spell turret: pay 25 source a Harm cast.
struct TurretPart;

#[mod_api::horizon_part]
impl BlockPart for TurretPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for TurretPart {
    fn block_entity(&self, _: LevelSide, _: &mut BlockEntityEvent<'_>) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick_turret(host, event);
    }
}

// ---------------------------------------------------------------------------
// Ticks
// ---------------------------------------------------------------------------

fn tick_jar(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let pos = event.pos;
    let mut jar = Store::new(JAR_CAPACITY);
    jar.insert(read_int(&event.entity.nbt, KEY_SOURCE));
    let source = jar.source();
    if read_int(&event.entity.nbt, KEY_SOURCE) != source {
        write_int(&mut event.entity.nbt, KEY_SOURCE, source);
    }
    let step = fill_state(source, JAR_CAPACITY);
    let shown = level_in_place(host)
        .and_then(|level| level.block_property(&*host, pos, FILL))
        .and_then(|value| value.parse::<u8>().ok());
    if shown != Some(step) {
        host.set_block_property(pos, FILL, &step.to_string());
    }
}

fn tick_link(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let Some(level) = level_in_place(host) else {
        *event.reply = BlockEntityTickReply::Unchanged;
        return;
    };
    if !push_due(level.game_time(&*host).unwrap_or(0)) {
        *event.reply = BlockEntityTickReply::Unchanged;
        return;
    }
    let pos = event.pos;
    let mut link = Store::new(LINK_CAPACITY);
    link.insert(read_int(&event.entity.nbt, KEY_SOURCE));
    link.insert(field_source(count_mature_crops(&*host, level, pos)));
    if link.source() > 0 {
        push_to_jar(host, level, pos, &mut link);
    }
    if read_int(&event.entity.nbt, KEY_SOURCE) != link.source() {
        write_int(&mut event.entity.nbt, KEY_SOURCE, link.source());
    } else {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

fn tick_mycelial(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let Some(level) = level_in_place(host) else {
        *event.reply = BlockEntityTickReply::Unchanged;
        return;
    };
    let pos = event.pos;
    let game_time = level.game_time(&*host).unwrap_or(0);
    let mut link = Store::new(LINK_CAPACITY);
    link.insert(read_int(&event.entity.nbt, KEY_SOURCE));
    let mut progress = read_int(&event.entity.nbt, KEY_PROGRESS);
    // Upstream order: super.tick() pushes first, then the %40 intake runs.
    if push_due(game_time) && link.source() > 0 {
        push_to_jar(host, level, pos, &mut link);
    }
    if intake_due(game_time) && link.room() > 0 {
        progress = feed_link(host, level, pos, &mut link, progress);
    }
    let mut changed = false;
    if read_int(&event.entity.nbt, KEY_SOURCE) != link.source() {
        write_int(&mut event.entity.nbt, KEY_SOURCE, link.source());
        changed = true;
    }
    if read_int(&event.entity.nbt, KEY_PROGRESS) != progress {
        write_int(&mut event.entity.nbt, KEY_PROGRESS, progress);
        changed = true;
    }
    if !changed {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

fn tick_volcanic(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let Some(level) = level_in_place(host) else {
        *event.reply = BlockEntityTickReply::Unchanged;
        return;
    };
    let pos = event.pos;
    let game_time = level.game_time(&*host).unwrap_or(0);
    let mut link = Store::new(LINK_CAPACITY);
    link.insert(read_int(&event.entity.nbt, KEY_SOURCE));
    let mut progress = read_int(&event.entity.nbt, KEY_PROGRESS);
    // Upstream order: super.tick() pushes first, then the %20 intake runs.
    if push_due(game_time) && link.source() > 0 {
        push_to_jar(host, level, pos, &mut link);
    }
    if volcanic_intake_due(game_time) && link.room() > 0 {
        progress = burn_fuel(host, level, pos, &mut link, progress);
    }
    let mut changed = false;
    if read_int(&event.entity.nbt, KEY_SOURCE) != link.source() {
        write_int(&mut event.entity.nbt, KEY_SOURCE, link.source());
        changed = true;
    }
    if read_int(&event.entity.nbt, KEY_PROGRESS) != progress {
        write_int(&mut event.entity.nbt, KEY_PROGRESS, progress);
        changed = true;
    }
    if !changed {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

/// One intake pass (`VolcanicSourcelinkTile.tick`): the first fuel item
/// entity in the link block's AABB inflated by 1 loses one item and credits
/// its `burn_time / 12` (coal 1600 -> 133), then the pass returns - upstream
/// consumes at most one dropped item per pass. A candidate whose whole value
/// would not fit is skipped while the link holds source (canConsumeEntireItem).
/// The crafting remainder (a lava bucket's bucket) is not returned: same
/// recorded gap as the mycelial link; coal has no remainder. Answers the new
/// progress (+1 per fuel burned, credited once - see runtime::fuel_progress).
fn burn_fuel(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    link: &mut Store,
    mut progress: i32,
) -> i32 {
    let min = [
        f64::from(pos[0] - 1),
        f64::from(pos[1] - 1),
        f64::from(pos[2] - 1),
    ];
    let max = [
        f64::from(pos[0] + 2),
        f64::from(pos[1] + 2),
        f64::from(pos[2] + 2),
    ];
    let Some(entities) = level.entities_in(&*host, min, max) else {
        return progress;
    };
    for entity in entities {
        if link.room() <= 0 {
            break;
        }
        let Some(item) = host.item_entity(entity) else {
            continue;
        };
        let Some(stack) = item.stack(&*host) else {
            continue;
        };
        let burn_time = host.item_burn_time(stack.item()).unwrap_or(0);
        let value = fuel_source(burn_time);
        if value <= 0 {
            continue;
        }
        if link.source() > 0 && link.source().saturating_add(value) > LINK_CAPACITY {
            continue;
        }
        let consumed = match stack.shrink(1) {
            Some(smaller) => item.set_stack(host, smaller).unwrap_or(false),
            None => entity.discard(&mut *host),
        };
        if consumed {
            link.insert(value);
            progress = progress.saturating_add(fuel_progress());
            return progress;
        }
    }
    progress
}

/// One intake pass (`MycelialSourcelinkTile.tick`): every food item entity in
/// the link block's AABB inflated by 1 loses one item and credits its
/// `getSourceValue`. The crafting remainder (a stew's bowl) is not returned:
/// recorded gap in notes.md. Answers the new progress.
fn feed_link(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    link: &mut Store,
    mut progress: i32,
) -> i32 {
    let min = [
        f64::from(pos[0] - 1),
        f64::from(pos[1] - 1),
        f64::from(pos[2] - 1),
    ];
    let max = [
        f64::from(pos[0] + 2),
        f64::from(pos[1] + 2),
        f64::from(pos[2] + 2),
    ];
    let Some(entities) = level.entities_in(&*host, min, max) else {
        return progress;
    };
    for entity in entities {
        if link.room() <= 0 {
            break;
        }
        let Some(item) = host.item_entity(entity) else {
            continue;
        };
        let Some(stack) = item.stack(&*host) else {
            continue;
        };
        let id = stack.item().id(&*host);
        let Some((nutrition, modifier)) = food_of(&*host, stack.item()) else {
            continue;
        };
        let magic = is_magic_food(&id);
        let value = food_source(nutrition, modifier, magic);
        let consumed = match stack.shrink(1) {
            Some(smaller) => item.set_stack(host, smaller).unwrap_or(false),
            None => entity.discard(&mut *host),
        };
        if consumed {
            link.insert(value);
            progress = progress.saturating_add(food_progress(magic));
        }
    }
    progress
}

/// `(nutrition, saturation_modifier)` of a food item key, `None` for anything
/// without a `minecraft:food` component (upstream's `food == null`). The
/// component carries the saturation *amount* (bread: 6.0, measured in game),
/// not the modifier upstream's formula reads, so it is converted back.
fn food_of(host: &dyn Host, key: mod_api::ItemKey) -> Option<(i32, f32)> {
    let food = host.item_default_component(key, FOOD_COMPONENT)?;
    let nutrition = tag_i32(food.get(NUTRITION)?)?;
    let amount = food
        .get(SATURATION)
        .and_then(tag_f32)
        .or_else(|| food.get(SATURATION_MODIFIER).and_then(tag_f32))
        .unwrap_or(0.0);
    Some((nutrition, saturation_modifier(nutrition, amount)))
}

fn tag_i32(tag: &Tag) -> Option<i32> {
    match tag {
        Tag::Int(value) => Some(*value),
        Tag::Long(value) => i32::try_from(*value).ok(),
        Tag::Float(bits) => Some(f32::from_bits(*bits) as i32),
        Tag::Double(bits) => Some(f64::from_bits(*bits) as i32),
        _ => None,
    }
}

fn tag_f32(tag: &Tag) -> Option<f32> {
    match tag {
        Tag::Float(bits) => Some(f32::from_bits(*bits)),
        Tag::Double(bits) => Some(f64::from_bits(*bits) as f32),
        Tag::Int(value) => Some(*value as f32),
        Tag::Long(value) => Some(*value as f32),
        _ => None,
    }
}

fn tick_turret(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let pos = event.pos;
    let Some(level) = level_in_place(host) else {
        *event.reply = BlockEntityTickReply::Unchanged;
        return;
    };
    let reach = runtime::TURRET_RANGE.ceil() as i32;
    let min = [
        f64::from(pos[0] - reach),
        f64::from(pos[1] - reach),
        f64::from(pos[2] - reach),
    ];
    let max = [
        f64::from(pos[0] + reach + 1),
        f64::from(pos[1] + reach + 1),
        f64::from(pos[2] + reach + 1),
    ];
    let Some(entities) = level.entities_in(&*host, min, max) else {
        *event.reply = BlockEntityTickReply::Unchanged;
        return;
    };
    let mut mobs: Vec<Mob> = Vec::new();
    let mut handles: Vec<(u32, mod_api::EntityRef)> = Vec::new();
    for entity in entities {
        if host.mob(entity).is_none() {
            continue;
        }
        let Some(living) = host.living(entity) else {
            continue;
        };
        let (Some(health), Some(max_health), Some(mob_pos)) = (
            living.health(&*host),
            living.max_health(&*host),
            entity.position(&*host),
        ) else {
            continue;
        };
        let mob = Mob {
            id: entity.id(),
            pos: mob_pos,
            health,
            max_health,
        };
        handles.push((mob.id, entity));
        mobs.push(mob);
    }
    let Some(target) = cast_target(pos, &mobs) else {
        *event.reply = BlockEntityTickReply::Unchanged;
        return;
    };
    let paid_positions = jars_in_radius(&*host, level, pos, SOURCE_RANGE);
    let mut paid: Vec<([i32; 3], Store)> = Vec::new();
    for jar_pos in paid_positions {
        if let Some(store) = jar_store(&*host, level, jar_pos) {
            paid.push((jar_pos, store));
        }
    }
    let mut stores: Vec<Store> = paid.iter().map(|(_, store)| *store).collect();
    if !take_across(&mut stores, CAST_COST) {
        *event.reply = BlockEntityTickReply::Unchanged;
        return;
    }
    for ((jar_pos, before), after) in paid.iter().zip(stores.iter()) {
        if before.source() != after.source() {
            set_jar_source(host, level, *jar_pos, after.source());
        }
    }
    let casts = read_int(&event.entity.nbt, KEY_CASTS).saturating_add(1);
    let spent = read_int(&event.entity.nbt, KEY_SPENT).saturating_add(CAST_COST);
    write_int(&mut event.entity.nbt, KEY_CASTS, casts);
    write_int(&mut event.entity.nbt, KEY_SPENT, spent);
    // Harm: one 5.0 blow through the pin's typed hurt (magic bypasses
    // armour); the engine resolves death, loot and the remaining health
    // exactly, as runtime::hit models it.
    if let Some((_, entity)) = handles.iter().find(|(id, _)| *id == target.id) {
        let entity = *entity;
        let _ = entity.hurt(host, "minecraft:magic", CAST_DAMAGE, None, None);
    }
}

// ---------------------------------------------------------------------------
// Field, jars, source movement
// ---------------------------------------------------------------------------

/// Grown crops in the link's sphere: a crop of the runtime list at its grown age.
fn count_mature_crops(host: &dyn Host, level: LevelRef, pos: [i32; 3]) -> usize {
    FIELD
        .iter()
        .filter(|offset| {
            let cell = [pos[0] + offset[0], pos[1] + offset[1], pos[2] + offset[2]];
            let Some(name) = block_id(host, level, cell) else {
                return false;
            };
            if crop_max_age(&name).is_none() {
                return false;
            }
            let age = level
                .block_property(host, cell, "age")
                .and_then(|age| age.parse().ok());
            is_mature_crop(&name, age)
        })
        .count()
}

fn push_to_jar(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3], link: &mut Store) {
    let jars = jars_in_radius(&*host, level, pos, PUSH_RANGE);
    let with_room: Vec<[i32; 3]> = jars
        .into_iter()
        .filter(|jar_pos| jar_store(&*host, level, *jar_pos).is_some_and(|j| j.room() > 0))
        .collect();
    let Some(target) = push_target(pos, &with_room) else {
        return;
    };
    let Some(mut jar) = jar_store(&*host, level, target) else {
        return;
    };
    if transfer(link, &mut jar) > 0 {
        set_jar_source(host, level, target, jar.source());
    }
}

/// Every source jar (a block entity whose block is the jar) inside the
/// Manhattan box of `radius`, in sorted order. Enumerating the level's block
/// entities replaces slice 1's hand-kept registry.
fn jars_in_radius(host: &dyn Host, level: LevelRef, pos: [i32; 3], radius: i32) -> Vec<[i32; 3]> {
    let min = [pos[0] - radius, pos[1] - radius, pos[2] - radius];
    let max = [
        pos[0] + radius + 1,
        pos[1] + radius + 1,
        pos[2] + radius + 1,
    ];
    let Some(ats) = level.block_entities(host, min, max) else {
        return Vec::new();
    };
    let mut found: Vec<[i32; 3]> = ats
        .into_iter()
        .map(|at| at.pos)
        .filter(|jar_pos| {
            within_manhattan(pos, *jar_pos, radius)
                && block_id(host, level, *jar_pos).as_deref() == Some(JAR)
        })
        .collect();
    found.sort_unstable();
    found.dedup();
    found
}

fn jar_store(host: &dyn Host, level: LevelRef, pos: [i32; 3]) -> Option<Store> {
    let data = host.block_entity(level, pos)?.data(host)?;
    if block_id(host, level, pos).as_deref() != Some(JAR) {
        return None;
    }
    let mut jar = Store::new(JAR_CAPACITY);
    jar.insert(read_int(&data, KEY_SOURCE));
    Some(jar)
}

fn set_jar_source(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3], source: i32) {
    let mut data = Compound::new();
    write_int(&mut data, KEY_SOURCE, source.clamp(0, JAR_CAPACITY));
    merge_data(host, level, pos, data);
}

// ---------------------------------------------------------------------------
// Readout and the harness filler
// ---------------------------------------------------------------------------

fn readout(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3]) -> String {
    let Some(data) = host.block_entity(level, pos).and_then(|e| e.data(&*host)) else {
        return format!("{pos:?} is not a mod block entity.");
    };
    let block = block_id(&*host, level, pos).unwrap_or_default();
    let source = read_int(&data, KEY_SOURCE);
    let t = level.game_time(&*host).unwrap_or(0);
    match block.as_str() {
        JAR => {
            let mut jar = Store::new(JAR_CAPACITY);
            jar.insert(source);
            let fill = level
                .block_property(&*host, pos, FILL)
                .and_then(|v| v.parse::<u8>().ok())
                .unwrap_or_else(|| fill_state(jar.source(), JAR_CAPACITY));
            format!(
                "Source jar at {pos:?}: source={}/{} fill={}",
                jar.source(),
                jar.capacity(),
                fill
            )
        }
        LINK => format!(
            "Agronomic sourcelink at {pos:?}: source={}/{LINK_CAPACITY} mature={} t={t}",
            source.clamp(0, LINK_CAPACITY),
            count_mature_crops(&*host, level, pos),
        ),
        MYCELIAL => format!(
            "Mycelial sourcelink at {pos:?}: source={}/{LINK_CAPACITY} progress={} t={t}",
            source.clamp(0, LINK_CAPACITY),
            read_int(&data, KEY_PROGRESS),
        ),
        VOLCANIC => format!(
            "Volcanic sourcelink at {pos:?}: source={}/{LINK_CAPACITY} progress={} t={t}",
            source.clamp(0, LINK_CAPACITY),
            read_int(&data, KEY_PROGRESS),
        ),
        TURRET => format!(
            "Spell turret at {pos:?}: casts={} spent={} t={t}",
            read_int(&data, KEY_CASTS),
            read_int(&data, KEY_SPENT),
        ),
        other => format!("{pos:?} is a {other}, not an Ars Nouveau machine."),
    }
}

fn set_source(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    amount: i32,
) -> Option<String> {
    let block = block_id(&*host, level, pos)?;
    if block != LINK && block != MYCELIAL && block != VOLCANIC && block != JAR {
        return None;
    }
    host.block_entity(level, pos)?;
    let mut data = Compound::new();
    write_int(&mut data, KEY_SOURCE, amount);
    merge_data(host, level, pos, data).then_some(block)
}

// ---------------------------------------------------------------------------
// Level, block, BE and NBT helpers
// ---------------------------------------------------------------------------

fn level_of(host: &dyn ServerHost, invocation: &mod_api::CommandInvocation) -> Option<LevelRef> {
    invocation
        .dimension
        .id(host)
        .and_then(|id| host.level(&id))
        .or_else(|| level_in_place(host))
}

fn level_in_place(host: &dyn ServerHost) -> Option<LevelRef> {
    host.levels()
        .list_levels()
        .into_iter()
        .find(|level| level.in_place(&*host))
}

fn block_id(host: &dyn Host, level: LevelRef, pos: [i32; 3]) -> Option<String> {
    level.block(host, pos).map(|key| key.id(host))
}

fn merge_data(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3], data: Compound) -> bool {
    host.block_entity(level, pos)
        .is_some_and(|entity| entity.merge_data(host, data).unwrap_or(false))
}

fn feedback(host: &mut dyn ServerHost, line: impl Into<String>) {
    let _ = host.commands().feedback(Text::literal(line.into()));
}

fn tag_of<'a>(nbt: &'a Compound, key: &str) -> Option<&'a Tag> {
    let units: Vec<u16> = key.encode_utf16().collect();
    nbt.iter()
        .find(|(name, _)| name.0 == units)
        .map(|(_, tag)| tag)
}

fn read_int(nbt: &Compound, key: &str) -> i32 {
    match tag_of(nbt, key) {
        Some(Tag::Int(value)) => *value,
        _ => 0,
    }
}

fn write_int(nbt: &mut Compound, key: &str, value: i32) {
    nbt.insert(key.into(), Tag::Int(value));
}
