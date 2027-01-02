"""python3 nas/test_block_island.py"""
import hashlib
import hmac
import http.client
import json
import pathlib
import tempfile
import threading
import unittest

import block_island
from block_island import Family

ANNA, LEO = "a" * 16, "b" * 16
PC1, PC2 = "11111111", "22222222"
NOON = 1798804800  # 2027-01-01 12:00 UTC
TODAY, YESTERDAY = "2027-01-01", "2026-12-31"


def player(id=ANNA, name="Anna", changed=10, time=None, **more):
    return {"id": id, "name": name, "changed": changed, "color": "#ef4b4b", "time": time or [45, 5, TODAY, {PC1: 1500}, 0], **more}


def report(pc=PC1, child=ANNA, state="playing", players=None, **more):
    return {"v": 1, "build": 5, "pc": pc, "zone": 0, "now": NOON, "child": child, "state": state,
            "players": [player()] if players is None else players, "removed": {}, **more}


class Rules(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.time = NOON
        self.family = self.open()

    def tearDown(self):
        self.folder.cleanup()

    def open(self):
        return Family(self.folder.name, lambda: self.time)

    def child(self, family=None, n=0):
        return (family or self.family).page()["children"][n]

    def test_minutes_of_a_child_who_plays(self):
        self.family.report(report())
        c = self.child()
        self.assertEqual([c["name"], c["played"], c["allowed"], c["left"], c["state"]], ["Anna", 25, 45, 20, "playing"])

    def test_a_closed_game_keeps_its_last_minutes_also_after_a_restart(self):
        self.family.report(report())
        self.time += 300
        self.assertEqual([self.child()[k] for k in ("state", "seen", "played")], ["closed", NOON, 25])
        self.family.save()
        self.assertEqual([self.child(self.open())[k] for k in ("state", "seen", "played")], ["closed", NOON, 25])

    def test_another_child_takes_over(self):
        self.family.report(report(players=[player(), player(LEO, "Leo", time=[0, 0, TODAY, {}, 0])]))
        self.time += 30
        self.family.report(report(child=LEO))
        self.assertEqual([(c["name"], c["state"], c["allowed"]) for c in self.family.page()["children"]], [("Leo", "playing", None), ("Anna", "left", 45)])

    def test_two_pcs_add_up_and_an_old_report_takes_nothing_away(self):
        self.family.report(report())
        self.family.report(report(PC2, "", players=[player(time=[45, 5, TODAY, {PC1: 60, PC2: 300}, 600])]))
        c = self.child()
        self.assertEqual([c["played"], c["allowed"], c["state"]], [30, 55, "playing"])

    def test_the_later_limit_name_and_hours_win(self):
        week = [[]] * 7
        self.family.report(report(players=[player(name="Ana", changed=20, time=[30, 9, TODAY, {}, 0], hours=[True, week, 5, 0, 0, 1])]))
        self.family.report(report(PC2, players=[player(hours=[False, week, 3, 0, 99, 8])]))
        c = self.child()
        self.assertEqual([c["name"], c["allowed"]], ["Ana", 30])
        self.assertEqual(self.family.data["players"][ANNA]["hours"], [True, week, 5, 0, 99, 8])

    def test_a_new_day_starts_at_midnight_on_the_pc(self):
        self.family.report(report(zone=-5 * 3600))
        self.time = NOON + 16 * 3600  # 23:00 there
        self.assertEqual(self.child()["played"], 25)
        self.time += 2 * 3600
        self.assertEqual([self.child()["played"], self.child()["allowed"]], [0, 45])
        self.family.report(report(players=[player()]))  # still about yesterday
        self.assertEqual(self.child()["played"], 0)

    def test_a_removed_child_stays_away(self):
        self.family.report(report())
        self.family.report(report(child="", players=[], removed={ANNA: 30}))
        self.family.report(report(PC2))  # has not heard of it
        self.assertEqual(self.family.page()["children"], [])
        self.family.report(report(PC2, players=[player(changed=40)]))
        self.assertEqual(len(self.family.page()["children"]), 1)

    def test_a_wrong_clock_is_said(self):
        self.family.report(report(now=NOON - 86400, players=[player(time=[45, 5, YESTERDAY, {PC1: 1500}, 0])]))
        self.assertTrue(self.family.page()["wrong_clock"])
        self.assertEqual(self.child()["played"], 0)

    def test_nonsense_harms_nothing(self):
        self.family.report(report())
        for wrong in [{}, report(pc="x"), report(players=7), report(players=[7, {}, player(id="../x"), player(name="\n"), player(changed=True)]),
                      report(child=["x"][0], removed=[1]), report(zone="x", now="y", state=[1]) | {"state": "x"},
                      report(players=[player(time=[1e99, "x", 3, [], None]), player(time=[45, 5, TODAY, {"zz": 5, PC1: -4, PC2: float("nan")}, -1], hours=["x"] * 6)])]:
            self.family.report(wrong)
        self.assertEqual(self.child()["played"], 25)

    def test_a_report_from_a_later_game_is_understood(self):
        self.family.report(report(players=[player(new={"x": 1}, time=[45, 5, TODAY, {PC1: 1500}, 0, "more"])], v=9, more="x"))
        self.assertEqual(self.child()["played"], 25)

    def test_data_of_version_1_loads(self):
        # Never change this text. For a new way of saving, add another one.
        old = '{"key": "%s", "linked": true, "zone": 0, "version": 1, "removed": {}, "players": {"%s": {"name": "Anna", "changed": 10, "color": "#ef4b4b", ' \
              '"limit": 45, "limit_when": 5, "day": "2027-01-01", "used": {"11111111": 1500}, "extra": 0, "seen": 1798848000, "seen_pc": "11111111"}}}' % ("cd" * 32, ANNA)
        path = pathlib.Path(self.folder.name) / "data.json"
        path.write_text(old)
        family = self.open()
        self.assertEqual([self.child(family)["played"], self.child(family)["state"], family.data["key"]], [25, "closed", "cd" * 32])

    def test_a_damaged_file_falls_back_to_the_one_before(self):
        self.family.report(report())
        self.family.save()
        self.family.save()
        (pathlib.Path(self.folder.name) / "data.json").write_text('{"key": ')
        again = self.open()
        self.assertEqual([self.child(again)["played"], again.data["key"]], [25, self.family.data["key"]])

    def test_a_code_works_once_and_not_for_guessing(self):
        code = self.family.new_code()["code"]
        self.assertEqual(self.family.new_code()["code"], code, "the same while it works")
        self.assertEqual(self.family.link(code), self.family.data["key"])
        self.assertIsNone(self.family.link(code))
        code = self.family.new_code()["code"]
        for _ in range(5):
            self.assertIsNone(self.family.link("%06d" % ((int(code) + 1) % 10 ** 6)))
        self.assertIsNone(self.family.link(code))
        code = self.family.new_code()["code"]
        self.time += 601
        self.assertIsNone(self.family.link(code))


class Network(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.server, self.family = block_island.serve(self.folder.name, 0)
        threading.Thread(target=self.server.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True).start()

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.folder.cleanup()

    def ask(self, method, path, body=b"", **headers):
        c = http.client.HTTPConnection("127.0.0.1", self.server.server_address[1], timeout=5)
        c.request(method, path, body, {k.replace("_", "-"): v for k, v in headers.items()})
        r = c.getresponse()
        return r.status, r.read(), r.headers

    def test_linking_reporting_and_looking(self):
        code = json.loads(self.ask("POST", "/code", X_Block_Island="1")[1])["code"]
        key = json.loads(self.ask("POST", "/link", json.dumps({"code": code}), X_Block_Island="1")[1])["key"]
        body = json.dumps(report(players=[player()])).encode()
        sign = hmac.new(bytes.fromhex(key), b"report\n" + body, hashlib.sha256).hexdigest()
        status, answer, headers = self.ask("POST", "/report", body, X_Block_Island="1", X_Sign=sign)
        self.assertEqual(status, 200)
        self.assertEqual(headers["X-Sign"], hmac.new(bytes.fromhex(key), b"answer " + sign.encode() + b"\n" + answer, hashlib.sha256).hexdigest())
        state = self.ask("GET", "/state")[1]
        self.assertEqual(json.loads(state)["children"][0]["name"], "Anna")
        self.assertNotIn(key.encode(), state)

    def test_who_is_not_linked_cannot_report(self):
        body = json.dumps(report()).encode()
        self.assertEqual(self.ask("POST", "/report", body, X_Block_Island="1", X_Sign="0" * 64)[0], 403)
        self.assertEqual(self.ask("POST", "/report", body, X_Block_Island="1")[0], 403)
        self.assertEqual(self.ask("POST", "/code")[0], 403, "a web page from elsewhere")
        self.assertEqual(self.family.page()["children"], [])

    def test_only_these_files(self):
        for path in ["/", "/icon.png", "/manifest.json"]:
            self.assertEqual(self.ask("GET", path)[0], 200)
        for path in ["/block_island.py", "/../block_island.py", "/data.json", "//etc/passwd"]:
            self.assertEqual(self.ask("GET", path)[0], 404)
        self.assertEqual(self.ask("POST", "/report", b"", Content_Length="999999999")[0], 413)


if __name__ == "__main__":
    unittest.main()
