# FINDINGS — Ars Nouveau 1.21.1-5.13.4 → the source loop that was ported

Read for this slice: the pack jar (below), and the public repository
`https://github.com/baileyholl/Ars-Nouveau` at commit
`d2d1401cff26fbe7c9a40b063a21aafbdb911496` (`main`, 2026-11-08;
`gradle.properties` says `mod_version=5.13.5`, one patch ahead of the pack's
5.13.4 — the files this slice reads are unchanged between them as far as the
behaviour below goes). The clone was read for behaviour only; the Rust is a
rewrite. Nothing was decompiled.

## 1. The jar, as an inventory

`ports/_shared/licence-cache/ars_nouveau-1.21.1-5.13.4.jar` — 19,872,506 B,
SHA-1 `50d712209c921e5af2d2983f424178c94277db0a`,
SHA-256 `6bd42eae022c6b78fb907e24bede2601af32861e238dcce2573ede23c9aec86c`.
10,289 entries; licence read in `LICENSE-NOTICE.md` (LGPL-3.0 code, **ARR
assets** → rank 4, local-only).

| Part | Count | Notes |
|---|---:|---|
| `assets/ars_nouveau/blockstates/` | 201 | blocks, incl. 5 sourcelinks, 3 turret forms, the jars, the ritual brazier, the relays, the ritual/imbuement/enchanting set |
| `assets/ars_nouveau/models/item/` | 448 | most of them glyph items (`glyph_*`), plus the block items and the spell book/parchment family |
| `assets/ars_nouveau/models/block/` | 430 | Blockbench models; the animated ones (sourcelinks, turret, jar) are drawn by GeckoLib renderers |
| `assets/ars_nouveau/textures/block/` | 243 | includes `source_jar.png`, `mana_still.png`, `agronomic_sourcelink.png`, `basic_spell_turret.png` |
| `data/ars_nouveau/recipe/` | 716 | shaped/shapeless plus the mod's own `ars_nouveau:enchanting_apparatus`, `imbuement`, `crush`, `scry` types |
| `data/ars_nouveau/loot_table/blocks/` | 183 | one per block, with `copy_components` for the jar's fill |
| `data/ars_nouveau/{glyph,ritual}/` | 0 | glyphs and rituals are **code registries**, not data |

Families in the jar that are *not* in this slice: the spell/glyph system (448
item models, a cast-method × effect × augment matrix), rituals (brazier,
tablets, augments), the enchanting apparatus, imbuement, the Archwood
tree/wood set, the entity set (starbuncle, wixie, drygmy, bookwyrm), the
familiars, the item/fluid logistics (relays, repositories, storage lecterns),
the scryers crystals, and the whole client UI (doc book, spell book screens).

The mana system the jar names **Source**: a liquid the mod calls `source`
(items `source_gem`, blocks of `source_gem`), stored by block entities, produced
by five **sourcelinks** (agronomic, mycelial, volcanic, vitalic, alchemical) and
spent by machines and spells.

## 2. The slice, and why this one

Class `content`, tier `deep` (the pack's own row). A `deep` mod cannot be ported
whole by one agent, so the brief asks for **the smallest honest spell/ritual
loop with its mana source**. The jar offers one such loop that closes in three
blocks and needs no glyph system, no ritual tablet and no client screen:

```
9x9 field of grown wheat          ars_nouveau:agronomic_sourcelink      ars_nouveau:source_jar        ars_nouveau:basic_spell_turret
   (81 crops)  ----------------->  samples the field, +20 a crop  --->  0..10,000 source,  ---->  pays 25 a cast, Harm takes 5
                                    pushes into the jar (range 5)        fill state 0..11           (Projectile 10 + Harm 15)
```

- The **mana source** is a sourcelink (the agronomic one: crops are its fuel),
  which is upstream's cheapest, most recognisable generator.
- The **mana store** is the Source Jar, whose `fill` block state makes its level
  visible without a menu or a screen — so a game run can *see* the mana.
- The **spell** is the basic spell turret paying a real glyph cost out of the
  jar: the smallest thing in the mod that spends source on a spell effect.
- Rejected: the mycelial/volcanic/alchemical sourcelinks (food, smelting-burn
  time and potion tables), the vitalic one (it needs mob age writes), rituals
  (tablet + augments + a ritual registry), and any glyph/spell-book work (the
  448-model matrix).

## 3. Upstream behaviour read (files → what the Rust implements)

| Upstream file | Behaviour taken |
|---|---|
| `api/source/AbstractSourceMachine.java:22,40-54,117-175` | the `source` saved key; a store clamped to `0..=max`; `transferSource` moves `min(transfer rate, source, room)` |
| `api/util/SourceUtil.java:25-45,71-140` | jars within Manhattan **5** may give; a cast draws across jars within **10**, and nothing is taken unless the jars hold the cost together |
| `common/block/tile/SourcelinkTile.java:52-70,86-96` | a 20,000 store that **never receives**; source moves to a nearby jar on `gameTime % 100 == 0`; `eventInRange` is a 15-block sphere |
| `common/block/tile/AgronomicSourcelinkTile.java:31-49` | **20** source per crop growth event in range (+25 for a magic plant, +50/+100 for trees) |
| `common/block/tile/SourceJarTile.java:44-77` | a 10,000 store; `fill` = 0 empty, 1 under 1,000, else `source / 1000 + 1`, capped at 11 |
| `common/block/tile/BasicSpellTurretTile.java:56-116` | the cast costs `spell.getCost()`, draws it from jars within 10, casts when it can pay |
| `common/spell/method/MethodProjectile.java:47` | Projectile costs **10** |
| `common/spell/effect/EffectHarm.java:55-70` | Harm costs **15** and deals **5.0** damage (`addDamageConfig(builder, 5.0)`) |
| `common/block/SourceJar.java:60-140` | the jar's `fill` `IntegerProperty 0..11`, waterloggable, `noOcclusion`, model rendered |
| `common/block/AgronomicSourcelinkBlock.java:20-50` | `noOcclusion`, a thin 4-arm shape (this slice keeps a full-cube collision, see deviations) |

A "Projectile → Harm" cast therefore costs **25 source** and deals **5 damage**,
which is the slice's whole spell.

## 4. Slice boundary

**In:** the three blocks above, their block entities and server ticks, source
storage/transfer across block entities, the field sampling, the jar's visible
`fill` state, the turret's paid cast harming a mob, `/arsnouveau info|source`,
one `.hmod` content half (three blocks, items, models, textures, loot, recipes,
lang, pickaxe tag) and one `.hnmod` that embeds it.

**Out (recorded, not silently dropped):**

| Left out | Why |
|---|---|
| The other four sourcelinks | each needs a table this slice does not carry (burn time, food, potion, mob age) |
| The glyph system, spell book, parchments, turret spell configuration | the 448-model glyph matrix; the turret casts one fixed spell here |
| Rituals (brazier, tablet, augments) | a second registry, a second paid-resource path, and a GUI |
| Archwood trees/wood set, the entity set, logistics relays, repositories | separate slices |
| Jar item fill model (`ars_nouveau:source` conditional item property), GeckoLib animations and particle trails | client-only or renderer work; the jar item shows the empty model |
| Waterlogging, comparator output, hopper interaction | the jar is a plain block here |
| The `cursed` ring / familiar / charm systems | separate systems entirely |

## 5. Deviations the Rust takes, and why

| Deviation | Upstream | Here | Consequence |
|---|---|---|---|
| **The field is sampled, not evented** | `CropGrowEvent.Post` adds 20 per growth; `SourcelinkEventQueue` holds the link positions | the link counts grown crops in its 15-block sphere every 100-tick cycle and adds `count × 20` | a static field of N crops yields `N × 20` per cycle; upstream yields 20 per *actual* growth. Faster and steadier than upstream, deterministic, and testable. The hook that would fix it is in §6 |
| **A direct hit, not a projectile** | spawns an `EntityProjectileSpell` that flies and can miss; mana is spent even on a miss | the turret damages the nearest living mob within 8 blocks with `native_set_mob_health`/`native_kill_mob`; no cast is paid when nothing is in reach | no travel, no knockback, no damage type or armour, no particles; a mob behind a wall can be hit |
| **The turret has no facing** | `facing` + `TRIGGERED` states, cast in the facing direction | a sphere around the turret | placement direction does nothing |
| **Jars are a registry, not a world scan** | `SourceManager` scans the level's source providers | a `Mutex<Vec<(dimension, position)>>` filled by each jar's own tick, pruned when a position stops being a jar | a jar that has never ticked (a chunk loaded and not yet ticked) is invisible for one tick |
| **Recipes use vanilla ingredients** | `c:glass_blocks`, `ars_nouveau:archwood_slab`, `c:gems/source`, a gold `c:` tag | `minecraft:glass`, `minecraft:oak_slab`, `minecraft:amethyst_shard`, `minecraft:gold_ingot` | the three blocks are craftable without the mod's own material chain |
| **Collision is a full cube** | the sourcelink and jar are thin, 4–14 px shapes | full-cube collision, `occludes: false` | you cannot walk through the gaps in a sourcelink |
| **The jar item shows its empty model** | a conditional item property picks the fill model | one model | the item in the inventory does not show its charge |
| **The magic-plant bonus is absent** | +25 for a `MAGIC_PLANTS` crop | every crop is 20 | the slice carries no magic plant |

## 6. API gaps this slice found (issue-shaped)

1. **No crop-growth event hook.** NeoForge's `CropGrowEvent.Post` is where
   upstream's agronomic sourcelink earns its mana. The pin has `random_tick`
   (before the block's own growth, and on `GameLevel` so a mod BE cannot be
   written from it) and nothing after the growth. *Ask:* "a `crop_grow` /
   `block_grew` hook after a plant grows, with the game handle, so a machine can
   be credited for the growth it caused."
2. **No way to spawn a mod's projectile.** The turret's spell is a projectile
   entity with its own travel and hit logic; the pin has `native_summon` (mobs)
   and `native_arrow`-style vanilla projectiles only, so the slice resolves the
   cast directly. *Ask:* "a helper to spawn and launch an entity from a native
   mod's block entity, or a `spell_projectile` shape."
3. **Damage without a damage type.** `native_set_mob_health` writes health and
   `native_kill_mob` kills; neither carries a damage source, so armour,
   invulnerability frames, knockback and death messages are all skipped.
   *Ask:* "`hurt_mob(dimension, id, amount, damage_type, source_pos)`."
4. **Conditional item model properties** (the jar item's own fill model): the
   pin documents them (`docs/native-mods.md`, "Conditional item model
   properties") but a content mod's item cannot declare one without a code half;
   out of scope here, recorded for the content half's next slice.

## 7. What the game run proved (see `notes.md` for the transcript)

The loop works end to end: 81 grown crops feed 1,620 source per 100-tick cycle
into the jar beside the link, a link 20 blocks from the field feeds nothing, the
turret pays exactly 25 per cast and Harm takes 5 health, a turret with no source
casts nothing, and the crop-fed loop casts.

## 8. Slice 2 findings: the mycelial sourcelink (2026-12-13)

Read at the same upstream commit (`d2d1401cff26fbe7c9a40b063a21aafbdb911496`):

| Upstream file | Behaviour taken |
|---|---|
| `common/block/tile/MycelialSourcelinkTile.java:31-62` | tick: super (100t push), then every 40t if it can accept source, consume 1 from each food item entity in AABB(block).inflate(1.0); pedestals in the surrounding 3x3x3 |
| `common/block/tile/MycelialSourcelinkTile.java:64-82` | value: `11*nutrition + (int)(30*(saturation_modifier*2))`; magic tag food then +10 and +(int)(mana*1.5); progress +1 (+4 if magic) |
| `common/datagen/ItemTagProvider.java:64-66` | MAGIC_FOOD = source berry pie, source berry roll (not carried in this port) |
| `common/block/MycelialSourcelinkBlock.java:50-61` | noOcclusion tickable block with a MycelialSourcelinkTile BE |
| `common/datagen/RecipeDatagen.java:385-391` | shaped gold/source-gem/mushroom stew (source gem uses slice 1's amethyst stand-in) |
| `common/event/EventHandler.java:323-331` | the only eat-finish handler is a familiar perk; eating never feeds any sourcelink |

Numbers that must not drift: intake period 40 ticks (after the 100-tick push
in the same tick), intake box = block AABB inflated by 1 (not sphere 15),
bread (nutrition 5, saturation modifier 0.6) = 91 source. At the Horizon
pin the food component carries the saturation *amount* (6.0 for bread), so
the glue converts amount / (2 * nutrition) before the formula; measured in
game (415 before the conversion, exactly 91 after). Pedestal intake and the
random action (mushrooms, dirt conversion) are recorded gaps in `notes.md`.

## 9. Slice 3 findings: the volcanic sourcelink (2026-12-13)

Read at the same upstream commit (`d2d1401cff26fbe7c9a40b063a21aafbdb911496`):

| Upstream file | Behaviour taken |
|---|---|
| `common/block/tile/VolcanicSourcelinkTile.java:27-59` | tick: super (100t push), then every 20t if it can accept source, scan item entities in AABB(block).inflate(1.0); consume the FIRST positively-valued one that fits whole, then RETURN (at most one dropped item per pass, unlike the mycelial link); pedestals afterwards |
| `common/block/tile/VolcanicSourcelinkTile.java:66-87` | value: `burnTime = stack.getBurnTime(SMELTING)`; `source = burnTime / 12`, progress +1 if burnTime > 0; blazing log item +100/+5 progress; `c:logs/archwood` +50/+3; fire essence sets source = 2000 |
| `common/block/tile/VolcanicSourcelinkTile.java:61-64` | `canConsumeEntireItem`: skipped while the link holds source unless source + value <= max source |
| `common/block/tile/VolcanicSourcelinkTile.java:37-41` | crafting remainder of the consumed stack respawned as a new item entity |
| `common/block/tile/VolcanicSourcelinkTile.java:89-112` | random action: progress >= 150 turns stone nearby into magma, >= 200 turns magma into lava (driven by `SourcelinkBlock.randomTick`) |
| `common/block/VolcanicSourcelinkBlock.java:46-53` | noOcclusion block, lightLevel 15, BE = VolcanicSourcelinkTile |
| `common/datagen/RecipeDatagen.java:151-156` | shaped gold/source-gem/lava bucket (source gem uses slice 1's amethyst stand-in; lava bucket reality: crafting leaves the empty bucket in the grid) |

Numbers that must not drift: intake period 20 ticks (after the 100-tick push
in the same tick), intake box = block AABB inflated by 1, value = smelting
burn time / 12 (coal 1600 -> 133, oak log 300 -> 25, stick 100 -> 8), one
item per pass. At the Horizon pin (`11cd443`) the burn time is read through
`Host::item_burn_time` (the `minecraft:cooking_fuel` component's
`burn_time`, context-int-provider resolved: coal's provider divides 1600 by
the normal-burn reducer) — measured in game: coal reads exactly 1600, bread
none, so one coal raises the jar by exactly 133. The blazing/archwood/fire
bonus items are not carried by this port, so those branches are inert
(`blocked(ars_nouveau:blazing_log)` et al. in `notes.md`); pedestal intake
stays `blocked(ars_nouveau:arcane_pedestal)`; the random action is not ported
but `progress` is counted (+1 per fuel).

## 10. Slice 4 findings: the alchemical sourcelink (2026-12-13)

Read at the same upstream commit (`d2d1401cff26fbe7c9a40b063a21aafbdb911496`):

| Upstream file | Behaviour taken |
|---|---|
| `common/block/tile/AlchemicalSourcelinkTile.java:22-44` | tick: super (100t push), then every 20t drain 100 from the first `PotionJarTile` within Manhattan 1 of `worldPosition.below(1)` holding >= 100; value below; guard `(source > 0 && canAcceptSource(source)) \|\| getSource() <= 0` |
| `common/block/tile/AlchemicalSourcelinkTile.java:27-37` | value: 75 base, per effect `duration/50 + amplifier*250 + 150`; distinct > 1 multiplies by `Math.pow(2.1, distinct)` |
| `common/block/tile/AlchemicalSourcelinkTile.java:46-55` | `findNearbyPotion`: `withinManhattan(below(1), 1, 1, 1)`, first jar with amount >= 100 (no fall-through to a second jar) |
| `common/block/tile/PotionJarTile.java:81-110,151-157` | jar: capacity 10,000; `canAccept` (valid contents = not water/mundane; empty jar or matching contents that fit); `add` +100/bottle; `remove` clears contents at 0 when unlocked |
| `common/block/PotionJar.java:73-107` | fill: held potion bottle +100 (survival loses bottle, gains glass bottle); empty by glass bottle / arrows (not ported this slice) |
| `common/block/AlchemicalSourcelinkBlock.java:41-52` | noOcclusion block, BE = AlchemicalSourcelinkTile |
| `common/datagen/RecipeDatagen.java:369-374,196-198` | alchemical: shaped gold/source-gem/brewing stand; potion jar: shapeless source jar + abjuration essence (both stand-ins as in slices 1-3) |

Numbers that must not drift: intake period 20 ticks (after the 100-tick push
in the same tick), search box = Manhattan 1 around the below cell (not the
inflate-1 AABB the volcanic/mycelial links use), drain = 100 units, value =
75 + per-effect terms with the 2.1^distinct multiplier. At the Horizon pin
(`11cd443`) the custom effects are read from the held stack's
`minecraft:potion_contents` patch (or item default) as raw `Tag`; the
registered potion's own effects have no resolver
(`blocked(Host::potion_effects)` in `notes.md`), so a brewed potion drains
for the 75 base only this slice. Measured in game: one custom strength
potion (duration 1200, amplifier 0) fills the jar to exactly 100 and drains
for exactly 249 source (75 + 24 + 150). The potion jar's contents are
persisted as the parsed effect list in BE NBT, not upstream's
`PotionContents` codec under `potionData` (deviation recorded in the gate
log P2); its `fill` block state follows the source jar's steps.

## 11. Slice 5 findings: the vitalic sourcelink (2026-12-13)

Read at the same upstream commit (`d2d1401cff26fbe7c9a40b063a21aafbdb911496`):

| Upstream file | Behaviour taken |
|---|---|
| `common/block/tile/VitalicSourcelinkTile.java:36-53` | tick: super (100t push), then every 60t scan `AgeableMob` in `AABB(block).inflate(15)`; each baby not blacklisted with `age < 0` is aged `min(0, age+500)` and credits +10 (no capacity guard; Quark poisoned-potato branch inert without Quark) |
| `common/block/tile/VitalicSourcelinkTile.java:55-59` | `BabyEntitySpawnEvent` -> 600 mana via the event queue at the parent's block position |
| `common/block/tile/VitalicSourcelinkTile.java:61-68` | `LivingDeathEvent` -> 200 mana (skips client side, `IDispellable`, `ISummon`, death-blacklist) via the event queue at the dead mob's block position |
| `api/source/SourcelinkEventQueue.java:28-48` + `common/block/tile/SourcelinkTile.java:86-88` + `api/util/BlockUtil.java:43-50` | first registered tile of the class with `eventInRange` (Euclidean block-position distance <= 15) and `canAcceptSource()` receives the amount, then break |
| `common/datagen/EntityTagProvider.java:51-62` | both vitalic blacklists = the four weald walkers (not carried here, inert) |
| `common/block/VitalicSourcelinkBlock.java:46-53` | noOcclusion block, BE = VitalicSourcelinkTile |
| `common/datagen/RecipeDatagen.java:377-384` | shaped gold/source-gem/glistering melon slice (source gem uses the slice-1 amethyst stand-in) |

Numbers that must not drift: passive period 60 ticks (after the 100-tick
push in the same tick), passive box = block AABB inflated by 15 (a cube,
unlike the sphere-15 event range), age step +500 capped at 0, +10 source
per baby per pass, breeding 600, death 200. At the Horizon pin
(`11cd443`) there is no typed mob-age read/write: the age is the saved
`Age` key read/written through `EntityRef::nbt`/`merge_nbt` (the
actuallyadditions feeder's `InLove` precedent), and `MobRef::set_baby`
only jumps to the -24000/0 endpoints. Measured in game: a pig summoned
at Age -500 beside the link reaches Age 0 in one pass and raises the jar
by exactly 10; a death beside it raises the jar by exactly 200; a
breeding beside it by exactly 600. All five sourcelinks now exist; the
remaining blocked rows are the arcane pedestal intake
(`blocked(ars_nouveau:arcane_pedestal)`), the volcanic bonus items, and
the registered-potion expansion (`blocked(Host::potion_effects)`).

## 12. Slice 6 findings: the arcane pedestal (2026-12-13)

Read at the same upstream commit (`d2d1401cff26fbe7c9a40b063a21aafbdb911496`):

| Upstream file | Behaviour taken |
|---|---|
| `common/block/tile/ArcanePedestalTile.java:15-48` + `common/block/tile/SingleItemTile.java` | the tile is a plain 1-slot `Container` (`itemStack` saved stack, `getItem(0)`/`removeItem`/`setItem`); NO tick, NO intake of its own. Any credit is computed by the consuming link |
| `common/block/tile/SourcelinkTile.java:57-65` | `getSurroundingPedestals`: the closed 3x3x3 cube (`betweenClosed(below.east.north, above.west.south)`) filtered to pedestal tiles - Chebyshev <= 1 |
| `common/block/tile/MycelialSourcelinkTile.java:50-60` | after the dropped-food loop, EACH surrounding pedestal with `getSourceValue(slot) > 0` credits the food formula, then `removeItem(0,1)` + `setItem(0, craftingRemainder)`; no break, no room re-check (store clamps) |
| `common/block/tile/VolcanicSourcelinkTile.java:47-57,61-87` | after the dropped scan (which RETURNs on a consume), each surrounding pedestal with value > 0 that fits whole or from empty credits `burnTime/12`, slot := remainder; NO return after a pedestal consume. Progress double-call defect as in slice 3 - credited once here |
| `common/block/ArcanePedestal.java:47-65,68-74,141-161` | main-hand `useItemOn`: empty hand takes the stack back as an item entity at the player; held item pops the old stack at the player and takes exactly 1 from the selected slot; breaking drops the held stack. Analog signal 15 / `hasSignal` and facing/waterlogged states are render/redstone only - not ported |
| `setup/registry/BlockRegistry.java:343,345` | `ARCANE_PEDESTAL` block+item and its tile type (shared upstream with the arcane platform - the platform is not carried here) |
| `common/datagen/RecipeDatagen.java:76-79` | shaped `xzx/yxy/yxy`: sourcestone (stone stand-in), `c:nuggets/gold` (gold ingot stand-in), source gem (amethyst stand-in) |

Numbers that must not drift: the pedestal pass runs inside the links' own
intake passes (%40 mycelial after dropped food, %20 volcanic after dropped
fuel with no dropped consume), the scan cube is Chebyshev <= 1 around the
link, and the values are the links' own (bread 91, coal 133 - PROPERTIES of
the slot item, read at the pin through `food_of`/`item_burn_time` from the
stored item key, never off a dropped entity). The slot item's crafting
remainder replaces the slot on consume (`Host::item_crafting_remainder`);
stack components of a placed item are not preserved (parsed id+count slot,
the slice-4 potion-jar storage deviation). At the Horizon pin the place
extract runs in survival: a creative hand's `ItemAccess.extract` gives
without losing, unlike upstream's unconditional `Inventory.removeItem`.

## Upstream defects fixed

- **Volcanic progress double-count** (`VolcanicSourcelinkTile.java:34-35,62,84`):
  `getSourceValue` mutates `this.progress` as a side effect and the tick
  calls it twice for one item (once for the value, once inside
  `canConsumeEntireItem`), so one coal credits progress twice upstream. The
  port computes (source, progress) once per candidate and credits progress
  once (coal: +1, asserted in e2e J). User-visible effect upstream is only
  faster heat for the random action, which this slice does not port; worth an
  upstream report only if the orchestrator asks.
