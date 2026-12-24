"""Runs three copies of the real game: a child's PC, a visitor and a parent's PC.

The parent links the child's PC with a code, lets the visitor in, brings back a
deleted island, copies an island, puts points back to zero, pauses play (also over a restart), removes the
visitor, and ends play. Every action goes through the real pages and the PIN.

    python tools/parent_test.py path/to/godot

Only needs Python; takes about a minute.
"""
import pathlib
import shutil
import sys
import tempfile
import time

from play_together_test import PORT, Copy, check


def main():
    godot = sys.argv[1] if len(sys.argv) > 1 else "godot"
    folder = pathlib.Path(tempfile.mkdtemp(prefix="parent-"))
    # Real PCs have an address each. Here they share one, so each needs a port of its own. Otherwise
    # another copy answers in the child's place while the child's game starts again.
    copies = [Copy(godot, folder, n, bot="parent_bot", port=PORT + 20 * i) for i, n in enumerate(["child", "visitor", "parent"])]
    child, visitor, parent = copies

    def press(*buttons, pin="4821", cards=()):
        return parent.ask("press", buttons=buttons, pin=pin, card=len(cards) - 1, cards=cards)

    try:
        for c in copies:
            c.wait("home", 90)
        child.ask("prepare", seconds=4)
        parents_island = parent.ask("look")["sum"]

        shown = child.ask("allow")
        there = parent.ask("manage", id=shown["id"], code=shown["code"])
        check(there == {"what": "manage", "pcs": 1, "here": 6, "bin": 1}, f"the parent's PC is linked and sees the islands {there}")

        wrong = press("Tab_pcs", "Add", pin="0000")
        check(wrong["page"] == "remote_pin" and wrong["code"] == "", "a wrong PIN does nothing and asks again")
        parent.ask("manage", id=shown["id"])
        code = press("Tab_pcs", "Add")["code"]
        check(len(code) == 6, "the code for a new PC shows on the parent's PC")
        visitor.order("visit", id=shown["id"], code=code, port=PORT)
        visitor.wait("visiting")
        check(child.ask("look")["pcs"] == 1, "a new PC joined with it")

        press("Tab_bin", cards=[0], pin="")
        page = parent.ask("press", buttons=[], card=0, cards=[0], pin="4821")
        now = child.ask("look")
        check(now["islands"] == 6 and now["bin"] == ["island_0"], f"the deleted island is back, and another one took its place {now['bin']} {page}")

        child.ask("red")
        press("Tab_copy", cards=[5])
        there = child.ask("look")["sum"]
        check(parent.ask("copied")["sum"] == there, "the copy of the open island is the same as the island")

        child.ask("earn", points=70)
        visitor.ask("earn", points=40)
        know = [c.ask("points") for c in (child, visitor)]
        check(all(k["points"] == {"Child": 70, "Visitor": 40} for k in know), f"both PCs know the points of both {know[0]['points']}")
        parent.ask("manage", id=shown["id"])
        press("Tab_points", "Zero_" + know[0]["ids"]["Child"], "Yes", pin="0000")
        check(child.ask("points")["points"]["Child"] == 70, "a wrong PIN leaves the points alone")
        parent.ask("manage", id=shown["id"])
        press("Tab_points", "Zero_" + know[0]["ids"]["Child"], "Yes")
        check(parent.ask("points")["shown"] == 2, "the parent sees both players")
        know = [c.ask("points")["points"] for c in (child, visitor)]
        check(all(k == {"Child": 0, "Visitor": 40} for k in know), f"one child is back to zero, on both PCs {know}")
        visitor.ask("earn", points=10)
        child.ask("earn", points=5)
        press("Tab_points", "ZeroAll", "Yes")
        know = [c.ask("points")["points"] for c in (child, visitor)]
        check(all(k == {"Child": 0, "Visitor": 0} for k in know), f"then everybody, and nothing comes back {know}")

        press("Tab_stop", "Pause")
        clocks = [c.ask("look") for c in (child, visitor)]
        check(all(c["clock"] and not c["frozen"] for c in clocks), "the child and the visitor see the clock")
        time.sleep(4)
        for c in (child, visitor):
            check(c.ask("look")["covered"], f"then everything sleeps for the {c.name}")
        visitor.ask("red")
        time.sleep(0.5)
        check(child.ask("look")["sum"] == there, "and nobody can build")

        child.order("quit")
        child.process.wait(20)
        time.sleep(1)
        child = Copy(godot, folder, "child", bot="parent_bot")
        copies.append(child)
        child.wait("home", 90)
        time.sleep(1)
        check(child.ask("look")["covered"], "starting the game again does not end the pause")
        child.ask("wake")
        check(not child.ask("look")["covered"], "the PIN on the child's PC does")

        parent.ask("manage", id=shown["id"])
        press("Tab_stop", "Pause")
        press("Resume")
        now = child.ask("look")
        check(not now["clock"] and not now["frozen"], "the parent can also change their mind")

        while visitor.ask("look")["visiting"]:
            time.sleep(1)
        visitor.order("visit", id=shown["id"], code="", port=PORT)
        visitor.wait("visiting")
        row = "Remove_" + (folder / "visitor" / "together.json").read_text().split('"device_id": "')[1][:32]
        press("Tab_pcs", row, "Yes")
        time.sleep(3)
        check(not visitor.ask("look")["visiting"], "a removed PC goes home at once")
        visitor.order("visit", id=shown["id"], code="", port=PORT)
        check(visitor.wait("ended")["reason"] == "not_paired", "and cannot come back without a new code")

        child.ask("hurry", seconds=2)
        press("Tab_stop", "End")
        child.process.wait(30)
        check(child.process.returncode == 0, "ending play closes the child's game")
        time.sleep(3)
        now = parent.ask("look")
        check(now["page"] == "choose_pc" and now["sum"] == parents_island, "the parent's PC goes back to the choice of PCs")
        for c in (visitor, parent):
            c.order("quit")
        for c in copies:
            c.process.wait(20)
            errors = c.errors()
            if c is parent:
                # The child's game ends itself above, while the parent's may still be sending to it. Then the
                # encryption notes that nobody is there any more.
                errors = [e for e in errors if e != "ERROR: Method/function failed. Returning: -0x6C00"]
            check(not errors, f"{c.name} ran without errors {errors[:3] if errors else ''}")
    finally:
        for c in copies:
            if c.process.poll() is None:
                c.process.kill()
    if check.failed:
        print(f"PARENT RESULT: FAIL (logs in {folder})")
        sys.exit(1)
    shutil.rmtree(folder, ignore_errors=True)
    print("PARENT RESULT: PASS")


if __name__ == "__main__":
    main()
