"""Runs seven copies of the real game on this computer and lets them play together.

One copy hosts and four visit. A sixth is turned away. A seventh is a
new PC that only gets the list of players. Everybody builds at the
same time while one visitor has poor Wi-Fi (delay and lost packets) and then
loses it completely for 20 seconds. At the end every copy must have exactly the
same island, and when the host closes, visitors must be back on their own.

    python tools/play_together_test.py path/to/godot

Only needs Python; takes about a minute.
"""
import json
import pathlib
import random
import select
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time

GAME = pathlib.Path(__file__).resolve().parent.parent / "game"
PORT, FIND_PORT, BAD_WIFI_PORT = 24780, 24781, 24790
BLACKOUT_SECONDS = 20


class BadWifi(threading.Thread):
    """Passes UDP packets between one visitor and the host, badly."""

    def __init__(self):
        super().__init__(daemon=True)
        self.front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.front.bind(("127.0.0.1", BAD_WIFI_PORT))
        self.links = {}  # visitor address -> socket towards the host
        self.off = False

    def run(self):
        waiting = []
        while True:
            back = {s: visitor for visitor, s in self.links.items()}
            ready, _, _ = select.select([self.front, *back], [], [], 0.003)
            for s in ready:
                try:
                    data, sender = s.recvfrom(65535)
                except OSError:
                    continue
                if s is self.front:
                    if sender not in self.links:
                        self.links[sender] = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                        self.links[sender].bind(("127.0.0.1", 0))
                    out, to = self.links[sender], ("127.0.0.1", PORT)
                else:
                    out, to = self.front, back[s]
                if not self.off and random.random() > 0.03:
                    waiting.append((time.time() + random.uniform(0.01, 0.04), out, data, to))
            now = time.time()
            for item in [w for w in waiting if w[0] <= now]:
                waiting.remove(item)
                item[1].sendto(item[2], item[3])


class Copy:
    """One running copy of the game."""

    def __init__(self, godot, folder, name, new=False, bot="play_together_bot", inside=(), port=None, more=()):
        self.name, self.folder, self.heard = name, folder / name, []
        self.folder.mkdir(exist_ok=True)
        self.log = open(folder / f"{name}.log", "a")
        self.process = subprocess.Popen(
            [*inside, godot, "--headless", "--path", str(GAME), "-s", f"res://tests/{bot}.gd", "--",
             *([] if new else [f"--name={name.capitalize()}"]), f"--data={self.folder.as_posix()}", f"--port={port or PORT}", f"--find-port={FIND_PORT}", *more],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        threading.Thread(target=self._listen, daemon=True).start()

    def _listen(self):
        for line in self.process.stdout:
            self.log.write(line)
            self.log.flush()
            if line.startswith("BOT "):
                self.heard.append(json.loads(line[4:]))

    def order(self, do, **more):
        tmp = self.folder / "order.tmp"
        tmp.write_text(json.dumps({"do": do, **more}))
        tmp.replace(self.folder / "order")

    def wait(self, what, seconds=40):
        """Waits for an answer and forgets everything heard before it."""
        end = time.time() + seconds
        while time.time() < end:
            for i, h in enumerate(self.heard):
                if h["what"] == what:
                    del self.heard[: i + 1]
                    return h
            time.sleep(0.02)
        raise SystemExit(f"FAIL: {self.name} never said '{what}'. Heard: {self.heard}")

    def ask(self, do, **more):
        self.order(do, **more)
        return self.wait(do)

    def errors(self):
        self.log.flush()
        text = pathlib.Path(self.log.name).read_text()
        # A late packet of a connection that has ended looks like a bad greeting (-0x7700).
        # All copies share one address here, so only one of them can answer the others: "ENet host".
        harmless = ["TLS handshake error: -30464", "Couldn't create an ENet host."]
        return [l for l in text.splitlines() if "ERROR" in l and not any(h in l for h in harmless)]


def check(ok, what):
    print(("  ok    " if ok else "  FAIL  ") + what, flush=True)
    if not ok:
        check.failed += 1


check.failed = 0


def main():
    godot = sys.argv[1] if len(sys.argv) > 1 else "godot"
    folder = pathlib.Path(tempfile.mkdtemp(prefix="play-together-"))
    wifi = BadWifi()
    wifi.start()
    copies = [Copy(godot, folder, n) for n in ["host", "ann", "ben", "cat", "dad", "sixth"]]
    host, *guests, sixth = copies
    try:
        for c in copies:
            c.wait("home", 90)
        host.ask("race")
        host.ask("share")
        own_islands = {g.name: g.ask("report")["sum"] for g in guests}

        cat = guests[2]
        cat.ask("menu")  # she visits straight from the menu

        slowest_join = 0.0
        for i, g in enumerate(guests):
            code = host.ask("code")
            start = time.time()
            g.order("visit", id=code["id"], code=code["code"], port=BAD_WIFI_PORT if i == 0 else PORT)
            g.wait("visiting")
            slowest_join = max(slowest_join, time.time() - start)
        check(slowest_join < 15, f"every visitor joins in under 15 s (slowest {slowest_join:.1f} s)")

        code = host.ask("code")
        sixth.order("visit", id=code["id"], code=code["code"], port=PORT)
        check(sixth.wait("ended")["reason"] == "full", "a sixth player is told the island is full")
        sixth.order("quit")

        new = Copy(godot, folder, "new", new=True)  # nobody has played on this PC yet
        copies.append(new)
        new.wait("menu", 60)
        code = host.ask("code")
        wrong = "000000" if code["code"] != "000000" else "111111"
        check(new.ask("link", id=code["id"], code=wrong) == {"what": "link", "page": "link", "players": []},
              "a new PC learns nothing with a wrong code")
        linked = new.ask("link", id=code["id"], code=code["code"])
        check(linked["page"] == "players" and {"Ann", "Ben", "Cat", "Dad", "Host"} <= set(linked["players"]),
              f"with the right code it shows everybody: {', '.join(linked['players'])}")
        new.order("quit")

        host.order("weather", kind=3)  # snow
        cat.order("pet")
        time.sleep(1.5)
        reports = [c.ask("report") for c in [host, *guests]]
        check(len({r["animals"] for r in reports}) == 1 and reports[0]["animals"] > 15,
              f"everybody sees the same {reports[0]['animals']} animals")
        check(max(r["time"] for r in reports) - min(r["time"] for r in reports) < 0.002, "it is the same time of day everywhere")
        check(all(r["weather"][0] == 3 for r in reports), "it snows for everybody")
        check(all(r["hearts"] == 1 for r in reports), "a visitor pets an animal and everybody sees the heart")

        everybody, (ann, ben, cat, dad) = [host, *guests], guests
        ben.order("robot", on=True)
        cat.order("challenge", id="plane_together")
        time.sleep(1.5)
        reports = [c.ask("report") for c in everybody]
        check([r["robots"] for r in reports] == [1, 1, 0, 1, 1], "the others see ben's robot")
        check(sorted(map(str, (r["together"] for r in reports))) == [f"['plane_together', {n}, 5]" for n in range(5)],
              "cat starts a challenge for all, and everybody gets their own part")
        ben.order("robot", on=False)
        time.sleep(0.5)  # a second order would replace the first before it is read
        for c in everybody:
            c.order("solve")
        check(all(c.wait("solve", 30)["star"] for c in everybody), "some build, some paint, and everybody gets the star")
        dad.order("challenge", id="two_circles")
        time.sleep(1)
        for c in everybody[:2]:
            c.order("stand")
        time.sleep(1.5)
        reports = [c.ask("report") for c in everybody]
        check(all("two_circles" in r["stars"] and not r["together"] for r in reports), "two players on the circles is enough")
        ann.order("challenge", id="paint_heart")
        time.sleep(1)
        ann.order("solve")
        check(ann.wait("solve", 30)["star"], "a visitor paints a picture on the wall")
        reports = [c.ask("report") for c in everybody]
        check(reports[0]["robots"] == 0, "ben's robot went home")
        check(not any("paint_heart" in r["stars"] for r in reports if r is not reports[1]), "the star is only for who did it")

        # Ann and Ben want the same car. The host decides who gets it.
        for c, car in zip(everybody, [0, 1, 1, 3, 4]):
            c.order("ride", car=car)
        riding = [c.wait("ride")["on"] for c in everybody]
        check(riding in ([True, True, False, True, True], [True, False, True, True, True]), "only one child gets the car that two want")
        before = host.ask("cars")
        time.sleep(1.5)
        cars = [c.ask("cars") for c in everybody]
        check(all(c["drivers"] == cars[0]["drivers"] for c in cars) and sorted(cars[0]["drivers"])[:2] == [-1, -1],
              f"everybody sees the same drivers {cars[0]['drivers']}")
        check(all(cars[i]["mine"] == (-1 if not on else [0, 1, 1, 3, 4][i]) for i, on in enumerate(riding)), "each drives their own car")
        check(all(c["seated"] == (3 if on else 4) for c, on in zip(cars, riding)), "and sees the others sitting in theirs")
        moved = [abs(cars[0]["at"][i][0] - before["at"][i][0]) for i in range(6)]
        check(all((m > 3) == (i in [0, 1, 3, 4]) for i, m in enumerate(moved)), f"all of them move, the parked ones do not {[round(m) for m in moved]}")
        racers = [c for c, on in zip(everybody, riding) if on]
        dad.order("start_race", kind=2)  # with a winner
        time.sleep(1.5)
        races = [c.ask("race_report") for c in everybody]
        check([r["kind"] == 2 and r["waiting"] for r in races] == riding, "dad starts a race for all who sit in a car")
        spots = {tuple(round(x) for x in r["spot"]) for r, on in zip(races, riding) if on}
        check(len(spots) == 4, f"each has a place on the grid {sorted(spots)}")
        time.sleep(4.5)
        gone = [c.ask("race_report") for c in racers]
        check(all(not r["waiting"] and tuple(round(x) for x in r["spot"]) not in spots for r in gone), "and off they go")
        for c, seconds in zip(racers, [95, 82, 90, 120]):
            c.order("podium", seconds=seconds)
        ends = [c.wait("podium", 10) for c in racers]
        check([e["place"] for e in ends] == [3, 1, 2, 4], f"the quickest wins {[e['place'] for e in ends]}")
        check(all(e["places"] == ends[0]["places"] for e in ends), "and everybody sees the same podium")
        points = [c.ask("report")["points"] for c in everybody]
        want = {c.name.capitalize(): 20 + (0 if c is not ann else 10) for c in everybody}  # together: 10 for the plane, 10 for the circles
        for c, place in zip(racers, [3, 1, 2, 4]):
            want[c.name.capitalize()] += 15 if place == 1 else 10
        check(all(p == want for p in points), f"every PC knows the same points for everybody {points[0]}")
        for c, on in zip(everybody, riding):
            if on:
                c.order("get_out")
        for c, on in zip(everybody, riding):
            if on:
                c.wait("get_out", 10)
        time.sleep(1.5)
        cars = [c.ask("cars") for c in everybody]
        check(all(c["drivers"] == [-1] * 6 and c["seated"] == 0 for c in cars), "everybody gets out")
        check(all(max(abs(a[k] - b[k]) for a, b in zip(c["at"], cars[0]["at"]) for k in (0, 1)) < 0.3 for c in cars),
              "and all cars stand in the same places everywhere")

        for c in everybody:
            c.order("collect")
        baskets = [c.wait("collect", 20) for c in everybody]
        check(all(b["counts"] == [0, 1, 0, 1] for b in baskets),
              f"each collects a block, builds with it and takes that back {[b['counts'] for b in baskets]}")
        check(len({b["spots"] for b in baskets}) == 1, "the same flowers grow for everybody")

        for c in everybody:
            c.order("build", on=True)
        time.sleep(8)
        print(f"        ann loses her Wi-Fi for {BLACKOUT_SECONDS} s", flush=True)
        wifi.off = True
        ann.wait("waiting", 10)
        time.sleep(BLACKOUT_SECONDS - 5)
        wifi.off = False
        back = ann.wait("rejoined", 20)
        check(True, f"ann comes back by herself ({back['chunks']} changed chunks redrawn)")
        time.sleep(4)
        for c in [host, *guests]:
            c.order("build", on=False)
        time.sleep(2)

        reports = {c.name: c.ask("report") for c in [host, *guests]}
        for name, r in reports.items():
            print(f"        {name}: {r['placed']} actions, sees {r['friends']} friends, delay {r['ping']} ms, "
                  f"slowest frame {r['slowest_ms']} ms, {r['slow_frames']} of {r['frames']} frames under 30 fps")
        check(len({r["sum"] for r in reports.values()}) == 1, "all five islands are identical")
        check(all(r["friends"] == 4 for r in reports.values()), "everybody sees the four others")
        check(all(sorted(r["names"]) == ["Ann", "Ben", "Cat", "Dad", "Host"] for r in reports.values()),
              "everybody sees everybody's name")
        r = reports["host"]
        check(r["slow_frames"] < r["frames"] * 0.02, "the host keeps up with five busy players")

        host.order("close")
        for g in guests:
            check(g.wait("ended")["reason"] == "closed", f"{g.name} is told that the island closed")
            if g is cat:
                g.wait("menu")
                check(True, "cat is back in the menu, where she started")
                continue
            g.wait("home")
            check(g.ask("report")["sum"] == own_islands[g.name], f"{g.name} is back on an unchanged home island")
        for c in [host, *guests]:
            c.order("quit")
        for c in copies:
            c.process.wait(20)
            errors = c.errors()
            check(not errors, f"{c.name} ran without errors {errors[:3] if errors else ''}")
    finally:
        for c in copies:
            if c.process.poll() is None:
                c.process.kill()
    if check.failed:
        print(f"PLAY TOGETHER RESULT: FAIL (logs in {folder})")
        sys.exit(1)
    shutil.rmtree(folder, ignore_errors=True)
    print("PLAY TOGETHER RESULT: PASS")


if __name__ == "__main__":
    main()
