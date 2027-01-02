"""Links and shares between four "PCs", each with its own network card on one home network.

The other tests run all copies at one address and tell them where to go. Here the
copies have to find each other, as the PCs at home do: linked once with a code, they
see every shared island by themselves and visit without a code. At the end one PC gets a
firewall that turns questions away, like Windows with the Wi-Fi set to "Public".

    sudo python tools/sharing_test.py path/to/godot

Only for Linux: needs root, `ip` and `iptables`, because it makes network
namespaces. It takes about a minute and cleans up after itself.
"""
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request

from play_together_test import FIND_PORT, PORT, Copy, check

NET = "blockisle"  # the name of the pretend network
NAS = "192.168.77.1"  # where the phone page runs, see nas/
NAS_PROGRAM = pathlib.Path(__file__).resolve().parent.parent / "nas" / "block_island.py"


def run(*command, needed=True):
    subprocess.run(command, check=needed, capture_output=not needed)


class Home:
    """A pretend home network with a few PCs."""

    def __init__(self, names):
        self.names = names

    def __enter__(self):
        self.take_down()
        run("ip", "link", "add", NET, "type", "bridge")
        run("ip", "link", "set", NET, "up")
        run("ip", "addr", "add", f"{NAS}/24", "dev", NET)
        for i, name in enumerate(self.names):
            space = f"{NET}-{name}"
            run("ip", "netns", "add", space)
            run("ip", "link", "add", f"bi-{name}", "type", "veth", "peer", "name", "eth0", "netns", space)
            run("ip", "link", "set", f"bi-{name}", "master", NET, "up")
            run("ip", "-n", space, "addr", "add", f"192.168.77.{10 + i}/24", "broadcast", "192.168.77.255", "dev", "eth0")
            run("ip", "-n", space, "link", "set", "lo", "up")
            run("ip", "-n", space, "link", "set", "eth0", "up")
            run("ip", "-n", space, "route", "add", "default", "dev", "eth0")
        return self

    def __exit__(self, *_):
        self.take_down()

    def take_down(self):
        for name in self.names:
            run("ip", "netns", "del", f"{NET}-{name}", needed=False)
        run("ip", "link", "del", NET, needed=False)

    def inside(self, name):
        return ["ip", "netns", "exec", f"{NET}-{name}"]

    def firewall(self, name, on):
        """Like the one of Windows: what a PC sends to itself still gets through."""
        own = f"192.168.77.{10 + self.names.index(name)}"
        run(*self.inside(name), "iptables", "-A" if on else "-D", "INPUT", "!", "-s", own, "-p", "udp", "--dport", f"{PORT}:{FIND_PORT}", "-j", "DROP")


def nas(path, body=None):
    request = urllib.request.Request(f"http://{NAS}:24685{path}", data=body, headers={"X-Block-Island": "1"})
    with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(request, timeout=5) as answer:
        return json.load(answer)


def until(ask, good, seconds):
    """Asks again and again; returns the last answer and how long it took."""
    start = time.time()
    while True:
        answer = ask()
        took = time.time() - start
        if good(answer) or took > seconds:
            return answer, took
        time.sleep(0.3)


def main():
    godot = shutil.which(sys.argv[1] if len(sys.argv) > 1 else "godot")
    folder = pathlib.Path(tempfile.mkdtemp(prefix="sharing-"))
    names = ["ann", "ben", "cat", "dad"]
    copies = []
    nas_program = None
    with Home(names) as home:
        try:
            copies += [Copy(godot, folder, n, inside=home.inside(n)) for n in names]
            ann, ben, cat, dad = copies
            for c in copies:
                c.wait("home", 90)
            for c in copies:
                c.id = c.ask("islands", wait=0.1)["me"]

            def shown(c):
                """Whose islands this PC shows."""
                return sorted(i[1][0] for i in c.ask("islands", wait=0.2)["islands"] if i[1] and i[3])

            # Ann's PC lets in Ben's and Cat's. Dad's is let in by Cat's.
            for new, old in [(ben, ann), (cat, ann), (dad, cat)]:
                code = old.ask("code")["code"]
                check(new.ask("link", code=code)["page"] != "link", f"{new.name}'s PC is linked with one code from {old.name}'s")
            everybody = {c.id for c in copies}
            for c in copies:
                pcs, took = until(lambda: set(c.ask("linked")["pcs"]), lambda p: p == everybody - {c.id}, 25)
                check(pcs == everybody - {c.id}, f"{c.name}'s PC is linked with all the others ({took:.0f} s)")
            colors = {c.name: c.ask("my_color")["mine"] for c in copies}
            check(len(set(colors.values())) == 4, f"everybody has another colour {colors}")

            shares = [c.ask("share") for c in [ann, ben]]
            check(all(s["open"] and not s["pin"] for s in shares), "ann and ben share with one click, without a PIN")
            for c, want in [(cat, ["Ann", "Ben"]), (dad, ["Ann", "Ben"]), (ann, ["Ben"])]:
                got, took = until(lambda: shown(c), lambda g: g == want, 20)
                check(got == want, f"{c.name} sees the islands of {got} ({took:.0f} s)")
            check(cat.ask("islands", wait=1)["cards"] == 2, "cat has two pictures to click")
            check(ann.ask("seen")["seen"] == "seen", "ann's PC knows that others can see her island")

            cat.order("click_island", id=ann.id)
            dad.order("click_island", id=ben.id)
            for c in [cat, dad]:
                c.wait("visiting", 20)
            time.sleep(1.5)
            reports = [c.ask("report") for c in copies]
            check([sorted(r["names"]) for r in reports] == [["Ann", "Cat"], ["Ben", "Dad"], ["Ann", "Cat"], ["Ben", "Dad"]],
                  "two pairs play on two islands at the same time")
            check(all(len(set(r["colors"].values())) == 2 for r in reports), "nobody has the colour of a friend")

            ben.order("close")
            check(dad.wait("ended")["reason"] == "closed", "ben stops sharing, so dad goes home")
            dad.wait("home")
            got, took = until(lambda: shown(dad), lambda g: g == ["Ann"], 20)
            check(got == ["Ann"], f"and only ann's island is left ({took:.0f} s)")

            home.firewall("dad", True)
            dad.ask("share")
            got, took = until(lambda: dad.ask("seen")["seen"], lambda s: s == "blocked", 25)
            check(got == "blocked", f"behind a firewall, dad's PC says that nobody can see the island ({took:.0f} s)")
            check(shown(ben) == ["Ann"], "and indeed ben does not see it")
            home.firewall("dad", False)
            got, took = until(lambda: dad.ask("seen")["seen"], lambda s: s == "seen", 25)
            check(got == "seen", f"without the firewall it says that they can ({took:.0f} s)")
            got, took = until(lambda: shown(ben), lambda g: g == ["Ann", "Dad"], 20)
            check(got == ["Ann", "Dad"], f"and ben sees it ({took:.0f} s)")

            ben.ask("setting", name="speed", which=2)
            for c in [ann, cat, dad]:
                got, took = until(lambda: c.ask("settings")["speed"], lambda s: s == 2.0, 15)
                check(got == 2.0, f"ben's PC makes the cars faster, and {c.name}'s PC follows ({took:.0f} s)")

            nas_program = subprocess.Popen([sys.executable, "-I", str(NAS_PROGRAM), "--data", str(folder / "nas")])
            time.sleep(1)
            result = ben.ask("phone", address=NAS, code=nas("/code", b"{}")["code"])["result"]
            check(result == "ok", "ben's PC is linked with the phone page")
            got, took = until(lambda: [c.ask("phone_state")["state"] for c in copies], lambda s: s == ["ok"] * 4, 25)
            check(got == ["ok"] * 4, f"and then all four PCs report to it ({took:.0f} s)")
            got = sorted(c["name"] for c in nas("/state")["children"])
            check(got == ["Ann", "Ben", "Cat", "Dad"], f"the phone shows {got}")

            # Ben's and Cat's PCs have the same PIN, dad's has another, and ann's has none.
            for c, pin in [(ben, "1234"), (cat, "1234"), (dad, "9999")]:
                c.ask("set_pin", pin=pin)
            answers = ben.ask("stop_all", order="pause", pin="1234")["answers"]
            check(answers == {ann.id: "ok", cat.id: "ok", dad.id: "pin"}, "one PIN stops play on every PC that has it, also on a visitor's")
            check([c.ask("stopped")["stopping"] for c in copies] == ["pause", "", "pause", ""], "the clock runs there and not on ben's own PC")
            answers = ben.ask("stop_all", order="resume", pin="1234")["answers"]
            check(answers[ann.id] == "ok" and not any(c.ask("stopped")["stopping"] for c in copies), "and everybody goes on")

            ben.ask("limit", name="Ann", minutes=30)
            got, took = until(lambda: ann.ask("time")["left"]["Ann"], lambda s: s > 0, 15)
            check(0 < got <= 1800 and ann.ask("time")["left"]["Cat"] == -1, f"ben's PC gives only Ann 30 minutes a day ({took:.0f} s)")
            ann.ask("play_until", left=5)
            time.sleep(1)
            t = ann.ask("time")
            check(t["clock"] and not t["covered"], "Ann sees the clock before the end")
            got, _ = until(lambda: ann.ask("time"), lambda t: t["covered"], 12)
            check(got["up"] and got["covered"], "then her time is up")
            t = cat.ask("time")
            check(not t["covered"] and not cat.ask("stopped")["frozen"], "Cat, who visits her island, plays on")
            got, took = until(lambda: ben.ask("time")["left"]["Ann"], lambda s: s == 0, 15)
            check(got == 0, f"she has no time left on another PC either ({took:.0f} s)")
            ann.ask("more_time", minutes=10)
            t = ann.ask("time")
            check(590 <= t["left"]["Ann"] <= 601 and not t["covered"], "a grown-up gives her 10 more minutes")
            ben.ask("today", name="Ann", hours="closed")
            got, took = until(lambda: ann.ask("time"), lambda t: t["clock"], 15)
            check(got["clock"] and not got["covered"], f"ben's PC says not today, and ann's shows the clock first ({took:.0f} s)")
            ben.ask("today", name="Ann", hours="week")
            got, took = until(lambda: ann.ask("time"), lambda t: not t["clock"], 15)
            check(not got["clock"] and not got["covered"], f"or like every week after all ({took:.0f} s)")

            ann.ask("remove_pc", id=dad.id)
            pcs, took = until(lambda: ben.ask("linked")["pcs"], lambda p: dad.id not in p, 40)
            check(dad.id not in pcs, f"ann removes dad's PC, and ben's PC hears of it ({took:.0f} s)")
            got, _ = until(lambda: shown(ben), lambda g: g == ["Ann"], 20)
            check(got == ["Ann"], "so ben cannot visit dad any more")

            # A PC that quits while another one greets it leaves an error in that one's log.
            busy, _ = until(lambda: [(c.name, b) for c in copies for b in [c.ask("busy")] if b["telling"] or b["greeting"]], lambda b: not b, 15)
            check(not busy, f"everybody has heard the news {busy or ''}")
            for c in copies:
                c.order("quit")
            for c in copies:
                c.process.wait(20)
                errors = c.errors()
                check(not errors, f"{c.name} ran without errors {errors[:3] if errors else ''}")
        finally:
            if nas_program:
                nas_program.kill()
                nas_program.wait()
            for c in copies:
                if c.process.poll() is None:
                    c.process.kill()
    if check.failed:
        print(f"SHARING RESULT: FAIL (logs in {folder})")
        sys.exit(1)
    shutil.rmtree(folder, ignore_errors=True)
    print("SHARING RESULT: PASS")


if __name__ == "__main__":
    main()
