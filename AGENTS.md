# This port — agent rules

Read `../_shared/AGENT_MOD_STRUCTURE.md` first, then this. The campaign rules are
`../../AGENTS.md`; this file only covers what is specific to `ars_nouveau`.

## Licence, first (superseded 2026-12-13 by the assets-ARR split)

**Code LGPL-3.0-only; assets All Rights Reserved → assets-ARR: port the
mechanics, regenerate EVERY asset.** `python3 var/autopilot/dispatch-gate.py
ars_nouveau` exits 0 (2026-12-13); that ruling supersedes the old rank-4
wording below this file previously carried. Every file under `assets/`,
`data/` and `icon.png` is written by `tools/gen_assets.py` — never copy jar
assets, never re-extract from the jar; jar-derived asset byte count must stay
**0** (`python3 tools/gen_assets.py --check` + the hash measurement in
`notes.md`). The jar stays in `ports/_shared/licence-cache/` as evidence only.
Publishing still needs the maintainer/orchestrator route — a slice agent does
not publish its own first version.

## Shape (native `.hmod` at pin `11cd443`, since the 2026-12-13 migration)

- `src/runtime.rs` — slice 1's pure rules **carried unchanged** (no game types,
  no I/O); `cargo test` must stay green. Do not edit its constants silently
  (see Numbers below).
- `src/lib.rs` — the one `impl Hooks` plus three block-entity Parts (link, jar,
  turret): BE declaration/ticks, the field scan, jar enumeration via
  `LevelRef::block_entities`, cross-BE `data`/`merge_data`, the turret cast,
  and the harness commands. The retired `mixins/`, `content/`, `.hnmod`,
  `tools/horizon.py` etc. are gone — do not recreate them.
- One flat package at the port root (`horizon-mod.toml`, `Cargo.toml`, `src/`,
  `assets/`, `data/`); the built `ars_nouveau.hmod` lives in the port root,
  never only in `target/`.

## Commands the harness reads

- `/arsnouveau info <x> <y> <z>` — one line, `key=value` fields (`source`,
  `mature`, `casts`, `spent`, `fill`, `t`). The e2e asserts those numbers.
- `/arsnouveau source <x> <y> <z> <amount>` — the harness's filler (a jar or a
  link), typed as `<pos:block_pos> <amount:integer>`; a bare `<x>` argument is
  dropped at load with a warning and the command never exists.

## Build and run

Compile steps through a slot with `BUILD_LOCAL` **unset** first (forwarded);
scoped-local only after a logged forwarded failure for that exact step — say
which step in the report. Game legs local through `launcher-game.sh build` +
a leased e2e. `CARGO_INCREMENTAL=0`, no `--target-dir`, no bare `cargo` outside
a slot. Every e2e log ends `EXIT:<n>` and lives in
`../_shared/evidence/ars_nouveau/repin-11cd443/`; run
`python3 ../tools/check-e2e-logs.py ars_nouveau --strict` and
`python3 ../tools/check-slice.py ars_nouveau --strict` before recording.

## Numbers that must not drift silently

`20` source per grown crop, `100` game ticks per push, push range `5` (Manhattan),
field radius `15` (sphere), jar `10,000`, link `20,000` (never receives), cast
`25` (Projectile 10 + Harm 15), Harm damage `5.0`. All are upstream's; they live
as constants in `runtime.rs` with the file they came from. Changing one needs a
`FINDINGS.md` entry and a new e2e number.
