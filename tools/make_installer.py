"""Builds the Windows installer, BlockIslandSetup-<version>.exe, and signs it.

Next to it comes a .zip with the installer and "Credits and licenses.txt", to give to friends.

    python tools/make_installer.py --key <secret key .pem> --out <folder>

Needs Godot 4.8 with its export templates, makensis (Debian/Ubuntu: "apt install nsis") and
openssl. Works on Linux and Windows. See docs/releases.md before giving a version to anybody.
"""
import argparse
import hashlib
import pathlib
import re
import struct
import subprocess
import sys
import tempfile
import zipfile

HERE = pathlib.Path(__file__).resolve().parent
MAGIC = b"BLKISLE1"  # the same as in game/net/updates.gd
NOTICES = "Credits and licenses.txt"


def constant(game, pattern):
    return re.search(pattern, (game / "net" / "updates.gd").read_text(encoding="utf-8"), re.S).group(1)


def signed(program, build, key, public_key, work):
    """The installer with its signature behind it. See Updates.read_build."""
    text = f"block-island|{build}|{len(program)}|{hashlib.sha256(program).hexdigest()}".encode()
    (work / "text").write_bytes(text)
    (work / "public.pem").write_text(public_key)
    subprocess.run(["openssl", "dgst", "-sha256", "-sign", str(key), "-out", str(work / "signature"), str(work / "text")], check=True)
    fits = subprocess.run(["openssl", "dgst", "-sha256", "-verify", str(work / "public.pem"), "-signature", str(work / "signature"), str(work / "text")],
                          capture_output=True)
    if fits.returncode:
        sys.exit("This key does not fit PUBLIC_KEY in game/net/updates.gd, so no PC would accept the installer.")
    signature = (work / "signature").read_bytes()
    return program + text + signature + struct.pack("<II", len(text), len(signature)) + MAGIC


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--key", required=True, type=pathlib.Path)
    p.add_argument("--out", required=True, type=pathlib.Path)
    p.add_argument("--godot", default="godot")
    p.add_argument("--makensis", default="makensis")
    p.add_argument("--game", type=pathlib.Path, default=HERE.parent / "game", help="only for tests")
    a = p.parse_args()
    game = a.game.resolve()
    build = int(constant(game, r"const BUILD := (\d+)"))
    a.out.mkdir(parents=True, exist_ok=True)
    known = [int(m.group(1)) for f in a.out.iterdir() if (m := re.fullmatch(r"BlockIslandSetup-(\d+)\.exe", f.name))]
    if known and max(known) >= build:
        sys.exit(f"Version {max(known)} is already in {a.out}. Raise BUILD in game/net/updates.gd first.")
    with tempfile.TemporaryDirectory() as folder:
        work = pathlib.Path(folder)
        subprocess.run([a.godot, "--headless", "--path", str(game), "--import"], check=True, stdout=subprocess.DEVNULL)
        exe = work / "BlockIsland.exe"
        subprocess.run([a.godot, "--headless", "--path", str(game), "--export-release", "Windows Desktop", str(exe)], check=True, stdout=subprocess.DEVNULL)
        if not exe.exists():
            sys.exit("Godot made no program. Are the export templates installed?")
        notices = work / NOTICES
        subprocess.run([a.godot, "--headless", "--path", str(game), "-s", str(HERE / "notices.gd"), "--", str(notices)], check=True, stdout=subprocess.DEVNULL)
        if not notices.exists() or "Juan Linietsky" not in notices.read_text(encoding="utf-8"):
            sys.exit("The credits and licenses were not written.")
        setup = work / "BlockIslandSetup.exe"
        subprocess.run([a.makensis, "-V2", "-INPUTCHARSET", "UTF8", f"-DBUILD={build}", f"-DPROGRAM={exe}", f"-DNOTICES={notices}", f"-DGAME={game}", f"-DOUT={setup}",
                        str(HERE / "installer" / "block_island.nsi")], check=True)
        out = a.out / f"BlockIslandSetup-{build}.exe"
        out.write_bytes(signed(setup.read_bytes(), build, a.key, constant(game, r'const PUBLIC_KEY := "(.*?)"'), work))
        with zipfile.ZipFile(out.with_suffix(".zip"), "w", zipfile.ZIP_DEFLATED) as z:
            z.write(out, out.name)
            z.write(notices, NOTICES)
    print(f"{out} ({out.stat().st_size / 1e6:.1f} MB)\nSHA-256 {hashlib.sha256(out.read_bytes()).hexdigest()}")


if __name__ == "__main__":
    main()
