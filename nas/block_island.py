"""The phone page of Block Island: what each child played today.

It runs all the time on something that is always on, such as a NAS. Every PC reports to it while
the game is open; phones at home look at the page:

    PC  --- POST /report, signed ---> this program <--- GET / --- phone
        <-- answer, signed ---------

The PCs always begin, so a PC that was off needs no special care. The answer is where a later
version can send what a grown-up chose on the phone.

Rules for changing this program:
* PCs with an older game keep reporting. Never expect something new in a report; look for it.
* The data of an older version of this program has to load. tests: test_block_island.py
* Only Python's own library, so that there is nothing to install.
"""
import argparse
import hashlib
import hmac
import json
import os
import pathlib
import re
import secrets
import signal
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = 1
PORT = 24685
HERE = pathlib.Path(__file__).resolve().parent
GONE_AFTER = 20  # seconds without a report: the game is closed
SAVE_EVERY = 60  # seconds, so that the disks can rest
CODE_SECONDS = 600
CODE_TRIES = 5
MAX_BODY = 256 * 1024
MAX_PLAYERS = 40
MAX_PCS = 16
DAY = 86400
WRONG_CLOCK = 600  # seconds
STATES = ("playing", "idle", "paused", "up")


def number(value, low=0, high=10 ** 11):
    """This value as a whole number, or None if it is none or out of reach."""
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not low <= value <= high:
        return None
    return int(value)


def is_hex(value, length):
    return isinstance(value, str) and re.fullmatch("[0-9a-f]{%d}" % length, value) is not None


def clean_name(value):
    return "".join(c for c in str(value)[:100] if c.isprintable()).strip()[:12]


def day_of(now, zone):
    return time.strftime("%Y-%m-%d", time.gmtime(now + zone))


class Family:
    """Everything that is known. Rules only: no network here, and the time is given to it."""

    def __init__(self, folder, now=time.time):
        self.path = pathlib.Path(folder) / "data.json"
        self.now = now
        self.lock = threading.RLock()
        self.data = {}
        self.pcs = {}  # PC -> what it said last: {"at", "child", "state", "build", "off"}
        self.code = ""
        self.code_until = 0
        self.code_tries = 0
        self._saved_at = 0
        self._dirty = False
        self._load()

    # ---------- keeping it ----------

    def _load(self):
        for path in (self.path, self.path.with_suffix(".old")):
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
            except FileNotFoundError:
                continue
            except (OSError, ValueError) as problem:
                print(f"Could not read {path}: {problem}")
                continue
            if isinstance(data, dict) and is_hex(data.get("key"), 64):
                self.data = data
                break
        self.data.setdefault("key", secrets.token_hex(32))
        self.data.setdefault("linked", False)
        self.data.setdefault("zone", 0)
        for part in ("players", "removed"):
            if not isinstance(self.data.get(part), dict):
                self.data[part] = {}
        self.save()

    def save(self):
        with self.lock:
            self.data["version"] = VERSION
            self.path.parent.mkdir(parents=True, exist_ok=True)
            new = self.path.with_suffix(".new")
            with open(new, "w", encoding="utf-8") as f:
                json.dump(self.data, f)
                f.flush()
                os.fsync(f.fileno())
            if self.path.exists():
                os.replace(self.path, self.path.with_suffix(".old"))
            os.replace(new, self.path)
            self._saved_at = self.now()
            self._dirty = False

    def tidy(self):
        """Called now and then."""
        with self.lock:
            if self._dirty and self.now() - self._saved_at >= SAVE_EVERY:
                self.save()

    # ---------- linking a PC ----------

    def new_code(self):
        """A code for one PC. It passes what it gets on to the PCs it is linked with."""
        with self.lock:
            if not self._code_works():
                self.code = "%06d" % secrets.randbelow(10 ** 6)
                self.code_until = self.now() + CODE_SECONDS
                self.code_tries = CODE_TRIES
            return {"code": self.code, "seconds": int(self.code_until - self.now())}

    def _code_works(self):
        return self.code != "" and self.code_tries > 0 and self.now() < self.code_until

    def link(self, code):
        """The key of the family for the right code, or None."""
        with self.lock:
            if not self._code_works() or not isinstance(code, str):
                return None
            if not hmac.compare_digest(code.encode(), self.code.encode()):
                self.code_tries -= 1
                return None
            self.code = ""
            self.data["linked"] = True
            self.save()
            return self.data["key"]

    def sign(self, what, body):
        return hmac.new(bytes.fromhex(self.data["key"]), what.encode() + b"\n" + body, hashlib.sha256).hexdigest()

    # ---------- what a PC reports ----------

    def report(self, r):
        with self.lock:
            now = self.now()
            pc = r.get("pc")
            if not is_hex(pc, 8):
                return
            zone = number(r.get("zone"), -DAY, DAY)
            if zone is not None and zone != self.data["zone"]:
                self.data["zone"] = zone
                self._dirty = True
            today = day_of(now, self.data["zone"])
            removed = r.get("removed")
            for id, when in list(removed.items())[:MAX_PLAYERS] if isinstance(removed, dict) else []:
                self._remove(id, number(when))
            players = r.get("players")
            for one in players[:MAX_PLAYERS] if isinstance(players, list) else []:
                if isinstance(one, dict):
                    self._merge_player(one, today)
            child = r.get("child") if r.get("child") in self.data["players"] else ""
            state = r.get("state") if r.get("state") in STATES else "idle"
            self.pcs[pc] = {"at": now, "child": child, "state": state, "build": number(r.get("build")) or 0,
                            "off": abs((number(r.get("now")) or now) - now) > WRONG_CLOCK}
            while len(self.pcs) > MAX_PCS:
                del self.pcs[min(self.pcs, key=lambda p: self.pcs[p]["at"])]
            if child:
                self.data["players"][child].update({"seen": int(now), "seen_pc": pc})
                self._dirty = True

    def _remove(self, id, when):
        if not is_hex(id, 16) or when is None or when <= self.data["removed"].get(id, -1):
            return
        known = self.data["players"].get(id)
        if known and known["changed"] >= when:
            return
        self.data["players"].pop(id, None)
        gone = self.data["removed"]
        gone[id] = when
        while len(gone) > MAX_PLAYERS * 2:
            del gone[min(gone, key=gone.get)]
        self._dirty = True

    def _merge_player(self, one, today):
        """The same rules as between two PCs: ProfileService.merge, PlayTime.merge and PlayHours.merge."""
        id, name, changed = one.get("id"), clean_name(one.get("name", "")), number(one.get("changed"))
        if not is_hex(id, 16) or name == "" or changed is None or changed <= self.data["removed"].get(id, -1):
            return
        players = self.data["players"]
        if id not in players:
            if len(players) >= MAX_PLAYERS:
                return
            self.data["removed"].pop(id, None)
            players[id] = {"name": name, "changed": changed}
        p = players[id]
        before = json.dumps(p, sort_keys=True)
        if changed > p["changed"]:
            p.update({"name": name, "changed": changed})
        color = one.get("color")
        if isinstance(color, str) and re.fullmatch("#[0-9a-f]{6}", color):
            p["color"] = color
        self._merge_time(p, one.get("time"), today)
        hours = one.get("hours")  # kept as it is, for a later version of this program
        if isinstance(hours, list) and len(hours) == 6 and len(json.dumps(hours)) < 4000:
            old = p.get("hours", [0, 0, -1, 0, 0, -1])
            week, decided = number(hours[2]), number(hours[5])
            if week is not None and decided is not None:
                p["hours"] = (hours[:3] if week > old[2] else old[:3]) + (hours[3:] if decided > old[5] else old[3:])
        if json.dumps(p, sort_keys=True) != before:
            self._dirty = True

    @staticmethod
    def _merge_time(p, t, today):
        if not isinstance(t, list) or len(t) < 5:
            return
        limit, when = number(t[0], 0, 1440), number(t[1])
        if limit is not None and when is not None and when > p.get("limit_when", -1):
            p["limit"], p["limit_when"] = limit, when
        if p.get("day") != today:
            p.update({"day": today, "used": {}, "extra": 0})
        if t[2] != today or not isinstance(t[3], dict):
            return
        for pc, seconds in t[3].items():
            seconds = number(seconds, 0, DAY)
            if is_hex(pc, 8) and seconds is not None and (pc in p["used"] or len(p["used"]) < MAX_PCS):
                p["used"][pc] = max(seconds, p["used"].get(pc, 0))
        p["extra"] = max(p["extra"], number(t[4], 0, DAY) or 0)

    # ---------- what a phone sees ----------

    def page(self):
        with self.lock:
            now = self.now()
            today = day_of(now, self.data["zone"])
            open_pcs = {pc: s for pc, s in self.pcs.items() if now - s["at"] < GONE_AFTER}
            out = []
            for id, p in self.data["players"].items():
                same_day = p.get("day") == today
                used = sum(p["used"].values()) if same_day else 0
                limit = p.get("limit", 0) * 60
                allowed = limit + (p["extra"] if same_day else 0) if limit else 0
                here = [s["state"] for s in open_pcs.values() if s["child"] == id]
                state = min(here, key=STATES.index) if here else \
                    "left" if p.get("seen_pc") in open_pcs else "closed" if p.get("seen") else "never"
                out.append({
                    "id": id, "name": p["name"], "color": p.get("color", "#4c8dff"), "state": state,
                    "played": used // 60, "allowed": -(-max(allowed, used) // 60) if limit else None,
                    "left": -(-max(0, allowed - used) // 60) if limit else None, "seen": p.get("seen"),
                })
            out.sort(key=lambda c: (c["state"] not in STATES, c["allowed"] is None and not c["played"], c["name"].lower()))
            return {"now": int(now), "zone": self.data["zone"], "linked": self.data["linked"], "children": out,
                    "wrong_clock": any(s["off"] for s in open_pcs.values())}


class Handler(BaseHTTPRequestHandler):
    server_version = "BlockIsland"
    sys_version = ""
    timeout = 10  # for a PC or phone that stops in the middle
    family = None
    files = {"/": ("page.html", "text/html; charset=utf-8"), "/icon.png": ("icon.png", "image/png"),
             "/manifest.json": ("manifest.json", "application/manifest+json")}

    def _send(self, status, body, kind="application/json", sign=None):
        if not isinstance(body, bytes):
            body = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Content-Security-Policy", "default-src 'self'; style-src 'unsafe-inline'; script-src 'unsafe-inline'")
        if sign:
            self.send_header("X-Sign", self.family.sign("answer " + sign, body))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/state":
            self._send(200, self.family.page())
        elif path in self.files:
            name, kind = self.files[path]
            self._send(200, (HERE / name).read_bytes(), kind)
        else:
            self._send(404, {"error": "nothing here"})

    def do_POST(self):
        size = self.headers.get("Content-Length", "")
        if not size.isdigit() or int(size) > MAX_BODY:
            self.close_connection = True
            return self._send(413, {"error": "too much"})
        body = self.rfile.read(int(size))
        # A web page from elsewhere cannot send this header, so it cannot ask for anything here.
        if self.headers.get("X-Block-Island") is None:
            return self._send(403, {"error": "not from here"})
        if self.path == "/code":
            return self._send(200, self.family.new_code())
        if self.path not in ("/link", "/report"):
            return self._send(404, {"error": "nothing here"})
        sign = self.headers.get("X-Sign", "")
        if self.path == "/report" and not hmac.compare_digest(sign.encode(), self.family.sign("report", body).encode()):
            return self._send(403, {"error": "not linked"})
        try:
            message = json.loads(body)
        except ValueError:
            message = None
        if not isinstance(message, dict):
            return self._send(400, {"error": "not understood"})
        if self.path == "/link":
            key = self.family.link(message.get("code"))
            return self._send(200, {"v": VERSION, "key": key}) if key else self._send(403, {"error": "code"})
        self.family.report(message)
        self._send(200, {"v": VERSION, "now": int(self.family.now())}, sign=sign)

    def log_message(self, *_):
        pass  # every few seconds the same


def serve(folder, port=PORT):
    family = Family(folder)
    handler = type("Here", (Handler,), {"family": family})
    server = ThreadingHTTPServer(("0.0.0.0", port), handler)
    server.daemon_threads = True
    return server, family


def main():
    p = argparse.ArgumentParser(description="The phone page of Block Island")
    p.add_argument("--data", required=True, help="folder for the minutes and the key")
    p.add_argument("--port", type=int, default=PORT)
    a = p.parse_args()
    server, family = serve(a.data, a.port)
    done = threading.Event()
    for s in (signal.SIGTERM, signal.SIGINT):
        signal.signal(s, lambda *_: done.set())
    threading.Thread(target=server.serve_forever, daemon=True).start()
    print(f"Block Island phone page, version {VERSION}, on port {server.server_address[1]}")
    while not done.wait(5):
        family.tidy()
    server.shutdown()
    family.save()
    print("Saved. Goodbye.")


if __name__ == "__main__":
    sys.exit(main())
