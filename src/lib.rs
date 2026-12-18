//! Ars Nouveau for Horizon — the source loop as one `impl Hooks` and nine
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
//! 12 (coal = 133 source), and pushes on the same cycle. Slice 4 adds the
//! alchemical sourcelink with its potion jar: every 20 ticks it drains 100
//! units from a potion jar within Manhattan 1 of the cell below it and
//! credits 75 plus, per stored effect, `duration/50 + amplifier*250 + 150`
//! (times `2.1^distinct` past one distinct effect), pushing on the same
//! cycle; a potion bottle right-clicked on the jar fills it by 100. Slice 5
//! adds the vitalic sourcelink: every 60 ticks it ages each baby in its
//! inflate-15 box by 500 ticks toward adult and credits 10 source a baby
//! (the age written through the entity's saved `Age` key, there being no
//! typed age setter at the pin), a breeding event credits the first
//! in-range link 600 and a death 200 (the upstream event queue, sphere 15),
//! and it pushes to a jar on the same 100-tick cycle. Slice 6 adds the
//! arcane pedestal: a one-item holder block with no tick of its own; the
//! mycelial link (%40, after its dropped food) and the volcanic link (%20,
//! after its dropped fuel) consume a positive food/fuel stack on each
//! pedestal in the surrounding 3x3x3 (bread = 91, coal = 133, the crafting
//! remainder taking the slot), and a pedestal outside that cube is never
//! read. Slice 8 carries the volcanic bonus items - the blazing log, one
//! archwood log declared in upstream's `c:logs/archwood` tag, and fire
//! essence - and both volcanic passes (dropped and pedestal) value them as
//! upstream does: a blazing log is `burnTime/12 + 100` with five extra
//! progress, an archwood-tag log `burnTime/12 + 50` with three, and fire
//! essence a flat 2,000 source with no progress of its own. The pure rules
//! are [`runtime`], unit-tested by `cargo test` alone; this file is only the
//! game glue.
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
    self, BabyEntitySpawnEvent, BlockClick, BlockEntityEvent, BlockEntityPart,
    BlockEntityTickEvent, BlockEntityTickReply, BlockEntityTicksEvent, BlockPart, Command,
    CommandArgumentValue, Compound, Flow, Hand, Hooks, Host, HostSide, HostTransaction, Identifier,
    InteractionResult, ItemPlace, ItemResource, ItemStack, LevelRef, LevelSide, LivingDeathEvent,
    OnDestroyedByPlayerEvent, RegisterCommandsEvent, Registrar, RegistrationContext,
    RightClickBlockEvent, RunModCommandEvent, ServerHost, Tag, Text, UseItemOnEvent,
};
use runtime::{
    CAST_COST, CAST_DAMAGE, JAR_CAPACITY, LINK_CAPACITY, LINK_RANGE, Mob, POTION_JAR_CAPACITY,
    POTION_JAR_DRAIN, PUSH_RANGE, PotionContents, PotionEffect, SOURCE_RANGE, Store,
    VITALIC_BABY_SOURCE, VITALIC_BREEDING_SOURCE, VITALIC_DEATH_SOURCE, VITALIC_RANGE,
    alchemical_accepts, alchemical_intake_due, cast_target, crop_max_age, event_in_range,
    field_source, fill_state, food_progress, food_source, intake_due, is_magic_food,
    is_mature_crop, offsets_within, pedestal_after_consume, pedestal_positions, potion_add,
    potion_can_accept, potion_jar_ready, potion_remove, potion_source, push_due, push_target,
    saturation_modifier, take_across, transfer, vitalic_age_step, vitalic_blacklisted,
    vitalic_can_accept, vitalic_intake_due, volcanic_intake_due, within_manhattan,
};

/// The agronomic sourcelink (`BlockRegistry.AGRONOMIC_SOURCELINK`).
const LINK: &str = "ars_nouveau:agronomic_sourcelink";
/// The mycelial sourcelink (`BlockRegistry.MYCELIAL_BLOCK`).
const MYCELIAL: &str = "ars_nouveau:mycelial_sourcelink";
/// The volcanic sourcelink (`BlockRegistry.VOLCANIC_BLOCK`).
const VOLCANIC: &str = "ars_nouveau:volcanic_sourcelink";
/// The alchemical sourcelink (`BlockRegistry.ALCHEMICAL_BLOCK`).
const ALCHEMICAL: &str = "ars_nouveau:alchemical_sourcelink";
/// The vitalic sourcelink (`BlockRegistry.VITALIC_BLOCK`).
const VITALIC: &str = "ars_nouveau:vitalic_sourcelink";
/// The potion jar (`BlockRegistry.POTION_JAR`), the alchemical link's feeder.
const POTION_JAR: &str = "ars_nouveau:potion_jar";
/// The source jar (`BlockRegistry.SOURCE_JAR`).
const JAR: &str = "ars_nouveau:source_jar";
/// The basic spell turret (`BlockRegistry.BASIC_SPELL_TURRET`).
const TURRET: &str = "ars_nouveau:basic_spell_turret";
/// The arcane pedestal (`BlockRegistry.ARCANE_PEDESTAL`): the one-slot
/// holder the mycelial and volcanic links feed from.
const PEDESTAL: &str = "ars_nouveau:arcane_pedestal";
/// The blazing log (`BlockRegistry.BLAZING_LOG`): +100 source / +5 progress.
const BLAZING_LOG: &str = "ars_nouveau:blazing_log";
/// The fire essence (`ItemsRegistry.FIRE_ESSENCE`): the source is set to 2,000.
const FIRE_ESSENCE: &str = "ars_nouveau:fire_essence";
/// Upstream's `ItemTagProvider.ARCHWOOD_LOG_TAG` (`c:logs/archwood`):
/// +50 source / +3 progress.
const ARCHWOOD_LOG_TAG: &str = "c:logs/archwood";

/// Block entity type names (this mod's namespace, one per block).
const LINK_TYPE: &str = "agronomic_sourcelink";
const MYCELIAL_TYPE: &str = "mycelial_sourcelink";
const VOLCANIC_TYPE: &str = "volcanic_sourcelink";
const ALCHEMICAL_TYPE: &str = "alchemical_sourcelink";
const VITALIC_TYPE: &str = "vitalic_sourcelink";
const POTION_JAR_TYPE: &str = "potion_jar";
const JAR_TYPE: &str = "source_jar";
const TURRET_TYPE: &str = "basic_spell_turret";
const PEDESTAL_TYPE: &str = "arcane_pedestal";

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
/// The potion jar's saved keys (`PotionJarTile.saveAdditional`: the fill
/// amount; this port stores the parsed contents beside it - see the
/// gate log P2 storage deviation).
const KEY_POTION_FILL: &str = "currentFill";
const KEY_POTION_ID: &str = "potion_id";
const KEY_POTION_EFFECTS: &str = "potion_effects";
/// The item component a potion stack carries its contents in.
const POTION_COMPONENT: &str = "minecraft:potion_contents";
/// The jar's block-state property (`SourceJar.fill`, 0..=11).
const FILL: &str = "fill";
/// The pedestal slot's saved keys (this port's parsed form of upstream's
/// `itemStack` stack, gate P0): the item id, empty for none, and its count.
const KEY_PEDESTAL_ITEM: &str = "pedestal_item";
const KEY_PEDESTAL_COUNT: &str = "pedestal_count";

/// The field offsets a link samples (`LINK_RANGE`'s sphere), computed once.
static FIELD: LazyLock<Vec<[i32; 3]>> = LazyLock::new(|| offsets_within(LINK_RANGE));

#[derive(Default)]
struct Mod;

#[mod_api::horizon_mod]
impl Hooks for Mod {
    /// Declare the nine block entity types and their Parts.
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
        let alchemical = r
            .block_entity_type(ALCHEMICAL_TYPE)
            .blocks(&[ALCHEMICAL])
            .build();
        let _ = r.block_entity_part(&alchemical, AlchemicalPart);
        let vitalic = r.block_entity_type(VITALIC_TYPE).blocks(&[VITALIC]).build();
        let _ = r.block_entity_part(&vitalic, VitalicPart);
        let potion_jar = r
            .block_entity_type(POTION_JAR_TYPE)
            .blocks(&[POTION_JAR])
            .build();
        let _ = r.block_entity_part(&potion_jar, PotionJarPart);
        let jar = r.block_entity_type(JAR_TYPE).blocks(&[JAR]).build();
        let _ = r.block_entity_part(&jar, JarPart);
        let turret = r.block_entity_type(TURRET_TYPE).blocks(&[TURRET]).build();
        let _ = r.block_entity_part(&turret, TurretPart);
        let pedestal = r
            .block_entity_type(PEDESTAL_TYPE)
            .blocks(&[PEDESTAL])
            .build();
        let _ = r.block_entity_part(&pedestal, PedestalPart);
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

    /// A baby was bred (`BabyEntitySpawnEvent`, upstream `babySpawnEvent`):
    /// the first vitalic link within sphere 15 of the parent that can still
    /// accept source is credited 600 (the upstream event queue). The baby
    /// always spawns: this listener never cancels.
    fn baby_entity_spawn(
        &self,
        host: &mut dyn ServerHost,
        event: &mut BabyEntitySpawnEvent<'_>,
    ) -> Flow {
        credit_vitalic_event(host, event.parent, VITALIC_BREEDING_SOURCE);
        Flow::Continue
    }

    /// A living thing died (`LivingDeathEvent`, upstream `livingDeath`): the
    /// first vitalic link within sphere 15 of the dead that can still accept
    /// source is credited 200. Upstream's dispellable/summon/blacklist
    /// filters are inert for the vanilla kinds this port's world holds
    /// (the blacklist is checked anyway, for the day a weald walker exists).
    /// The death always proceeds: never cancelled here.
    fn living_death(&self, host: &mut dyn ServerHost, event: &mut LivingDeathEvent<'_>) -> Flow {
        if !vitalic_blacklisted(event.kind) {
            credit_vitalic_event(host, event.entity, VITALIC_DEATH_SOURCE);
        }
        Flow::Continue
    }

    /// An empty main hand right-clicking a pedestal takes its item back
    /// (`ArcanePedestal.useItemOn`'s empty-hand branch). This branch lives
    /// here, not in the pedestal Part's `use_item_on`, because the Part is
    /// a replace hook whose empty-hand answer is the template's
    /// `useWithoutItem` (gate S2); `right_click_block` fires before block
    /// use for every hand, empty included. Non-empty clicks fall through
    /// to the Part untouched, so the two branches never both act.
    fn right_click_block(&self, host: HostSide<'_>, event: &mut RightClickBlockEvent<'_>) -> Flow {
        let HostSide::Server(host) = host else {
            return Flow::Continue;
        };
        if event.cancelled || !pedestal_take_back(host, event.click) {
            return Flow::Continue;
        }
        *event.cancellation_result = InteractionResult::Success;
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

/// The alchemical sourcelink: drain a potion jar below it every 20
/// ticks, push to a jar every 100 (upstream `AlchemicalSourcelinkTile.tick`
/// calling `SourcelinkTile.tick` first). It reads no dropped items.
struct AlchemicalPart;

#[mod_api::horizon_part]
impl BlockPart for AlchemicalPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for AlchemicalPart {
    fn block_entity(&self, _: LevelSide, _: &mut BlockEntityEvent<'_>) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick_alchemical(host, event);
    }
}

/// The vitalic sourcelink: age the babies in its inflate-15 box every 60
/// ticks (+500 ticks of age, +10 source a baby), push to a jar every 100
/// (upstream `VitalicSourcelinkTile.tick` calling `SourcelinkTile.tick`
/// first). Breeding and death credits arrive through the Hooks events.
struct VitalicPart;

#[mod_api::horizon_part]
impl BlockPart for VitalicPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for VitalicPart {
    fn block_entity(&self, _: LevelSide, _: &mut BlockEntityEvent<'_>) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick_vitalic(host, event);
    }
}

/// The potion jar: clamp its fill, show its `fill` state, and take a
/// potion bottle right-click for +100 fill (the glass bottle comes
/// back to a survival hand, upstream `PotionJar.useItemOn`).
struct PotionJarPart;

#[mod_api::horizon_part]
impl BlockPart for PotionJarPart {
    fn use_item_on(
        &self,
        host: &mut dyn ServerHost,
        event: &mut UseItemOnEvent<'_>,
    ) -> Option<InteractionResult> {
        potion_jar_click(host, event.click, event.click.stack)
    }
}

#[mod_api::horizon_part]
impl BlockEntityPart for PotionJarPart {
    fn block_entity(&self, _: LevelSide, _: &mut BlockEntityEvent<'_>) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick_potion_jar(host, event);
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

/// The arcane pedestal: a one-slot holder with no intake tick of its own
/// (upstream `ArcanePedestalTile` is a plain `Container`); the mycelial and
/// volcanic links read the slot on their own intake passes. A held item
/// right-click places one item (popping any old stack at the player), and
/// breaking it drops the held stack (`ArcanePedestal.useItemOn` /
/// `playerWillDestroy`).
struct PedestalPart;

#[mod_api::horizon_part]
impl BlockPart for PedestalPart {
    fn use_item_on(
        &self,
        host: &mut dyn ServerHost,
        event: &mut UseItemOnEvent<'_>,
    ) -> Option<InteractionResult> {
        pedestal_click(host, event.click, event.click.stack)
    }

    fn on_destroyed_by_player(
        &self,
        host: &mut dyn ServerHost,
        event: &mut OnDestroyedByPlayerEvent<'_>,
    ) -> Option<bool> {
        let pos = event.pos;
        if let Some(level) = level_in_place(host) {
            let (id, count) = pedestal_state(&*host, level, pos);
            if count > 0 {
                let centre = [
                    f64::from(pos[0]) + 0.5,
                    f64::from(pos[1]) + 0.5,
                    f64::from(pos[2]) + 0.5,
                ];
                spawn_pedestal_stack(host, level, centre, &id, count);
            }
        }
        // The break itself is unchanged: the pedestal drops as its loot says.
        None
    }
}

#[mod_api::horizon_part]
impl BlockEntityPart for PedestalPart {
    fn block_entity(&self, _: LevelSide, _: &mut BlockEntityEvent<'_>) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick_pedestal(host, event);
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
        // Upstream then reads the surrounding pedestals in the same pass.
        progress = feed_pedestals(host, level, pos, &mut link, progress);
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
        let (next, consumed) = burn_fuel(host, level, pos, &mut link, progress);
        progress = next;
        // Upstream returns after one dropped consume, so the pedestals are
        // read only when no dropped fuel was taken this pass.
        if !consumed {
            progress = burn_pedestal_fuel(host, level, pos, &mut link, progress);
        }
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

fn tick_alchemical(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let Some(level) = level_in_place(host) else {
        *event.reply = BlockEntityTickReply::Unchanged;
        return;
    };
    let pos = event.pos;
    let game_time = level.game_time(&*host).unwrap_or(0);
    let mut link = Store::new(LINK_CAPACITY);
    link.insert(read_int(&event.entity.nbt, KEY_SOURCE));
    // Upstream order: super.tick() pushes first, then the %20 drain runs.
    if push_due(game_time) && link.source() > 0 {
        push_to_jar(host, level, pos, &mut link);
    }
    if alchemical_intake_due(game_time) && link.source() < LINK_CAPACITY {
        drain_potion_jar(host, level, pos, &mut link);
    }
    if read_int(&event.entity.nbt, KEY_SOURCE) != link.source() {
        write_int(&mut event.entity.nbt, KEY_SOURCE, link.source());
    } else {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

fn tick_vitalic(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let Some(level) = level_in_place(host) else {
        *event.reply = BlockEntityTickReply::Unchanged;
        return;
    };
    let pos = event.pos;
    let game_time = level.game_time(&*host).unwrap_or(0);
    let mut link = Store::new(LINK_CAPACITY);
    link.insert(read_int(&event.entity.nbt, KEY_SOURCE));
    // Upstream order: super.tick() pushes first, then the %60 scan runs.
    if push_due(game_time) && link.source() > 0 {
        push_to_jar(host, level, pos, &mut link);
    }
    if vitalic_intake_due(game_time) {
        age_babies(host, level, pos, &mut link);
    }
    if read_int(&event.entity.nbt, KEY_SOURCE) != link.source() {
        write_int(&mut event.entity.nbt, KEY_SOURCE, link.source());
    } else {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

/// One passive pass (`VitalicSourcelinkTile.tick:38-52`): every baby mob in
/// the link block's AABB inflated by 15 is aged 500 ticks toward adult and
/// credits 10 source, with no capacity guard (a full link still ages its
/// babies; the store clamps the credit). The mob's age is the `Age` key of
/// its saved compound: the pin has no typed age read/write
/// (`blocked(MobRef::set_age)` in the gate log), and `MobRef::set_baby` only
/// jumps to the -24000/0 endpoints, so the step is written through
/// `EntityRef::merge_nbt` (the `/data merge entity` path the feeder port
/// uses for `InLove` at this pin). A mob with no saved `Age` is not an
/// ageable mob upstream (`AgeableMob` is the scanned class) and is skipped,
/// as is a blacklisted kind.
fn age_babies(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3], link: &mut Store) {
    let range = f64::from(VITALIC_RANGE);
    let min = [
        f64::from(pos[0]) - range,
        f64::from(pos[1]) - range,
        f64::from(pos[2]) - range,
    ];
    let max = [
        f64::from(pos[0] + 1) + range,
        f64::from(pos[1] + 1) + range,
        f64::from(pos[2] + 1) + range,
    ];
    let Some(entities) = level.entities_in(&*host, min, max) else {
        return;
    };
    for entity in entities {
        let Some(living) = host.living(entity) else {
            continue;
        };
        if living.baby(&*host) != Some(true) {
            continue;
        }
        let kind = entity.kind(&*host).map(|key| key.id(&*host));
        if kind.as_deref().is_some_and(vitalic_blacklisted) {
            continue;
        }
        let Some(age) = entity_age(host, entity) else {
            continue;
        };
        let Some(next) = vitalic_age_step(age) else {
            continue;
        };
        let mut patch = Compound::new();
        write_int(&mut patch, "Age", next);
        if entity.merge_nbt(&mut *host, patch) {
            link.insert(VITALIC_BABY_SOURCE);
        }
    }
}

/// The `Age` of an ageable mob from its saved compound, `None` for a mob
/// that saves no `Age` (every non-ageable kind) or a non-int value.
fn entity_age(host: &mut dyn ServerHost, entity: mod_api::EntityRef) -> Option<i32> {
    let nbt = entity.nbt(&mut *host)?;
    match tag_of(&nbt, "Age") {
        Some(Tag::Int(value)) => Some(*value),
        _ => None,
    }
}

/// Credits `amount` to the first vitalic link that can still accept source
/// within sphere 15 of the entity `entity_id` (`SourcelinkEventQueue` +
/// `SourcelinkTile.eventInRange`), in sorted position order (upstream walks
/// a hash set; the first-match rule is the same). The entity's own level
/// bounds the scan, and unresolved entities credit nothing.
fn credit_vitalic_event(host: &mut dyn ServerHost, entity_id: u32, amount: i32) {
    let Some(entity) = host.entity(entity_id) else {
        return;
    };
    let (Some(level), Some(source_pos)) = (entity.level(&*host), entity.block_position(&*host))
    else {
        return;
    };
    let min = [
        source_pos[0] - VITALIC_RANGE,
        source_pos[1] - VITALIC_RANGE,
        source_pos[2] - VITALIC_RANGE,
    ];
    let max = [
        source_pos[0] + VITALIC_RANGE + 1,
        source_pos[1] + VITALIC_RANGE + 1,
        source_pos[2] + VITALIC_RANGE + 1,
    ];
    let Some(ats) = level.block_entities(&*host, min, max) else {
        return;
    };
    let mut links: Vec<[i32; 3]> = ats
        .into_iter()
        .map(|at| at.pos)
        .filter(|link_pos| {
            event_in_range(*link_pos, source_pos)
                && block_id(&*host, level, *link_pos).as_deref() == Some(VITALIC)
        })
        .collect();
    links.sort_unstable();
    links.dedup();
    for link_pos in links {
        let Some(data) = host
            .block_entity(level, link_pos)
            .and_then(|e| e.data(&*host))
        else {
            continue;
        };
        let current = read_int(&data, KEY_SOURCE).clamp(0, LINK_CAPACITY);
        if !vitalic_can_accept(current) {
            continue;
        }
        let mut link = Store::new(LINK_CAPACITY);
        link.insert(current);
        link.insert(amount);
        let mut patch = Compound::new();
        write_int(&mut patch, KEY_SOURCE, link.source());
        if merge_data(host, level, link_pos, patch) {
            return;
        }
    }
}

/// The first ready potion jar for the alchemical drain
/// (`findNearbyPotion`: Manhattan 1 around the cell below the link,
/// fill at least 100), in sorted position order. Unlike the volcanic
/// scan this never falls through to a second jar: upstream returns the
/// first ready jar and the guard decides.
fn drain_potion_jar(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3], link: &mut Store) {
    let below = [pos[0], pos[1] - 1, pos[2]];
    let mut candidates: Vec<[i32; 3]> = Vec::new();
    for dx in -1..=1 {
        for dy in -1..=1 {
            for dz in -1..=1 {
                let cell = [below[0] + dx, below[1] + dy, below[2] + dz];
                if within_manhattan(below, cell, 1) {
                    candidates.push(cell);
                }
            }
        }
    }
    candidates.sort_unstable();
    for cell in candidates {
        if block_id(&*host, level, cell).as_deref() != Some(POTION_JAR) {
            continue;
        }
        let Some((fill, contents)) = potion_jar_state(&*host, level, cell) else {
            continue;
        };
        if !potion_jar_ready(fill) {
            continue;
        }
        let value = potion_source(&contents.effects);
        if !alchemical_accepts(link.source(), value) {
            return;
        }
        let (remaining, clear) = potion_remove(fill, POTION_JAR_DRAIN);
        let empty = PotionContents::default();
        write_potion_jar(
            host,
            level,
            cell,
            remaining,
            if clear { &empty } else { &contents },
        );
        link.insert(value);
        return;
    }
}

/// `(fill, contents)` of the potion jar at `pos`, `None` without a
/// readable block entity there.
fn potion_jar_state(
    host: &dyn Host,
    level: LevelRef,
    pos: [i32; 3],
) -> Option<(i32, PotionContents)> {
    let data = host.block_entity(level, pos)?.data(host)?;
    let fill = read_int(&data, KEY_POTION_FILL);
    let mut contents = PotionContents {
        potion: tag_of(&data, KEY_POTION_ID)
            .and_then(|tag| match tag {
                Tag::String(value) => Some(value.to_string_lossy()),
                _ => None,
            })
            .unwrap_or_default(),
        effects: Vec::new(),
    };
    if let Some(Tag::List(entries)) = tag_of(&data, KEY_POTION_EFFECTS) {
        for entry in entries {
            if let Tag::Compound(effect) = entry {
                let id = tag_of(effect, "id").and_then(|tag| match tag {
                    Tag::String(value) => Some(value.to_string_lossy()),
                    _ => None,
                });
                if let Some(id) = id {
                    contents.effects.push(PotionEffect {
                        id,
                        duration: tag_of(effect, "duration").and_then(tag_i32).unwrap_or(0),
                        amplifier: tag_of(effect, "amplifier").and_then(tag_i32).unwrap_or(0),
                    });
                }
            }
        }
    }
    Some((fill, contents))
}

/// Writes a potion jar's fill and contents through its block entity.
fn write_potion_jar(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    fill: i32,
    contents: &PotionContents,
) {
    let mut data = Compound::new();
    write_int(
        &mut data,
        KEY_POTION_FILL,
        fill.clamp(0, POTION_JAR_CAPACITY),
    );
    write_string(&mut data, KEY_POTION_ID, &contents.potion);
    let mut entries = Vec::new();
    for effect in &contents.effects {
        let mut entry = Compound::new();
        write_string(&mut entry, "id", &effect.id);
        write_int(&mut entry, "duration", effect.duration);
        write_int(&mut entry, "amplifier", effect.amplifier);
        entries.push(Tag::Compound(entry));
    }
    data.insert(KEY_POTION_EFFECTS.into(), Tag::List(entries));
    merge_data(host, level, pos, data);
}

fn write_string(nbt: &mut Compound, key: &str, value: &str) {
    nbt.insert(key.into(), Tag::String(value.into()));
}

fn tick_potion_jar(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let pos = event.pos;
    let fill = read_int(&event.entity.nbt, KEY_POTION_FILL).clamp(0, POTION_JAR_CAPACITY);
    if read_int(&event.entity.nbt, KEY_POTION_FILL) != fill {
        write_int(&mut event.entity.nbt, KEY_POTION_FILL, fill);
    }
    // `PotionJarTile.updateBlock` shows the same fill steps as the source jar.
    let step = fill_state(fill, POTION_JAR_CAPACITY);
    let shown = level_in_place(host)
        .and_then(|level| level.block_property(&*host, pos, FILL))
        .and_then(|value| value.parse::<u8>().ok());
    if shown != Some(step) {
        host.set_block_property(pos, FILL, &step.to_string());
    }
}

/// One right-click on the potion jar (`PotionJar.useItemOn`): a held
/// potion bottle whose contents the jar can accept adds 100 fill; a
/// survival hand loses the bottle and gains the glass bottle back, a
/// creative hand (`hasInfiniteMaterials`) keeps its bottle and gains
/// nothing, exactly as upstream branches. Anything else passes.
fn potion_jar_click(
    host: &mut dyn ServerHost,
    click: &BlockClick<'_>,
    held: Option<&ItemStack>,
) -> Option<InteractionResult> {
    let level = host.level(click.dimension.key().id())?;
    let pos = click.pos;
    if block_id(&*host, level, pos).as_deref() != Some(POTION_JAR) {
        return None;
    }
    let stack = held?;
    if stack.count() == 0 || stack.item().id(&*host) != "minecraft:potion" {
        return None;
    }
    let incoming = potion_contents_of(&*host, stack)?;
    if incoming.is_empty() {
        return None;
    }
    let (fill, stored) = potion_jar_state(&*host, level, pos)?;
    if !potion_can_accept(fill, &stored, &incoming) {
        return None;
    }
    write_potion_jar(
        host,
        level,
        pos,
        potion_add(fill, POTION_JAR_DRAIN),
        &incoming,
    );
    let creative = host
        .player(click.player)
        .and_then(|player| player.has_infinite_materials(&*host))
        .unwrap_or(false);
    if !creative {
        let hand = ItemPlace::PlayerHand {
            player: click.player,
            hand: click.hand,
        };
        let held_resource = ItemResource::of(stack);
        let bottle_key = Identifier::parse("minecraft:glass_bottle")
            .ok()
            .and_then(|id| host.item_key(&id));
        host.transaction(|host, tx| {
            hand.extract(host, tx, &held_resource, 1);
            if let Some(key) = bottle_key {
                let bottle = ItemStack::of(key);
                hand.insert(host, tx, &ItemResource::of(&bottle), 1);
            }
            Ok::<(), ()>(())
        })
        .ok();
    }
    Some(InteractionResult::Success)
}

/// The contents of a potion stack: its `minecraft:potion_contents`
/// patch, or the item's default component when the stack carries no
/// patch (the `food_of` precedent). The registered potion id's own
/// effects cannot be expanded at this pin (`blocked(Host::potion_effects)`,
/// gate P4), so only the id and the custom effects are read.
fn potion_contents_of(host: &dyn Host, stack: &ItemStack) -> Option<PotionContents> {
    let tag = stack
        .components()
        .and_then(|patch| tag_of(patch.as_nbt(), POTION_COMPONENT))
        .cloned()
        .or_else(|| host.item_default_component(stack.item(), POTION_COMPONENT))?;
    let Tag::Compound(contents) = &tag else {
        return None;
    };
    let mut parsed = PotionContents {
        potion: tag_of(contents, "potion")
            .and_then(|tag| match tag {
                Tag::String(value) => Some(value.to_string_lossy()),
                _ => None,
            })
            .unwrap_or_default(),
        effects: Vec::new(),
    };
    if let Some(Tag::List(entries)) = tag_of(contents, "custom_effects") {
        for entry in entries {
            if let Tag::Compound(effect) = entry {
                let id = tag_of(effect, "id").and_then(|tag| match tag {
                    Tag::String(value) => Some(value.to_string_lossy()),
                    _ => None,
                });
                if let Some(id) = id {
                    parsed.effects.push(PotionEffect {
                        id,
                        duration: tag_of(effect, "duration").and_then(tag_i32).unwrap_or(0),
                        amplifier: tag_of(effect, "amplifier").and_then(tag_i32).unwrap_or(0),
                    });
                }
            }
        }
    }
    Some(parsed)
}

/// One intake pass (`VolcanicSourcelinkTile.tick`): the first fuel item
/// entity in the link block's AABB inflated by 1 loses one item and credits
/// its `burn_time / 12` (coal 1600 -> 133), then the pass returns - upstream
/// consumes at most one dropped item per pass. A candidate whose whole value
/// would not fit is skipped while the link holds source (canConsumeEntireItem).
/// The crafting remainder (a lava bucket's bucket) is not returned: same
/// recorded gap as the mycelial link; coal has no remainder. Answers the new
/// progress (as fuel_value returns it, credited once for the item)
/// and whether an item was consumed (upstream returns after one, so the
/// pedestal pass runs only when this answers false).
fn burn_fuel(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    link: &mut Store,
    mut progress: i32,
) -> (i32, bool) {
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
        return (progress, false);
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
        let (value, progress_delta) =
            runtime::fuel_value(burn_time, fuel_bonus(&*host, stack.item()));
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
            progress = progress.saturating_add(progress_delta);
            return (progress, true);
        }
    }
    (progress, false)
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

/// The pedestal's own tick only sanitizes its slot (upstream's tile never
/// ticks): a negative count, or a count with no item, reads as empty.
fn tick_pedestal(_host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let id_empty = match tag_of(&event.entity.nbt, KEY_PEDESTAL_ITEM) {
        Some(Tag::String(value)) => value.to_string_lossy().is_empty(),
        _ => true,
    };
    let count = read_int(&event.entity.nbt, KEY_PEDESTAL_COUNT);
    if count < 0 || (id_empty && count != 0) {
        write_int(&mut event.entity.nbt, KEY_PEDESTAL_COUNT, 0);
    } else {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

/// `(item id, count)` of the pedestal slot at `pos`, `("", 0)` when empty
/// or unreadable.
fn pedestal_state(host: &dyn Host, level: LevelRef, pos: [i32; 3]) -> (String, i32) {
    let Some(data) = host.block_entity(level, pos).and_then(|e| e.data(host)) else {
        return (String::new(), 0);
    };
    let id = match tag_of(&data, KEY_PEDESTAL_ITEM) {
        Some(Tag::String(value)) => value.to_string_lossy(),
        _ => String::new(),
    };
    let count = read_int(&data, KEY_PEDESTAL_COUNT);
    if id.is_empty() {
        (String::new(), 0)
    } else {
        (id, count.max(0))
    }
}

/// Writes the pedestal slot at `pos` through its block entity.
fn write_pedestal(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3], id: &str, count: i32) {
    let mut data = Compound::new();
    write_string(&mut data, KEY_PEDESTAL_ITEM, id);
    write_int(&mut data, KEY_PEDESTAL_COUNT, count.max(0));
    merge_data(host, level, pos, data);
}

/// A plain stack of `count` of item `id`, `None` for an empty slot, a
/// non-positive count, or an unknown item.
fn stack_of(host: &dyn Host, id: &str, count: i32) -> Option<ItemStack> {
    if id.is_empty() || count <= 0 {
        return None;
    }
    let key = host.item_key(&Identifier::parse(id).ok()?)?;
    ItemStack::new(key, u32::try_from(count).ok()?)
}

/// Spawns the pedestal stack as an item entity at `at` with no pickup delay
/// (upstream's `new ItemEntity(level, x, y, z, stack)`); false when the
/// stack cannot be built or spawned, so a caller never loses it silently.
fn spawn_pedestal_stack(
    host: &mut dyn ServerHost,
    level: LevelRef,
    at: [f64; 3],
    id: &str,
    count: i32,
) -> bool {
    let Some(stack) = stack_of(&*host, id, count) else {
        return false;
    };
    matches!(
        level.spawn_item(host, at[0], at[1], at[2], stack, 0),
        Ok(Some(_))
    )
}

/// Consumes one item from the pedestal slot at `pos` the way the links'
/// pedestal loops leave it upstream: `removeItem(0, 1)`, then the slot
/// becomes the crafting remainder (which replaces the stack wholesale).
fn consume_pedestal_slot(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    id: &str,
    count: i32,
) {
    let remainder = stack_of(&*host, id, 1)
        .and_then(|one| host.item_crafting_remainder(&one))
        .map(|stack| stack.item().id(&*host));
    let (next_id, next_count) = pedestal_after_consume(id, count, remainder.as_deref());
    write_pedestal(host, level, pos, &next_id, next_count);
}

/// The pedestal blocks in `pos`'s surrounding 3x3x3
/// (`SourcelinkTile.getSurroundingPedestals`), in ascending position order.
fn surrounding_pedestals(host: &dyn Host, level: LevelRef, pos: [i32; 3]) -> Vec<[i32; 3]> {
    pedestal_positions(pos)
        .into_iter()
        .filter(|cell| block_id(host, level, *cell).as_deref() == Some(PEDESTAL))
        .collect()
}

/// One pedestal pass for the mycelial link (`MycelialSourcelinkTile.tick`'s
/// pedestal loop): every surrounding pedestal holding a positive-value food
/// loses one item and credits its `getSourceValue`. No room re-check inside
/// the loop upstream - the store clamps - so none here either. Answers the
/// new progress.
fn feed_pedestals(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    link: &mut Store,
    mut progress: i32,
) -> i32 {
    for cell in surrounding_pedestals(&*host, level, pos) {
        let (id, count) = pedestal_state(&*host, level, cell);
        if count <= 0 {
            continue;
        }
        let Some(key) = stack_of(&*host, &id, 1).map(|stack| stack.item()) else {
            continue;
        };
        let Some((nutrition, modifier)) = food_of(&*host, key) else {
            continue;
        };
        let magic = is_magic_food(&id);
        let value = food_source(nutrition, modifier, magic);
        if value <= 0 {
            continue;
        }
        consume_pedestal_slot(host, level, cell, &id, count);
        link.insert(value);
        progress = progress.saturating_add(food_progress(magic));
    }
    progress
}

/// One pedestal pass for the volcanic link (`VolcanicSourcelinkTile.tick`'s
/// pedestal loop): each surrounding pedestal holding a positive-value fuel
/// that fits whole (or while the link is empty) loses one item and credits
/// `burnTime / 12`; unlike the dropped scan there is no return, so later
/// pedestals are tried against the updated store. Progress is credited
/// once per item (upstream's value call runs twice - gate P4 defect).
/// Answers the new progress.
fn burn_pedestal_fuel(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    link: &mut Store,
    mut progress: i32,
) -> i32 {
    for cell in surrounding_pedestals(&*host, level, pos) {
        let (id, count) = pedestal_state(&*host, level, cell);
        if count <= 0 {
            continue;
        }
        let Some(key) = stack_of(&*host, &id, 1).map(|stack| stack.item()) else {
            continue;
        };
        let burn_time = host.item_burn_time(key).unwrap_or(0);
        let (value, progress_delta) = runtime::fuel_value(burn_time, fuel_bonus(&*host, key));
        if value <= 0 {
            continue;
        }
        if link.source() > 0 && link.source().saturating_add(value) > LINK_CAPACITY {
            continue;
        }
        consume_pedestal_slot(host, level, cell, &id, count);
        link.insert(value);
        progress = progress.saturating_add(progress_delta);
    }
    progress
}

/// The bonus family of a fuel item, as `VolcanicSourcelinkTile.getSourceValue`
/// tests it: the blazing log first, else the `c:logs/archwood` tag, then fire
/// essence (which can also be a log member, but never reaches that branch).
fn fuel_bonus(host: &dyn Host, item: mod_api::ItemKey) -> runtime::FuelBonus {
    let id = item.id(host);
    if id == BLAZING_LOG {
        return runtime::FuelBonus::BlazingLog;
    }
    if item_in_tag(host, item, ARCHWOOD_LOG_TAG) {
        return runtime::FuelBonus::ArchwoodLog;
    }
    if id == FIRE_ESSENCE {
        return runtime::FuelBonus::FireEssence;
    }
    runtime::FuelBonus::None
}

/// Whether `item` is in the merged item tag `tag` (`Tags::is_in_tag`).
/// The name is resolved per call: a `TagKey` belongs to one host's key table,
/// so it is not cached across ticks, and one lookup per scanned item is cheap
/// next to the tag walk `item_tags` would do. An unknown tag, or tags that are
/// not loaded yet, answer false.
fn item_in_tag(host: &dyn Host, item: mod_api::ItemKey, tag: &str) -> bool {
    let Some(key) = Identifier::parse(tag)
        .ok()
        .and_then(|id| host.tags().key(&id))
    else {
        return false;
    };
    host.tags().is_in_tag(item, key).unwrap_or(false)
}

/// One main-hand click on the pedestal with an item in hand
/// (`ArcanePedestal.useItemOn`): the old stack (if any) pops out at the
/// player, exactly one item leaves the hand for the slot. The empty-hand
/// take-back is `pedestal_take_back`'s branch (via `right_click_block`).
/// A survival hand loses the item; a creative hand gives without losing
/// at this pin (gate S2), which the caller-visible count shows honestly.
fn pedestal_click(
    host: &mut dyn ServerHost,
    click: &BlockClick<'_>,
    held: Option<&ItemStack>,
) -> Option<InteractionResult> {
    if click.hand != Hand::Main {
        return None;
    }
    let level = host.level(click.dimension.key().id())?;
    let pos = click.pos;
    if block_id(&*host, level, pos).as_deref() != Some(PEDESTAL) {
        return None;
    }
    let stack = held?;
    if stack.count() == 0 {
        return None;
    }
    let id = stack.item().id(&*host);
    let (old_id, old_count) = pedestal_state(&*host, level, pos);
    if old_count > 0 {
        let at = host.player(click.player)?.entity().position(&*host)?;
        if !spawn_pedestal_stack(host, level, at, &old_id, old_count) {
            return None;
        }
    }
    let hand = ItemPlace::PlayerHand {
        player: click.player,
        hand: click.hand,
    };
    let resource = ItemResource::of(stack);
    let took = host
        .transaction(|host, tx| -> Result<u32, ()> { Ok(hand.extract(host, tx, &resource, 1)) })
        .ok()
        .unwrap_or(0);
    if took == 0 {
        return None;
    }
    write_pedestal(host, level, pos, &id, 1);
    Some(InteractionResult::Success)
}

/// The empty-hand take-back (`ArcanePedestal.useItemOn`): the slot's stack
/// spawns at the player and the slot clears. True only when an empty main
/// hand actually took a non-empty pedestal.
fn pedestal_take_back(host: &mut dyn ServerHost, click: &BlockClick<'_>) -> bool {
    if click.hand != Hand::Main {
        return false;
    }
    if click.stack.is_some_and(|stack| stack.count() > 0) {
        return false;
    }
    let Some(level) = host.level(click.dimension.key().id()) else {
        return false;
    };
    if block_id(&*host, level, click.pos).as_deref() != Some(PEDESTAL) {
        return false;
    }
    let (id, count) = pedestal_state(&*host, level, click.pos);
    if count <= 0 {
        return false;
    }
    let Some(at) = host
        .player(click.player)
        .and_then(|player| player.entity().position(&*host))
    else {
        return false;
    };
    if !spawn_pedestal_stack(host, level, at, &id, count) {
        return false;
    }
    write_pedestal(host, level, click.pos, "", 0);
    true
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
        ALCHEMICAL => format!(
            "Alchemical sourcelink at {pos:?}: source={}/{LINK_CAPACITY} t={t}",
            source.clamp(0, LINK_CAPACITY),
        ),
        VITALIC => format!(
            "Vitalic sourcelink at {pos:?}: source={}/{LINK_CAPACITY} t={t}",
            source.clamp(0, LINK_CAPACITY),
        ),
        POTION_JAR => {
            let fill = read_int(&data, KEY_POTION_FILL).clamp(0, POTION_JAR_CAPACITY);
            let step = level
                .block_property(&*host, pos, FILL)
                .and_then(|v| v.parse::<u8>().ok())
                .unwrap_or_else(|| fill_state(fill, POTION_JAR_CAPACITY));
            let (_, contents) =
                potion_jar_state(&*host, level, pos).unwrap_or((fill, PotionContents::default()));
            format!(
                "Potion jar at {pos:?}: fill_amount={}/{} fill={} effects={} potion={}",
                fill,
                POTION_JAR_CAPACITY,
                step,
                contents.effects.len(),
                if contents.potion.is_empty() {
                    "-"
                } else {
                    &contents.potion
                }
            )
        }
        TURRET => format!(
            "Spell turret at {pos:?}: casts={} spent={} t={t}",
            read_int(&data, KEY_CASTS),
            read_int(&data, KEY_SPENT),
        ),
        PEDESTAL => {
            let id = match tag_of(&data, KEY_PEDESTAL_ITEM) {
                Some(Tag::String(value)) => value.to_string_lossy(),
                _ => String::new(),
            };
            let count = read_int(&data, KEY_PEDESTAL_COUNT).max(0);
            format!(
                "Arcane pedestal at {pos:?}: item={} count={} t={t}",
                if id.is_empty() || count == 0 {
                    "none"
                } else {
                    &id
                },
                if id.is_empty() { 0 } else { count },
            )
        }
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
    if block != LINK
        && block != MYCELIAL
        && block != VOLCANIC
        && block != ALCHEMICAL
        && block != VITALIC
        && block != JAR
    {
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
