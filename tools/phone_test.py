"""The game and the phone page together: link them, report, NAS off and on again.

    python3 tools/phone_test.py path/to/godot
"""
import json
import pathlib
import subprocess
import sys
import tempfile
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
PORT = 24695


def ask(path, post=False):
    r = urllib.request.Request(f"http://127.0.0.1:{PORT}{path}", data=b"{}" if post else None, headers={"X-Block-Island": "1"})
    with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(r, timeout=5) as answer:
        return json.load(answer)


def until(done, what, seconds=60):
    end = time.time() + seconds
    while time.time() < end:
        try:
            if done():
                print("  ok    phone: " + what, flush=True)
                return
        except (OSError, IndexError):  # not running yet, or linked but nobody reported yet
            pass
        time.sleep(0.2)
    raise SystemExit("PHONE TEST: FAIL, waited too long: " + what)


def main():
    with tempfile.TemporaryDirectory() as folder:
        folder = pathlib.Path(folder)
        started = []

        def nas():
            started.append(subprocess.Popen([sys.executable, "-I", "-u", str(ROOT / "nas" / "block_island.py"), "--data", str(folder / "nas"), "--port", str(PORT)]))
            until(lambda: ask("/state") is not None, "the program runs")
            return started[-1]

        def anna():
            return ask("/state")["children"][0]

        try:
            first = nas()
            (folder / "pc").mkdir()
            log = open(folder / "pc.log", "w")
            game = subprocess.Popen([sys.argv[1], "--headless", "--path", str(ROOT / "game"), "-s", "res://tests/phone_bot.gd", "--",
                                     f"--data={folder / 'pc'}", "--name=Anna", f"--nas=127.0.0.1:{PORT}", "--code=" + ask("/code", True)["code"],
                                     "--port=25680", "--find-port=25681"], stdout=log, stderr=subprocess.STDOUT)
            started.append(game)
            try:
                until(lambda: ask("/state")["linked"] and anna()["state"] == "playing", "Anna plays")
                c = anna()
                assert [c["name"], c["played"], c["allowed"], c["left"]] == ["Anna", 25, 45, 20], c
                first.terminate()
                first.wait(10)
                (folder / "pc" / "off").touch()
                until(lambda: "LOST" in (folder / "pc.log").read_text(), "the game noticed that the NAS is off")
                nas()
                assert anna()["played"] == 25 and ask("/state")["linked"], "the minutes are still there"
                (folder / "pc" / "on").touch()
                until(lambda: anna()["state"] == "paused", "Anna's game is paused")
                assert game.wait(30) == 0, "the game failed"
                until(lambda: anna()["state"] == "closed", "the game is closed", 40)
                assert anna()["played"] == 25 and anna()["seen"], anna()
            finally:
                text = (folder / "pc.log").read_text()
                print(text)
            assert "PHONE RESULT: PASS" in text and "SCRIPT ERROR" not in text
        finally:
            for p in started:
                p.kill()
                p.wait()
    print("PHONE TEST: PASS")


if __name__ == "__main__":
    main()
