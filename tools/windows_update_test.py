"""Installs the game on Windows, updates it from "another PC", and removes it again.

    python tools/windows_update_test.py path/to/godot_console.exe

Only for a Windows computer that nobody uses, such as GitHub's: it fills %APPDATA%\\KidsBlocks,
and stops if there is something in it. Makes two versions with a key of its own, so it needs
no secret. The child's PC has version 1 and a folder that a version before the installer
saved. Dad's PC (the same computer, other folders) has version 2 and gives it away.
"""
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
import winreg
import zipfile

from play_together_test import Copy, check

HERE = pathlib.Path(__file__).resolve().parent
UNINSTALL = r"Software\Microsoft\Windows\CurrentVersion\Uninstall\BlockIsland"


def installed_version():
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, UNINSTALL) as k:
            return winreg.QueryValueEx(k, "DisplayVersion")[0]
    except FileNotFoundError:
        return None


def until(good, seconds):
    end = time.time() + seconds
    while time.time() < end:
        if good():
            return True
        time.sleep(0.5)
    return bool(good())


def running(exe):
    """Process ids of this very program."""
    out = subprocess.run(["powershell", "-NoProfile", "-Command", f"(Get-Process BlockIsland -ErrorAction SilentlyContinue | Where-Object Path -eq '{exe}').Id"],
                         capture_output=True, text=True).stdout
    return [int(x) for x in out.split()]


def close(exe):
    for pid in running(exe):
        subprocess.run(["taskkill", "/F", "/PID", str(pid)], capture_output=True)
    until(lambda: not running(exe), 10)


def islands(data):
    return {f.name: hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted((data / "worlds").rglob("*.bin"))}


def make_versions(godot, folder):
    key = folder / "key.pem"
    subprocess.run(["openssl", "genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", str(key)], check=True, capture_output=True)
    public = subprocess.run(["openssl", "pkey", "-in", str(key), "-pubout"], check=True, capture_output=True, text=True).stdout.replace("\r", "")
    makers = []
    for build in (1, 2):
        game = folder / f"game{build}"
        shutil.copytree(HERE.parent / "game", game, ignore=shutil.ignore_patterns(".godot"))
        code = game / "net" / "updates.gd"
        text = code.read_text(encoding="utf-8")
        text = re.sub(r"const BUILD := \d+", f"const BUILD := {build}", text)
        text = re.sub(r'const PUBLIC_KEY := ".*?"', lambda _: f'const PUBLIC_KEY := "{public}"', text, flags=re.S)
        code.write_text(text, encoding="utf-8", newline="\n")
        makers.append(subprocess.Popen([sys.executable, str(HERE / "make_installer.py"), "--key", str(key), "--out", str(folder), "--godot", godot, "--game", str(game),
                                        "--makensis", shutil.which("makensis") or r"C:\Program Files (x86)\NSIS\makensis.exe"]))
    for m in makers:
        if m.wait():
            sys.exit("could not make the installers")
    return [folder / f"BlockIslandSetup-{b}.exe" for b in (1, 2)]


def link(godot, folder):
    """The child's PC gets its old folder, and is linked with dad's."""
    with zipfile.ZipFile(HERE.parent / "game" / "tests" / "old_data" / "before_installer.zip") as z:
        z.extractall(folder / "kid")
    dad, kid = Copy(godot, folder, "dad", port=24900), Copy(godot, folder, "kid", port=24920)
    try:
        for c in (dad, kid):
            c.wait("home", 120)
        dad.ask("share")
        code = dad.ask("code")
        kid.order("visit", id=code["id"], code=code["code"], port=24900)
        kid.wait("visiting")
        for c in (kid, dad):
            c.order("quit")
            c.process.wait(30)
    finally:
        for c in (dad, kid):
            if c.process.poll() is None:
                c.process.kill()
    return folder / "dad", folder / "kid"


def look_at_installer(setup):
    """The words on its pages, as a person sees them. Closed again before anything is installed."""
    script = """
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
$all = [System.Windows.Automation.Condition]::TrueCondition
function Words {
    $by = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ProcessIdProperty, PID)
    foreach ($w in [System.Windows.Automation.AutomationElement]::RootElement.FindAll('Children', $by)) {
        $w.FindAll('Descendants', $all) | ForEach-Object { $_.Current.Name } | Where-Object { $_ }
    }
}
Words; '===='
(New-Object -ComObject WScript.Shell).AppActivate(PID) | Out-Null
(New-Object -ComObject WScript.Shell).SendKeys('{ENTER}'); Start-Sleep 2
Words
"""
    window = subprocess.Popen([str(setup)])
    time.sleep(6)
    seen = subprocess.run(["powershell", "-NoProfile", "-Command", script.replace("PID", str(window.pid))], capture_output=True, text=True, errors="replace")
    window.kill()
    window.wait(20)
    print(seen.stdout, seen.stderr)
    first, _, second = seen.stdout.partition("====")
    check("Block Island" in first, "the installer asks for the folder")
    check("Let the PCs at home see each other" in second, "and then what to do")


def main():
    godot = str(pathlib.Path(sys.argv[1]).resolve())
    data = pathlib.Path(os.environ["APPDATA"]) / "KidsBlocks"
    if (data / "together.json").exists() or (data / "worlds").exists() or installed_version():
        sys.exit(f"The game is in use on this computer ({data}). This test is not for it.")
    folder = pathlib.Path(tempfile.mkdtemp(prefix="windows-update-"))
    first, second = make_versions(godot, folder)
    look_at_installer(first)
    dad_data, kid_data = link(godot, folder)
    if data.exists():
        shutil.rmtree(data)  # only logs, from Godot and the copies above
    shutil.copytree(kid_data, data)
    before = islands(data)
    store = json.loads((dad_data / "together.json").read_text(encoding="utf-8"))
    store["shared_build"] = 2  # what the button and the PIN do
    (dad_data / "together.json").write_text(json.dumps(store), encoding="utf-8")

    dad_exe = folder / "Dad's PC" / "BlockIsland.exe"
    kid_exe = pathlib.Path(os.environ["LOCALAPPDATA"]) / "Programs" / "Block Island" / "BlockIsland.exe"
    logs = {}

    def play(exe, name, *more):
        logs[name] = folder / f"{name}.log"
        return subprocess.Popen([str(exe), "--headless", "--log-file", str(logs[name]), "--", *more])

    # The game writes its log out after an error or at the end. The child's always has one: dad's copy, on
    # the same computer, has the port of the game already.
    def said(name, what):
        return name in logs and logs[name].exists() and what in logs[name].read_text(encoding="utf-8", errors="replace")

    try:
        subprocess.run(f'"{second}" /S /D={dad_exe.parent}', check=True, timeout=120)
        check(dad_exe.exists(), "dad's PC has version 2, in a folder of its own choice")
        subprocess.run(f'"{first}" /S /D={kid_exe.parent}', check=True, timeout=120)
        check(kid_exe.exists() and installed_version() == "1", f"the child's PC has version {installed_version()}")
        check(len(before) == 256 and islands(data) == before, "installing leaves the islands alone")
        credits = kid_exe.parent / "Credits and licenses.txt"
        check(credits.exists() and "Godot Engine contributors" in credits.read_text(encoding="utf-8"), "the credits and licenses are next to the game")
        link_file = pathlib.Path(os.environ["APPDATA"]) / "Microsoft/Windows/Start Menu/Programs/Block Island.lnk"
        check(link_file.exists(), "the game is in the start menu")

        dad = play(dad_exe, "dad", f"--data={dad_data.as_posix()}")
        time.sleep(8)
        check(dad.poll() is None, "dad opens the game")
        kid = play(kid_exe, "kid")
        check(until(lambda: said("kid", "version 1"), 60), "the child opens the game: version 1")
        waiting = data / "update" / "BlockIslandSetup-2.exe"
        start = time.time()
        check(until(waiting.exists, 90), f"version 2 arrives while the child plays ({time.time() - start:.0f} s)")

        refused = subprocess.run(f'"{first}" /S /D={kid_exe.parent}', timeout=120)
        check(refused.returncode != 0 and kid.poll() is None, "nobody can install over a game that is open")
        kid.kill()
        kid.wait(20)

        start = time.time()
        again = play(kid_exe, "kid again")
        check(again.wait(60) == 0, "at the next start the game makes way for the installer")
        check(until(lambda: installed_version() == "2", 90), f"which installs version {installed_version()}")
        check(until(lambda: running(kid_exe), 60), f"and opens the game again, {time.time() - start:.0f} s after the click")
        close(kid_exe)
        play(kid_exe, "kid new")
        check(until(lambda: said("kid new", "version 2"), 60), "it is version 2")
        check(until(lambda: not waiting.exists(), 20), "and the installer that was fetched is cleared away")
        time.sleep(3)
        check(islands(data) == before, "every island is as it was")
        store = json.loads((data / "together.json").read_text(encoding="utf-8"))
        players = json.loads((data / "profiles.json").read_text(encoding="utf-8"))
        check(store["device_id"] == "97e3ab55e9eff9c0a7871c6f1883caf5" and json.loads((dad_data / "together.json").read_text(encoding="utf-8"))["device_id"] in store["family"]["members"],
              "the PCs are still linked")
        check({"Ann", "Ben"} <= {p["name"] for p in players["players"]}, "the players are there")
        check(store["shared_build"] == 2, "and this PC can pass version 2 on")
        check((kid_exe.parent / "BlockIslandSetup.exe").read_bytes() == second.read_bytes(), "with the very same installer")
        check(not any(said(n, "SCRIPT ERROR") for n in logs), "no errors in the games")
        close(kid_exe)

        subprocess.run([str(kid_exe.parent / "Uninstall.exe"), "/S"], check=True, timeout=60)
        check(until(lambda: not kid_exe.exists() and installed_version() is None, 60), "removing the game removes the program")
        check(until(lambda: not credits.exists(), 10), "and the credits")
        check(islands(data) == before, "and keeps the islands")
    finally:
        close(dad_exe)
        close(kid_exe)
        for name, log in logs.items():
            if check.failed and log.exists():
                print(f"---- {name}\n{log.read_text(encoding='utf-8', errors='replace')[-3000:]}")
    if check.failed:
        sys.exit("WINDOWS RESULT: FAIL")
    print("WINDOWS RESULT: PASS")


if __name__ == "__main__":
    main()
