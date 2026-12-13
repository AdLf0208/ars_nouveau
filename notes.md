# ars_nouveau — slice 1: the source loop (sourcelink → jar → turret)

| | |
|---|---|
| Pack row | Ars Nouveau, `content`, tier `deep`, core, P0 |
| Mod version | 1.21.1-5.13.4 (`ars_nouveau-1.21.1-5.13.4.jar`, SHA-1 `50d71220…db0a`, kept in `../_shared/licence-cache/`) |
| Upstream | <https://github.com/baileyholl/Ars-Nouveau>, commit `d2d1401cff26fbe7c9a40b063a21aafbdb911496` |
| Pin | Horizon `1d63e0a5…` (slice 1) — **superseded 2026-12-13 by `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`; see the migration section at the end** |
| Licence | **code LGPL-3.0-only; assets ARR → assets-ARR split (2026-12-13): regenerate every asset, 0 jar bytes; first publication via orchestrator. Slice-1 rank-4 wording below is superseded history** (`LICENSE-NOTICE.md`) |
| Approach (`horizon/docs/modpacks.md`) | `deep` tier → behaviour port with the AE2 content-in-bundle pattern: a machines-shaped slice (block entities, ticks, a paid resource) with the smallest honest content carry |

> **Licence: the brief's premise does not hold.** The brief calls this mod
> "GPL-3.0-only, copyleft, publishable with the full GPL text". That is what
> `neoforge.mods.toml` says; the jar's own `META-INF/LICENSE.txt` adds a clause
> the manifest does not carry: *"All assets including textures and models are All
> Rights Reserved … You may not redistribute or modify any of the assets."*
> Under ARCHITECTURE.md §8 that makes the port **rank 4, local-only forever** —
> no registry entry, no release, no PR — regardless of the maintainer's copyleft
> approval. It was built because the orchestrator dispatched it explicitly (the
> ARR rule's exception (c)); `LICENSE-NOTICE.md` quotes the file and records what
> would be needed to publish it lawfully (the author's permission, or assets
> authored here). **Do not submit this port anywhere.**

## Why this slice

The mod is one of the largest in the pack (10,289 jar entries, 201 blockstates,
448 glyph item models, 716 recipes). The brief asks for **one spell/ritual loop
with its mana source**, chosen from the jar's inventory. The loop that closes in
three blocks — a crop-fed sourcelink, the jar that stores source, and a turret
that spends it on a real glyph cost — needs no glyph matrix, no ritual tablet and
no client screen. `FINDINGS.md` §2 records what was rejected and why.

## Class / tier and the shape taken

`deep` is right: the slice needs block entities with server ticks, cross-block-
entity state (the link pushes into the jar, the turret draws from it), a
`Game`-side cast that harms a mob, and a visible block state (`fill`) driven from
the block entity's own tick. It is neither `data` (it is all behaviour) nor
`client` (nothing here draws).

## The rules, and where they come from

| Rule | Value | Upstream |
|---|---|---|
| A grown crop is worth | 20 source | `AgronomicSourcelinkTile.cropGrow` |
| The field is sampled within | 15 blocks (sphere) | `SourcelinkTile.eventInRange` |
| A link pushes every | 100 game ticks | `SourcelinkTile.tick` |
| …to a jar within | Manhattan 5 | `SourceUtil.canGiveSource(pos, level, 5)` |
| Link store | 20,000, never receives | `SourcelinkTile.createDefaultStorage` |
| Jar store | 10,000 | `SourceJarTile.createDefaultStorage` |
| Jar `fill` | 0 empty, 1 under 1,000, `source/1000+1`, cap 11 | `SourceJarTile.updateBlock`, `SourceJar.fill` |
| Cast cost | 25 (Projectile 10 + Harm 15) | `MethodProjectile`, `EffectHarm` |
| …drawn from jars within | Manhattan 10 | `BasicSpellTurretTile.shootSpell` |
| Harm damage | 5.0 | `EffectHarm.addDamageConfig(builder, 5.0)` |
| Turret reach | 8 blocks, direct hit | **port's** (`FINDINGS.md` §5: no projectile spawn) |

## Hooks (all stamped at the pin)

| Hook (API) | Helper | What it does |
|---|---|---|
| `block_entity` (15) | `block_entity.rs` | the sourcelink, jar and turret get a block entity |
| `block_entity_ticks` (15) | `block_entity_ticks.rs` | they tick on the server |
| `block_entity_tick` (17) | `block_entity_tick.rs` | jar: `fill` state + registration; link: sample + push; turret: cast |
| `register_commands` (8) | `register_commands.rs` | `/arsnouveau info\|source` |
| `perform_command` (8) | `perform_command.rs` | runs them for the acting player |
| `content_root` (bindings as AE2/charginggadgets) | `embedded_content.rs` | writes the embedded `.hmod` and adds it to the dev list |

Helpers used inside those: `native_mod_block_entity`, `native_change_mod_block_entity`
(API 18, cross-block-entity source), `native_set_block_property_with` (API 24/33
flags), `native_mobs` / `native_set_mob_health` / `native_kill_mob` (API 37),
`native_feedback`, `native_set_block` (only through the commands and the e2e).

## Slice boundary

In: the three blocks, their block entities and ticks, source storage and transfer,
the field sampling, the jar's `fill` state, the paid cast, `/arsnouveau info|source`,
and the content half (blocks, items, carried blockstates/models/textures, loot,
recipes, lang, pickaxe tag) embedded in the `.hnmod`.

Out, with reasons, in `FINDINGS.md` §4 (other sourcelinks, glyphs/spell book,
rituals, Archwood, entities, logistics, item fill model, GeckoLib animation,
waterlogging/comparator, the charm/familiar systems).

## Deviations from upstream (full table in `FINDINGS.md` §5)

1. **A sampled field, not a growth event**: the pin has no crop-growth hook, and
   `random_tick` runs *before* growth and on `GameLevel` (which cannot write a
   mod block entity). The link samples its sphere every cycle and awards
   `grown crops × 20`. Faster and steadier than upstream; deterministic for tests.
2. **A direct hit, not a projectile entity**: no mod projectile spawn exists.
3. **The turret has no facing** (a sphere).
4. **A jar registry** (each jar registers itself) instead of a world scan of
   Manhattan 10 every tick.
5. **Vanilla recipe ingredients** (`c:` tags and `ars_nouveau:archwood_slab` are
   not carried).
6. **Full-cube collision**, no waterlogging, no comparator output.
7. **The jar item shows its empty model** (no conditional item property here).

## API gaps this slice hit (issue-shaped, `FINDINGS.md` §6)

- **No crop-growth event hook** (`CropGrowEvent.Post`): the reason for deviation 1.
- **No way to spawn a mod projectile**: the reason for deviation 2.
- **No damage source** on `native_set_mob_health`/`native_kill_mob`: no armour,
  no invulnerability frames, no knockback, no death message.

## Verification

Everything below was run in this session; each row names the artefact that holds
the proof.

| Step | Command | Result |
|---|---|---|
| Runtime TDD (red) | `cargo test --offline` in the port, before the runtime existed | **red**: 91 compile errors (`Store`, `fill_state`, `transfer`, `push_due`, `field_source`, `cast_target`, `hit`, … not found) — the log of the first run is in the session transcript |
| Runtime TDD (green) | `cargo test --offline` | **18 passed, 0 failed** (re-run after `cargo fmt`: same 18) |
| Staged plan | `python3 tools/horizon.py stage` | exit 0, `stage_changed: true`, pin `1d63e0a` |
| Game-crate compile | `python3 tools/horizon.py check` | `cargo_exit: 0` (`target/horizon-check.log`) |
| Embedded tests | `python3 tools/horizon.py test` (`game::ars_nouveau::tests`) | `cargo_exit: 0` (`target/horizon-test.log`) |
| Warnings | `grep -c warning target/horizon-check.log` after the cleanup | **0** (the first check had 4 dead-code warnings — `Store::capacity`, `manhattan_offsets`, `can_cast`, `pay_for_cast` — removed rather than silenced) |
| Content package | `cargo-horizon-mod build` + `check` | `no code: content only`; **28,221 B**, SHA-256 `83f62e2789a44614b83e464fd1422b4ac232a48885aa3dfd87a1e46f35bf3258`, **39 entries** |
| Formatting + lints | `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings` | both exit 0; `cargo fmt` was applied once after the game runs (whitespace only), then the suite and the package were rebuilt |
| Code package | `tools/package.py` (which refuses a stale embedded copy) | **35,592 B**, SHA-256 `8af91ba8c12ee7db672a2958596208965f38bdf2cfa8b400ae300af2e5c203ee`, **11 entries**, embeds `data/ars_nouveau-content.hmod` |
| Game run, default mode | `build-slot.sh e2e -- tools/e2e.sh`, binary from that lease's own build | **PASS + `EXIT:0`** — `_shared/evidence/ars_nouveau/e2e-1.log` (legs A–E) |
| Game run, one-file install | `EMBEDDED=1 tools/e2e.sh` | **PASS + `EXIT:0`** — `e2e-2-embedded.log`: the control launch (no embedded file) knows no id; the bundle writes `ars_nouveau-embedded-content.hmod` (28,221 B) byte-identical to `content/ars_nouveau.hmod`; legs A–E pass with **no `--dev-mod`** |
| Negative leg | `SELFTEST=1 tools/e2e.sh` | **FAIL + `EXIT:1`** — `e2e-3-selftest.log`: leg A's flipped assertion reads `the jar holds 3240 source, so the field is doing work`, proving the scenario can fail |
| Log gate | `python3 ports/tools/check-e2e-logs.py ars_nouveau --strict` | `3 logs, 3 ok, missing-exit 0, bad-exit 0` |
| Skills gate | `python3 ports/tools/check-skills.py --notes ports/ars_nouveau` | PASS (this file's `Skills:` line) |

**Provenance of the game runs.** `e2e-1.log` is the final default-mode run: it
went through the slot registry and forwarded to the second machine, which rebuilt
the port's game binary in that lease (`build-slot: slot 3/6`, `EXIT:0`). The
embedded and selftest legs ran the **same binary a following lease built for this
port** (`ports/_shared/build-slots/slot-2/target/fast/horizon-client`, 16:21;
`strings` finds `ars_nouveau:agronomic_sourcelink` in it, and `tools/e2e.sh`
refuses a binary without this port's ids), pinned by absolute path: no build ran
and no cache was written by those two. The reason is infrastructure, not the
port — the shared stage/target churn of 2026-11-10 (two jobs in one slot, the
`could not parse/generate dep info (os error 2)` failure, a runner edited under
the wave) made repeated builds unreliable for an hour. All three logs are the
current script: the field is grown nether wart, because wheat pops in the End
when a neighbour update reaches it (one run sampled 80 of 81 crops).

Transcript highlights (from the embedded run, the current script):

```
control: without the embedded file: no jar block, no ars_nouveau item
embedded content: 28221 B at …/.horizon-cache/ars_nouveau-embedded-content.hmod, identical to content/ars_nouveau.hmod
Agronomic sourcelink at [260, 101, 6]: source=0/20000 mature=81 t=361
Source jar at [261, 101, 6]: source=3240/10000 fill=4
Agronomic sourcelink at [280, 101, 6]: source=0/20000 mature=0 t=609
Source jar at [281, 101, 6]: source=0/10000 fill=0
Spell turret at [260, 101, -14]: casts=26 spent=650 t=680
Source jar at [261, 101, -14]: source=1350/10000 fill=2
Spell turret at [260, 101, -30]: casts=0 spent=0 t=771
Spell turret at [258, 101, 6]: casts=2 spent=50 t=1007
PASS: …
EXIT:0
```

That is upstream's arithmetic visible in game: 81 grown crops × 20 = 1,620 source
a 100-tick cycle (3,240 after two), the `fill` state `3240/1000+1 = 4`, nothing
for a link 20 blocks from the field, `source + spent = 2000` for the turret
(1,350 + 650), no casts and an untouched pig with an empty jar, and the crop-fed
loop's own turret killing its pig in 2 casts (50 source).

## Port tooling that had to change (`tools/horizon.py`)

The campaign's shared-slot churn hit this port and the tool now defends against
it, which is worth knowing before the next slice:

- the runner deletes `stage/modded` before a lease, but the mixin CLI publishes
  only the files it transformed — the port's copy fills in the pin's untouched
  files afterwards, or cargo cannot find `crates/horizon-client/src/main.rs`;
- a shared target can hold another port's `fast/horizon-client` while cargo calls
  the crate fresh, so the two entry files get a fresh mtime before the build, and
  `tools/e2e.sh` refuses a binary without this port's ids;
- cargo dep-info files that name paths which no longer exist are dropped before a
  build (the `could not parse/generate dep info` failure).

## Gaps left for the next slice

- The other four sourcelinks (mycelial needs food values, volcanic smelting burn
  times, alchemical potions, vitalic mob age).
- The jar's other machinery: waterlogging, comparator output, hopper interaction,
  and the item's fill model.
- Any of the spell system proper (glyphs, spell book, turret spell configuration),
  which is what this slice deliberately does not attempt.
- A `crop_grow` hook (upstream issue shape in `FINDINGS.md` §6) would replace the
  sampled field and make the rate exactly upstream's.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Migration slice (2026-12-13): retired `.hnmod` at `1d63e0a` → native `.hmod` at `11cd443`

Pin: Horizon `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + horizon-mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`, `api = "0.2"`, game 26.3. Evidence:
`ports/_shared/evidence/ars_nouveau/repin-11cd443/` (`gate.log`, `sdk-*.log`,
`launcher-build.log`, `provenance.log`, `e2e-default.log`, `e2e-selftest.log`).

**Licence split superseding the old rank-4 wording above.**
`python3 var/autopilot/dispatch-gate.py ars_nouveau` exits **0**:
*"licence -> assets-ARR only, code=LGPL-3.0-only: port mechanics, regenerate
every asset (0 bytes from the jar)"*; *"registry -> not on main: a first
publication"*. The 2026-11-21 assets-ARR ruling supersedes slice 1's
rank-4/local-only wording (kept above as history). Code is LGPL-3.0-only;
**every asset is regenerated** by `tools/gen_assets.py` (procedural PNG
textures, cube models, blockstates, items, lang, block declarations, loot,
recipes, tag, `icon.png`). Measured against the jar
(`ports/_shared/licence-cache/ars_nouveau-1.21.1-5.13.4.jar`, 10,289 entries):
49 generated files, 8,416 bytes total, **jar-derived asset bytes 0**
(`provenance.log`); `gen_assets.py --check` green. No publishing in this
slice: the first `.hmod` publication is the orchestrator/publisher's step.
**Publishable: yes** (LGPL-3.0 code + regenerated assets), pending that route.

**Carried unchanged:** `src/runtime.rs` is byte-identical to slice 1's
`mixins/ars_nouveau/runtime.rs` (sha256 `8a0f6a1762a35cb2…47f`, packed ==
tree per `verify-sdk-package.py`); all 18 carried tests pass on the new tree.
Slice-1 constants untouched: crop 20, sphere 15, push 100t, Manhattan 5,
link 20000, jar 10000 with `fill` 0 / <1000→1 / `source/1000+1` cap 11, cast
25, jars Manhattan 10, harm 5.0, reach 8.

**New glue (`src/lib.rs`, SDK Parts at `11cd443`):** gate-first surfaces
(`gate.log`, all FOUND, no `blocked(symbol)` for the core loop):
`Registrar::block_entity_type`/`block_entity_part` (three BE types),
`BlockEntityPart::{block_entity_ticks,block_entity_tick}` + `BlockEntityTickReply`,
crop scan via `LevelRef::block`+`block_property("age")`, jar enumeration via
`LevelRef::block_entities` (replaces slice 1's hand registry),
cross-BE `data`/`merge_data`, jar `fill` via `set_block_property`, targets via
`entities_in` + `living.health/max_health`, cast via `EntityRef::hurt`
(`minecraft:magic`), cadence via `level.game_time`, commands
`register_commands`/`run_mod_command`. Deviations kept: sampled field (no
crop-growth hook), direct hit (no projectile spawn).

**Removed from the package surface:** `mixins/`, `content/`, `ars_nouveau.hnmod`,
`rust-toolchain.toml`, `compatibility.json`, `tools/horizon.py`, `package.py/sh`,
`assemble_content.py`, `tools/audit/`, `PLAN.md` (retired format; `FINDINGS.md`
and this history stay).

**Defect found and fixed in game (upstream-defect rule):** slice 1's recipes
used the 1.21.1 `{"item": "…"}` ingredient dialect; at 26.3 the server rejects
every ingredient (`recipes: invalid ingredient`, 26 lines in the first
migration selftest log) and the recipes are dead data. The generator now emits
the 26.3 string dialect (`"minecraft:glass"`), and phase F proves all three
recipes craft with **zero** rejected ingredients in the load log.

### Ladder (all through `build-slot.sh`; `BUILD_LOCAL` unset forwarded FIRST per step)

| Step | Forwarded first | Result |
|---|---|---|
| `build` (package) | 1st attempt **failed**: remote had no signed SDK (GitHub 404) before `.horizon/` existed | scoped-local authorised for `build` after that logged failure; after the local SDK fetch synced, later forwarded builds **succeed** — final bytes built forwarded ×2, `cmp`-identical |
| `test` | forwarded | **18 passed, 0 failed** (`sdk-test.log`) |
| `lint` (clippy) | forwarded | first run 1 `borrow_deref_ref` error, fixed; rerun **0 warnings, exit 0** (`sdk-clippy.log`) |
| `fmt` | forwarded `--check` showed diffs; forwarded `cargo fmt` does not sync source back, so the exact diff hunks were applied to the tree and re-verified forwarded | **FMT-CLEAN, exit 0** (`sdk-fmt.log`) |
| `check` | forwarded `check` PASS (package verdict + sha) | — |
| `check`/`fits` | forwarded `fits` **failed** (`no SDK release for a build starting 11cd443` / signature, logged exact step) | scoped-local `check`+`fits` with `HORIZON_SDK_BASE=…/sdk/11cd443/channel`: **`11cd443  made for`, exit 0** (`sdk-check-fits.log`) |
| Package | build ×2 | **52,286 B, sha256 `26a7fe1537915d942dbd9f1a54793d136e2fe7aa7e93a6e35826b5f364d82bcf`, 58 entries**, delivered at port root `ars_nouveau.hmod`; `verify-sdk-package.py ars_nouveau` **1/1 PASS** |
| Launcher game | `launcher-game.sh build ars_nouveau` | `Compiling ars_nouveau (1 of 1)`, `native-11cd443-522a18f27041`, exit 0 (`launcher-build.log`) |

### In-game proof on the final bytes (`e2e-default.log` PASS + `EXIT:0`; `e2e-selftest.log` FAIL + `EXIT:1`)

```
control (CONTROL=1, unmodded game): without the package: no jar block, no ars_nouveau item
A  Agronomic sourcelink at [260, 101, 6]: source=0/20000 mature=81 t=426
   Source jar at [261, 101, 6]: source=4860/10000 fill=5        (3 whole 1,620 cycles, exact)
B  link 20 blocks away: mature=0, jar=0, fill=0                 (inert control)
C  Spell turret: casts=1 spent=25; jar 25 -> 0; golem 100.0 -> 95.0 hp (exactly -5.0, one cast on exactly 25)
D  empty jar: casts=0 spent=0, pig untouched at 10.0 hp         (inert control)
E  crop-fed loop turret: casts=11 spent=275, pig killed
F  all 3 recipes craft in a real crafting table (result slot 200, grid empties,
   distinctive ingredient consumed; 2 wrong-ingredient controls -> null);
   no recipe ingredient rejected at load
SELFTEST=1: FAIL: selftest: the jar holds 4860 source … EXIT:1
```

### Coverage (slice-1 families)

| Family | Status |
|---|---|
| Agronomic sourcelink field sampling (sphere 15, 20/crop, 100t) | tested — e2e A (exact cycles), B (inert) |
| Link → jar push (Manhattan 5, transfer cap) | tested — e2e A in game at distance 1; range/cap rules unit-tested (18) |
| Source jar store 10,000 + `fill` 0..11 | tested — e2e A fill=5 exact + block state, C/D fill=0 |
| Turret cast cost 25 drawn across jars (Manhattan 10) | tested — e2e C exact single cast; multi-jar draw unit-tested |
| Harm 5.0 within reach 8 | tested — e2e C parsed 100.0 → 95.0; e2e E loop kill |
| Recipes ×3 | tested — e2e F crafting table (all three; controls empty) |
| Blocks/items place + give + readback | tested — e2e give/setblock readbacks in A–E |
| Unknown id without package | tested — CONTROL leg |
| Loot tables ×3 | carried (26.3 singular condition), **not proven this slice** |
| Other sourcelinks, glyphs/spell book, rituals, Archwood, entities, logistics, jar hopper/comparator/waterlogging, item fill model | not ported (FINDINGS §4) |

## Slice 2 (2026-12-13): the mycelial sourcelink — dropped food, not eating

Pin: Horizon `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + horizon-mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`, `api = "0.2"`, game 26.3. Version
**0.2.1**. Evidence: `ports/_shared/evidence/ars_nouveau/repin-11cd443/`
(`gate-mycelial.log`, `sdk-test-red-mycelial.log`, `sdk-test-mycelial.log`,
`sdk-clippy-mycelial.log`, `sdk-fmt-mycelial.log`, `sdk-build-mycelial.log`,
`sdk-check-mycelial.log`, `sdk-fits-mycelial-forwarded.log`,
`verify-package-mycelial.log`, `provenance-mycelial.log`,
`launcher-build-mycelial.log`, `forwarded-attempt-mycelial.log`,
`mycelial-415-failure.log`, `e2e-mycelial.log`, `e2e-mycelial-selftest.log`).
Upstream read at commit `d2d1401cff26fbe7c9a40b063a21aafbdb911496` (mod
5.13.5, one patch ahead of the pack jar 5.13.4; clone deleted after the gate).

**Gate verdict — the brief premise does not hold, the artefact wins.**
The brief (and slice 1's Next-slice proposal above, kept as history) assumed
eating a food near the link feeds it through `living_entity_use_item_finish`
inside a sphere of 15. Upstream `MycelialSourcelinkTile.tick` (lines 31-62)
does no such thing: every 40 ticks, if it can accept source, it consumes one
item from each food item entity in an AABB inflated by 1 around its own
block, plus food on surrounding arcane pedestals. The only
`LivingEntityUseItemEvent.Finish` handlers are a familiar perk
(`EventHandler.java:323-331`, `FamiliarWhirlisprig.java:68-84`); the mycelial
tile never joins the event queue (`usesEventQueue` stays false, and
`eventInRange` sphere 15 gates only agronomic/vitalic events). Per-part
verdicts, each cited in `gate-mycelial.log`:

| Part | Verdict |
|---|---|
| eating -> source via `living_entity_use_item_finish` + sphere 15 | `blocked(not-upstream)`: hook FOUND at the pin (both sides, `entity` None for a player; bhc/solcarrot use it) but upstream wires no such handler to this block, so it is recorded, not wired — no invented mechanic |
| dropped-food intake (inflate-1 AABB, every 40 ticks) | FOUND: `entities_in` + `item_entity` stack/`set_stack`/`discard` |
| food -> source formula | FOUND (`getSourceValue`, lines 64-82): `11 * nutrition + (int)(30 * (saturation_modifier * 2))`; magic food (tag: source berry pie/roll, neither carried here) then +10 and +150% of the running total. Bread 5/0.6 = **91** |
| arcane pedestal intake | `blocked(ars_nouveau:arcane_pedestal)`: no pedestal block/BE in this port |
| random action (mushrooms on mycelium, dirt->mycelium at progress thresholds) | not ported this slice: driven by random tick upstream; no random-tick dispatch verified for this content block. `progress` is still counted per food fed |
| jar push (100 ticks, Manhattan 5, link 20000 never receives) | FOUND, inherited unchanged from slice 1 |

**Measured correction (pin representation, not an upstream defect):** the
first in-game run consumed exactly one bread (progress=1) but raised the jar
by 415, not 91 — 415 = 55 + 360, so the component value read as a modifier
was 6.0. Horizon's `minecraft:food` component carries the saturation
*amount* (bread 5 × 0.6 × 2 = 6.0). The glue now converts
`amount / (2 * nutrition)` back to the modifier (`runtime::saturation_modifier`,
TDD red in `sdk-test-red-saturation.log`), after which bread reads exactly
5/0.6 and the jar rises exactly 91. The failed run is kept as
`mycelial-415-failure.log`.

**What changed:** fourth block `ars_nouveau:mycelial_sourcelink` (block, BE
part, loot, pickaxe tag, recipe: gold/amethyst stand-in/mushroom stew centre
per `RecipeDatagen` with the slice-1 source-gem stand-in) generated by
`tools/gen_assets.py` (57 files, 9,967 B; jar-derived bytes **0** per
`provenance-mycelial.log`); runtime rules `food_source`, `food_progress`,
`is_magic_food`, `saturation_modifier`, `intake_due` (25 tests, was 18); glue
`tick_mycelial`/`feed_link`/`food_of` (push first like `super.tick()`, then
the 40-tick intake; the crafting remainder of a stew keeps the bowl upstream
and is **not** returned here — recorded gap, bread has no remainder).
`/arsnouveau info` gains `progress=` for this link; `/arsnouveau source`
accepts it as a filler target.

### Ladder (`BUILD_LOCAL` unset forwarded FIRST per step)

| Step | Forwarded first | Result |
|---|---|---|
| test (red) | forwarded | exit 101, missing `food_source`/`intake_due` symbols (22 errors), then the saturation-conversion red exit 101 (5 errors) |
| test | forwarded | **25 passed, 0 failed** |
| lint (clippy) | forwarded | **0 warnings, exit 0** |
| fmt | forwarded `--check` showed diffs; exact hunks applied to the tree (migration-slice precedent) and re-verified forwarded | **FMT-CLEAN, exit 0** |
| build | forwarded ×2 | **58,364 B, sha256 `05c9e184acbb04b1ef89ac388959d8d77a7e328e268fe6430589dbb060afef69`, 66 entries**, `cmp`-identical, delivered at port root |
| check | forwarded `check` PASS (package verdict + sha) | — |
| fits | forwarded **`11cd443  made for`, exit 0** — unlike the migration slice, where forwarded fits failed (`no SDK release for a build starting 11cd443`), this slice needed **no scoped-local** for check/fits | — |
| package | `verify-sdk-package.py ars_nouveau` | **1/1 PASS** (25 tests, clippy, check, fits, skills) |
| launcher game | `launcher-game.sh build ars_nouveau` | `Compiling ars_nouveau (1 of 1)`, `native-11cd443-d418207dc8c2`, exit 0 |
| e2e | forwarded **failed for that exact step** (remote runner: `ports/ars_nouveau/tools/e2e.sh: No such file or directory`, EXIT:127, `forwarded-attempt-mycelial.log`) → scoped-local leased e2e (the port's game-legs-local rule) | see below |

### In-game proof on the final bytes (`e2e-mycelial.log` PASS + EXIT:0)

```
control (CONTROL=1, unmodded game): without the package: no jar block, no ars_nouveau item
A  Agronomic sourcelink mature=81; jar source=3240/10000 fill=4 (2 whole 1,620 cycles, exact)
B  link 20 blocks away: mature=0, jar=0, fill=0                 (inert control)
C  turret casts=1 spent=25; jar 25 -> 0; golem 100.0 -> 95.0 hp (exactly -5.0)
D  empty jar: casts=0 spent=0, pig untouched at 10.0 hp         (inert control)
E  crop-fed loop turret: casts=11 spent=275, pig killed
G  ate bread ~4.5 blocks from the mycelial link (sphere 15): link source=0 progress=0,
   jar=0 after 160 ticks                                         (upstream: eating is inert)
H  1 dropped bread beside the link: consumed, progress=1,
   jar source=91/10000 fill=1                                    (exactly 11*5 + (int)(30*0.6*2) = 91)
I  bread dropped 20 blocks from a second link: progress=0, jar=0,
   bread entity remains                                         (inert control)
F  all 4 recipes craft in a real crafting table (mycelial included);
   no recipe ingredient rejected at load
SELFTEST=1: FAIL: selftest: the jar holds 4860 source ... EXIT:1 (e2e-mycelial-selftest.log)
```

### Coverage (slice-2 families)

| Family | Status |
|---|---|
| Mycelial dropped-food intake (inflate-1 AABB, 40t, formula per food) | tested — e2e H exact 91 (bread); apple/beef/golden carrot/stew arithmetic unit-tested (25) |
| Mycelial intake range bound | tested — e2e I (20 blocks away: jar 0, bread remains) |
| Eating near the link | `blocked(not-upstream)` — differential e2e G proves eating credits nothing, matching upstream; the pin hook exists but is deliberately not wired |
| Mycelial link -> jar push (100t, Manhattan 5) | tested — e2e H in game; range/cap rules unit-tested |
| Mycelial recipe + block place/give/readback | tested — e2e F crafting table, e2e G/H placement readbacks |
| Mycelial loot table | carried (26.3 singular condition), **not proven this slice** (same status as slice-1 loot) |
| Arcane pedestal intake | `blocked(ars_nouveau:arcane_pedestal)` |
| Random action (mushroom growth, dirt->mycelium conversion) | not ported (no verified random-tick dispatch for this content block); `progress` counting tested in e2e H |
| Crafting remainder returned on consume (stew bowl) | gap: consumed without returning the remainder; no verified `minecraft:crafting_remainder` read+spawn path used |
| Slice-1 families (agronomic link, jar fill, turret, recipes) | tested — e2e A-F green in the same run |

**Changelog 0.2.1:** adds the mycelial sourcelink (dropped food every 40
ticks, bread = 91 source, 100-tick jar push) and its recipe; no behaviour
change to the 0.2.0 source loop. Not published by this agent (0.2.0 was
first-published by the orchestrator/publisher, PR #2047); the orchestrator
appends this bump to the retained entry.

## Slice 3 (2026-12-13): the volcanic sourcelink — dropped fuel, one per pass

Pin: Horizon `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + horizon-mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`, `api = "0.2"`, game 26.3. Version
**0.2.2**. Evidence: `ports/_shared/evidence/ars_nouveau/repin-11cd443/`
(`gate-volcanic.log`, `sdk-test-red-volcanic.log`, `sdk-test-volcanic.log`,
`sdk-clippy-volcanic.log`, `sdk-fmt-volcanic.log`, `sdk-build-volcanic.log`,
`sdk-check-volcanic.log`, `sdk-fits-volcanic-forwarded.log`,
`verify-package-volcanic.log`, `provenance-volcanic.log`,
`launcher-build-volcanic.log`, `forwarded-attempt-volcanic.log`,
`e2e-volcanic-fail-tickrange.log`, `e2e-volcanic-fail2-tpnear.log`,
`e2e-volcanic-fail3-motion.log`, `probe-volcanic*.log` (probes 1-7),
`e2e-volcanic.log`, `e2e-volcanic-selftest.log`).
Upstream read at commit `d2d1401cff26fbe7c9a40b063a21aafbdb911496` (mod
5.13.5; clone deleted after the gate, jar kept in licence-cache).

**Gate verdict — implementable in full for the generic fuel rule.** Upstream
`VolcanicSourcelinkTile.tick` (lines 27-59): super (100t push) first, then
every 20 ticks it scans item entities in `AABB(block).inflate(1.0)`, consumes
the first positively-valued one that fits whole (`canConsumeEntireItem` or
empty link) and **returns** — at most one dropped item per pass, unlike the
mycelial link. `getSourceValue` (lines 66-87): `source = burnTime / 12` over
the SMELTING burn time (progress +1), blazing log +100, archwood log +50,
fire essence = 2000. Per-part verdicts, each cited in `gate-volcanic.log`:

| Part | Verdict |
|---|---|
| dropped-fuel intake (inflate-1 AABB, every 20 ticks, one per pass) | FOUND: `entities_in` + `item_entity` stack/`set_stack`/`discard` (slice 2) |
| burn-time value (`burnTime / 12` per fuel: coal 1600 -> 133, log 300 -> 25, stick 100 -> 8, blaze rod 2400 -> 200, lava bucket 20000 -> 1666) | FOUND dedicated pin surface: `Host::item_burn_time` (cooking_fuel `burn_time`, provider-resolved; coal's provider is 1600 / normal-burn reducer). No component spelunking needed |
| can-consume-entire guard (skip while holding source unless it fits) | FOUND in the port's own store maths (`link.source() + value <= 20000` or empty) |
| blazing log +100 / archwood log +50 / fire essence =2000 | `blocked(ars_nouveau:blazing_log)` et al.: those items/tags do not exist in this port, so the branches are inert for every obtainable item; generic fuel covers the rest |
| arcane pedestal intake | `blocked(ars_nouveau:arcane_pedestal)` (same as slice 2) |
| random action (stone -> magma >=150 progress, magma -> lava >=200) | not ported this slice (no verified random-tick dispatch); `progress` is counted (+1 per fuel) and read out |
| crafting remainder returned on consume (lava bucket -> bucket) | gap carried from slice 2: no verified remainder read+spawn path used here; coal has no remainder, and e2e F shows the *crafting* remainder (bucket in the grid) works at the pin |

**What changed:** fifth block `ars_nouveau:volcanic_sourcelink` (block, BE
part, loot, pickaxe tag, recipe: gold/amethyst stand-in/lava bucket centre
per `RecipeDatagen:151-156`) generated by `tools/gen_assets.py` (65 files,
11,548 B; jar-derived bytes **0** per `provenance-volcanic.log` — SHA-256 of
every generated file against all jar entries, zero matches); runtime rules
`fuel_source`, `fuel_progress`, `volcanic_intake_due`, `VOLCANIC_PERIOD=20`
(29 tests, was 25); glue `tick_volcanic`/`burn_fuel` (push first like
`super.tick()`, then the 20-tick one-item intake via `item_burn_time`);
`/arsnouveau info` gains the volcanic readout with `progress=`;
`/arsnouveau source` accepts the volcanic link as a filler target. Version
bump 0.2.1 -> **0.2.2** (manifest + Cargo).

### Upstream defects fixed

- **Progress double-count** (`VolcanicSourcelinkTile.java:34-35,62,84`):
  `getSourceValue` mutates `progress` as a side effect and the tick calls it
  twice per item (value + `canConsumeEntireItem`), so one coal credits
  progress twice upstream. The port computes (source, progress) once and
  credits +1 (e2e J asserts `progress=1`). Flagged in `FINDINGS.md` under
  Upstream defects fixed; upstream effect is only faster heat, and the
  random action is not ported here.

### Debugging the J leg (three failed full runs, kept as evidence)

The first J runs failed with `progress=0` while isolated probes at the same
station passed. Systematic probing (temporary sticky probe keys in the BE
NBT, probes 1-7 logs) isolated two harness facts, neither a product defect:
(1) BEs in chunks 2+ away from the player do not tick headless (far probe:
`probe_seen=0` over 226 ticks) — the player now teleports beside the station
like leg H already did; (2) summoned item entities **buoy upward** in this
game (probe6a coal: y 101.5 -> 102.65 -> 108.1 -> 110.6, exiting the box top
y=103 before the first %20 pass in the full run's deterministic RNG
sequence), and random spawn velocity drifts them sideways. The volcanic
summons therefore pin `Motion:[0.0,0.0,0.0]` (probe6a: x/z stayed exactly
268.5/-19.5) and **drop the item onto the floor** inside the box instead of
floating it (probe7: rests at y=101.42, consumed, jar exactly 133). The
probe instrumentation was removed after diagnosis; the rebuilt package is
byte-identical to the pre-probe build (sha256 `e9a07bfc…`, below).

### Ladder (`BUILD_LOCAL` unset forwarded FIRST per step)

| Step | Forwarded first | Result |
|---|---|---|
| test (red) | forwarded | exit 101, missing `fuel_source`/`volcanic_intake_due`/`VOLCANIC_PERIOD` symbols (15 errors) |
| test | forwarded | **29 passed, 0 failed** |
| lint (clippy) | forwarded | **0 warnings, exit 0** |
| fmt | forwarded `--check` showed one diff; exact hunk applied to the tree (precedent) and re-verified forwarded | **FMT-CLEAN, exit 0** |
| build | forwarded ×2 | **62,185 B, sha256 `e9a07bfcbe7f2df9fbaae3293367131bba8f6655785be2731aa7bbb2190acaf5`, 74 entries**, `cmp`-identical, delivered at port root |
| check | forwarded `check` PASS (package verdict + sha) | — |
| fits | forwarded **`11cd443  made for`, exit 0** — no scoped-local needed for check/fits (slice-2 pattern) | — |
| package | `verify-sdk-package.py ars_nouveau` | **1/1 PASS** (29 tests, clippy, check, fits, skills) |
| launcher game | `launcher-game.sh build ars_nouveau` | `Compiling ars_nouveau (1 of 1)`, `native-11cd443-7ad4fc3b7bfe`, mod 0.2.2, exit 0 |
| e2e (game leg) | forwarded **failed for that exact step** (remote runner: `ports/ars_nouveau/tools/e2e.sh: No such file or directory`, EXIT:127, `forwarded-attempt-volcanic.log`) → scoped-local leased e2e (the port's game-legs-local rule) | see below |

### In-game proof on the final bytes (`e2e-volcanic.log` PASS + EXIT:0)

```
control (CONTROL=1, unmodded game): without the package: no jar block, no ars_nouveau item
A  Agronomic sourcelink mature=81; jar source=4860/10000 fill=5 (3 whole 1,620 cycles, exact)
B  link 20 blocks away: mature=0, jar=0, fill=0                 (inert control)
C  turret casts=1 spent=25; jar 25 -> 0; golem 100.0 -> 95.0 hp (exactly -5.0)
D  empty jar: casts=0 spent=0, pig untouched at 10.0 hp         (inert control)
E  crop-fed loop turret: casts=11 spent=275, pig killed
G  ate bread ~4.5 blocks from the mycelial link: link source=0 progress=0, jar=0 (upstream differential)
H  1 dropped bread beside the mycelial link: consumed, progress=1, jar 0 -> 91 (exactly 91)
I  bread dropped 20 blocks from a second mycelial link: progress=0, jar=0, bread remains (inert)
J  1 dropped coal beside the volcanic link (floor-resting in its inflate-1
   box): consumed, progress=1, jar 0 -> 133/10000 fill=1 (exactly 1600/12)
L  bread dropped beside the same volcanic link: progress still 1,
   jar still 133, bread entity remains                          (volcanic ignores food)
K  coal dropped 20 blocks from a second volcanic link: progress=0, jar=0,
   coal entity remains                                          (inert control)
F  all 5 recipes craft in a real crafting table (volcanic included; its
   lava bucket leaves the empty bucket in the centre slot, asserted);
   no recipe ingredient rejected at load
SELFTEST=1: FAIL: selftest: the jar holds 3240 source ... EXIT:1 (e2e-volcanic-selftest.log)
```

### Coverage (slice-3 families)

| Family | Status |
|---|---|
| Volcanic dropped-fuel intake (inflate-1 AABB, 20t, one per pass, `burnTime/12`) | tested — e2e J exact 133 (coal); per-fuel arithmetic unit-tested (29) |
| Volcanic intake range bound | tested — e2e K (20 blocks away: jar 0, coal remains; player chunked between link and coal so the link ticks) |
| Food beside the volcanic link | tested — e2e L differential (bread credits nothing, jar stays 133; contrast mycelial H = 91) |
| Volcanic progress counting (+1 per fuel, credited once) | tested — e2e J/L parsed readout; upstream double-count fixed (see defects) |
| Volcanic link -> jar push (100t, Manhattan 5) | tested — e2e J in game; range/cap rules unit-tested |
| Volcanic recipe + block place/give/readback | tested — e2e F crafting table (bucket remainder in centre slot asserted), e2e J placement readback |
| Volcanic loot table | carried (26.3 singular condition), **not proven this slice** (same status as slices 1-2 loot) |
| Blazing log +100 / archwood log +50 / fire essence =2000 | `blocked(ars_nouveau:blazing_log)` — items/tags not carried by this port |
| Arcane pedestal intake | `blocked(ars_nouveau:arcane_pedestal)` |
| Random action (stone -> magma -> lava heat conversion) | not ported (no verified random-tick dispatch); `progress` counting tested in e2e J/L |
| Crafting remainder returned on consume (lava bucket -> bucket entity) | gap: consumed without returning the remainder (slice-2 gap carried); coal has no remainder. Note e2e F proves the pin handles the crafting-table remainder |
| Slices 1-2 families (agronomic link, jar fill, turret, mycelial link, recipes) | tested — e2e A-I + F green in the same run |

**Changelog 0.2.2:** adds the volcanic sourcelink (one dropped fuel every
20 ticks, worth burn time / 12 — coal = 133 source — with the 100-tick jar
push) and its lava-bucket recipe; no behaviour change to the 0.2.1 source
loop. Not published by this agent (0.2.1 was just published on retained
PR #2047 by the orchestrator); the orchestrator appends this bump to the
retained entry (publisher resolves it).

## Slice 4 (2026-12-13): the alchemical sourcelink — drain a potion jar, not a dropped item

Pin: Horizon `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + horizon-mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`, `api = "0.2"`, game 26.3. Version
**0.2.3**. Evidence: `ports/_shared/evidence/ars_nouveau/repin-11cd443/`
(`gate-alchemical.log`, `sdk-test-red-alchemical.log`,
`sdk-test-alchemical.log`, `sdk-clippy-alchemical.log`,
`sdk-fmt-alchemical.log`, `sdk-build-alchemical.log`,
`sdk-check-alchemical.log`, `verify-package-alchemical.log`,
`provenance-alchemical.log`, `launcher-build-alchemical.log`,
`forwarded-attempt-alchemical.log`, `probe-alchemical.sh`,
`probe-alchemical1.log`, `probe-alchemical2.log`, `e2e-alchemical.log`,
`e2e-alchemical-selftest.log`).
Upstream read at commit `d2d1401cff26fbe7c9a40b063a21aafbdb911496` (mod
5.13.5; clone deleted after the gate, jar kept in licence-cache).

**Gate verdict — the brief premise does not hold again, the artefact wins.**
The brief assumed a dropped-item intake in an inflate-1 box (volcanic copy).
`AlchemicalSourcelinkTile.tick` (lines 22-44) has no dropped-item intake at
all: super (100t push) first, then every 20 ticks it drains 100 units from
the first `PotionJarTile` within Manhattan 1 of the cell **below** the link
holding at least 100 (`findNearbyPotion`, lines 46-55), and credits
`75 + sum(duration/50 + amplifier*250 + 150 per effect)`, multiplied by
`2.1^distinct` when more than one distinct effect type is present
(`source *= Math.pow(2.1, size)`, line 36). Per-part verdicts, each cited
in `gate-alchemical.log`:

| Part | Verdict |
|---|---|
| alchemical link intake (super push, then %20 drain of jar-below) | FOUND: BE scan of the below cell's Manhattan-1 neighbourhood + cross-BE `data`/`merge_data` (slices 1-3 pattern) |
| potion jar block/BE (hard dependency) | FOUND as content block + BE Part with the same `fill` 0..11 declaration; contents stored as the parsed effect list (storage deviation below) |
| potion jar fill (`useItemOn` bottle +100, glass bottle back) | FOUND: `BlockPart::use_item_on` + `ItemPlace::PlayerHand` transaction; creative branch via `has_infinite_materials`. Empty-by-bottle and tipped-arrow branches not ported (gaps below) |
| value: potion `custom_effects` | FOUND: read as raw `Tag` from the stack's `minecraft:potion_contents` patch (or the item's default component) |
| value: registered potion id expansion (`getAllEffects`) | `blocked(Host::potion_effects)`: no such symbol in the pin's surface (`surface.json` has no `PotionContents` type; vocab grep finds only `living_potion_affected`). A standard brewed potion (id only) fills the jar and drains for the 75 base only in this slice — recorded gap, no invented vanilla table |
| arcane pedestal intake | not applicable upstream (the alchemical tile has none) |
| wand lock | not ported (no wand); jar never locked here |

**What changed:** sixth block `ars_nouveau:alchemical_sourcelink` plus the
feeder block `ars_nouveau:potion_jar` (both generated by
`tools/gen_assets.py`: 103 files, 18,454 B; jar-derived bytes **0** per
`provenance-alchemical.log`; recipes per `RecipeDatagen:369-374` gold/
amethyst stand-in/brewing stand and `:196-198` shapeless source jar +
amethyst stand-in for the abjuration essence); runtime rules
`potion_source`, `alchemical_intake_due`, `alchemical_accepts`,
`potion_jar_ready`, `potion_can_accept`, `potion_add`, `potion_remove`
(39 tests, was 29); glue `tick_alchemical`/`drain_potion_jar` and the
potion jar's `use_item_on` fill; `/arsnouveau info` gains the alchemical
readout and the potion jar readout (`fill_amount=`, `effects=`, `potion=`);
`/arsnouveau source` accepts the alchemical link as a filler target.
Version bump 0.2.2 -> **0.2.3** (manifest + Cargo).

### Debugging legs M/N/O (probe-kept)

Probe 1 isolated the first M failure: `ctl interact` raycasts, and with the
jar in the floor the link above occludes every face (`probe-alchemical1.log`);
the station therefore raises the jar one level (jar at feet level, link
above it) so the west face is reachable — probe 2 then filled 100 and drained
for exactly 249 per 100 (`probe-alchemical2.log`). Two further harness
facts, both fixed in the script, no product defect: station M originally sat
within Manhattan 5 of the mycelial jar, which sorts first and took the
249 push (moved to z=-8); and leg N's leftover water bottle was what
`ctl select` picked in leg O (the fill helper now clears potions first).
Leg A's block-state/fill pair also gained a retry loop for a push cycle
landing between the two reads (pre-existing race, assertion unchanged).

### Ladder (`BUILD_LOCAL` unset forwarded FIRST per step)

| Step | Forwarded first | Result |
|---|---|---|
| test (red) | forwarded | exit 101, missing `potion_source`/`PotionContents`/period symbols |
| test | forwarded | **39 passed, 0 failed** (one `potion_remove` floor bug found by its own test and fixed) |
| lint (clippy) | forwarded | **0 warnings, exit 0** |
| fmt | forwarded `--check` showed diffs; exact hunks applied to the tree (precedent) and re-verified forwarded | **FMT-CLEAN, exit 0** |
| build | forwarded ×2 | **80,962 B, sha256 `beea55f0c824e96b34c0dd68e3473bbbbcdc96e8028e524c46778da9a7387128`, 112 entries**, `cmp`-identical, delivered at port root |
| check | forwarded PASS: `ars_nouveau 0.2.3 (native-mod, format native-1/11cd443.../e59da909..., for 26.3)`, 80962 B sha matches | — |
| fits | forwarded **`11cd443  made for`, exit 0** (logged in `sdk-check-alchemical.log`) — no scoped-local needed | — |
| package | `verify-sdk-package.py ars_nouveau` | **1/1 PASS** (39 tests, clippy, check, fits, skills) |
| launcher game | `launcher-game.sh build ars_nouveau` | `Compiling ars_nouveau (1 of 1)`, `native-11cd443-a1494766bc60`, mod 0.2.3, exit 0 |
| e2e (game leg) | forwarded **failed for that exact step** (remote runner: `ports/ars_nouveau/tools/e2e.sh: No such file or directory`, EXIT:127, `forwarded-attempt-alchemical.log`) → scoped-local leased e2e (the port's game-legs-local rule) | see below |

### In-game proof on the final bytes (`e2e-alchemical.log` PASS + EXIT:0)

```
control (CONTROL=1, unmodded game): without the package: no jar block, no ars_nouveau item
A  Agronomic sourcelink mature=81; jar source=4860/10000 fill=5 (3 whole 1,620 cycles, exact)
B  link 20 blocks away: mature=0, jar=0, fill=0                 (inert control)
C  turret casts=1 spent=25; jar 25 -> 0; golem 100.0 -> 95.0 hp (exactly -5.0)
D  empty jar: casts=0 spent=0, pig untouched at 10.0 hp         (inert control)
E  crop-fed loop turret: casts=11 spent=275, pig killed
G  ate bread ~4.5 blocks from the mycelial link: link source=0 progress=0, jar=0 (upstream differential)
H  1 dropped bread beside the mycelial link: consumed, progress=1, jar 0 -> 91 (exactly 91)
I  bread dropped 20 blocks from a second mycelial link: progress=0, jar=0, bread remains (inert)
J  1 dropped coal beside the volcanic link: consumed, progress=1, jar 0 -> 133 (exactly 1600/12)
L  bread dropped beside the same volcanic link: progress still 1, jar still 133, bread remains (volcanic ignores food)
K  coal dropped 20 blocks from a second volcanic link: progress=0, jar=0, coal remains (inert control)
M  1 custom strength potion bottle (1200 ticks, amp 0) on the potion jar:
   fill_amount 100, effects=1; drained to 0, jar 0 -> 249 (exactly 75+24+150)
N  water potion on the jar: refused (fill=0, effects=0), link source=0, jar=0 (inert)
O  filled jar 2 blocks from the below-cell: fill stays 100, link source=0, jar=0 (inert)
F  all 7 recipes craft in a real crafting table (alchemical + potion jar included);
   no recipe ingredient rejected at load
SELFTEST=1: FAIL: selftest: the jar holds 4860 source ... EXIT:1 (e2e-alchemical-selftest.log)
```

### Coverage (slice-4 families)

| Family | Status |
|---|---|
| Alchemical drain of the potion jar below (Manhattan 1 of below-cell, %20, -100 per pass) | tested — e2e M exact 249 (one custom strength effect); multi-effect/multiplier arithmetic unit-tested (39) |
| Potion jar fill by bottle (`useItemOn` +100, contents match, water refused) | tested — e2e M fill 100/effects=1 (creative bottle kept, upstream branch); e2e N water refused |
| Alchemical drain range bound | tested — e2e O (jar 2 blocks from the below-cell: fill stays 100, jar 0) |
| Alchemical link -> jar push (100t, Manhattan 5) | tested — e2e M in game; range/cap rules unit-tested |
| Registered-potion value (potion id expansion) | `blocked(Host::potion_effects)` — brewed potions drain for the 75 base only this slice (gate P4) |
| Potion jar empty-by-bottle / tipped arrows / wand lock | not ported this slice (gaps; the alchemical drain empties the jar itself) |
| Alchemical + potion jar recipes, block place/give/readback | tested — e2e F crafting table (both new recipes), e2e M/N/O placement + info readbacks |
| Alchemical + potion jar loot tables | carried (26.3 singular condition), **not proven this slice** (same status as slices 1-3 loot) |
| Blazing log / archwood / fire essence (volcanic) | `blocked(ars_nouveau:blazing_log)` unchanged — items/tags not carried |
| Arcane pedestal intake | `blocked(ars_nouveau:arcane_pedestal)` unchanged (not applicable to alchemical upstream) |
| Slices 1-3 families (agronomic link, jar fill, turret, mycelial/volcanic links, recipes) | tested — e2e A-L + F green in the same run |

**Changelog 0.2.3:** adds the alchemical sourcelink and its potion jar (a
potion bottle fills the jar by 100; the link drains 100 every 20 ticks for
75 plus each custom effect's duration/50 + amplifier*250 + 150, multiplied
by 2.1^distinct past one effect — a strength-1200 bottle is worth 249 —
and pushes to a jar every 100 ticks) and both recipes; no behaviour change
to the 0.2.2 source loop. Standard brewed potions currently drain for the
75 base only (`blocked(Host::potion_effects)`). Not published by this agent
(0.2.2 was just published on retained PR #2065 by the orchestrator per the
brief; the publisher resolves the retained PR); the changelog file for the
publisher is `var/autopilot/changelog-ars_nouveau-0.2.3.txt`.

## Slice 5 (2026-12-13): the vitalic sourcelink — aged babies, breeding and death

Pin: Horizon `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + horizon-mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`, `api = "0.2"`, game 26.3. Version
**0.2.4**. Evidence: `ports/_shared/evidence/ars_nouveau/repin-11cd443/`
(`gate-vitalic.log`, `sdk-test-red-vitalic.log`, `sdk-test-vitalic.log`,
`sdk-clippy-vitalic.log`, `sdk-fmt-vitalic.log`, `sdk-build-vitalic.log`,
`sdk-check-vitalic.log`, `sdk-fits-vitalic-forwarded.log`,
`verify-package-vitalic.log`, `provenance-vitalic.log`,
`launcher-build-vitalic.log`, `forwarded-attempt-vitalic.log`,
`probe-vitalic-m.sh/.log`, `probe-vitalic-age.sh/.log`,
`e2e-vitalic-fail*.log` (fail1-minteract, fail2/fail3-mdrainrace,
fail4-minteract, fail5-ageparse, fail6-forcedage, fail7-cubeshare,
fail8-initialrace, fail9-feedB, fail10-cowmatch, fail11-minteract2),
`e2e-vitalic.log`, `e2e-vitalic-selftest.log`).
Upstream read at commit `d2d1401cff26fbe7c9a40b063a21aafbdb911496` (mod
5.13.5; clone deleted after the gate, jar kept in licence-cache).

**Gate verdict — three sources, all landable; no dropped-item intake.**
`VitalicSourcelinkTile.tick` (lines 36-53): super push (100t) first, then
every 60 ticks every baby `AgeableMob` in `AABB(block).inflate(15)` is aged
`min(0, age+500)` and credits 10 (no capacity guard; the store clamps).
Breeding (`BabyEntitySpawnEvent`, :55-59) credits 600 and death
(`LivingDeathEvent`, :61-68) 200 through `SourcelinkEventQueue` to the
first accepting vitalic link within sphere 15 (`eventInRange`,
`BlockUtil.distanceFrom` = Euclidean block-position distance). Per-part
verdicts, each cited in `gate-vitalic.log`:

| Part | Verdict |
|---|---|
| passive baby aging (%60, inflate-15 cube, +500 age, +10/baby) | FOUND via saved NBT: `LivingRef::baby` read + `Age` key through `EntityRef::nbt`/`merge_nbt` (the feeder port's `InLove` precedent at this pin). Typed `MobRef::age`/`MobRef::set_age` ABSENT — recorded `blocked(MobRef::set_age)` as a typed call; `MobRef::set_baby` exists but only jumps to -24000/0 and cannot express +500 steps. Age-key presence narrows to ageable mobs (no typed ageable-class query exists) |
| breeding +600 | FOUND: `Hooks::baby_entity_spawn` (parent id resolved via `host.entity`/`level`/`block_position`; first accepting link in sphere 15, sorted order vs upstream's hash-set walk) |
| death +200 | FOUND: `Hooks::living_death` (evilcraft precedent); dispellable/summon/blacklist filters inert for carried kinds (blacklist checked anyway) |
| growth/death blacklists | inert: the four weald walkers are not carried (checked in runtime) |
| registered-potion expansion | unchanged: `blocked(Host::potion_effects)` (slice 4, not retried) |
| arcane pedestal | not applicable to this tile upstream; `blocked(ars_nouveau:arcane_pedestal)` unchanged |

**What changed:** seventh block `ars_nouveau:vitalic_sourcelink` (block, BE
part, loot, pickaxe tag, recipe: gold/amethyst stand-in/glistering melon
centre per `RecipeDatagen:377-384`) generated by `tools/gen_assets.py`
(111 files, 19,958 B; jar-derived bytes **0** per `provenance-vitalic.log`);
runtime rules `vitalic_age_step`, `vitalic_intake_due`, `vitalic_blacklisted`,
`event_in_range`, `vitalic_can_accept`, period/amount consts (45 tests,
was 39); glue `tick_vitalic`/`age_babies` (push first, then the %60 scan;
age written only on a successful `merge_nbt`, credit clamped by the
store) and the two event hooks crediting through `credit_vitalic_event`;
`/arsnouveau info` gains the vitalic readout, `/arsnouveau source` accepts
it as a filler target. Version bump 0.2.3 -> **0.2.4** (manifest + Cargo).
All five sourcelinks now exist.

### Debugging legs P/Q/R/S and the M-leg harness (all probe-kept)

Eight fault lines, none a product defect (the aging, credits and pushes
measured exact once the harness was sound): (1) the far station at z=-18
shared an inflate-cube edge with P's baby, which that link aged and
credited instead (`fail7-cubeshare`); the far link moved to (254,-34) so
both cubes/spheres are disjoint. (2) `Age` readback: the whole-compound
grep matched `ForcedAge: 0` (`\bAge:` fixes it, `probe-vitalic-age.log`),
and `name=` selectors do not match JSON custom names (position selectors
used). (3) The initial Age read races the first %60 pass. (4) Leg M's
interact: held-item selection lag under load (verified-held loop), the
drain racing the fill read (drain staged off with a full link/jar while
the fill is asserted, then zeroed for the real drain), and aimless
raycasts (look-at-block before interact) — `probe-vitalic-m.log` shows
the same sequence landing cleanly in isolation. (5) Breeding: a per-cow
`InLove` position check matched the other cow (`fail10-cowmatch`); the
rounds now feed every adult in a widened window unconditionally and let
the link's own reading judge. R stages deterministically: jar full +
link at capacity-600, so the breeding credit fills the link exactly and
the newborn's passive +10s clamp at the full link; the jar is then set
to 9,400 and the next push must land exactly 600.

### Ladder (`BUILD_LOCAL` unset forwarded FIRST per step)

| Step | Forwarded first | Result |
|---|---|---|
| test (red) | forwarded | exit 101, missing vitalic symbols (28 errors) |
| test | forwarded | **45 passed, 0 failed** |
| lint (clippy) | forwarded | **0 warnings, exit 0** |
| fmt | forwarded `--check` showed diffs; exact hunks applied to the tree (precedent) and re-verified forwarded | **exit 0** |
| build | forwarded ×2 | **87,411 B, sha256 `eb9d08df5178e9797b520969f713375605ef7fd0f8f7eb8a73da9147388acc1e`, 120 entries**, `cmp`-identical, delivered at port root |
| check | forwarded PASS: `ars_nouveau 0.2.4 (native-mod, format native-1/11cd443.../e59da909..., for 26.3)`, 87411 B sha matches | — |
| fits | forwarded **`11cd443  made for`, exit 0** (`sdk-fits-vitalic-forwarded.log`) — no scoped-local needed | — |
| package | `verify-sdk-package.py ars_nouveau` | **1/1 PASS** (45 tests, clippy, check, fits, skills) |
| launcher game | `launcher-game.sh build ars_nouveau` | `Compiling ars_nouveau (1 of 1)`, `native-11cd443-1d64ed957345`, mod 0.2.4, exit 0 |
| e2e (game leg) | forwarded **failed for that exact step** (remote runner: `ports/ars_nouveau/tools/e2e.sh: No such file or directory`, EXIT:127, `forwarded-attempt-vitalic.log`) → scoped-local leased e2e (the port's game-legs-local rule) | see below |

### In-game proof on the final bytes (`e2e-vitalic.log` PASS + EXIT:0)

```
control (CONTROL=1, unmodded game): without the package: no jar block, no ars_nouveau item
A  Agronomic sourcelink mature=81; jar source=4860/10000 fill=5 (3 whole 1,620 cycles, exact)
B  link 20 blocks away: mature=0, jar=0, fill=0                 (inert control)
C  turret casts=1 spent=25; jar 25 -> 0; golem 100.0 -> 95.0 hp (exactly -5.0)
D  empty jar: casts=0 spent=0, pig untouched at 10.0 hp         (inert control)
E  crop-fed loop turret: casts=11 spent=275, pig killed
G  ate bread ~4.5 blocks from the mycelial link: link source=0 progress=0, jar=0 (upstream differential)
H  1 dropped bread beside the mycelial link: consumed, progress=1, jar 0 -> 91 (exactly 91)
I  bread dropped 20 blocks from a second mycelial link: progress=0, jar=0, bread remains (inert)
J  1 dropped coal beside the volcanic link: consumed, progress=1, jar 0 -> 133 (exactly 1600/12)
L  bread beside the same volcanic link: progress still 1, jar still 133, bread remains (volcanic ignores food)
K  coal dropped 20 blocks from a second volcanic link: progress=0, jar=0, coal remains (inert control)
M  1 custom strength potion bottle (1200 ticks, amp 0) on the potion jar:
   fill_amount 100, effects=1; drained to 0, jar 0 -> 249 (exactly 75+24+150)
N  water potion on the jar: refused (fill=0, effects=0), link source=0, jar=0 (inert)
O  filled jar 2 blocks from the below-cell: fill stays 100, link source=0, jar=0 (inert)
P0 baby pig (Age -492) 20 blocks from the far vitalic link: far link source=0, jar=0 (inert)
P  1 baby pig beside the link (Age -492): aged to Age 0 in one +500 pass
   (220 natural ticks from -500 reach only -280), jar 0 -> 10 (exactly one
   +10 pass); as an adult it then credits nothing (jar still 10 after 220t)
Q  that pig killed beside the link: jar 10 -> 210 (exactly +200 death credit)
R  two wheat-fed cows breed beside the link (jar full, link 19400):
   link 19400 -> 20000 (exactly +600 breeding credit); jar set to 9400,
   next push -> 10000 (exactly +600)
S  the far baby killed 20 blocks from the far link: far link source=0,
   jar=0 (inert, outside sphere 15)
F  all 8 recipes craft in a real crafting table (vitalic included);
   no recipe ingredient rejected at load
SELFTEST=1: FAIL: selftest: the jar holds 3240 source ... EXIT:1 (e2e-vitalic-selftest.log)
```

### Coverage (slice-5 families)

| Family | Status |
|---|---|
| Vitalic passive baby aging (inflate-15 cube, %60, +500 age, +10/baby) | tested — e2e P exact one pass (−492→0, jar +10), adult differential inert, P0 out-of-box inert; age-step arithmetic unit-tested (45) |
| Vitalic breeding credit (+600, sphere 15, first accepting link) | tested — e2e R exact (link 19400→20000, jar 9400→10000) |
| Vitalic death credit (+200, sphere 15) | tested — e2e Q exact delta 10→210; S far-death differential inert |
| Vitalic link -> jar push (100t, Manhattan 5) | tested — e2e P/Q/R in game; range/cap rules unit-tested |
| Vitalic recipe + block place/give/readback | tested — e2e F crafting table, e2e P placement readback |
| Vitalic loot table | carried (26.3 singular condition), **not proven this slice** (same status as slices 1-4 loot) |
| Typed mob-age surface | `blocked(MobRef::set_age)` as a typed call — landed via the saved `Age` key (`EntityRef::nbt`/`merge_nbt`, feeder precedent); `MobRef::set_baby` endpoints cannot express +500 steps |
| Registered-potion value (potion id expansion) | `blocked(Host::potion_effects)` unchanged (slice 4) |
| Blazing log / archwood / fire essence (volcanic) | `blocked(ars_nouveau:blazing_log)` unchanged |
| Arcane pedestal intake (mycelial/volcanic) | `blocked(ars_nouveau:arcane_pedestal)` unchanged (not applicable to vitalic upstream) |
| Slices 1-4 families (agronomic/mycelial/volcanic/alchemical links, jar fill, turret, potion jar, recipes) | tested — e2e A-O + F green in the same run |

**Changelog 0.2.4:** adds the vitalic sourcelink and its recipe (a baby
beside it is aged 500 ticks every 60 ticks for 10 source, a breeding
beside it credits 600 and a death 200, all within sphere 15 / the
inflate-15 cube, pushed to a jar every 100 ticks); no behaviour change
to the 0.2.3 source loop. Standard brewed potions still drain for the
75 base only (`blocked(Host::potion_effects)`). Not published by this
agent (0.2.3 was just published on retained PR #2073 per the brief; the
publisher resolves the retained PR); the changelog file for the
publisher is `var/autopilot/changelog-ars_nouveau-0.2.4.txt`.

## Next slice

**Slice 6 — the arcane pedestal, gate first** (coverage rows above:
`blocked(ars_nouveau:arcane_pedestal)` on the mycelial and volcanic
links; FINDINGS §4 logistics family). Read `ArcanePedestalTile` upstream
semantics before designing (surrounding-pedestal scan in
`SourcelinkTile.getSurroundingPedestals`, what each link takes from a
pedestal: mycelial food, volcanic fuel), then gate the pin's container/
item surfaces per part; absent surface -> `blocked(<symbol>)` with the
gate log, keeping 0.2.4 legs green. It fits the tier because the
sourcelink tick + BE-item patterns are established; this slice would
add the pedestal block, its item slot and the two intake paths. In-game
assertion (values gated on the read): one food on a pedestal beside the
mycelial link raises its jar by exactly the upstream-cited amount
(parsed `/arsnouveau info` delta, pedestal emptying per rule); the same
food on a pedestal beside the volcanic link credits its fuel value only
for fuel; a pedestal outside the surrounding 3x3x3 credits nothing.
Harness notes carried over: stand the player in the station chunk;
verify held items before `ctl interact` fills and aim with
`look-at-block` (slice 5 probes).

## Slice 6 (2026-12-13): the arcane pedestal — the links read its slot

Pin: Horizon `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + horizon-mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`, `api = "0.2"`, game 26.3. Version
**0.2.5** (not published by this agent; 0.2.4 was just published, PR #2091 -
the publisher appends this bump to the retained entry). Evidence:
`ports/_shared/evidence/ars_nouveau/repin-11cd443/`
(`gate-pedestal.log`, `sdk-test-red-pedestal.log`, `sdk-test-pedestal.log`,
`sdk-clippy-pedestal.log`, `sdk-fmt-pedestal.log`, `sdk-build-pedestal.log`,
`sdk-check-pedestal.log`, `sdk-fits-pedestal-forwarded.log`,
`verify-package-pedestal.log`, `provenance-pedestal.log`,
`launcher-build-pedestal.log`, `probe-pedestal-forwarded.log`,
`probe-pedestal-forwarded2.log`, `probe-pedestal.sh`/`probe-pedestal.log`,
`probe-pedestal-fail1-void.log`, `probe-pedestal-fail2-unloaded.log`,
`forwarded-attempt-pedestal.log`,
`e2e-pedestal-fail1.log`, `e2e-pedestal-fail2-turretjar.log`,
`e2e-pedestal.log`, `e2e-pedestal-selftest.log`).
Upstream read at commit `d2d1401cff26fbe7c9a40b063a21aafbdb911496` (mod
5.13.5; clone deleted after the gate, jar kept in licence-cache).

**Gate verdict — the pedestal has no intake of its own; both links read it.**
`ArcanePedestalTile` is a plain 1-slot container (`SingleItemTile`,
`ArcanePedestalTile.java:15-48`): no tick, no credit. `SourcelinkTile.
getSurroundingPedestals` (`SourcelinkTile.java:57-65`) scans the closed
3x3x3 cube around a link. Inside the mycelial %40 pass, after its dropped
food, each surrounding pedestal with a positive food value credits the food
formula and has its slot replaced by the crafting remainder
(`MycelialSourcelinkTile.java:50-60,64-82`). Inside the volcanic %20 pass,
after the dropped scan (which returns on a consume), each surrounding
pedestal with a positive fuel value that fits whole or from empty credits
`burnTime / 12` the same way, with no return between pedestals
(`VolcanicSourcelinkTile.java:47-57,61-87`). Per-part verdicts, each cited
in `gate-pedestal.log`:

| Part | Verdict |
|---|---|
| pedestal block/BE (1-slot holder, place-one main-hand, take-back, replace pops old at player, break drops held) | FOUND: `BlockPart::use_item_on` + `PlayerHand` transaction, `Hooks::right_click_block` for the empty-hand branch (the Part's replace hook routes empty hands to `useWithoutItem`), `level_spawn_item` for the pops, `BlockPart::on_destroyed_by_player` for break-drop |
| surrounding scan (Chebyshev <= 1 cube) | FOUND: `LevelRef::block_entities` enumeration filtered by the runtime `pedestal_in_range`/`pedestal_positions` rule; order sorted (upstream `betweenClosed` order) |
| mycelial pedestal credit (food formula, every positive pedestal, %40 after dropped) | FOUND (reuses `food_of`/`food_source`): bread = **91** |
| volcanic pedestal credit (burn/12, fits-whole-or-empty guard, %20 after dropped, no return) | FOUND (reuses `item_burn_time`/`fuel_source`): coal = **133**; progress credited once (upstream double-call defect, gate P4) |
| crafting remainder into the slot | FOUND: `Host::item_crafting_remainder` (data read); `pedestal_after_consume` mirrors upstream `removeItem`+`setItem` |
| blazing log +100 / archwood +50 / fire essence =2000 (volcanic pedestal slot) | `blocked(ars_nouveau:blazing_log)` unchanged — items/tags not carried |
| registered-potion expansion | `blocked(Host::potion_effects)` **unchanged** (slice 4 row stands) |
| arcane platform (mini pedestal sharing the tile upstream), enchanting apparatus/imbuement/scryers/wixie pedestal consumers, facing/waterlogged states, comparator signal 15, custom name | not ported (recorded gaps in FINDINGS §12) |

**What changed:** ninth block `ars_nouveau:arcane_pedestal` (block, BE Part
with place/take/replace/break-drop, loot, pickaxe tag, recipe: stone/
gold-ingot/amethyst stand-ins per `RecipeDatagen:76-79`) generated by
`tools/gen_assets.py` (119 files, 21,454 B; jar-derived bytes **0** per
`provenance-pedestal.log`); runtime rules `pedestal_in_range`,
`pedestal_positions`, `pedestal_after_consume` (49 tests, was 45); glue
`feed_pedestals` (mycelial, after dropped food) and `burn_pedestal_fuel`
(volcanic, only when no dropped fuel was consumed), `pedestal_click` /
`pedestal_take_back` / break-drop spawn, `/arsnouveau info` pedestal
readout (`item=`/`count=`). Place/take run in survival in the e2e: at this
pin a creative hand's extract gives without losing (gate S2), unlike
upstream's unconditional `Inventory.removeItem`; survival takes exactly 1.
Version bump 0.2.4 -> **0.2.5** (manifest + Cargo).

### Ladder (`BUILD_LOCAL` unset forwarded FIRST per step)

| Step | Forwarded first | Result |
|---|---|---|
| test (red) | forwarded | exit 101, missing `pedestal_in_range`/`pedestal_positions`/`pedestal_after_consume` (15 errors) |
| test | forwarded | **49 passed, 0 failed** |
| lint (clippy) | forwarded | **0 warnings, exit 0** |
| fmt | forwarded `--check` showed 6 diffs; exact hunks applied to the tree (precedent) and re-verified forwarded | **FMT-CLEAN, exit 0** |
| build | forwarded ×2 | **95,036 B, sha256 `4e1397d88798df301e0b0f90df5d7e20ddb7dc418a2c53a5beab0ee1902f88fb`, 128 entries**, `cmp`-identical, delivered at port root |
| check | forwarded PASS: `ars_nouveau 0.2.5 (native-mod, format native-1/11cd443.../e59da909..., for 26.3)`, 95036 B sha matches | — |
| fits | forwarded **`11cd443  made for`, exit 0** (`sdk-fits-pedestal-forwarded.log`) — no scoped-local needed | — |
| package | `verify-sdk-package.py ars_nouveau` | **1/1 PASS** (49 tests, clippy, check, fits, skills) |
| launcher game | `launcher-game.sh build ars_nouveau` | `Compiling ars_nouveau (1 of 1)`, `native-11cd443-935537076b06`, mod 0.2.5, exit 0 |
| probe (game leg) | forwarded **failed for that exact step** (remote runner: script `No such file or directory`, EXIT:127, `probe-pedestal-forwarded.log`) → scoped-local leased probe | see probe log |
| e2e (game leg) | forwarded **failed for that exact step** (remote runner: `ports/ars_nouveau/tools/e2e.sh: No such file or directory`, EXIT:127, `forwarded-attempt-pedestal.log`) → scoped-local leased e2e (the port's game-legs-local rule) | see below |

### Debugging the pedestal legs (probe-kept)

Four harness fault lines, no product defect (place/take/credits measured
exact once the harness was sound): (1) probe v1 teleported the player into
the End before the arena floor existed — fell into the void, dead long
before the first interact (`probe-pedestal-fail1-void.log`); v2 filled first
from the spawn dimension — `execute in` fills/setblocks in UNLOADED End
chunks silently no-op (floor read back `air`); v3 follows `arena()` exactly
(tp first, wait loaded, then fill) and went green on every behaviour
(place: hand −1; take-back: hand +1 spawned-and-picked-up; bread on the
volcanic pedestal: 0, kept; coal: jar exactly 133). (2) The e2e's numeric
field parser (`[-0-9]*`) cannot read `item=minecraft:bread` — first full run
failed on the assert text while the game log showed the slot holding bread
(`e2e-pedestal-fail1.log`); `ITEM` now parses as a bare token. (3) Staging:
a full link beside an EMPTY jar pushes 10,000 during the slot assert
(probe-measured), so T/U stage jar-full AND link-full, then zero link
first (the slice-5 M pattern). (4) Turret-jar cross-talk: the first T spot's
jar (257,101,12) sat within Manhattan 10 of station E's turret
(258,101,6), which draws jars in sorted order — during the long T window
ambient casts drained the pushed 91 before the read (link progress=1,
link=0, jar=0; `e2e-pedestal-fail2-turretjar.log`). T moved to the far
corner (290,101,-36), >10 from every turret and >5 from every other
link's push box; the rerun is exact.

### In-game proof on the final bytes (`e2e-pedestal.log` PASS + EXIT:0)

```
control (CONTROL=1, unmodded game): without the package: no jar block, no ars_nouveau item
A  Agronomic sourcelink mature=81; jar source=4860/10000 fill=5 (3 whole 1,620 cycles, exact)
B  link 20 blocks away: mature=0, jar=0, fill=0                 (inert control)
C  turret casts=1 spent=25; jar 25 -> 0; golem 100.0 -> 95.0 hp (exactly -5.0)
D  empty jar: casts=0 spent=0, pig untouched at 10.0 hp         (inert control)
E  crop-fed loop turret: casts=11 spent=275, pig killed
G  ate bread ~4.5 blocks from the mycelial link: link source=0 progress=0, jar=0 (upstream differential)
H  1 dropped bread beside the mycelial link: consumed, progress=1, jar 0 -> 91 (exactly 91)
I  bread dropped 20 blocks from a second mycelial link: progress=0, jar=0, bread remains (inert)
J  1 dropped coal beside the volcanic link: consumed, progress=1, jar 0 -> 133 (exactly 1600/12)
L  bread beside the same volcanic link: progress still 1, jar still 133, bread remains (volcanic ignores food)
K  coal dropped 20 blocks from a second volcanic link: progress=0, jar=0, coal remains (inert control)
M  1 custom strength potion bottle (1200 ticks, amp 0) on the potion jar:
   fill_amount 100, effects=1; drained to 0, jar 0 -> 249 (exactly 75+24+150)
N  water potion on the jar: refused (fill=0, effects=0), link source=0, jar=0 (inert)
O  filled jar 2 blocks from the below-cell: fill stays 100, link source=0, jar=0 (inert)
P0 baby pig (Age -492) 20 blocks from the far vitalic link: far link source=0, jar=0 (inert)
P  1 baby pig beside the link (Age -492): aged to Age 0 in one +500 pass, jar 0 -> 10 (exactly one +10 pass)
Q  that pig killed beside the link: jar 10 -> 210 (exactly +200 death credit)
R  two wheat-fed cows breed beside the link (jar full, link 19400):
   link 19400 -> 20000 (exactly +600 breeding credit); jar set to 9400,
   next push -> 10000 (exactly +600)
S  the far baby killed 20 blocks from the far link: far link source=0,
   jar=0 (inert, outside sphere 15)
T  1 bread placed in survival on a pedestal beside the mycelial link
   (290,101,-36): hand 1 -> 0, slot item=minecraft:bread count=1 asserted
   staged-full; consumed, progress=1, jar 0 -> 91 (exactly 91), slot empty
U  bread on the volcanic pedestal: link source=0 progress=0, jar=0, slot
   keeps bread x1 (wrong-item differential); empty-hand take-back emptied
   the slot and returned the bread to the survival inventory; then 1 coal
   placed: hand 1 -> 0, slot coal x1 -> empty, jar 0 -> 133 (exactly 133)
V  bread on a pedestal at dx=2 from a mycelial link: link source=0
   progress=0, jar=0, slot keeps bread x1 (inert, outside the 3x3x3)
F  all 9 recipes craft in a real crafting table (arcane pedestal included);
   no recipe ingredient rejected at load
SELFTEST=1: FAIL: selftest: the jar holds 4860 source ... EXIT:1 (e2e-pedestal-selftest.log)
```

### Coverage (slice-6 families)

| Family | Status |
|---|---|
| Arcane pedestal block/BE slot (place-one survival, take-back empty-hand, break-drop) | tested — e2e T/U placement + counts, U take-back; break-drop gated (S4), not asserted this slice |
| Mycelial pedestal credit (3x3x3, %40 after dropped, bread = 91) | tested — e2e T exact |
| Volcanic pedestal credit (burn/12, fits guard, %20, coal = 133) | tested — e2e U exact |
| Wrong item on a pedestal (bread on volcanic) | tested — e2e U differential (0, slot kept) |
| Pedestal outside the 3x3x3 (dx=2) | tested — e2e V (0, slot kept) |
| Pedestal recipe + block place/give/readback | tested — e2e F crafting table (9th recipe), e2e T/U/V readbacks |
| Pedestal loot table | carried (26.3 singular condition), **not proven this slice** (same status as slices 1-5 loot) |
| Registered-potion value (potion id expansion) | `blocked(Host::potion_effects)` unchanged (slice 4) |
| Blazing log / archwood / fire essence (volcanic, dropped + pedestal) | `blocked(ars_nouveau:blazing_log)` unchanged |
| Arcane platform, apparatus/imbuement/scryers/wixie pedestal consumers, facing/waterlogged, comparator signal, custom name, stack components on the pedestal | not ported (FINDINGS §12) |
| Slices 1-5 families (all five links, jar fill, turret, potion jar, recipes) | tested — e2e A-S + F green in the same run |

## Next slice

**Slice 7 — gate first, from the remaining blocked rows.** The pedestal
blocker is discharged; what remains above `blocked(Host::potion_effects)`
(slice 4: standard brewed potions drain for the 75 base only) and
`blocked(ars_nouveau:blazing_log)` (volcanic bonus items not carried).
Re-gate `Host::potion_effects` at the then-current pin before designing:
a resolved registered-potion effect list would let a brewed strength
potion drain for its true value in game (parsed jar delta = upstream
`75 + duration/50 + amplifier*250 + 150` per effect, `2.1^distinct` past
one), with the slice-4 custom-effect leg M (249) as the control that must
stay exact. Harness notes carried over: player in the station chunk,
`Motion:[0.0,0.0,0.0]` gravity-drops, survival for hand-consuming
interactions, stage intakes off while asserting slots.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port
