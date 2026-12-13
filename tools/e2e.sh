#!/usr/bin/env bash
# In-game proof for the Ars Nouveau migration slice (flat native `.hmod`, pin 11cd443):
# the crop-fed source loop, proven on the final bytes through `horizon-ctl`.
#
# The game is a launcher-built client carrying this package (no `--dev-mod`):
#   ports/tools/launcher-game.sh build ars_nouveau --port ports/ars_nouveau
#   eval "$(ports/tools/launcher-game.sh env ars_nouveau)"
#   ports/tools/build-slot.sh run --job e2e-arsnouveau --port ports/ars_nouveau \
#       --step e2e -- bash ports/ars_nouveau/tools/e2e.sh
#
# Every mod command is typed with `ctl chat "/cmd"` (the console path bypasses
# `run_mod_command`). Arena: The End void at x=260 (no ambient item entities).
#
#  A  81 grown nether wart beside the link: the jar gains whole 1,620-source cycles
#     (81 x 20), its parsed `fill` state equals source/1000+1 (cap 11), and the
#     block state reads `fill=<that exact step>`; the link itself holds 0.
#  B  control: a link 20 blocks from the field samples 0 crops; its jar stays 0/fill 0.
#  C  exact cast: a jar holding exactly 25 source beside a turret and an iron golem:
#     casts==1, spent==25, jar==0, and the golem's parsed health drops by exactly 5.0.
#  D  control: a turret beside an EMPTY jar casts nothing; the pig's health is unchanged.
#  E  the whole loop: station A's crop-fed jar feeds its own turret; the pig loses
#     health (or dies) and spent == casts x 25.
#  F  every carried recipe crafts in a real crafting table (id+count, grid
#     emptied, distinctive ingredient consumed; wrong-ingredient controls empty),
#     and the server log carries no "recipes: invalid ingredient" rejection.
#  G  mycelial differential: eating a bread within sphere 15 of the mycelial
#     link credits NOTHING (upstream EventHandler.eatEvent is a familiar perk;
#     the link only eats dropped food - gate-mycelial.log P1).
#  H  mycelial intake: one dropped bread inside the link's inflate-1 box is
#     consumed and the linked jar rises by exactly 91 (11*5 + (int)(30*0.6*2)).
#  I  control: a bread dropped 20 blocks from a second mycelial link is not
#     consumed; that jar stays 0 and the bread entity remains.
#  J  volcanic intake: one dropped coal inside the link's inflate-1 box is
#     consumed and the linked jar rises by exactly 133 (burn 1600 / 12);
#     progress=1 (credited once - upstream double-counts, see gate P2a).
#     The player stands in the station chunk: BEs 2+ chunks away do not tick
#     headless (probe-measured in slice 3).
#  K  control: a coal dropped 20 blocks from a second volcanic link is not
#     consumed; that jar stays 0 and the coal entity remains.
#  L  volcanic differential: a bread dropped beside the volcanic link credits
#     NOTHING (jar stays exactly 133, progress stays 1, bread remains) -
#     volcanic ignores food, unlike the mycelial link in H.
#  M  alchemical intake: upstream drains a POTION JAR below the link, not a
#     dropped item (gate-alchemical.log P0). One custom-effect potion bottle
#     (strength 1200/0) right-clicked on the jar fills it 100; the link then
#     drains it to 0 and the linked jar rises by exactly
#     75 + 1200/50 + 0*250 + 150 = 249.
#  N  control: a water potion is refused by the jar (upstream canAccept);
#     fill stays 0 and the linked jar stays 0.
#  O  control: the same filled potion jar 2 blocks from the below-cell of a
#     second alchemical link is never drained (fill stays 100, jar stays 0).
# SELFTEST=1 flips A's assertion (jar must read 0) -> FAIL + EXIT:1.
# CONTROL=1 (with CONTROL_GAME from launcher-game.sh env) first launches the
# unmodded game: the jar id and the `/arsnouveau` command must be unknown there.
set -Eeuo pipefail
export LC_ALL=C
[ -z "${AN_DEBUG:-}" ] || set -x

CONTROL=${CONTROL:-0}
SELFTEST=${SELFTEST:-0}
KEEP=${KEEP:-0}

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/ars_nouveau
PIN_BIN=$CLONE/ports/_shared/bin/horizon-11cd443
CTL=${CTL:-$PIN_BIN/horizon-ctl}
GAME=${GAME:-}
CONTROL_GAME=${CONTROL_GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-/tmp/opencode/ars_nouveau-e2e.sock}
SCRATCH_PARENT=${E2E_TMP:-/tmp/opencode}
WORLD=ArsNouveauE2E
CONTROL_WORLD=ArsNouveauControl
X0=260
FIELD=81
PER_CROP=20
PER_CYCLE=$((FIELD * PER_CROP))
CAST_COST=25
CAST_DAMAGE=5
LINK=ars_nouveau:agronomic_sourcelink
MYCELIAL=ars_nouveau:mycelial_sourcelink
VOLCANIC=ars_nouveau:volcanic_sourcelink
ALCHEMICAL=ars_nouveau:alchemical_sourcelink
POTIONJAR=ars_nouveau:potion_jar
JAR=ars_nouveau:source_jar
TURRET=ars_nouveau:basic_spell_turret
BREAD_VALUE=91
COAL_VALUE=133
POTION_VALUE=249
FLOOR=100
Y=$((FLOOR + 1))
SOURCE=0 MATURE=0 CASTS=0 SPENT=0 T=0 JAR_FILL=0 PROGRESS=0 FILL_AMOUNT= EFFECTS=

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -n "$GAME" ] && [ -x "$GAME" ] || { echo "GAME unset/missing: run launcher-game.sh build + env first" >&2; echo "EXIT:1"; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
# The launcher game must carry this mod: the stub loads libars_nouveau.so
# beside it, and this port's block id is compiled into that library (the stub
# itself carries no mod strings).
MOD_SO="$(dirname "$GAME")/libars_nouveau.so"
[ -f "$MOD_SO" ] || MOD_SO=$GAME
strings -a "$MOD_SO" | grep -F 'ars_nouveau:agronomic_sourcelink' >/dev/null \
    || { echo "FAIL: $MOD_SO is not this port's mod library (no ars_nouveau in it)" >&2; echo "EXIT:1"; exit 1; }

mkdir -p "$SCRATCH_PARENT"
SCRATCH=$(mktemp -d "$SCRATCH_PARENT/ars_nouveau-home.XXXXXX")
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1 HORIZON_LAUNCHER_NO_SELF_UPDATE=1
mkdir -p "$(dirname "$SOCK")" "$XDG_CONFIG_HOME"
rm -f "$SOCK"

ctl() { "$CTL" --socket "$SOCK" "$@"; }
say() { ctl chat "/$1" >/dev/null; }
# Dump first, verdict last: check-slice reads the verdict from the log tail.
fail() { ctl logs --lines 40 >&2 || true; echo "FAIL: $*" >&2; exit 1; }
on_error() { ctl logs --lines 40 >&2 || true; echo "FAIL: line $1: '$2' exited $?" >&2; }
trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

cleanup() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    if [ "$KEEP" = 1 ]; then
        echo "kept scratch: $SCRATCH" >&2
    else
        rm -rf "$SCRATCH" 2>/dev/null || true
    fi
    echo "EXIT:$status"
}
trap cleanup EXIT

launch() { # launch GAME WORLD
    local game=$1 world=$2
    rm -f "$SOCK"
    cd "$SCRATCH"
    echo "  launch: $(basename "$game") world=$world (no --dev-mod: the package carries its content)" >&2
    "$CTL" --socket "$SOCK" launch --game "$game" --world "$world" --seed 20261105 \
        --creative --offscreen --wait --resources "$RES" >/dev/null
    ctl wait-ready 120 >/dev/null
    ctl wait 40
}

block_state() { ctl block "$1" "$2" "$3" | jq -r '.state // .name // .block // empty'; }

fill_for() { # fill_for SOURCE — SourceJarTile.updateBlock, capped 11
    local step=0
    if [ "$1" -gt 0 ]; then
        if [ "$1" -lt 1000 ]; then step=1; else step=$(( $1 / 1000 + 1 )); fi
    fi
    [ "$step" -gt 11 ] && step=11
    echo "$step"
}

# Chat delivery lags; snapshot the reply-line count before sending, then poll
# for a NEW line (naturesaura pattern). Prefix is the machine line at this pos.
snap_count() { ctl messages 40 | jq -r '.chat[]' | grep -c -F "$1" || true; }
wait_line() { # wait_line PREFIX BEFORE
    local pat=$1 before=$2 now msgs line="" tries=0
    while [ "$tries" -lt 120 ]; do
        ctl wait 2 >/dev/null
        msgs=$(ctl messages 40 | jq -r '.chat[]')
        line=$(grep -F "$pat" <<<"$msgs" | head -1 || true)
        now=$(grep -c -F "$pat" <<<"$msgs" || true)
        [ "$now" -gt "$before" ] && break
        tries=$((tries + 1))
    done
    echo "$line"
}

field_of() { sed -n "s/.* $1=\([-0-9]*\).*/\1/p" <<<"$INFO_LINE" | head -1; }

# `/arsnouveau info X Y Z`: parse key=value fields into SOURCE/MATURE/CASTS/SPENT/JAR_FILL/T.
info() { # info X Y Z
    local pat="at [$1, $2, $3]:" before value
    before=$(snap_count "$pat")
    say "arsnouveau info $1 $2 $3"
    INFO_LINE=$(wait_line "$pat" "$before")
    [ -n "$INFO_LINE" ] || fail "no /arsnouveau info reply for $1 $2 $3"
    for pair in SOURCE:source MATURE:mature CASTS:casts SPENT:spent JAR_FILL:fill PROGRESS:progress FILL_AMOUNT:fill_amount EFFECTS:effects T:t; do
        value=$(field_of "${pair#*:}")
        [ -z "$value" ] || printf -v "${pair%%:*}" '%s' "$value"
    done
    echo "  $INFO_LINE" >&2
}

jar_source() { info "$1" "$2" "$3"; [ -n "${SOURCE:-}" ] || fail "the jar at $1 $2 $3 answered no source"; }

set_source() { # set_source X Y Z AMOUNT
    local pat="Ars machine" before line
    before=$(snap_count "$pat")
    say "arsnouveau source $1 $2 $3 $4"
    line=$(wait_line "source=$4" "$before")
    case "$line" in
        *"Ars machine"*"source=$4"*) ;;
        *) fail "/arsnouveau source $1 $2 $3 $4 answered '$line'" ;;
    esac
    echo "  $line" >&2
}

mob_health() { # mob_health TYPE X Y Z — parsed health of the mob at that cell (empty if gone)
    ctl entities 64 "$1" | jq -r --argjson x "$2" --argjson y "$3" --argjson z "$4" '
        [.entities[]
         | select(.kind == "mob")
         | select((.pos[0] - $x) < 2 and (.pos[0] - $x) > -2)
         | select((.pos[2] - $z) < 2 and (.pos[2] - $z) > -2)
         | select((.pos[1] - $y) < 3 and (.pos[1] - $y) > -3)
         | .health]
        | if length == 0 then empty else add end'
}

item_entities_at() { # item_entities_at X Y Z — item entities within ~1.5 blocks of the cell
    ctl entities 64 minecraft:item | jq -r --argjson x "$1" --argjson y "$2" --argjson z "$3" '
        [.entities[]
         | select((.pos[0] - $x) < 1.5 and (.pos[0] - $x) > -1.5)
         | select((.pos[2] - $z) < 1.5 and (.pos[2] - $z) > -1.5)
         | select((.pos[1] - $y) < 2 and (.pos[1] - $y) > -2)]
        | length'
}

health_is() { # health_is ACTUAL EXPECTED — exact within float print noise
    awk -v a="$1" -v e="$2" 'BEGIN { d = a - e; if (d < 0) d = -d; exit !(d < 0.001) }'
}

arena() {
    ctl command "execute in minecraft:the_end run tp @s $((X0 + 12)).5 $Y 0.5" >/dev/null
    local loaded=false i
    for i in $(seq 1 120); do
        ctl wait 5 >/dev/null
        if [ "$(ctl block "$X0" "$FLOOR" 0 | jq -r '.loaded // false')" = true ]; then
            loaded=true; break
        fi
    done
    [ "$loaded" = true ] || fail "the End arena chunk never loaded"
    ctl command "execute in minecraft:the_end run fill $((X0 - 8)) $FLOOR -36 $((X0 + 32)) $FLOOR 14 minecraft:stone" >/dev/null
    ctl wait 6 >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 - 8)) $Y -36 $((X0 + 32)) $((Y + 8)) 14 minecraft:air" >/dev/null
    ctl wait 6 >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=!player]" >/dev/null
    ctl command "execute in minecraft:the_end run tp @s $((X0 + 12)).5 $Y 0.5" >/dev/null
    ctl wait 10
    [ "$(block_state "$X0" "$FLOOR" 0)" = "minecraft:stone" ] || fail "the arena floor is not stone"
    [ "$(block_state "$X0" "$Y" 0)" = "minecraft:air" ] || fail "the arena air above the floor is not air"
}

field() {
    ctl command "execute in minecraft:the_end run fill $((X0 - 4)) $FLOOR -4 $((X0 + 4)) $FLOOR 4 minecraft:soul_sand" >/dev/null
    ctl wait 4 >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 - 4)) $Y -4 $((X0 + 4)) $Y 4 minecraft:nether_wart[age=3]" >/dev/null
    ctl wait 4 >/dev/null
    [ "$(block_state "$X0" "$Y" 0)" = "minecraft:nether_wart[age=3]" ] || fail "the wart field did not fill: $(block_state "$X0" "$Y" 0)"
    ctl command "execute in minecraft:the_end run setblock $X0 $Y 6 $LINK" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $((X0 + 1)) $Y 6 $JAR" >/dev/null
    ctl wait 4 >/dev/null
    case "$(block_state "$X0" "$Y" 6)" in "$LINK"*) ;; *) fail "the sourcelink did not place: $(block_state "$X0" "$Y" 6)" ;; esac
    case "$(block_state "$((X0 + 1))" "$Y" 6)" in "$JAR"*) ;; *) fail "the jar did not place: $(block_state "$((X0 + 1))" "$Y" 6)" ;; esac
}

control_leg() {
    echo "== control: the unmodded game must not know the jar id or the command =="
    [ -n "$CONTROL_GAME" ] && [ -x "$CONTROL_GAME" ] || { echo "  CONTROL_GAME unset; skipping control leg" >&2; return 0; }
    launch "$CONTROL_GAME" "$CONTROL_WORLD"
    arena
    ctl command "execute in minecraft:the_end run setblock $X0 $Y 0 $JAR" >/dev/null 2>&1 || true
    ctl wait 4 >/dev/null
    local name
    name=$(block_state "$X0" "$Y" 0)
    [ "$name" = "minecraft:air" ] || fail "the control game holds $name, so the jar id was known without the package"
    ctl command "give @s $JAR 1" >/dev/null 2>&1 || true
    ctl wait 4 >/dev/null
    ctl inventory | jq -e '[.hotbar[], .main[] | select(.item != null) | .item | select(startswith("ars_nouveau:"))] | length == 0' >/dev/null \
        || fail "the control game gave an ars_nouveau item without the package"
    echo "  without the package: no jar block, no ars_nouveau item"
    ctl quit >/dev/null 2>&1 || true
    sleep 2
}

echo "== launch (The End arena, launcher game carrying ars_nouveau.hmod) =="
if [ "$CONTROL" = 1 ]; then control_leg; fi
launch "$GAME" "$WORLD"
arena

ctl command "give @s $JAR 1" >/dev/null
ctl wait 4 >/dev/null
ctl inventory | jq -e '[.hotbar[], .main[] | select(.item != null) | .item | select(startswith("ars_nouveau:"))] | length >= 1' >/dev/null \
    || fail "the jar item did not register: $(ctl inventory | jq -c '{hotbar,main}')"

echo "== A: 81 grown crops are worth 1,620 source a cycle, and the jar shows it =="
field
ctl wait 220 >/dev/null
info $X0 $Y 6
[ "$MATURE" = "$FIELD" ] || fail "the link samples $MATURE crops, expected $FIELD"
[ "$SOURCE" = 0 ] || fail "the link still holds $SOURCE source: it pushes what it samples"
jar_source $((X0 + 1)) $Y 6
if [ "$SELFTEST" = 1 ]; then
    echo "(selftest: asserting the jar holds 0)"
    [ "$SOURCE" = 0 ] || fail "selftest: the jar holds $SOURCE source, so the field is doing work"
fi
[ "$SOURCE" -gt 0 ] || fail "the jar took no source from an 81-crop field"
[ $((SOURCE % PER_CYCLE)) -eq 0 ] \
    || fail "the jar holds $SOURCE, not a whole number of 1,620-source cycles"
# A push cycle landing between the block-state read and the info snapshot
# makes the pair disagree by one cycle (observed flake: state fill=5 vs
# info source still at the fill=4 cycle). Retry the pair until consistent;
# the assertion itself is unchanged.
WANT_FILL=$(fill_for "$SOURCE")
WANT_STATE=""
for _ in $(seq 1 8); do
    WANT_STATE=$(block_state "$((X0 + 1))" "$Y" 6)
    jar_source $((X0 + 1)) $Y 6
    WANT_FILL=$(fill_for "$SOURCE")
    [ "$WANT_STATE" = "$JAR[fill=$WANT_FILL]" ] && break
done
[ "$JAR_FILL" = "$WANT_FILL" ] \
    || fail "the jar's fill is $JAR_FILL, expected $WANT_FILL for $SOURCE source"
[ "$WANT_STATE" = "$JAR[fill=$WANT_FILL]" ] \
    || fail "the block state says $WANT_STATE, expected fill=$WANT_FILL"
echo "  $((SOURCE / PER_CYCLE)) cycles: the jar holds $SOURCE source, fill=$JAR_FILL (exact)"

echo "== B: a link 20 blocks from the field samples nothing (control, inert) =="
ctl command "execute in minecraft:the_end run setblock $((X0 + 20)) $Y 6 $LINK" >/dev/null
ctl command "execute in minecraft:the_end run setblock $((X0 + 21)) $Y 6 $JAR" >/dev/null
ctl wait 220 >/dev/null
info $((X0 + 20)) $Y 6
[ "$MATURE" = 0 ] || fail "the link far from the field samples $MATURE crops"
[ "$SOURCE" = 0 ] || fail "the link far from the field holds $SOURCE source"
jar_source $((X0 + 21)) $Y 6
[ "$SOURCE" = 0 ] || fail "the far jar holds $SOURCE source, so the field is not what fed station 1"
[ "$JAR_FILL" = 0 ] || fail "the far jar shows fill=$JAR_FILL"
echo "  20 blocks away: mature=0, jar=0, fill=0 (inert)"

echo "== C: exactly one paid cast — jar 25 -> 0, casts 1, health drops exactly 5.0 =="
ctl command "execute in minecraft:the_end run kill @e[type=!player]" >/dev/null
ctl wait 3 >/dev/null
ctl command "execute in minecraft:the_end run setblock $X0 $Y -14 $TURRET" >/dev/null
ctl command "execute in minecraft:the_end run setblock $((X0 + 1)) $Y -14 $JAR" >/dev/null
ctl command "execute in minecraft:the_end run summon minecraft:iron_golem $X0 $Y -11 {NoAI:1b,Silent:1b}" >/dev/null
ctl wait 8 >/dev/null
C_HEALTH_BEFORE=$(mob_health minecraft:iron_golem "$X0" "$Y" -11)
[ -n "$C_HEALTH_BEFORE" ] || fail "the golem beside the turret is missing"
info $X0 $Y -14
[ "${CASTS:-0}" = 0 ] || fail "the turret already cast ${CASTS:-0} times with no source"
set_source $((X0 + 1)) $Y -14 25
# Poll until the single cast lands and the jar is drained; with exactly 25 in
# the jar the turret can never cast twice, so the post-reads are one state.
for _ in $(seq 1 40); do
    info $X0 $Y -14
    if [ "${CASTS:-0}" = 1 ]; then break; fi
    ctl wait 5 >/dev/null
done
[ "${CASTS:-0}" = 1 ] || fail "the turret cast ${CASTS:-0} times on exactly 25 source, expected 1"
[ "$SPENT" = 25 ] || fail "the turret spent $SPENT for one cast, expected 25"
ctl wait 10 >/dev/null
jar_source $((X0 + 1)) $Y -14
[ "$SOURCE" = 0 ] || fail "the jar holds $SOURCE after one 25-source cast, expected 0"
C_HEALTH_AFTER=$(mob_health minecraft:iron_golem "$X0" "$Y" -11)
[ -n "$C_HEALTH_AFTER" ] || fail "the golem vanished after one cast"
WANT_HEALTH=$(awk -v b="$C_HEALTH_BEFORE" 'BEGIN { printf "%s", b - 5.0 }')
health_is "$C_HEALTH_AFTER" "$WANT_HEALTH" \
    || fail "one Harm took $C_HEALTH_BEFORE -> $C_HEALTH_AFTER health, expected exactly -5.0"
echo "  1 cast: spent=25, jar 25 -> 0, golem $C_HEALTH_BEFORE -> $C_HEALTH_AFTER hp (exactly -5.0)"

echo "== D: a turret beside an empty jar casts nothing and hurts nobody (control, inert) =="
ctl command "execute in minecraft:the_end run setblock $X0 $Y -30 $TURRET" >/dev/null
ctl command "execute in minecraft:the_end run setblock $((X0 + 1)) $Y -30 $JAR" >/dev/null
ctl command "execute in minecraft:the_end run summon minecraft:pig $X0 $Y -27 {NoAI:1b,Silent:1b}" >/dev/null
ctl wait 8 >/dev/null
D_HEALTH_BEFORE=$(mob_health minecraft:pig "$X0" "$Y" -27)
[ -n "$D_HEALTH_BEFORE" ] || fail "the pig beside the empty-jar turret is missing"
ctl wait 40 >/dev/null
info $X0 $Y -30
[ "${CASTS:-0}" = 0 ] || fail "the turret cast $CASTS times with no source"
[ "${SPENT:-x}" = 0 ] || fail "the turret spent $SPENT with no source"
jar_source $((X0 + 1)) $Y -30
[ "$SOURCE" = 0 ] || fail "the empty jar holds $SOURCE source"
D_HEALTH_AFTER=$(mob_health minecraft:pig "$X0" "$Y" -27)
[ "$D_HEALTH_AFTER" = "$D_HEALTH_BEFORE" ] \
    || fail "the pig lost health ($D_HEALTH_BEFORE -> $D_HEALTH_AFTER) with no source to pay for it"
echo "  no source: 0 casts, pig untouched at $D_HEALTH_AFTER hp (inert)"

echo "== E: the whole loop — station A's crop-fed jar feeds its own turret =="
ctl command "execute in minecraft:the_end run summon minecraft:pig $((X0 - 2)) $Y 9 {NoAI:1b,Silent:1b}" >/dev/null
ctl wait 8 >/dev/null
E_HEALTH_BEFORE=$(mob_health minecraft:pig "$((X0 - 2))" "$Y" 9)
[ -n "$E_HEALTH_BEFORE" ] || fail "the pig beside station 1's turret is missing"
ctl command "execute in minecraft:the_end run setblock $((X0 - 2)) $Y 6 $TURRET" >/dev/null
ctl wait 200 >/dev/null
info $((X0 - 2)) $Y 6
[ "${CASTS:-0}" -gt 0 ] || fail "the turret of the crop-fed loop never cast"
[ "$SPENT" -eq $((CASTS * CAST_COST)) ] \
    || fail "the loop's turret spent $SPENT for $CASTS casts"
E_HEALTH_AFTER=$(mob_health minecraft:pig "$((X0 - 2))" "$Y" 9)
if [ -n "$E_HEALTH_AFTER" ]; then
    awk -v before="$E_HEALTH_BEFORE" -v after="$E_HEALTH_AFTER" 'BEGIN { exit !(after < before) }' \
        || fail "the loop's pig took no harm ($E_HEALTH_BEFORE -> $E_HEALTH_AFTER)"
    echo "  crops -> jar -> turret: $CASTS casts, $SPENT source spent, pig $E_HEALTH_BEFORE -> $E_HEALTH_AFTER hp"
else
    echo "  crops -> jar -> turret: $CASTS casts, $SPENT source spent, the pig was killed"
fi

echo "== G/H/I: the mycelial sourcelink eats dropped food beside it, nothing else =="
# Station G: link (268,101,10), jar (269,101,10). Station I: link (268,101,-34), jar (269,101,-34).
ctl command "execute in minecraft:the_end run setblock 268 $Y 10 $MYCELIAL" >/dev/null
ctl command "execute in minecraft:the_end run setblock 269 $Y 10 $JAR" >/dev/null
ctl command "execute in minecraft:the_end run setblock 268 $Y -34 $MYCELIAL" >/dev/null
ctl command "execute in minecraft:the_end run setblock 269 $Y -34 $JAR" >/dev/null
ctl wait 8 >/dev/null
case "$(block_state 268 "$Y" 10)" in "$MYCELIAL"*) ;; *) fail "the mycelial link did not place: $(block_state 268 "$Y" 10)" ;; esac

echo "== G: eating bread within sphere 15 of the link credits nothing (upstream differential) =="
ctl command "execute in minecraft:the_end run tp @s 272.5 $Y 10.5" >/dev/null
ctl wait 4 >/dev/null
ctl give minecraft:bread 1 >/dev/null
ctl wait 5 >/dev/null
ctl select minecraft:bread >/dev/null
if ! reply=$(ctl use-item --hold 2.2); then fail "use-item (eat bread) failed: $reply"; fi
ctl wait 160 >/dev/null
info 268 $Y 10
[ "${SOURCE:-x}" = 0 ] || fail "eating credited the mycelial link $SOURCE source (upstream credits nothing)"
[ "${PROGRESS:-x}" = 0 ] || fail "eating advanced mycelial progress to $PROGRESS"
jar_source 269 $Y 10
[ "$SOURCE" = 0 ] || fail "eating raised the mycelial jar to $SOURCE"
echo "  ate bread at ~4.5 blocks from the link: link source=0 progress=0, jar=0 (inert, upstream)"

echo "== H: one dropped bread beside the link is worth exactly 91 source in the jar =="
ctl command "execute in minecraft:the_end run tp @s $((X0 + 12)).5 $Y 0.5" >/dev/null
ctl wait 4 >/dev/null
ctl command "execute in minecraft:the_end run summon minecraft:item 268.5 101.5 11.5 {Item:{id:\"minecraft:bread\",count:1},NoGravity:1b,PickupDelay:32767s}" >/dev/null
ctl wait 6 >/dev/null
H_ITEMS_BEFORE=$(item_entities_at 268 "$Y" 11)
echo "  bread entities beside the link right after the drop: $H_ITEMS_BEFORE (0 can mean a %40 intake tick already took it)" >&2
ctl wait 220 >/dev/null
info 268 $Y 10
[ "${SOURCE:-x}" = 0 ] || fail "the mycelial link still holds $SOURCE after the push cycles"
[ "${PROGRESS:-x}" = 1 ] || fail "mycelial progress is ${PROGRESS:-none}, expected 1 for one bread"
jar_source 269 $Y 10
[ "$SOURCE" = "$BREAD_VALUE" ] \
    || fail "one bread raised the jar to $SOURCE, expected exactly $BREAD_VALUE (11*5 + (int)(30*0.6*2))"
H_ITEMS_AFTER=$(item_entities_at 268 "$Y" 11)
[ "${H_ITEMS_AFTER:-x}" = 0 ] || fail "the bread entity was not consumed ($H_ITEMS_AFTER left beside the link)"
echo "  1 dropped bread: consumed, progress=1, jar 0 -> $SOURCE (exactly $BREAD_VALUE)"

echo "== I: a bread dropped 20 blocks from a link is not consumed (control, inert) =="
ctl command "execute in minecraft:the_end run summon minecraft:item 268.5 101.5 -13.5 {Item:{id:\"minecraft:bread\",count:1},NoGravity:1b,PickupDelay:32767s}" >/dev/null
ctl wait 220 >/dev/null
info 268 $Y -34
[ "${SOURCE:-x}" = 0 ] || fail "the far mycelial link holds $SOURCE source"
[ "${PROGRESS:-x}" = 0 ] || fail "the far link's progress is $PROGRESS"
jar_source 269 $Y -34
[ "$SOURCE" = 0 ] || fail "the far jar holds $SOURCE source, so intake is not range-bound"
I_ITEMS=$(item_entities_at 268 "$Y" -14)
[ "${I_ITEMS:-0}" -ge 1 ] || fail "the far bread entity vanished (found ${I_ITEMS:-none})"
echo "  20 blocks away: link progress=0, jar=0, bread entity remains (inert)"

echo "== J/K/L: the volcanic sourcelink burns dropped fuel beside it, nothing else =="
# Station J: link (268,101,-20), jar (269,101,-20). Station K: link (280,101,-34), jar (281,101,-34).
ctl command "execute in minecraft:the_end run setblock 268 $Y -20 $VOLCANIC" >/dev/null
ctl command "execute in minecraft:the_end run setblock 269 $Y -20 $JAR" >/dev/null
ctl command "execute in minecraft:the_end run setblock 280 $Y -34 $VOLCANIC" >/dev/null
ctl command "execute in minecraft:the_end run setblock 281 $Y -34 $JAR" >/dev/null
ctl wait 8 >/dev/null
case "$(block_state 268 "$Y" -20)" in "$VOLCANIC"*) ;; *) fail "the volcanic link did not place: $(block_state 268 "$Y" -20)" ;; esac

echo "== J: one dropped coal beside the link is worth exactly 133 source in the jar =="
# The player must stand in the station's chunk: BEs 2+ chunks away do not
# tick in this headless game (measured with the volcanic probe, slice 3).
# The summons below pin Motion:[0,0,0] and DROP the item onto the floor
# inside the box (no NoGravity): this game's item entities buoy upward
# (~9 blocks over 200 ticks, probe-measured), which carried a floating coal
# out of the box top before the first %20 intake pass, and random spawn
# velocity drifts it sideways. A resting item stays in the box until taken.
ctl command "execute in minecraft:the_end run tp @s 272.5 $Y -19.5" >/dev/null
ctl wait 6 >/dev/null
ctl command "execute in minecraft:the_end run summon minecraft:item 268.5 102.5 -18.5 {Item:{id:\"minecraft:coal\",count:1},Motion:[0.0,0.0,0.0],PickupDelay:32767s}" >/dev/null
ctl wait 6 >/dev/null
J_ITEMS_BEFORE=$(item_entities_at 268 "$Y" -19)
echo "  coal entities beside the link right after the drop: $J_ITEMS_BEFORE (0 can mean a %20 intake tick already took it)" >&2
ctl wait 220 >/dev/null
info 268 $Y -20
[ "${SOURCE:-x}" = 0 ] || fail "the volcanic link still holds $SOURCE after the push cycles"
[ "${PROGRESS:-x}" = 1 ] || fail "volcanic progress is ${PROGRESS:-none}, expected 1 for one coal (credited once, gate P2a)"
jar_source 269 $Y -20
[ "$SOURCE" = "$COAL_VALUE" ] \
    || fail "one coal raised the jar to $SOURCE, expected exactly $COAL_VALUE (1600/12)"
J_ITEMS_AFTER=$(item_entities_at 268 "$Y" -19)
[ "${J_ITEMS_AFTER:-x}" = 0 ] || fail "the coal entity was not consumed ($J_ITEMS_AFTER left beside the link)"
echo "  1 dropped coal: consumed, progress=1, jar 0 -> $SOURCE (exactly $COAL_VALUE)"

echo "== L: a bread dropped beside the volcanic link credits nothing (differential vs H) =="
ctl command "execute in minecraft:the_end run summon minecraft:item 268.5 102.5 -18.5 {Item:{id:\"minecraft:bread\",count:1},Motion:[0.0,0.0,0.0],PickupDelay:32767s}" >/dev/null
ctl wait 220 >/dev/null
info 268 $Y -20
[ "${SOURCE:-x}" = 0 ] || fail "the volcanic link holds $SOURCE after the bread"
[ "${PROGRESS:-x}" = 1 ] || fail "bread advanced volcanic progress to ${PROGRESS:-none}, expected still 1"
jar_source 269 $Y -20
[ "$SOURCE" = "$COAL_VALUE" ] \
    || fail "bread beside the volcanic link moved its jar to $SOURCE, expected still exactly $COAL_VALUE"
L_ITEMS=$(item_entities_at 268 "$Y" -19)
[ "${L_ITEMS:-0}" -ge 1 ] || fail "the bread beside the volcanic link vanished (found ${L_ITEMS:-none})"
echo "  bread beside the volcanic link: jar still $SOURCE, progress=1, bread entity remains (inert, upstream)"

echo "== K: a coal dropped 20 blocks from a volcanic link is not consumed (control, inert) =="
# Stand between the two chunks: the link's chunk (z=-34) must tick for this
# control to mean anything, and the coal's chunk (z=-14) must stay listed.
ctl command "execute in minecraft:the_end run tp @s 280.5 $Y -24.5" >/dev/null
ctl wait 6 >/dev/null
ctl command "execute in minecraft:the_end run summon minecraft:item 280.5 102.5 -13.5 {Item:{id:\"minecraft:coal\",count:1},Motion:[0.0,0.0,0.0],PickupDelay:32767s}" >/dev/null
ctl wait 220 >/dev/null
info 280 $Y -34
[ "${SOURCE:-x}" = 0 ] || fail "the far volcanic link holds $SOURCE source"
[ "${PROGRESS:-x}" = 0 ] || fail "the far link's progress is $PROGRESS"
jar_source 281 $Y -34
[ "$SOURCE" = 0 ] || fail "the far jar holds $SOURCE source, so intake is not range-bound"
K_ITEMS=$(item_entities_at 280 "$Y" -14)
[ "${K_ITEMS:-0}" -ge 1 ] || fail "the far coal entity vanished (found ${K_ITEMS:-none})"
echo "  20 blocks away: link progress=0, jar=0, coal entity remains (inert)"

echo "== M/N/O: the alchemical sourcelink drains a potion jar below it =="
# Station M: potion jar (268,101,-8) with the alchemical link directly above
# it at (268,102,-8), source jar (269,102,-8) - z=-8 keeps every other
# station's jar outside the push box (the mycelial jar at z=10 would otherwise
# sort first and take the push). Station N: same shape at
# x=280. Station O: alchemical (288,102,12) with its potion jar 2 blocks from
# the below-cell (288,101,12), at (288,101,14). The jar sits one level up so
# ctl interact can reach its west face - with the jar in the floor the link
# occludes every face from the raycast (probe-alchemical1.log).
ctl command "execute in minecraft:the_end run setblock 268 $Y -8 $POTIONJAR" >/dev/null
ctl command "execute in minecraft:the_end run setblock 268 $((Y + 1)) -8 $ALCHEMICAL" >/dev/null
ctl command "execute in minecraft:the_end run setblock 269 $((Y + 1)) -8 $JAR" >/dev/null
ctl command "execute in minecraft:the_end run setblock 280 $Y 12 $POTIONJAR" >/dev/null
ctl command "execute in minecraft:the_end run setblock 280 $((Y + 1)) 12 $ALCHEMICAL" >/dev/null
ctl command "execute in minecraft:the_end run setblock 281 $((Y + 1)) 12 $JAR" >/dev/null
ctl command "execute in minecraft:the_end run setblock 288 $Y 14 $POTIONJAR" >/dev/null
ctl command "execute in minecraft:the_end run setblock 288 $((Y + 1)) 12 $ALCHEMICAL" >/dev/null
ctl command "execute in minecraft:the_end run setblock 289 $((Y + 1)) 12 $JAR" >/dev/null
ctl wait 8 >/dev/null
case "$(block_state 268 $((Y + 1)) -8)" in "$ALCHEMICAL"*) ;; *) fail "the alchemical link did not place: $(block_state 268 $((Y + 1)) 12)" ;; esac
case "$(block_state 268 "$Y" -8)" in "$POTIONJAR"*) ;; *) fail "the potion jar did not place: $(block_state 268 "$Y" 12)" ;; esac

fill_with_strength_potion() { # fill_with_strength_potion JARX JARZ — one custom-effect bottle onto the jar's west face
    # Clear first: a leftover water bottle from leg N would be what
    # `ctl select minecraft:potion` picks, and the jar refuses water.
    ctl command "clear @s minecraft:potion" >/dev/null
    ctl command "give @s minecraft:potion[potion_contents={custom_effects:[{id:\"minecraft:strength\",duration:1200,amplifier:0}]}] 1" >/dev/null
    ctl wait 5 >/dev/null
    ctl select minecraft:potion >/dev/null
    ctl interact "$1" "$Y" "$2" west --sneak >/dev/null
    ctl wait 6 >/dev/null
}

echo "== M: one strength potion bottle fills the jar 100; the link drains it and the jar rises exactly 249 =="
ctl command "execute in minecraft:the_end run tp @s 266.5 $Y -7.5" >/dev/null
ctl wait 6 >/dev/null
fill_with_strength_potion 268 -8
info 268 $Y -8
[ "${FILL_AMOUNT:-x}" = 100 ] || fail "one potion bottle filled the jar to ${FILL_AMOUNT:-none}, expected exactly 100"
[ "${EFFECTS:-x}" = 1 ] || fail "the jar stored ${EFFECTS:-none} effects, expected 1 (custom strength)"
M_POTIONS=$(ctl inventory | jq -r '.counts["minecraft:potion"] // 0')
[ "${M_POTIONS:-0}" -ge 1 ] || fail "the creative fill consumed the potion bottle (expected upstream creative branch: kept)"
ctl wait 220 >/dev/null
info 268 $((Y + 1)) -8
[ "${SOURCE:-x}" = 0 ] || fail "the alchemical link still holds $SOURCE after the push cycles"
jar_source 269 $((Y + 1)) -8
[ "$SOURCE" = "$POTION_VALUE" ] \
    || fail "one drained potion raised the jar to $SOURCE, expected exactly $POTION_VALUE (75 + 1200/50 + 150)"
info 268 $Y -8
[ "${FILL_AMOUNT:-x}" = 0 ] || fail "the potion jar still holds ${FILL_AMOUNT:-none} after the drain, expected 0 (100 drained)"
echo "  1 bottle: jar fill 100 -> 0, linked jar 0 -> $POTION_VALUE (exactly 75 + 1200/50 + 150)"

echo "== N: a water potion is refused by the jar and credits nothing (control) =="
ctl command "execute in minecraft:the_end run tp @s 278.5 $Y 12.5" >/dev/null
ctl wait 6 >/dev/null
ctl command "clear @s minecraft:potion" >/dev/null
ctl give minecraft:potion 1 >/dev/null
ctl wait 5 >/dev/null
ctl select minecraft:potion >/dev/null
ctl interact 280 $Y 12 west --sneak >/dev/null
ctl wait 6 >/dev/null
info 280 $Y 12
[ "${FILL_AMOUNT:-x}" = 0 ] || fail "a water potion filled the jar to ${FILL_AMOUNT:-none}, expected 0 (canAccept refuses water)"
[ "${EFFECTS:-x}" = 0 ] || fail "the water fill stored ${EFFECTS:-none} effects, expected 0"
ctl wait 220 >/dev/null
info 280 $((Y + 1)) 12
[ "${SOURCE:-x}" = 0 ] || fail "the water-fed alchemical link holds $SOURCE source"
jar_source 281 $((Y + 1)) 12
[ "$SOURCE" = 0 ] || fail "the refused water potion raised its jar to $SOURCE, expected 0"
echo "  water refused: fill=0, link source=0, jar=0 (inert, upstream canAccept)"

echo "== O: a filled jar 2 blocks from the below-cell is never drained (control, inert) =="
ctl command "execute in minecraft:the_end run tp @s 286.5 $Y 13.5" >/dev/null
ctl wait 6 >/dev/null
fill_with_strength_potion 288 14
info 288 $Y 14
[ "${FILL_AMOUNT:-x}" = 100 ] || fail "the far potion jar filled to ${FILL_AMOUNT:-none}, expected 100"
ctl wait 220 >/dev/null
info 288 $((Y + 1)) 12
[ "${SOURCE:-x}" = 0 ] || fail "the far alchemical link holds $SOURCE source"
jar_source 289 $((Y + 1)) 12
[ "$SOURCE" = 0 ] || fail "the far jar holds $SOURCE source, so the drain is not range-bound"
info 288 $Y 14
[ "${FILL_AMOUNT:-x}" = 100 ] || fail "the far potion jar drained to ${FILL_AMOUNT:-none}, expected still 100 (outside Manhattan 1 of below)"
echo "  out of reach: potion jar still fill_amount=100, link source=0, jar=0 (inert)"

echo "== F: every carried recipe crafts in a real crafting table =="
rejected=""
if [ -f "$HORIZON_HOME/logs/latest.log" ]; then
    rejected=$(grep -a "recipes: invalid ingredient" "$HORIZON_HOME/logs/latest.log" || true)
fi
if [ -n "$rejected" ]; then
    echo "  the server rejected these ingredients at load:" >&2
    echo "$rejected" | sed 's/^/  /' >&2
fi
ctl command "gamemode survival @s" >/dev/null
ctl command "clear @s" >/dev/null
python3 "$PORT/tools/craft_check.py" "$SOCK" "$CTL" $((X0 + 24)) "$Y" -20 \
    || fail "the crafting-table recipe check failed"
ctl close >/dev/null 2>&1 || true
ctl command "gamemode creative @s" >/dev/null
ctl command "clear @s" >/dev/null
ctl wait 3
[ -z "$rejected" ] || fail "the server rejected a carried recipe ingredient (see lines above)"
echo "  no recipe ingredient was rejected at load"

echo "PASS: 81 grown crops feed whole 1,620-source cycles into the jar (fill exact, block state exact), a link 20 blocks away is inert, one cast on exactly 25 source spends 25 and takes exactly 5.0 health, an empty jar casts nothing, the crop-fed loop's turret casts, eating bread credits no mycelial source while one dropped bread raises its jar by exactly 91 and a bread 20 blocks away is inert, one dropped coal raises a volcanic jar by exactly 133 while a coal 20 blocks away and a bread beside the link credit nothing, one strength potion bottle filling the potion jar below the alchemical link drains to raise its jar by exactly 249 while a refused water potion and an out-of-reach filled jar credit nothing, and all seven carried recipes craft in a real crafting table with no rejected ingredient"
