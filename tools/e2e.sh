#!/usr/bin/env bash
# In-game proof for the Ars Nouveau migration slice (flat native `.hmod`, pin 11cd443):
# the crop-fed source loop, proven on the final bytes through `horizon-ctl`.
#
# The game is a launcher-built client carrying this package (no `--dev-mod`):
#   ports/tools/gh-slice.sh prepare (hosted) ars_nouveau --port ports/ars_nouveau
#   eval "$(ports/tools/hosted workflow env (gh-slice.sh) ars_nouveau)"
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
#  P  vitalic passive: a baby pig (Age -500) beside the link is aged by
#     exactly one +500 pass to Age >= 0 and credits exactly 10 source (one
#     pass only: 220 ticks of natural ageing from -500 could not reach 0);
#     as an adult it then credits nothing. A baby 20 blocks from a second
#     link (outside its inflate-15 cube) credits nothing there.
#  Q  vitalic death: killing that pig beside the link credits exactly 200
#     (parsed jar delta 10 -> 210).
#  R  vitalic breeding: with the jar full and the link at capacity-600, two
#     wheat-fed cows breed; the link reads exactly capacity (600 landed,
#     passive baby credits clamped at full), then the jar is set to 9,400
#     and the next push lands exactly 600 (9,400 -> 10,000).
#  S  vitalic far differential: killing the far baby 20 blocks from the
#     second link credits nothing (sphere 15; second jar stays 0).
#  T  pedestal food: one bread placed (survival, one leaves the hand) on an
#     arcane pedestal beside the mycelial link is consumed by its %40 pass
#     and its jar rises by exactly 91; the slot empties. The link is staged
#     full while the slot is asserted, then zeroed (slice-5 M-leg pattern).
#  U  pedestal fuel + wrong-item differential: a bread on the volcanic
#     link's pedestal credits nothing and stays (volcanic ignores food);
#     taken back empty-handed, a coal placed there is consumed and its jar
#     rises by exactly 133.
#  V  pedestal out of cube: a bread on a pedestal at dx=2 from a mycelial
#     link (outside the surrounding 3x3x3) credits nothing; jar 0, slot kept.
#  W/X/Y/Z  volcanic bonus identities, one dropped item at a time beside
#     station J, cumulative and exact: an oak log is 300/12 = 25 (control);
#     a blazing log is 25 + 100 = 125 with progress +5; a red archwood log
#     (c:logs/archwood) 25 + 50 = 75 with progress +3; fire essence sets the
#     source to exactly 2000 and adds no progress. U2 repeats the blazing
#     log on the volcanic pedestal: the same exact 125.
#  vision  two frames after the assertions (the volcanic station with a
#     blazing log beside it; the archwood log and fire essence on the floor),
#     read-open by the agent and never committed.
# SELFTEST=1 flips A's assertion (jar must read 0) -> FAIL + EXIT:1.
# CONTROL=1 (with CONTROL_GAME from hosted workflow env (gh-slice.sh)) first launches the
# unmodded game: the jar id and the `/arsnouveau` command must be unknown there.
set -Eeuo pipefail
export LC_ALL=C
[ -z "${AN_DEBUG:-}" ] || set -x

CONTROL=${CONTROL:-0}
SELFTEST=${SELFTEST:-0}
KEEP=${KEEP:-0}

CLONE=${CLONE:-$PWD}
PORT=${PORT:-$CLONE}
PIN_BIN=$CLONE/ports/_shared/bin/horizon-7ec3f5b
CTL=${CTL:-$PIN_BIN/horizon-ctl}
GAME=${GAME:-}
CONTROL_GAME=${CONTROL_GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-/tmp/opencode/ars_nouveau-e2e.sock}
SCRATCH_PARENT=${E2E_TMP:-/tmp/opencode}
SHOT_DIR=${SHOT_DIR:-}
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
VITALIC=ars_nouveau:vitalic_sourcelink
POTIONJAR=ars_nouveau:potion_jar
PEDESTAL=ars_nouveau:arcane_pedestal
JAR=ars_nouveau:source_jar
TURRET=ars_nouveau:basic_spell_turret
BREAD_VALUE=91
COAL_VALUE=133
POTION_VALUE=249
VITALIC_BABY_VALUE=10
VITALIC_DEATH_VALUE=200
VITALIC_BREEDING_VALUE=600
# Slice 8: volcanic bonus identities. Every carried log is a 300-burn log at
# 26.3, so oak = 300/12 = 25, archwood = 25+50, blazing = 25+100; fire essence
# sets its source to 2000 whatever its (absent) burn time.
OAK_LOG_VALUE=25
ARCHWOOD_LOG_VALUE=75
BLAZING_LOG_VALUE=125
FIRE_ESSENCE_VALUE=2000
BLAZING_LOG=ars_nouveau:blazing_log
ARCHWOOD_LOG=ars_nouveau:red_archwood_log
FIRE_ESSENCE=ars_nouveau:fire_essence
FLOOR=100
Y=$((FLOOR + 1))
SOURCE=0 MATURE=0 CASTS=0 SPENT=0 T=0 JAR_FILL=0 PROGRESS=0 FILL_AMOUNT= EFFECTS= ITEM= PCOUNT=

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -n "$GAME" ] && [ -x "$GAME" ] || { echo "GAME unset/missing: run gh-slice.sh prepare (hosted) + env first" >&2; echo "EXIT:1"; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
# The launcher game must carry this mod: its library loads beside the game or
# from horizon-native-mods/ in the same export (both layouts occur), and this
# port's block id is compiled into that library (the stub itself carries no
# mod strings).
MOD_SO=$(find "$(dirname "$GAME")" -name 'libars_nouveau.so' -print -quit 2>/dev/null || true)
[ -n "$MOD_SO" ] || MOD_SO=$GAME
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
    for pair in SOURCE:source MATURE:mature CASTS:casts SPENT:spent JAR_FILL:fill PROGRESS:progress FILL_AMOUNT:fill_amount EFFECTS:effects PCOUNT:count T:t; do
        value=$(field_of "${pair#*:}")
        [ -z "$value" ] || printf -v "${pair%%:*}" '%s' "$value"
    done
    # item= carries an id (minecraft:bread), which field_of's numeric
    # [-0-9]* capture cannot read; parse it as a bare non-space token.
    ITEM=$(sed -n 's/.* item=\([^ ]*\).*/\1/p' <<<"$INFO_LINE" | head -1)
    [ -n "$ITEM" ] || ITEM=none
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
    echo "(selftest, must fail)"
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

echo "== W/X/Y/Z: the volcanic bonus items (blazing log, archwood tag, fire essence) =="
# One dropped item at a time beside station J's link, cumulative and exact
# from the coal leg above (jar $COAL_VALUE, progress 1). Leftover item entities
# are cleared first so the scan and the counts see only the item under test.
clear_items() { ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null; ctl wait 4 >/dev/null; }
drop_item() { # drop_item ITEM
    ctl command "execute in minecraft:the_end run summon minecraft:item 268.5 102.5 -18.5 {Item:{id:\"$1\",count:1},Motion:[0.0,0.0,0.0],PickupDelay:32767s}" >/dev/null
    ctl wait 6 >/dev/null
}

echo "== W: a plain oak log is worth exactly 25 (burn 300 / 12, control) =="
clear_items
drop_item minecraft:oak_log
ctl wait 220 >/dev/null
info 268 $Y -20
[ "${SOURCE:-x}" = 0 ] || fail "the volcanic link still holds $SOURCE after the oak-log push"
[ "${PROGRESS:-x}" = 2 ] || fail "oak progress is ${PROGRESS:-none}, expected 2 (1 coal + 1 log)"
jar_source 269 $Y -20
[ "$SOURCE" = $((COAL_VALUE + OAK_LOG_VALUE)) ] \
    || fail "one oak log raised the jar to $SOURCE, expected exactly $((COAL_VALUE + OAK_LOG_VALUE)) (133 + 300/12)"
W_ITEMS=$(item_entities_at 268 "$Y" -19)
[ "${W_ITEMS:-x}" = 0 ] || fail "the oak log entity was not consumed ($W_ITEMS left beside the link)"
echo "  oak log: consumed, progress=2, jar -> $SOURCE (exactly +$OAK_LOG_VALUE)"

echo "== X: a blazing log is worth exactly burn 300 / 12 + 100 = 125, progress +5 =="
clear_items
drop_item "$BLAZING_LOG"
ctl wait 220 >/dev/null
info 268 $Y -20
[ "${SOURCE:-x}" = 0 ] || fail "the volcanic link still holds $SOURCE after the blazing-log push"
[ "${PROGRESS:-x}" = 8 ] || fail "blazing progress is ${PROGRESS:-none}, expected 8 (2 + 1 burn + 5)"
jar_source 269 $Y -20
[ "$SOURCE" = $((COAL_VALUE + OAK_LOG_VALUE + BLAZING_LOG_VALUE)) ] \
    || fail "one blazing log raised the jar to $SOURCE, expected exactly $((COAL_VALUE + OAK_LOG_VALUE + BLAZING_LOG_VALUE)) (158 + 25 + 100)"
X_ITEMS=$(item_entities_at 268 "$Y" -19)
[ "${X_ITEMS:-x}" = 0 ] || fail "the blazing log entity was not consumed ($X_ITEMS left beside the link)"
echo "  blazing log: consumed, progress=8, jar -> $SOURCE (exactly +$BLAZING_LOG_VALUE)"

echo "== Y: an archwood log (c:logs/archwood) is worth 300 / 12 + 50 = 75, progress +3 =="
clear_items
drop_item "$ARCHWOOD_LOG"
ctl wait 220 >/dev/null
info 268 $Y -20
[ "${SOURCE:-x}" = 0 ] || fail "the volcanic link still holds $SOURCE after the archwood push"
[ "${PROGRESS:-x}" = 12 ] || fail "archwood progress is ${PROGRESS:-none}, expected 12 (8 + 1 burn + 3)"
jar_source 269 $Y -20
[ "$SOURCE" = $((COAL_VALUE + OAK_LOG_VALUE + BLAZING_LOG_VALUE + ARCHWOOD_LOG_VALUE)) ] \
    || fail "one archwood log raised the jar to $SOURCE, expected exactly $((COAL_VALUE + OAK_LOG_VALUE + BLAZING_LOG_VALUE + ARCHWOOD_LOG_VALUE)) (283 + 25 + 50)"
Y_ITEMS=$(item_entities_at 268 "$Y" -19)
[ "${Y_ITEMS:-x}" = 0 ] || fail "the archwood log entity was not consumed ($Y_ITEMS left beside the link)"
echo "  archwood log: consumed, progress=12, jar -> $SOURCE (exactly +$ARCHWOOD_LOG_VALUE: the tag, not the burn time)"

echo "== Z: fire essence sets the source to exactly 2000 and adds no progress =="
clear_items
drop_item "$FIRE_ESSENCE"
ctl wait 220 >/dev/null
info 268 $Y -20
[ "${SOURCE:-x}" = 0 ] || fail "the volcanic link still holds $SOURCE after the fire-essence push"
[ "${PROGRESS:-x}" = 12 ] || fail "fire essence advanced progress to ${PROGRESS:-none}, expected still 12 (the essence sets source only)"
jar_source 269 $Y -20
[ "$SOURCE" = $((COAL_VALUE + OAK_LOG_VALUE + BLAZING_LOG_VALUE + ARCHWOOD_LOG_VALUE + FIRE_ESSENCE_VALUE)) ] \
    || fail "fire essence raised the jar to $SOURCE, expected exactly $((COAL_VALUE + OAK_LOG_VALUE + BLAZING_LOG_VALUE + ARCHWOOD_LOG_VALUE + FIRE_ESSENCE_VALUE)) (358 + 2000)"
Z_ITEMS=$(item_entities_at 268 "$Y" -19)
[ "${Z_ITEMS:-x}" = 0 ] || fail "the fire essence entity was not consumed ($Z_ITEMS left beside the link)"
echo "  fire essence: consumed, progress=12, jar -> $SOURCE (exactly +$FIRE_ESSENCE_VALUE)"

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
    # Verify the held stack really is the potion before interacting: in
    # the full run the select can lag the accumulated inventory under
    # load, and an interact with any other held item is a silent pass
    # (measured red at slice 5; probe-vitalic-m.log shows the same
    # sequence landing first try with a verified held potion).
    for _ in 1 2 3 4 5; do
        ctl select minecraft:potion >/dev/null
        ctl wait 3 >/dev/null
        HELD_ITEM=$(ctl inventory | jq -r '.held.item // empty')
        [ "$HELD_ITEM" = "minecraft:potion" ] && break
    done
    echo "  held after select: ${HELD_ITEM:-none} (inventory counts: $(ctl inventory | jq -c '.counts'))" >&2
    # The selected stack's own NBT: proves what the potion carries (the
    # custom_effects patch) when a fill is refused.
    echo "  selected stack: $(ctl command "data get entity @s SelectedItem" 2>&1 | head -c 300)" >&2
    # The interact raycast can miss under machine load (measured red at
    # slice 5: fill stayed 0 with the reply discarded, and again with a
    # verified held potion but no aim). Aim at the face first, and retry
    # only while the jar still reads empty, so a landed fill is never
    # doubled; the caller's fill==100 assertion is unchanged.
    for _ in 1 2 3 4 5; do
        ctl look-at-block "$1" "$Y" "$2" west >/dev/null 2>&1 || true
        ctl wait 2 >/dev/null
        echo "  interact $1 $Y $2 west: $(ctl interact "$1" "$Y" "$2" west 2>&1)" >&2
        ctl wait 6 >/dev/null
        info "$1" "$Y" "$2"
        [ "${FILL_AMOUNT:-0}" != 0 ] && break
        ctl wait 6 >/dev/null
    done
    if [ "${FILL_AMOUNT:-0}" = 0 ]; then
        echo "  player effects after the refused fill: $(ctl command "data get entity @s ActiveEffects" 2>&1 | head -c 300)" >&2
    fi
}

echo "== M: one strength potion bottle fills the jar 100; the link drains it and the jar rises exactly 249 =="
ctl command "execute in minecraft:the_end run tp @s 266.5 $Y -7.5" >/dev/null
ctl wait 6 >/dev/null
# Stage the drain off while the fill is asserted: with the link full the
# upstream guard refuses the drain, and with the jar full the %100 push
# moves nothing, so the fill cannot be drained between the interact and
# the read (measured red twice at slice 5: the reply said fill=1, the
# next read already showed the drained 0). Both are then zeroed and the
# real drain+push is asserted below, unchanged.
set_source 269 $((Y + 1)) -8 10000
set_source 268 $((Y + 1)) -8 20000
fill_with_strength_potion 268 -8
# No second info read here: the helper's own read already proved the fill,
# and the link drains the jar on the next %20 boundary, so a re-read races
# the drain (measured red at slice 5: helper read 100, caller read the
# drained 0). The assertion below uses the helper's captured read.
[ "${FILL_AMOUNT:-x}" = 100 ] || fail "one potion bottle filled the jar to ${FILL_AMOUNT:-none}, expected exactly 100"
[ "${EFFECTS:-x}" = 1 ] || fail "the jar stored ${EFFECTS:-none} effects, expected 1 (custom strength)"
M_POTIONS=$(ctl inventory | jq -r '.counts["minecraft:potion"] // 0')
[ "${M_POTIONS:-0}" -ge 1 ] || fail "the creative fill consumed the potion bottle (expected upstream creative branch: kept)"
set_source 269 $((Y + 1)) -8 0
set_source 268 $((Y + 1)) -8 0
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
ctl interact 280 $Y 12 west >/dev/null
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

echo "== P/Q/R/S: the vitalic sourcelink ages babies, and is credited for breeding and death =="
# Station P: link (276,101,-2), jar (277,101,-2). Station P2 (far): link
# (254,101,-34), jar (255,101,-34) — its cube and sphere are disjoint
# from station P's (a nearer far link at z=-18 shared an inflate-cube edge
# with P's baby and took its +10; measured red at slice 5). The far baby
# stands at (254,101,-14):
# 20 blocks from P2 (outside its inflate-15 cube and its sphere) and
# outside P's cube too, so neither link can credit it. The player stands
# in each station's chunk while its legs run (slice-3 lesson).
pig_age() { # pig_age X Z — parsed Age of the pig at that cell (empty if unreadable).
    # Whole-entity SNBT, not the `Age` path argument: with a path the reply
    # is a bare number with no `Age:` prefix to parse (the feeder precedent
    # greps the whole compound the same way).
    # \b matters: the compound carries ForcedAge: 0 early, and a bare
    # 'Age:' grep matches inside it (probe-vitalic-age.log).
    ctl command "data get entity @e[type=minecraft:pig,x=$1,y=$Y,z=$2,distance=..3,limit=1]" 2>&1 \
        | grep -oE '\bAge: -?[0-9]+' | grep -oE -- '-?[0-9]+' | head -1 || true
}
echo "== P0: a baby 20 blocks from the far link credits nothing (out-of-box control) =="
ctl command "execute in minecraft:the_end run setblock 254 $Y -34 $VITALIC" >/dev/null
ctl command "execute in minecraft:the_end run setblock 255 $Y -34 $JAR" >/dev/null
ctl wait 8 >/dev/null
case "$(block_state 254 "$Y" -34)" in "$VITALIC"*) ;; *) fail "the far vitalic link did not place: $(block_state 254 "$Y" -34)" ;; esac
ctl command "execute in minecraft:the_end run tp @s 254.5 $Y -33.5" >/dev/null
ctl wait 6 >/dev/null
ctl command "execute in minecraft:the_end run summon minecraft:pig 254.5 $Y -13.5 {Age:-500,NoAI:1b,Silent:1b,PersistenceRequired:1b,CustomName:'\"VitFar\"'}" >/dev/null
ctl wait 6 >/dev/null
FAR_AGE=$(pig_age 254 -14)
echo "  far baby Age right after the summon: '${FAR_AGE:-none}'" >&2
[ -n "$FAR_AGE" ] || fail "the far baby pig's Age could not be read back (data get entity)"
awk -v a="$FAR_AGE" 'BEGIN { exit !(a < 0 && a >= -500) }' \
    || fail "the far pig summoned at Age -500 reads Age=$FAR_AGE, expected a baby in [-500,0)"
ctl wait 220 >/dev/null
info 254 $Y -34
[ "${SOURCE:-x}" = 0 ] || fail "the far vitalic link holds $SOURCE source from an out-of-box baby"
jar_source 255 $Y -34
[ "$SOURCE" = 0 ] || fail "the out-of-box baby raised the far jar to $SOURCE, expected 0"
echo "  baby 20 blocks away: far link source=0, jar=0 (inert, outside the inflate-15 cube)"

echo "== P: one baby beside the link is aged exactly one +500 pass and credits exactly 10 =="
ctl command "execute in minecraft:the_end run setblock 276 $Y -2 $VITALIC" >/dev/null
ctl command "execute in minecraft:the_end run setblock 277 $Y -2 $JAR" >/dev/null
ctl wait 8 >/dev/null
case "$(block_state 276 "$Y" -2)" in "$VITALIC"*) ;; *) fail "the vitalic link did not place: $(block_state 276 "$Y" -2)" ;; esac
ctl command "execute in minecraft:the_end run tp @s 276.5 $Y -1.5" >/dev/null
ctl wait 6 >/dev/null
ctl command "execute in minecraft:the_end run summon minecraft:pig 274.5 $Y -2.5 {Age:-500,NoAI:1b,Silent:1b,PersistenceRequired:1b,CustomName:'\"VitBaby\"'}" >/dev/null
ctl wait 6 >/dev/null
BABY_AGE=$(pig_age 274 -2)
echo "  baby Age right after the summon: '${BABY_AGE:-none}' (raw: $(ctl command "data get entity @e[type=minecraft:pig,x=274,y=$Y,z=-2,distance=..3,limit=1]" 2>&1 | head -c 300))" >&2
[ -n "$BABY_AGE" ] || fail "the baby pig's Age could not be read back (data get entity)"
# 0 is accepted here: a %60 pass may already have aged it between the
# summon and this read (the far baby above, which no link can reach,
# proves the summon itself lands at -500; reaching 0 within ~15 ticks
# of the summon is itself proof the vitalic pass, not ageing, did it).
awk -v a="$BABY_AGE" 'BEGIN { exit !(a <= 0 && a >= -500) }' \
    || fail "the pig summoned at Age -500 reads Age=$BABY_AGE, expected a baby in [-500,0]"
ctl wait 220 >/dev/null
BABY_AGE=$(pig_age 274 -2)
echo "  baby Age after the vitalic passes: '${BABY_AGE:-none}' (220 ticks of natural ageing from -500 reach only -280)" >&2
[ -n "$BABY_AGE" ] || fail "the baby pig vanished before its Age could be read back"
awk -v a="$BABY_AGE" 'BEGIN { exit !(a >= 0) }' \
    || fail "one vitalic pass must age Age -500 to 0 (min(0, age+500)); it reads $BABY_AGE"
jar_source 277 $Y -2
[ "$SOURCE" = "$VITALIC_BABY_VALUE" ] \
    || fail "one aged baby raised the jar to $SOURCE, expected exactly $VITALIC_BABY_VALUE (one +10 pass, then adult)"
info 276 $Y -2
[ "${SOURCE:-x}" = 0 ] || fail "the vitalic link still holds $SOURCE after the push cycles"
echo "  1 baby aged -500 -> $BABY_AGE: jar 0 -> $VITALIC_BABY_VALUE (exactly one +10 pass)"
ctl wait 220 >/dev/null
jar_source 277 $Y -2
[ "$SOURCE" = "$VITALIC_BABY_VALUE" ] \
    || fail "the now-adult pig kept crediting: jar=$SOURCE, expected still exactly $VITALIC_BABY_VALUE"
echo "  adult differential: jar still $SOURCE after another 220 ticks (adults credit nothing)"

echo "== Q: killing the pig beside the link credits exactly 200 =="
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:pig,x=274,y=$Y,z=-2,distance=..3]" >/dev/null
ctl wait 220 >/dev/null
info 276 $Y -2
[ "${SOURCE:-x}" = 0 ] || fail "the vitalic link holds $SOURCE after the death push"
jar_source 277 $Y -2
[ "$SOURCE" = $((VITALIC_BABY_VALUE + VITALIC_DEATH_VALUE)) ] \
    || fail "the death beside the link raised the jar to $SOURCE, expected exactly $((VITALIC_BABY_VALUE + VITALIC_DEATH_VALUE)) (10 + 200)"
echo "  1 death beside the link: jar $VITALIC_BABY_VALUE -> $SOURCE (exactly +$VITALIC_DEATH_VALUE)"

echo "== R: breeding two cows beside the link credits exactly 600 =="
# Deterministic staging: with the jar full, pushes move nothing, and with
# the link at capacity-600 the breeding credit fills it exactly; the baby
# the breeding makes is then aged by the passive scan but its +10 credits
# clamp at the full link, so the 600 that later pushes is exact. The jar
# is then set to 9,400 and the next push must land exactly 600.
set_source 277 $Y -2 10000
set_source 276 $Y -2 19400
ctl command "execute in minecraft:the_end run tp @s 273.5 $Y -4.5" >/dev/null
ctl wait 6 >/dev/null
ctl command "execute in minecraft:the_end run summon minecraft:cow 274.5 $Y -4.5 {Silent:1b,PersistenceRequired:1b,CustomName:'\"VitCowA\"'}" >/dev/null
ctl command "execute in minecraft:the_end run summon minecraft:cow 275.5 $Y -4.5 {Silent:1b,PersistenceRequired:1b,CustomName:'\"VitCowB\"'}" >/dev/null
ctl wait 10 >/dev/null
# Both cows by their summon window (order-free: both are fed either way);
# name matching would depend on ctl's custom-name field spelling.
COW_IDS=$(ctl entities 64 minecraft:cow | jq -r '[.entities[] | select(.kind == "mob") | select(.pos[0] > 272 and .pos[0] < 278 and .pos[2] > -7 and .pos[2] < -2)] | .[].id')
COW_A=$(head -1 <<<"$COW_IDS"); COW_B=$(tail -1 <<<"$COW_IDS")
echo "  breeding cows: A='${COW_A:-none}' B='${COW_B:-none}'; entities say: $(ctl entities 64 minecraft:cow | head -c 400)" >&2
[ -n "$COW_A" ] && [ -n "$COW_B" ] || fail "the breeding cows' ids could not be read from ctl entities"
ctl command "give @s minecraft:wheat 4" >/dev/null
ctl wait 5 >/dev/null
# Held-item verification, as in the potion helper: a lagging select
# interacts with whatever else is held and silently feeds nothing.
for _ in 1 2 3 4 5; do
    ctl select minecraft:wheat >/dev/null
    ctl wait 3 >/dev/null
    HELD_ITEM=$(ctl inventory | jq -r '.held.item // empty')
    [ "$HELD_ITEM" = "minecraft:wheat" ] && break
done
echo "  held after select: ${HELD_ITEM:-none}" >&2
[ "$HELD_ITEM" = "minecraft:wheat" ] || fail "the wheat select never held (held=${HELD_ITEM:-none})"
# Feed each cow in the window, re-reading ids/positions every round,
# standing the player beside the cow, and verifying InLove from its
# saved data. A single interact-entity can miss once a cow wanders
# (measured red at slice 5: cow B's click failed after cow A was fed).
cow_love() { # cow_love X Z — parsed InLove of the cow nearest that exact point
    ctl command "data get entity @e[type=minecraft:cow,x=$1,y=$Y,z=$2,distance=..1,limit=1]" 2>&1 \
        | grep -oE '\bInLove: -?[0-9]+' | grep -oE -- '-?[0-9]+' | head -1 || true
}
# Feed every adult in the widened window each round (re-feeding a cow
# already in love is harmless and resets its timer), then poll for the
# breeding credit. Per-cow love checks by position selector can match
# the OTHER cow when the two stand close (measured red at slice 5: cow
# B was counted in love from cow A's compound and never fed), so the
# rounds feed unconditionally and let the link's own reading judge.
R_FED=""
for _round in 1 2 3 4; do
    mapfile -t COW_ROWS < <(ctl entities 64 minecraft:cow | jq -r '[.entities[] | select(.kind == "mob") | select(.baby == false) | select(.pos[0] > 265 and .pos[0] < 282 and .pos[2] > -12 and .pos[2] < 2)] | .[] | "\(.id) \(.pos[0]) \(.pos[2])"')
    [ "${#COW_ROWS[@]}" -ge 2 ] || echo "  round $_round: only ${#COW_ROWS[@]} adult cows in the window" >&2
    for row in "${COW_ROWS[@]}"; do
        read -r CID CX CZ <<<"$row"
        NEAR_X=$(awk -v x="$CX" 'BEGIN { printf "%s", x - 1.5 }')
        ctl command "execute in minecraft:the_end run tp @s $NEAR_X $Y $CZ" >/dev/null
        ctl wait 3 >/dev/null
        ctl look-at-entity "$CID" >/dev/null 2>&1 || true
        ctl interact-entity "$CID" >/dev/null 2>&1 || true
        ctl wait 3 >/dev/null
        LOVE=$(cow_love "$CX" "$CZ")
        echo "  round $_round fed cow $CID at $CX,$CZ: InLove=${LOVE:-none}" >&2
    done
    for _poll in $(seq 1 12); do
        info 276 $Y -2
        if [ "${SOURCE:-x}" = 20000 ]; then R_FED=yes; break; fi
        ctl wait 8 >/dev/null
    done
    [ -n "$R_FED" ] && break
done
info 276 $Y -2
if [ "${SOURCE:-x}" != 20000 ]; then
    [ -n "$R_FED" ] || fail "breeding never happened across four feed rounds (last link read source=${SOURCE:-none}); cows: $(ctl entities 64 minecraft:cow | head -c 400)"
fi
R_OK=""
for _ in $(seq 1 60); do
    info 276 $Y -2
    if [ "${SOURCE:-x}" = 20000 ]; then R_OK=yes; break; fi
    ctl wait 10 >/dev/null
done
[ -n "$R_OK" ] || fail "breeding never filled the vitalic link to capacity (last read source=${SOURCE:-none}, expected 19400+600); cows: $(ctl entities 64 minecraft:cow | head -c 400)"
echo "  breeding landed: link source 19400 -> 20000 (exactly +$VITALIC_BREEDING_VALUE)"
set_source 277 $Y -2 9400
R_JAR_OK=""
for _ in $(seq 1 40); do
    jar_source 277 $Y -2
    if [ "$SOURCE" = 10000 ]; then R_JAR_OK=yes; break; fi
    ctl wait 10 >/dev/null
done
[ -n "$R_JAR_OK" ] || fail "the push never landed the breeding credit: jar reads $SOURCE, expected 10000 (9400 + 600)"
echo "  breeding push: jar 9400 -> $SOURCE (exactly +$VITALIC_BREEDING_VALUE)"

echo "== S: killing the far baby 20 blocks from the far link credits nothing (differential) =="
ctl command "execute in minecraft:the_end run tp @s 254.5 $Y -33.5" >/dev/null
ctl wait 6 >/dev/null
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:pig,x=254,y=$Y,z=-14,distance=..3]" >/dev/null
ctl wait 220 >/dev/null
info 254 $Y -34
[ "${SOURCE:-x}" = 0 ] || fail "the far vitalic link holds $SOURCE source from a death 20 blocks away"
jar_source 255 $Y -34
[ "$SOURCE" = 0 ] || fail "the far death raised the far jar to $SOURCE, expected 0 (sphere 15)"
echo "  death 20 blocks away: far link source=0, jar=0 (inert, outside sphere 15)"

echo "== T/U/V: the arcane pedestal feeds the link beside it, nothing else =="
# Stations: T mycelial link (290,101,-36), jar (291,101,-36), pedestal
# (289,101,-36) west of the link. U volcanic link (288,101,-30), jar
# (289,101,-30), pedestal (287,101,-30). V mycelial link (252,101,-18),
# jar (253,101,-18), pedestal (254,101,-18) at dx=2 - outside the cube.
# The player stands in each station's chunk (slice-3 lesson).
# T sits at the far corner deliberately (fail1: the first T spot's jar was
# within Manhattan 10 of station E's turret (258,101,6), which draws jars
# in sorted order - ambient-mob casts drained the pushed 91 before the
# read). (291,-36) is >10 from every turret and >5 from every other
# link's push box, so nothing else can take from or give to its jar.
ctl command "execute in minecraft:the_end run setblock 290 $Y -36 $MYCELIAL" >/dev/null
ctl command "execute in minecraft:the_end run setblock 291 $Y -36 $JAR" >/dev/null
ctl command "execute in minecraft:the_end run setblock 289 $Y -36 $PEDESTAL" >/dev/null
ctl command "execute in minecraft:the_end run setblock 288 $Y -30 $VOLCANIC" >/dev/null
ctl command "execute in minecraft:the_end run setblock 289 $Y -30 $JAR" >/dev/null
ctl command "execute in minecraft:the_end run setblock 287 $Y -30 $PEDESTAL" >/dev/null
ctl command "execute in minecraft:the_end run setblock 252 $Y -18 $MYCELIAL" >/dev/null
ctl command "execute in minecraft:the_end run setblock 253 $Y -18 $JAR" >/dev/null
ctl command "execute in minecraft:the_end run setblock 254 $Y -18 $PEDESTAL" >/dev/null
ctl wait 8 >/dev/null
case "$(block_state 289 "$Y" -36)" in "$PEDESTAL"*) ;; *) fail "the pedestal did not place: $(block_state 289 "$Y" -36)" ;; esac

# Place/take run in SURVIVAL: upstream placement removes the item from the
# selected slot, while a creative hand at this pin gives without losing
# (gate S2) - the inventory counts below prove the hand side exactly.
ctl command "gamemode survival @s" >/dev/null
ctl wait 5 >/dev/null

inv_count() { ctl inventory | jq -r --arg i "$1" '.counts[$i] // 0'; }

pedestal_place() { # pedestal_place ITEM PX PY PZ BX BZ FACE — give 1 in survival, verify held, aim, interact (no sneak)
    ctl command "clear @s" >/dev/null
    ctl command "give @s $1 1" >/dev/null
    ctl wait 5 >/dev/null
    local held=""
    for _ in 1 2 3 4 5; do
        ctl select "$1" >/dev/null
        ctl wait 3 >/dev/null
        held=$(ctl inventory | jq -r '.held.item // empty')
        [ "$held" = "$1" ] && break
    done
    [ "$held" = "$1" ] || fail "the $1 select never held (held=${held:-none})"
    ctl command "execute in minecraft:the_end run tp @s $2 $3 $4" >/dev/null
    ctl wait 5 >/dev/null
    # Retry the interact only while the slot still reads empty (the slice-5
    # M-leg pattern: a single raycast can miss under machine load - measured
    # red in slice 7's first run, slot none, hand still holding the bread).
    # The held check stops the loop before a second interact could run with
    # an empty hand (which would be a take-back, not a place).
    for _ in 1 2 3 4 5; do
        ctl look-at-block "$5" "$Y" "$6" "$7" >/dev/null 2>&1 || true
        ctl wait 2 >/dev/null
        ctl interact "$5" "$Y" "$6" "$7" >/dev/null
        ctl wait 6 >/dev/null
        held=$(ctl inventory | jq -r '.held.item // empty')
        [ "$held" = "$1" ] || break
        info "$5" "$Y" "$6"
        [ "${ITEM:-none}" != none ] && break
        ctl wait 6 >/dev/null
    done
}

pedestal_take() { # pedestal_take PX PY PZ BX BZ FACE — empty hand, interact; the stack spawns at the player
    ctl command "execute in minecraft:the_end run tp @s $1 $2 $3" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl wait 5 >/dev/null
    local held
    held=$(ctl inventory | jq -r '.held.item // empty')
    [ -z "$held" ] || fail "the hand was not empty before take-back (held=$held)"
    # Same retry pattern as pedestal_place: retry only while the slot still
    # holds its item (an empty-pedestal interact is inert, so this is safe).
    for _ in 1 2 3 4 5; do
        ctl look-at-block "$4" "$Y" "$5" "$6" >/dev/null 2>&1 || true
        ctl wait 2 >/dev/null
        ctl interact "$4" "$Y" "$5" "$6" >/dev/null
        ctl wait 8 >/dev/null
        info "$4" "$Y" "$5"
        [ "${ITEM:-none}" = none ] && break
    done
}

echo "== T: one bread on a pedestal beside the mycelial link is worth exactly 91 =="
# Stage the intake off while the slot is asserted (jar full so no push can
# move anything, link full so the upstream %40 gate refuses; probe-measured:
# a full link beside an empty jar pushes 10,000 before the zeroing), then
# zero link first, jar second, for the real consume (slice-5 M pattern).
set_source 291 $Y -36 10000
set_source 290 $Y -36 20000
pedestal_place minecraft:bread 287.5 $Y -35.5 289 -36 west
info 289 $Y -36
[ "${ITEM:-x}" = "minecraft:bread" ] || fail "the pedestal holds item=${ITEM:-none}, expected minecraft:bread after placement"
[ "${PCOUNT:-x}" = 1 ] || fail "the pedestal holds count=${PCOUNT:-none}, expected exactly 1"
[ "$(inv_count minecraft:bread)" = 0 ] || fail "placing left bread in the survival hand, expected exactly one taken"
set_source 290 $Y -36 0
set_source 291 $Y -36 0
ctl wait 220 >/dev/null
info 290 $Y -36
[ "${SOURCE:-x}" = 0 ] || fail "the mycelial link still holds $SOURCE after the push cycles"
[ "${PROGRESS:-x}" = 1 ] || fail "mycelial pedestal progress is ${PROGRESS:-none}, expected 1 for one bread"
jar_source 291 $Y -36
[ "$SOURCE" = "$BREAD_VALUE" ] \
    || fail "one pedestal bread raised the jar to $SOURCE, expected exactly $BREAD_VALUE (11*5 + (int)(30*0.6*2))"
info 289 $Y -36
[ "${ITEM:-x}" = none ] || fail "the pedestal still holds item=${ITEM:-none} after the consume, expected none"
[ "${PCOUNT:-x}" = 0 ] || fail "the pedestal still holds count=${PCOUNT:-none} after the consume, expected 0"
echo "  1 pedestal bread: hand 1 -> 0, slot bread x1 -> empty, jar 0 -> $BREAD_VALUE (exactly $BREAD_VALUE)"

echo "== U: bread on the volcanic pedestal credits nothing; coal credits exactly 133 =="
pedestal_place minecraft:bread 285.5 $Y -29.5 287 -30 west
info 287 $Y -30
[ "${ITEM:-x}" = "minecraft:bread" ] || fail "the volcanic pedestal holds item=${ITEM:-none}, expected minecraft:bread"
[ "${PCOUNT:-x}" = 1 ] || fail "the volcanic pedestal holds count=${PCOUNT:-none}, expected exactly 1"
ctl wait 220 >/dev/null
info 288 $Y -30
[ "${SOURCE:-x}" = 0 ] || fail "the volcanic link holds $SOURCE source from a pedestal bread"
[ "${PROGRESS:-x}" = 0 ] || fail "a pedestal bread advanced volcanic progress to ${PROGRESS:-none}"
jar_source 289 $Y -30
[ "$SOURCE" = 0 ] || fail "a pedestal bread raised the volcanic jar to $SOURCE, expected 0 (volcanic burns fuel, not food)"
info 287 $Y -30
[ "${ITEM:-x}" = "minecraft:bread" ] || fail "the pedestal bread vanished (item=${ITEM:-none}), expected it kept"
[ "${PCOUNT:-x}" = 1 ] || fail "the pedestal bread count is ${PCOUNT:-none}, expected still 1"
echo "  bread on the volcanic pedestal: link source=0 progress=0, jar=0, slot keeps bread x1 (differential vs T)"
pedestal_take 285.5 $Y -29.5 287 -30 west
info 287 $Y -30
[ "${ITEM:-x}" = none ] || fail "take-back left item=${ITEM:-none} on the pedestal, expected none"
[ "${PCOUNT:-x}" = 0 ] || fail "take-back left count=${PCOUNT:-none} on the pedestal, expected 0"
TAKE_OK=""
for _ in $(seq 1 10); do
    [ "$(inv_count minecraft:bread)" -ge 1 ] && { TAKE_OK=yes; break; }
    ctl wait 5 >/dev/null
done
[ -n "$TAKE_OK" ] || fail "take-back spawned no bread the player could pick up (inventory bread=$(inv_count minecraft:bread))"
echo "  empty-hand take-back: slot empty, the bread came back to the survival inventory"
set_source 289 $Y -30 10000
set_source 288 $Y -30 20000
pedestal_place minecraft:coal 285.5 $Y -29.5 287 -30 west
info 287 $Y -30
[ "${ITEM:-x}" = "minecraft:coal" ] || fail "the pedestal holds item=${ITEM:-none}, expected minecraft:coal after placement"
[ "${PCOUNT:-x}" = 1 ] || fail "the pedestal holds count=${PCOUNT:-none}, expected exactly 1"
[ "$(inv_count minecraft:coal)" = 0 ] || fail "placing left coal in the survival hand, expected exactly one taken"
set_source 288 $Y -30 0
set_source 289 $Y -30 0
ctl wait 220 >/dev/null
info 288 $Y -30
[ "${SOURCE:-x}" = 0 ] || fail "the volcanic link still holds $SOURCE after the push cycles"
[ "${PROGRESS:-x}" = 1 ] || fail "volcanic pedestal progress is ${PROGRESS:-none}, expected 1 for one coal"
jar_source 289 $Y -30
[ "$SOURCE" = "$COAL_VALUE" ] \
    || fail "one pedestal coal raised the jar to $SOURCE, expected exactly $COAL_VALUE (1600/12)"
info 287 $Y -30
[ "${ITEM:-x}" = none ] || fail "the pedestal still holds item=${ITEM:-none} after the coal, expected none"
echo "  1 pedestal coal: slot coal x1 -> empty, jar 0 -> $COAL_VALUE (exactly $COAL_VALUE)"

echo "== U2: a blazing log on the volcanic pedestal credits exactly 125 =="
# Stage the intake off while the slot is asserted (jar full so no push can
# move anything, link full so the %20 gate refuses), then zero the link first
# and the jar second for the real consume (slice-5 M pattern, as T/U).
set_source 289 $Y -30 10000
set_source 288 $Y -30 20000
pedestal_place "$BLAZING_LOG" 285.5 $Y -29.5 287 -30 west
info 287 $Y -30
[ "${ITEM:-x}" = "$BLAZING_LOG" ] || fail "the volcanic pedestal holds item=${ITEM:-none}, expected $BLAZING_LOG"
[ "${PCOUNT:-x}" = 1 ] || fail "the volcanic pedestal holds count=${PCOUNT:-none}, expected exactly 1"
[ "$(inv_count "$BLAZING_LOG")" = 0 ] || fail "placing left the blazing log in the survival hand, expected exactly one taken"
set_source 288 $Y -30 0
set_source 289 $Y -30 0
ctl wait 220 >/dev/null
info 288 $Y -30
[ "${SOURCE:-x}" = 0 ] || fail "the volcanic link still holds $SOURCE after the pedestal push cycles"
[ "${PROGRESS:-x}" = 7 ] || fail "blazing pedestal progress is ${PROGRESS:-none}, expected 7 (1 coal + 1 burn + 5)"
jar_source 289 $Y -30
[ "$SOURCE" = "$BLAZING_LOG_VALUE" ] \
    || fail "one pedestal blazing log raised the jar to $SOURCE, expected exactly $BLAZING_LOG_VALUE (300/12 + 100)"
info 287 $Y -30
[ "${ITEM:-x}" = none ] || fail "the pedestal still holds item=${ITEM:-none} after the blazing log, expected none"
echo "  1 pedestal blazing log: slot -> empty, jar 0 -> $SOURCE (exactly $BLAZING_LOG_VALUE, the same value as the dropped leg)"

echo "== V: a pedestal at dx=2 from the mycelial link credits nothing (outside the cube) =="
pedestal_place minecraft:bread 255.5 $Y -17.5 254 -18 east
info 254 $Y -18
[ "${ITEM:-x}" = "minecraft:bread" ] || fail "the outside pedestal holds item=${ITEM:-none}, expected minecraft:bread"
ctl wait 220 >/dev/null
info 252 $Y -18
[ "${SOURCE:-x}" = 0 ] || fail "the mycelial link holds $SOURCE source from an outside pedestal"
[ "${PROGRESS:-x}" = 0 ] || fail "an outside pedestal advanced mycelial progress to ${PROGRESS:-none}"
jar_source 253 $Y -18
[ "$SOURCE" = 0 ] || fail "an outside pedestal raised the jar to $SOURCE, expected 0 (outside the 3x3x3)"
info 254 $Y -18
[ "${ITEM:-x}" = "minecraft:bread" ] || fail "the outside pedestal bread vanished (item=${ITEM:-none}), expected it kept"
[ "${PCOUNT:-x}" = 1 ] || fail "the outside pedestal count is ${PCOUNT:-none}, expected still 1"
echo "  pedestal at dx=2: link source=0 progress=0, jar=0, slot keeps bread x1 (inert, outside the cube)"
ctl command "gamemode creative @s" >/dev/null
ctl wait 3 >/dev/null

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

# ------------------------------------------------------------------ vision
# Frames are captured inside this same default leg after the assertions, for
# the read-open check (never a separate rebuild or lease). SHOT_DIR is the
# hosted workflow's e2e-shots/ (uploaded as e2e-shots-<runid>).
echo "== vision: frames of the volcanic station and the carried bonus items =="
SHOT_DIR=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOT_DIR"
SHOTS_OK=0
SHOTS_TRIED=0
shot() { # shot NAME
    local out="$SHOT_DIR/$1.png"
    SHOTS_TRIED=$((SHOTS_TRIED + 1))
    if ctl screenshot "$out" >/dev/null 2>&1 && [ -s "$out" ]; then
        SHOTS_OK=$((SHOTS_OK + 1))
        echo "  screenshot: $out"
    else
        echo "  screenshot $1 FAILED (recorded; no visual claim for it)" >&2
    fi
}
ctl command "gamemode creative @s" >/dev/null
ctl command "clear @s" >/dev/null
clear_items
ctl command "execute in minecraft:the_end run tp @s 271.5 $Y -19.5" >/dev/null
# Two blocks east of the link: outside its inflate-1 intake box, so the frame
# shows the item instead of racing the next %20 consume.
ctl command "execute in minecraft:the_end run summon minecraft:item 269.5 101.5 -19.5 {Item:{id:\"$BLAZING_LOG\",count:1},Motion:[0.0,0.0,0.0],PickupDelay:32767s}" >/dev/null
ctl look-at-block 268 $Y -20 >/dev/null 2>&1 || true
ctl wait 5 >/dev/null
shot volcanic-blazing-log
ctl command "execute in minecraft:the_end run summon minecraft:item 266.5 101.5 -16.5 {Item:{id:\"$ARCHWOOD_LOG\",count:1},Motion:[0.0,0.0,0.0],PickupDelay:32767s}" >/dev/null
ctl command "execute in minecraft:the_end run summon minecraft:item 267.5 101.5 -16.5 {Item:{id:\"$FIRE_ESSENCE\",count:1},Motion:[0.0,0.0,0.0],PickupDelay:32767s}" >/dev/null
ctl command "execute in minecraft:the_end run tp @s 267.5 $Y -13.5" >/dev/null
ctl look-at-block 267 $FLOOR -17 >/dev/null 2>&1 || true
ctl wait 10 >/dev/null
shot bonus-items
echo "  frames taken: $SHOTS_OK/$SHOTS_TRIED (read-open by the agent, never committed)"

echo "PASS: 81 grown crops feed whole 1,620-source cycles into the jar (fill exact, block state exact), a link 20 blocks away is inert, one cast on exactly 25 source spends 25 and takes exactly 5.0 health, an empty jar casts nothing, the crop-fed loop's turret casts, eating bread credits no mycelial source while one dropped bread raises its jar by exactly 91 and a bread 20 blocks away is inert, one dropped coal raises a volcanic jar by exactly 133 while a coal 20 blocks away and a bread beside the link credit nothing, one strength potion bottle filling the potion jar below the alchemical link drains to raise its jar by exactly 249 while a refused water potion and an out-of-reach filled jar credit nothing, one baby pig aged by the vitalic link raises its jar by exactly 10 while a baby 20 blocks away and the same pig grown credit nothing, a death beside the vitalic link raises its jar by exactly 200 and a breeding beside it by exactly 600 while a death 20 blocks away credits nothing, one bread on an arcane pedestal beside the mycelial link raises its jar by exactly 91 and one coal on the volcanic link's pedestal by exactly 133 while a bread there and a bread on a pedestal outside the 3x3x3 credit nothing, one dropped oak log raises a volcanic jar by exactly 25 while a blazing log raises it by exactly 125 with progress +5, an archwood-tag log by exactly 75 with +3 and fire essence sets exactly 2,000 with no progress, the same blazing log on the volcanic pedestal credits the same exact 125, and all nine carried recipes craft in a real crafting table with no rejected ingredient"
