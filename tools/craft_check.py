#!/usr/bin/env python3
"""Craft all nine recipes the ars_nouveau package carries, in a real crafting table.

Called by `tools/e2e.sh` with the open game's control socket. The crafting
table exposes the 3x3 grid as slots 100-108 (row-major) and the result as 200
(`ctl screen`). For each carried recipe this places the ingredients in the
shape the recipe declares, asserts the result's id and count, shift-clicks it
into the inventory, and asserts the grid emptied and the distinctive
ingredient was consumed. Two wrong-ingredient controls must craft nothing.

    python3 tools/craft_check.py SOCK CTL X Y Z
"""
import json
import subprocess
import sys

GRID = {
    "tl": 100, "tm": 101, "tr": 102,
    "ml": 103, "mm": 104, "mr": 105,
    "bl": 106, "bm": 107, "br": 108,
}
RESULT = 200
AMETHYST = "minecraft:amethyst_shard"
GOLD = "minecraft:gold_ingot"


def main() -> int:
    sock, ctl, x, y, z = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5]

    def run(*args):
        out = subprocess.run([ctl, "--socket", sock, *args], text=True, capture_output=True)
        try:
            return json.loads(out.stdout)
        except json.JSONDecodeError:
            raise SystemExit(f"ctl {' '.join(args)}: {out.stdout}{out.stderr}")

    def wait(ticks=4):
        run("wait", str(ticks))

    def slots():
        screen = run("screen")
        if "slots" not in screen:
            raise SystemExit(f"no menu is open: {screen}")
        return screen["slots"]

    def find(item):
        for slot in slots():
            if slot.get("item") == item:
                return slot["slot"]
        raise SystemExit(f"missing ingredient {item} in the inventory")

    def result():
        stack = [s for s in slots() if s["slot"] == RESULT]
        if not stack or not stack[0].get("item"):
            return None
        return stack[0]

    def grid_is_empty():
        return all(not s.get("item") for s in slots() if 100 <= s["slot"] <= 108)

    def count(item):
        return run("inventory").get("counts", {}).get(item, 0)

    def place(item, targets):
        for target in targets:
            slot = find(item)
            run("click-slot", str(slot))
            wait(1)
            run("click-slot", str(target), "right")
            wait(1)
            run("click-slot", str(slot))
            wait(1)

    def setup(ingredients):
        try:
            run("close")
        except SystemExit:
            pass
        wait(4)
        run("setblock", x, y, z, "minecraft:air")
        run("setblock", x, y, z, "minecraft:crafting_table")
        wait(2)
        run("command", f"tp @s {float(x) - 0.5} {y} {float(z) + 0.5}")
        wait(3)
        run("command", "clear @s")
        for item, n in ingredients:
            run("give", item, str(n))
        wait(3)
        run("interact", x, y, z)
        # Menu opening lags under load, and a single interact can miss the
        # table's raycast entirely (measured red on the seventh recipe):
        # re-aim and re-interact while no menu is open, poll for the slots
        # instead of trusting one fixed wait.
        for attempt in range(6):
            for _ in range(20):
                if "slots" in run("screen"):
                    return
                wait(2)
            if attempt < 5:
                run("look-at-block", x, y, z)
                wait(2)
                # Re-check immediately before the retry: the menu may have
                # opened during the aim, and an interact inside it would click.
                if "slots" in run("screen"):
                    return
                run("interact", x, y, z)
        raise SystemExit("crafting table menu never opened")

    failures = []

    def check(label, ingredients, placements, want_item, want_count, consumed_item, remainder=None):
        setup(ingredients)
        for item, targets in placements:
            place(item, targets)
        got = result()
        print(f"  {label} -> {json.dumps(got)}")
        if not got or got.get("item") != want_item or got.get("count") != want_count:
            failures.append(f"{label}: expected {want_count} {want_item}, got {got}")
            return
        run("click-slot", str(RESULT), "shift")
        wait(4)
        if count(want_item) < want_count:
            failures.append(f"{label}: crafted stack reached inventory as {count(want_item)}")
        if remainder is not None:
            # A crafting remainder (lava bucket -> bucket) legitimately stays
            # in its grid slot; any OTHER leftover is still a failure.
            centre = [s for s in slots() if s["slot"] == GRID["mm"]]
            held = centre[0].get("item") if centre else None
            print(f"  {label}: centre slot after craft holds {held!r} (remainder {remainder!r} allowed)")
            if held not in (None, remainder):
                failures.append(f"{label}: centre slot holds {held!r} after the craft, expected empty or {remainder!r}")
            leftovers = [s for s in slots() if 100 <= s["slot"] <= 108 and s.get("item") and s["slot"] != GRID["mm"]]
            if leftovers:
                failures.append(f"{label}: grid still holds ingredients after the craft: {leftovers}")
        elif not grid_is_empty():
            failures.append(f"{label}: grid still holds ingredients after the craft")
        if count(consumed_item) != 0:
            failures.append(f"{label}: {consumed_item} was not consumed ({count(consumed_item)} left)")
        run("command", "clear @s")
        wait(2)

    def empty_control(label, ingredients, placements):
        setup(ingredients)
        for item, targets in placements:
            place(item, targets)
        got = result()
        print(f"  {label} -> {json.dumps(got)}")
        if got is not None:
            failures.append(f"{label}: the control crafted {got['item']} x{got['count']}")

    def every(*slots):
        return list(slots)

    # agronomic_sourcelink: " s " / "gig" / " s " (amethyst, gold, wheat centre)
    check(
        "agronomic sourcelink: 2 amethyst, 2 gold and wheat in the centre",
        [(AMETHYST, 2), (GOLD, 2), ("minecraft:wheat", 1)],
        [
            (AMETHYST, every(GRID["tm"], GRID["bm"])),
            (GOLD, every(GRID["ml"], GRID["mr"])),
            ("minecraft:wheat", every(GRID["mm"])),
        ],
        "ars_nouveau:agronomic_sourcelink", 1, "minecraft:wheat",
    )
    # basic_spell_turret: xxx / xzy / yyy (amethyst, redstone centre, gold)
    check(
        "basic spell turret: 4 amethyst, redstone centre and 4 gold",
        [(AMETHYST, 4), ("minecraft:redstone_block", 1), (GOLD, 4)],
        [
            (AMETHYST, every(GRID["tl"], GRID["tm"], GRID["tr"], GRID["ml"])),
            ("minecraft:redstone_block", every(GRID["mm"])),
            (GOLD, every(GRID["mr"], GRID["bl"], GRID["bm"], GRID["br"])),
        ],
        "ars_nouveau:basic_spell_turret", 1, "minecraft:redstone_block",
    )
    # mycelial_sourcelink: " s " / "gig" / " s " (amethyst, gold, mushroom stew centre)
    check(
        "mycelial sourcelink: 2 amethyst, 2 gold and mushroom stew in the centre",
        [(AMETHYST, 2), (GOLD, 2), ("minecraft:mushroom_stew", 1)],
        [
            (AMETHYST, every(GRID["tm"], GRID["bm"])),
            (GOLD, every(GRID["ml"], GRID["mr"])),
            ("minecraft:mushroom_stew", every(GRID["mm"])),
        ],
        "ars_nouveau:mycelial_sourcelink", 1, "minecraft:mushroom_stew",
    )
    # volcanic_sourcelink: " s " / "gig" / " s " (amethyst, gold, lava bucket
    # centre; the empty bucket is the crafting remainder and may stay in mm)
    check(
        "volcanic sourcelink: 2 amethyst, 2 gold and a lava bucket in the centre",
        [(AMETHYST, 2), (GOLD, 2), ("minecraft:lava_bucket", 1)],
        [
            (AMETHYST, every(GRID["tm"], GRID["bm"])),
            (GOLD, every(GRID["ml"], GRID["mr"])),
            ("minecraft:lava_bucket", every(GRID["mm"])),
        ],
        "ars_nouveau:volcanic_sourcelink", 1, "minecraft:lava_bucket",
        remainder="minecraft:bucket",
    )
    # alchemical_sourcelink: " s "/"gig"/" s " (amethyst, gold, brewing stand centre)
    check(
        "alchemical sourcelink: 2 amethyst, 2 gold and a brewing stand in the centre",
        [(AMETHYST, 2), (GOLD, 2), ("minecraft:brewing_stand", 1)],
        [
            (AMETHYST, every(GRID["tm"], GRID["bm"])),
            (GOLD, every(GRID["ml"], GRID["mr"])),
            ("minecraft:brewing_stand", every(GRID["mm"])),
        ],
        "ars_nouveau:alchemical_sourcelink", 1, "minecraft:brewing_stand",
    )
    # vitalic_sourcelink: " s "/"gig"/" s " (amethyst, gold, glistering melon centre)
    check(
        "vitalic sourcelink: 2 amethyst, 2 gold and a glistering melon slice in the centre",
        [(AMETHYST, 2), (GOLD, 2), ("minecraft:glistering_melon_slice", 1)],
        [
            (AMETHYST, every(GRID["tm"], GRID["bm"])),
            (GOLD, every(GRID["ml"], GRID["mr"])),
            ("minecraft:glistering_melon_slice", every(GRID["mm"])),
        ],
        "ars_nouveau:vitalic_sourcelink", 1, "minecraft:glistering_melon_slice",
    )
    # potion_jar: shapeless source jar + amethyst (abjuration essence stand-in)
    check(
        "potion jar: a source jar and an amethyst shard, shapeless",
        [("ars_nouveau:source_jar", 1), (AMETHYST, 1)],
        [
            ("ars_nouveau:source_jar", every(GRID["tl"])),
            (AMETHYST, every(GRID["mm"])),
        ],
        "ars_nouveau:potion_jar", 1, AMETHYST,
    )
    # arcane_pedestal: xzx / yxy / yxy (4 stone, 4 gold sides, amethyst
    # top-centre; stand-ins per gen_assets.py)
    check(
        "arcane pedestal: 4 stone, 4 gold and an amethyst shard",
        [("minecraft:stone", 4), (GOLD, 4), (AMETHYST, 1)],
        [
            ("minecraft:stone", every(GRID["tl"], GRID["tr"], GRID["mm"], GRID["bm"])),
            (GOLD, every(GRID["ml"], GRID["mr"], GRID["bl"], GRID["br"])),
            (AMETHYST, every(GRID["tm"])),
        ],
        "ars_nouveau:arcane_pedestal", 1, AMETHYST,
    )
    # source_jar: yyy / x x / yyy (oak slab frame, glass sides)
    check(
        "source jar: 6 oak slabs around 2 glass",
        [("minecraft:oak_slab", 6), ("minecraft:glass", 2)],
        [
            ("minecraft:oak_slab", every(GRID["tl"], GRID["tm"], GRID["tr"], GRID["bl"], GRID["bm"], GRID["br"])),
            ("minecraft:glass", every(GRID["ml"], GRID["mr"])),
        ],
        "ars_nouveau:source_jar", 1, "minecraft:glass",
    )

    # Controls: a wrong centre/side ingredient leaves the result empty.
    empty_control(
        "sourcelink with dirt where the wheat goes",
        [(AMETHYST, 2), (GOLD, 2), ("minecraft:dirt", 1)],
        [
            (AMETHYST, every(GRID["tm"], GRID["bm"])),
            (GOLD, every(GRID["ml"], GRID["mr"])),
            ("minecraft:dirt", every(GRID["mm"])),
        ],
    )
    empty_control(
        "source jar with stone where the glass goes",
        [("minecraft:oak_slab", 6), ("minecraft:stone", 2)],
        [
            ("minecraft:oak_slab", every(GRID["tl"], GRID["tm"], GRID["tr"], GRID["bl"], GRID["bm"], GRID["br"])),
            ("minecraft:stone", every(GRID["ml"], GRID["mr"])),
        ],
    )

    if failures:
        for line in failures:
            print(f"  FAIL {line}", file=sys.stderr)
        return 1
    print("  all nine carried recipes craft their declared id and count, the grid empties (bucket remainder aside),")
    print("  each distinctive ingredient is consumed, and two wrong-ingredient controls craft nothing")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
