# Block Island

A private, friendly block-building game for two kids (ages 5 and 7), built with
[Godot 4.8](https://godotengine.org/). It runs entirely offline on home PCs: no
accounts, no internet features, no ads, no data collection.

![The island in Milestone 1](docs/images/milestone1.png)

**Status: Milestone 2 (playing together).** You can walk or fly around a
generated island, place and remove blocks, undo mistakes, and the island is
saved automatically. Up to five PCs on the home network can build on the same
island at once (see [Play together](#3-play-together)).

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

### What you see on the screen

![The game screen, with a number and an explanation for each part](docs/images/game-screen.png)

### Who is playing

When the game starts, each child clicks their own picture. Somebody new clicks
the green **+**, types a name (on the keyboard, or by clicking letters) and
chooses a drawn face. The pencil changes a name or picture later. To switch player
during the game, press Esc and click your own figure at the top right.

To use a photo instead (JPG, PNG or WebP):

1. Click the pencil on the player, then the green tick.
2. Click the camera and type your PIN. Without a PIN yet, you choose one here.
3. Click **Choose a photo...**, then drag and zoom until the face fills the circle.
   **Turn** helps if the photo lies on its side.
4. Click the green tick. The child can now choose between the photo and a face.

Do this on one PC only. Paired PCs copy the list and the photos to each other
whenever they meet, so a child finds their picture on every PC. **Remove photo**
deletes it on all of them, the next time they meet. The game keeps a small copy
in `%APPDATA%\KidsBlocks\photos` and does not touch your original.

For the copying, the other PC's island must be open. On a PC
that has never been paired, or while the host is off, only the players made on
that PC appear. Names and photos are only sent to PCs
you paired, inside your home network. They are not encrypted by the game yet
(planned for Milestone 5), so your Wi-Fi password is what protects them.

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
| Play together: open your island or visit another | P, or the friends button |
| Send a picture to the others (wave, heart, come here, look, thumbs up) | X C V B N, or click it |
| Show speed (frames per second) | F3 |

A see-through block shows where your next block will go. Nothing can be
broken for good: the bottom layer of rock cannot be removed, Undo remembers the
last 200 changes, and a backup is made every time the island is opened.

### Where the island is saved

`%APPDATA%\KidsBlocks\worlds\My_Island\` (paste that into the File Explorer
address bar). Backups (the newest 10) are in `%APPDATA%\KidsBlocks\backups\`.
The game saves every minute and when the window is closed. If a save is ever
damaged, the game restores the newest working backup automatically.

## 3. Play together

![Friends on one island](docs/images/milestone2.png)

**The idea:** one PC opens its island (the *host*), and up to four others visit
it. The host keeps the only real copy, so nothing can get out of step. What
visitors build stays on the host's island and is saved there. Each visitor's
own island waits safely at home.

### Once for each PC, by a grown-up

Every PC needs the same version of the game and the same home Wi-Fi.

1. **On the host** (usually the 2022 laptop) press **P**, then click the
   **lock** ("Grown-ups"). Choose a 4-digit PIN the first time. A page with a
   six-digit code appears.
2. **Windows asks about the firewall** the first time. Tick **Private networks**
   only, and click **Allow access**. (A child's account may ask for an
   administrator password.) Only the host needs this.
3. **On the other PC** press **P**. The host's badge appears, for example a red
   star, with a small lock on it. Click it and type the code.

A code works for one PC and two minutes, and only while its page stays open. The
page closes when the PC is paired. For the next PC press **P**, click the
**lock** and type your PIN again.

### Every time after that, by the children

- **Host:** just start the game. The island opens by itself. The **door** on the
  P page closes and opens it.
- **Visitor:** press **P** and click the badge. Press **P** and click the
  **house** to go home.
- Everybody has their own colour, their own Undo, and a heart above their head
  that shows through hills. The little figures at the top right show who is
  playing; the one on a white card is you.
- If the Wi-Fi drops, the visitor sees a Wi-Fi picture and is reconnected
  automatically (it tries for a minute). Their character dozes until then.

### If the badge does not appear

1. Check that both PCs are on the same Wi-Fi, not one on a guest network.
2. On the host, check that Windows calls the Wi-Fi a **Private** network
   (*Settings > Network & internet > Wi-Fi > properties*), and that Block
   Island is allowed in *Windows Security > Firewall > Allow an app*. Another
   antivirus with its own firewall may need the same permission.
3. Some routers block searching. On the host, the lock page shows the PC's
   address, such as `192.168.1.20`. On the visitor, open the lock page, type
   that address and click **Look there too**.

Forgot the PIN? Close the game and delete `together.json` in
`%APPDATA%\KidsBlocks`. Islands are not touched, but that PC must be paired
again.

## 4. Make an .exe for the kids' laptops

1. In Godot: **Project > Export...**. The first time, Godot says export
   templates are missing: click **Manage Export Templates > Download and
   Install** (about 1 GB, once).
2. Select **Windows Desktop** and click **Export Project**. It writes
   `build/BlockIsland.exe` (one file, about 100 MB).
3. Copy the `.exe` to each laptop (USB stick or a shared folder) and
   double-click it. Windows SmartScreen will warn about an unknown app the
   first time: click **More info > Run anyway**. (The warning appears because
   the file is not code-signed; a proper installer comes in Milestone 6.)

## 5. Tests

There are three kinds of automated check.

* **Unit tests** (56 tests: blocks, undo, terrain, meshing, aiming, saving,
  backups, walking, collisions, players and shared play). In Godot's FileSystem panel (bottom left),
  double-click `tests/run_tests.tscn`, then press **F6** (Run Current Scene).
  A window says "All tests passed" in green, and the Output panel lists every
  test; the last line says how many failed.
* **Smoke test** (the full-size game without a window): builds an island,
  builds and removes 100 blocks, undoes, saves, reloads and checks the
  reloaded island is identical. From a terminal:
  `godot --headless --path game -- --smoke` and look for `SMOKE RESULT: PASS`.
* **Play-together test**: runs six copies of the game that build on one island,
  with one on bad Wi-Fi, and checks that all islands end up identical.
  `python tools/play_together_test.py path\to\godot.exe` (about a minute).

All run automatically on GitHub for every push (see the Actions tab).

The hands-on checks for each milestone are in
[docs/acceptance-tests.md](docs/acceptance-tests.md).

## Project layout

```
game/
  core/       pure game logic, no graphics: blocks, chunks, world, commands, terrain, aiming
  render/     block textures (painted in code), chunk meshes, world view
  player/     movement, collisions, controls
  net/        shared play: hosting, visiting, finding islands, pairing
  services/   saving, loading, backups, the list of players
  ui/         on-screen picture bar, Undo button, loading screen, play-together window
  tests/      automated tests and the tiny test runner
  main.gd     starts everything and connects the parts
docs/         architecture notes and acceptance tests
```

## Licences and credits

All code and textures are original to this project. Textures are painted by
code in `game/render/texture_atlas.gd`, so there are no third-party image
files. See [CREDITS.md](CREDITS.md).
