# Block Island

A private, friendly block-building game for two kids (ages 5 and 7), built with
[Godot 4.8](https://godotengine.org/). It runs entirely offline on home PCs: no
accounts, no internet features, no ads, no data collection.

![The island in Milestone 1](docs/images/milestone1.png)

**Status: Milestone 1 (playable prototype).** You can walk or fly around a
generated island, place and remove blocks, undo mistakes, and the island is
saved automatically. Two-PC play arrives in Milestone 2.

The full plan (technology choice, architecture, security, milestones) is in the
project's planning doc; a short version of the architecture is in
[docs/architecture.md](docs/architecture.md).

---

## 1. One-time setup (about 10 minutes)

You need three free tools. Nothing here needs the command line.

1. **Godot 4.8 (Standard, Windows 64-bit).** Download the zip from
   <https://godotengine.org/download/windows/> (choose *Godot Engine*, not the
   *.NET* version). Unzip it to a folder such as `C:\Tools\Godot`. There is no
   installer: the `.exe` inside is the whole editor. Pin it to the taskbar.
2. **GitHub Desktop** from <https://desktop.github.com/>. Sign in, then
   *File > Clone repository > lambertopisani/minecraft-game*, with the local
   path `C:\Dev\minecraft-game` (outside OneDrive, so it does not sync
   Godot's cache files). Until a milestone's pull request is merged, switch
   *Current branch* to that milestone's branch.
3. **VS Code** (optional, for reading and editing scripts) with the
   *godot-tools* extension.

## 2. Open and play

1. Start Godot. In the Project Manager click **Import**, browse to the cloned
   folder, and pick **`game/project.godot`**. Click **Import & Edit**.
   The first import takes up to a minute.
2. Press **F5** (or the ▶ button at the top right). The island is built in a
   few seconds and the game starts.
3. Click in the window to start playing.

### Controls

| Action | Keys and mouse |
| --- | --- |
| Walk | W A S D |
| Look around | Mouse (after clicking in the window), or the arrow keys |
| Jump / swim up | Space (one-block steps are climbed automatically) |
| Fly on and off | F, then Space to go up and Shift to go down |
| Place a block | Left click, or E |
| Remove a block | Right click, or Q |
| Choose a block | Click it in the picture bar, keys 1 to 9, or the mouse wheel |
| Undo | Ctrl+Z, or the curved-arrow button (top left) |
| Let go of the mouse | Esc |
| Help: a picture of all the keys | H to open and close, or the Help button (when the mouse pointer is showing) |
| Show speed (frames per second) | F3 |

A see-through block shows where your next block will go. Nothing can be
broken for good: the bottom layer of rock cannot be removed, Undo remembers the
last 200 changes, and a backup is made every time the island is opened.

### Where the island is saved

`%APPDATA%\KidsBlocks\worlds\My_Island\` (paste that into the File Explorer
address bar). Backups (the newest 10) are in `%APPDATA%\KidsBlocks\backups\`.
The game saves every minute and when the window is closed. If a save is ever
damaged, the game restores the newest working backup automatically.

## 3. Make an .exe for the kids' laptops

1. In Godot: **Project > Export...**. The first time, Godot says export
   templates are missing: click **Manage Export Templates > Download and
   Install** (about 1 GB, once).
2. Select **Windows Desktop** and click **Export Project**. It writes
   `build/BlockIsland.exe` (one file, about 100 MB).
3. Copy the `.exe` to each laptop (USB stick or a shared folder) and
   double-click it. Windows SmartScreen will warn about an unknown app the
   first time: click **More info > Run anyway**. (The warning appears because
   the file is not code-signed; a proper installer comes in Milestone 6.)

## 4. Tests

There are two kinds of automated check.

* **Unit tests** (32 tests: blocks, undo, terrain, meshing, aiming, saving,
  backups, walking and collisions). In Godot's FileSystem panel (bottom left),
  double-click `tests/run_tests.tscn`, then press **F6** (Run Current Scene).
  A window says "All tests passed" in green, and the Output panel lists every
  test; the last line says how many failed.
* **Smoke test** (the full-size game without a window): builds an island,
  builds and removes 100 blocks, undoes, saves, reloads and checks the
  reloaded island is identical. From a terminal:
  `godot --headless --path game -- --smoke` and look for `SMOKE RESULT: PASS`.

Both run automatically on GitHub for every push (see the Actions tab).

The hands-on checks for each milestone are in
[docs/acceptance-tests.md](docs/acceptance-tests.md).

## Project layout

```
game/
  core/       pure game logic, no graphics: blocks, chunks, world, commands, terrain, aiming
  render/     block textures (painted in code), chunk meshes, world view
  player/     movement, collisions, controls
  services/   saving, loading, backups
  ui/         on-screen picture bar, Undo button, loading screen
  tests/      automated tests and the tiny test runner
  main.gd     starts everything and connects the parts
docs/         architecture notes and acceptance tests
```

## Licences and credits

All code and textures are original to this project. Textures are painted by
code in `game/render/texture_atlas.gd`, so there are no third-party image
files. See [CREDITS.md](CREDITS.md).
