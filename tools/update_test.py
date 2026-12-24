"""A new version travels from dad's PC to a child's PC, on a pretend home network.

Dad's PC has version 2 with its installer, the child's has version 1. Nothing travels before a
grown-up says so with the PIN. The child closes the game in the middle, and the rest comes
later. An installer that was changed, or that somebody else signed, is thrown away.
Installing itself needs Windows: see windows_update_test.py.

    sudo python tools/update_test.py path/to/godot

Only for Linux, like sharing_test.py. Also needs openssl. Takes about a minute.
"""
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time

from make_installer import signed
from play_together_test import Copy, check
from sharing_test import Home, until

SIZE = 40_000_000


def new_key(folder, name):
    key = folder / f"{name}.pem"
    subprocess.run(["openssl", "genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", key], check=True, capture_output=True)
    return key, subprocess.run(["openssl", "pkey", "-in", key, "-pubout"], check=True, capture_output=True, text=True).stdout


def main():
    godot = shutil.which(sys.argv[1] if len(sys.argv) > 1 else "godot")
    folder = pathlib.Path(tempfile.mkdtemp(prefix="update-"))
    work = folder / "work"
    work.mkdir()
    key, public = new_key(folder, "ours")
    other_key, other_public = new_key(folder, "other")
    packages = {n: folder / f"{n}.setup" for n in ["dad", "kid"]}

    def package(name, build, sign=(key, public)):
        packages[name].write_bytes(signed(os.urandom(SIZE), build, sign[0], sign[1], work))

    package("dad", 2)
    package("kid", 1)
    copies = []
    with Home(["dad", "kid"]) as home:
        def start(name, build):
            c = Copy(godot, folder, name, inside=home.inside(name), more=[f"--setup={packages[name]}"])
            copies.append(c)
            c.wait("home", 90)
            c.ask("version", build=build, key=public)
            return c

        def state(c, good, seconds=30):
            return until(lambda: c.ask("versions"), good, seconds)

        try:
            dad, kid = start("dad", 2), start("kid", 1)
            kid.ask("link", code=dad.ask("code")["code"])
            now, _ = state(dad, lambda s: s["can"] and s["others"])
            check([o["build"] for o in now["others"].values()] == [1], "dad's PC knows that the child's has version 1")
            check(now["news"], "and reminds the grown-up that there is something to give")
            time.sleep(3)
            check(not kid.ask("versions")["files"], "but nothing travels before a grown-up says so")

            dad.ask("set_pin", pin="4821")
            wrong = dad.ask("give_version", pin="0000")
            check(wrong["asked"] and not wrong["shared"], "it needs the PIN")
            check(dad.ask("give_version", pin="4821")["shared"], "and with the PIN it is given")
            now, _ = state(kid, lambda s: s["progress"] > 0.1)
            check(0.1 < now["progress"] < 1, f"it is on its way ({now['progress']:.0%})")
            kid.order("quit")
            kid.process.wait(20)
            part = kid.folder / "update" / "BlockIslandSetup-2.part"
            had = part.stat().st_size
            check(0 < had < SIZE, f"the child closes the game with {had / 1e6:.0f} of {SIZE / 1e6:.0f} MB there")

            kid = start("kid", 1)
            kid.ask("versions")
            now, took = state(kid, lambda s: s["waiting"], 60)
            check(now["waiting"] == 2 and now["files"] == ["BlockIslandSetup-2.exe"], f"the rest comes the next time ({took:.0f} s)")
            check((kid.folder / "update" / "BlockIslandSetup-2.exe").read_bytes() == packages["dad"].read_bytes(), "every byte is right")
            print(f"        slowest frame of the child's game meanwhile: {now['slowest'] * 1000:.0f} ms")
            now, _ = state(dad, lambda s: any(o["waiting"] == 2 for o in s["others"].values()))
            check([o["waiting"] for o in now["others"].values()] == [2], "dad's PC knows that it will be installed at the next start")

            # Something that is not from us, on the PC that is trusted.
            for what, sign in [("changed on the way", (key, public)), ("signed by somebody else", (other_key, other_public))]:
                build = 3 if "changed" in what else 4
                package("dad", build, sign)
                dad.ask("version", build=build, key=sign[1])
                state(dad, lambda s: s["can"])
                if "changed" in what:
                    with open(packages["dad"], "r+b") as f:
                        f.seek(12345)
                        f.write(b"something else")
                dad.ask("give_version", pin="4821")
                now, _ = state(kid, lambda s: s["progress"] > 0.3)
                check(now["progress"] > 0.3, f"an installer {what} is fetched")
                now, _ = state(kid, lambda s: s["progress"] < 0)
                dad.ask("version", build=1, key=public)  # stop giving it
                time.sleep(2)
                now = kid.ask("versions")
                check(now["waiting"] == 2 and now["files"] == ["BlockIslandSetup-2.exe"], f"an installer {what} is not kept {now['files']}")

            for c in [dad, kid]:
                c.order("quit")
                c.process.wait(20)
                errors = c.errors()
                check(not errors, f"{c.name} ran without errors {errors[:3] if errors else ''}")
        finally:
            for c in copies:
                if c.process.poll() is None:
                    c.process.kill()
    if check.failed:
        print(f"UPDATE RESULT: FAIL (logs in {folder})")
        sys.exit(1)
    shutil.rmtree(folder, ignore_errors=True)
    print("UPDATE RESULT: PASS")


if __name__ == "__main__":
    main()
