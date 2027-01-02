# Block Island

A private, friendly block-building game for young children, built with
[Godot 4.8](https://godotengine.org/). It runs entirely offline on home PCs: no
accounts, no internet features, no ads, and nothing about the children leaves the home network.

![The island in Milestone 1](docs/images/milestone1.png)

**Status: Milestone 6: an installer, and linked PCs copy new versions from each other.** Each child picks their own
picture, then an island, and plays: walking or flying, placing and removing
blocks, undoing mistakes, petting the animals that live there, and doing challenges: paintings, models and robot puzzles. Islands are saved automatically. Up to five PCs on the home network can build on the same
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
2. Press **F5** (or the ▶ button at the top right).
3. Click who is playing, then an island, or the green **+** for a new one. It
   is built in a few seconds. The game always starts in a maximized window.

### What you see on the screen

Every page of the game has a labelled picture: [in English](docs/guide/README.md) and
[en español](docs/guide/LEEME.md). For why things work as they do, and for small tricks, there are two more pages:

- **Tips and Tricks: Parents**, [in English](docs/tips/tips-and-tricks-parents.md) and [en español](docs/tips/trucos-y-consejos-padres.md)
- **Tips and Tricks: Players**, [in English](docs/tips/tips-and-tricks-players.md) and [en español](docs/tips/trucos-y-consejos-jugadores.md)

This is the game itself:

![The game screen, with a number and an explanation for each part](docs/guide/game-en.png)

### Who is playing

When the game starts, each child clicks their own picture. Somebody new clicks
the green **+**, types a name (on the keyboard, or by clicking letters) and
chooses a drawn face and a colour. The pencil changes them later. To switch player
during the game, press Esc and click your own figure at the top right. Every
player goes on where they last were on that island, with the block they had.

The **lock** next to the faces is for grown-ups and asks for the PIN. There you say
whether a player is a younger or an older child, switch the voice on or off, or
remove a player from the list.

To **remove a player**, click their pencil and then the bin at the bottom left. It asks for
the PIN and whether you are sure. Linked PCs remove the player too, the next time they
meet. The islands that player made stay.

To use a photo instead (JPG, PNG or WebP):

1. Click the pencil on the player, then the green tick.
2. Click the camera and type your PIN. Without a PIN yet, you choose one here.
3. Click **Choose a photo...**, then drag and zoom until the face fills the circle.
   **Turn** helps if the photo lies on its side.
4. Click the green tick. The child can now choose between the photo and a face.

Do this on one PC only. Linked PCs copy the list and the photos to each other
whenever they meet, so a child finds their picture on every PC. **Remove photo**
deletes it on all of them, the next time they meet. The game keeps a small copy
in `%APPDATA%\KidsBlocks\photos` and does not touch your original.

For the copying, the game must be open on both PCs; no island has to be shared. On a PC
that was never linked, only the players made on that PC appear. Names and photos are only sent to PCs
you linked, inside your home network, and they are encrypted on the way.

### The eight ways to play

Every page of the [guide](docs/guide/README.md) for one of these says the same three things: the goal, how to play and the points.

| | The goal | Points |
| --- | --- | --- |
| Free building | Make anything you want | 10 for every 10 minutes of playing, up to 30 a day |
| The basket (T) | Collect things and build with them | The same |
| Paint a picture (R) | Fill all the squares with colour | 10 or 20 |
| Build a model (R) | Finish the plane, the castle or the truck | 10, 20 or 30 |
| Animals and numbers (R) | Find, count and make small things | 10 or 20 |
| The robot (R) | Give it the right steps | 10, 20 or 30 |
| Play together (P) | Build on one island, and win as a team | 10 or 20 each |
| Races | Drive all the laps and reach the finish | 10, or 15 for winning against others |

### Islands

![The page with the islands](docs/images/islands.png)

After "who is playing" comes this page. Later it opens with the palm tree button
at the top left of the game (press Esc first to get the mouse pointer).

- **Click a picture** to play on that island. The picture shows the place where
  somebody last built, and below it is who made the island. The yellow one is where you were last.
- **Green +** makes a new island: the child picks a landscape from six pictures (see
  [Landscapes and weather](#landscapes-and-weather)). There is room for six on each PC.
- **On the right** are the islands that friends share on other PCs, with a picture and who is there. Click one to visit it.
- **Your face with the arrow** goes back to "who is playing". So does Esc at the start of the game.
- **Red button** saves and closes the game.

With six islands, the green + asks which one should go. The child clicks it and
then *holds* the green tick for two seconds; a quick click does nothing. The
island that is open cannot be chosen. A deleted island stays in
recycle bin for 30 days. To bring it back: **Grown-ups > This PC > Deleted islands**, or
[from your own PC](#4-manage-the-kids-islands-from-your-own-pc).

### The voice

The game says what each page asks, such as "Pick an island!". The yellow speaker says
it again. For a younger child it also says the name of each block. The
sentences are recordings inside the game, so they sound the same on every PC and
nothing has to be installed in Windows. `tools/voices/make_voices.py` made them with a
computer voice; run it again after changing a sentence.

### Spanish or English

The game starts in Spanish. The **Español** button at the bottom right of "who is
playing" changes everything it says and shows to English, and back. Each PC
remembers its own choice. All texts are in `game/services/words.gd`.

### Animals, day and night

![Six kinds of animals](docs/images/animals.png)

Sheep, cows, pigs, chickens, rabbits and ducks live on a meadow island, also on the ones
from before there were animals. Other landscapes have their own animals. One of most kinds starts near the middle.

- **Point at an animal** and the aiming dot becomes a heart. **Click** to pet it. For a
  younger child the game says its name.
- **It then follows you** for 40 seconds; pet it again for longer. Where it stops
  is its new home, so children can bring animals to a place they built. Animals
  hop over one block. A fence two blocks high keeps them in.
- **Nothing can hurt them.** They float in water, and climb out when a block is put on them.

One day takes 16 minutes: 11 of day and 5 of night. At night the animals sleep, and there
are stars, a moon and fireflies. It stays bright enough to build, and nothing scary comes
out. The island remembers the time of day, and everybody on it sees the same.

### Landscapes and weather

![Meadow, beach, snow, desert, race track and just building](docs/images/landscapes.png)

| Landscape | What is there | Its own animals | Weather |
| --- | --- | --- | --- |
| Meadow | Hills, trees | Sheep, cows, pigs, chickens | Rain, then a rainbow |
| Beach | Sand, palm trees, shallow water | Turtles, crabs | Rain, then a rainbow |
| Snow | White hills, pines, ice | Penguins, foxes | Snow |
| Desert | Dunes, cactuses, a pond with palm trees | Camels, lizards | Now and then rain and a rainbow |
| Race track | A ready-made track, pit lane, garages, grandstand, start lights | The usual ones, few | Rain, then a rainbow |
| Just building | Nearly flat grass, a few trees | None | Always a clear day, no night |

Islands from before this version are meadows. Their land stays as it was; only the weather is new.
Rabbits and ducks live everywhere except on the island just for building, where the challenges with animals are not shown.

![A race car on the race track](docs/images/race-track.png)

The race track is made of normal blocks, so children can change it, and Undo works. The road is level and nine blocks
wide everywhere. The teams and colours are made up.

### Race cars

![Two children race](docs/images/race-cars.png)

Six cars wait in front of the garages of every race track island, also one made with an older version.

1. Walk up to a car and point at it. The dot in the middle becomes a **steering wheel**. Click to get in.
2. Drive with the **arrow keys** (or W A S D). Every child steers alone.
3. **Space** stops the car, and lets you out once it stands still.

**Races.** Everybody who wants to race gets into a car. Then one of them presses:

- **1, the flags with the smiles: race for fun.** Everybody who arrives gets a star. No places, no times.
- **2, the cup: race with a winner.** A medal with the place at the finish, and a podium for all at the end.

All cars line up on the grid in a random order, five red lights go on, and at green they race for three laps, or the number a grown-up chose (about two
minutes). Who gets out leaves the race. If one child is still on the way two minutes after the first one arrived, the race ends.

There are no crashes. Cars slide along walls, climb one-block steps, float on water and push each
other gently, and whoever is stuck for two seconds is put back on the road. The map shows where everybody is, and the flags count the laps.

![Rain, snow and rainbows](docs/images/weather.png)

Clouds come every few minutes, and most of the time they bring rain or snow for a minute or two. Rain
changes nothing on the island, stops at roofs, and there is no thunder. A rainbow is
opposite the sun. Everybody on an island sees the same weather.

The third tab of the picture bar has **snow, ice, cactus, palm leaves, pine branches, road and chequered blocks**, for every island.

### The basket: collecting things to build with

![Collecting flowers, wood and bricks](docs/images/basket.png)

The **basket** button (or T) switches between two ways to build, at any time and on any island:

- **All blocks** (white button): as many of each as you like. This is how everybody starts.
- **Collecting** (yellow button): only what is in the basket. The number on a block is how many are left.

| Do this | Get this |
| --- | --- |
| Take a block away (right click) | That block |
| Take away a piece of a tree trunk | 4 planks |
| Click a flower | 4 blocks of its colour |
| Click firewood or a pile of bricks | 4 planks or 4 bricks |

When a block is used up, a picture shows where to find more: the flower, the tree, or the kind of
island. Snow, ice, pine, cactus, palm leaves, road and chequered blocks only come from their own islands. There is nothing to
combine and nothing can be lost: *Undo* also puts things back in the basket.

Flowers, firewood and bricks only show while collecting, and are not part of the island. Picked ones grow again
after four minutes. Every child has their own basket and their own choice, also when two play on one island.
The basket goes along to other islands and on visits. It is kept on this PC, in `baskets.json`, and does not go to
other PCs. In challenges there are always all blocks.

### Challenges and the robot

![Models to build](docs/images/challenges.png)

The **star** button (or R) opens three pages. Challenges only come when a child asks for one.
Nothing has a clock and nothing can go wrong. A finished one gives a star, which also goes to linked PCs.

- **Pictures to paint:** 20 pictures and an empty canvas. The game puts up a white wall, and
  the child clicks or drags to paint its squares.
- **Models to build:** plane, submarine, control tower, runway, helicopter, rocket, boat, train,
  truck, castle, bridge, robot, a cat house, race car, garage, podium and trophy. See-through blocks show the layer to build now, like the steps of a building kit.
- **Animals, numbers and robot puzzles:** counting, towers, bridges, pets, and picture cards that tell a robot where to go.
  Only this page is different for a younger and an older child.

**Too large for the screen?** The finished picture always stays in the corner, and the
**eye** button (or G) moves the view back until everything fits, and turns around a model. It also works without a challenge:
then it turns around what was built nearby.

**Colours** are free at first. The lock on "who is playing" has the choice for each player:
*Free colours*, or *Follow the leader* to copy the colours that are shown.

**Two players:** cards with two figures need a friend on the same island. One child builds
the plane or the race car while the other paints it.

**The robot** on the left also works on the island itself: it walks and puts down blocks as its cards say.

To add a challenge, see [docs/challenges.md](docs/challenges.md).

## Points and cups

Whatever a child does earns points, and points bring cups. The number of jewels on a card says how much a challenge is worth.

| What | Points |
| --- | --- |
| Normal, for example a small painting | 10 |
| Difficult, for example the boat | 20 |
| Most difficult, for example the castle (for the younger child) | 30 |
| The same challenge again | half, once a day |
| Finishing a race / winning it against others | 10 / 15 |
| Ten minutes of playing | 10, at most 30 a day |

**Example:** Leo paints the heart (10), builds the boat (20) and finishes a race (10). That is 40, and with ten more the bronze cup is Leo's.
The cups are bronze (50), silver (150) and gold (300), then another gold one every 300.

Points are saved per child and shared between linked PCs. Nothing in the game takes them away. A grown-up can: **Grown-ups > This PC > Points**, or
from your own PC with **Manage another PC**, for one child or for everybody, with the PIN. Do it while the PCs are playing
together, because points earned on a PC that has not heard of the reset yet are lost when it does.

### Controls

| Action | Keys and mouse |
| --- | --- |
| Walk | W A S D |
| Look around | Mouse (after clicking in the window), or the arrow keys |
| Jump / swim up | Space (one-block steps are climbed automatically) |
| Fly on and off | F, then Space to go up and Shift to go down |
| Place a block | Left click, or E |
| Remove a block | Right click, or Q |
| Pet an animal | Point at it and click |
| Get into a race car | Point at it and click, or E |
| Drive | Arrow keys, or W A S D |
| Stop the car and get out | Space |
| Start a race, in a car | 1 for fun, 2 with a winner |
| Choose a block | Click it in the picture bar, keys 1 to 9, or the mouse wheel |
| Switch between nature blocks, colours, and snow and plants | Click the tree, the paint or the cactus, or 0 |
| Collect things, or go back to all blocks | T, or the basket button |
| Pick a flower, firewood or bricks (while collecting) | Point at it and click |
| Challenges and robot | R, or the star button |
| Look from further back, and go on building | Tab, or the button with the magnifying glass |
| See all of what you are building | G, or the eye button |
| Undo | Ctrl+Z, or the curved-arrow button (top left) |
| Let go of the mouse | Esc |
| Help: a picture of all the keys | H to open and close, or the Help button (when the mouse pointer is showing) |
| Play together: open your island or visit another | P, or the friends button |
| Send a picture to the others: hello (X), I love it (C), come to me (V), look at this (B), well done (N) | Press the key, or click it |
| Show speed (frames per second) | F3 |

A see-through block shows where your next block will go. Nothing can be
broken for good: the bottom layer of rock cannot be removed, Undo remembers the
last 200 changes, and a backup is made every time the island is opened.

### Where the islands are saved

`%APPDATA%\KidsBlocks\worlds\` (paste that into the File Explorer
address bar), one folder for each island. Backups (the newest 10 of each) are in `%APPDATA%\KidsBlocks\backups\`.
The game saves every minute, and when you leave an island or close the window. If a save is ever
damaged, the game restores the newest working backup automatically.

## 3. Play together

![Friends on one island](docs/images/milestone2.png)

**The idea:** one PC opens its island (the *host*), and up to four others visit
it. The host keeps the only real copy, so nothing can get out of step. What
visitors build stays on the host's island and is saved there. Each visitor's
own island waits safely at home.

### Link each new PC once, by a grown-up

Every PC needs the same version of the game and the same home Wi-Fi. No island has to be open.

1. **On a PC where you already play,** press **P**, click **Grown-ups: link another PC** and type the PIN (choose a
   4-digit one the first time). A page with a six-digit code appears.
2. **On the new PC,** click **Link PC** on the very first page and type the code. The players and photos
   appear, so do not add them again.

That is all. The new PC is now linked **both ways** and with **every PC you linked before**, also with those that are switched
off now: they hear about it the next time they meet. Example: the kids' PC and yours are linked. You link dad's PC with
yours, and dad's PC and the kids' PC can visit each other too.

After each PC a new code appears by itself, for the next one. PCs that were linked in an older version need no new code.

**Windows asks about the firewall** the first time. Tick **Private networks** only, and click **Allow
access**. (A child's account may ask for an administrator password.) Do this on every PC that will share an island.

### Every day, by the children

![The page for playing together](docs/guide/friends-en.png)

- **To share:** press **P** and click **Share island**. No PIN. The others hear it and see it right away. The same button
  stops sharing. The game remembers the choice for the next time.
- **To visit:** click the picture of the island, on the right of the page with the islands or on the P page. Press **P** and
  click the **house** to go home.
- **Several islands at the same time:** each PC can share one, so two pairs can play on two islands. Changing to
  another island sends visitors home, so the game asks first.
- **Colours:** each child picks their own, once, and wears it everywhere. Colours that somebody else has cannot be picked. The little
  figures at the top right show who is playing. The one on a white card is you, the one with a house owns the island.
- Everybody has their own Undo, and a heart above their head that shows through hills.
- If the Wi-Fi drops, the visitor sees a Wi-Fi picture and is reconnected
  automatically (it tries for a minute). Their character dozes until then.

### If the others do not see an island

The game notices it. Under **Share island** it says whether the others can see the island, and **What can I do?** shows
these steps:

1. Open the game on both PCs, on the same Wi-Fi, not one on a guest network.
2. Tell Windows that the Wi-Fi is your home: *Settings > Network & internet > Wi-Fi > properties > **Private network***. Do it on
   each PC. With "Public", a PC sees the others but nobody sees it.
3. Let the game through: *Windows Security > Firewall > Allow an app*, and tick Private for BlockIsland. Another
   antivirus with its own firewall may need the same.
4. All PCs need the newest version of the game.
5. Some routers block searching. The same page shows the address of the PC, such as `192.168.1.20`, and has a
   place to type the address of the other one.

Forgot the PIN? Close the game and delete `together.json` in
`%APPDATA%\KidsBlocks`. Islands are not touched, but that PC must be linked
again, also with your own PC. If it was paused, it is not any more.

## Settings, and stopping all PCs at once

**Grown-ups > Settings of the game** asks for the PIN. What you choose there goes to every linked PC, within
seconds or the next time they meet:

| Setting | Choices (the usual one in bold) |
|---|---|
| Play time a day, for each child | **Off**, 15, 30, 45, 60, 90, 120 minutes |
| Hours, for each child | **Any time**, or a week with up to four times a day |
| Speed of the race cars | Calm, **fast** (1.5 times), very fast (2 times) |
| Laps in a race | 1, **3**, 5 |
| Points for a challenge | **By age** (a castle: 30 for the younger child, 20 for the older), the same for all (30 each) |
| Night on the islands | **Yes**, always day |

**Play time a day** counts only while the child uses the keyboard or the mouse: an open game that nobody touches stops counting after
a minute. **Grown-ups** shows today's minutes of each child at the top, and the page about play time also how many are left. The game asks the other PCs
again every 10 seconds while one of them is open. If a PC is off, its last minutes count.

It counts on all linked PCs together, so changing to another laptop does not start it again. With 30
minutes, a clock appears after 28. After 30 the island is saved and sleeps for that child. Another child can take over
with their own time, and visitors play on. After the lock and the PIN you choose 5, 10, 15, 30 or 60 more minutes for today. A new player starts with
the lowest limit in the family, and with hours if somebody has them. A PC that is not linked, or cannot see the others, only knows its own minutes.

**Hours** are on the same page, in the last column. Click the plus of a day, choose from when until when, and on which days. On
these days the child may play only then. **Only today** opens the whole day or closes it, and ends by itself at midnight.

The clock wins: with hours until 18:00 and 45 minutes a day, a child who starts at 17:40 sees the clock at 17:58 and stops at 18:00. The
island then says when they may play again, and wakes up by itself. Extra minutes with the PIN also count after the hours. The game
trusts the clock and the time zone of Windows.

**The same child twice?** A new Windows account on a PC starts with an empty game. Click **Link PC** on its first page
instead of typing the name again; then the child is already on the list. If a name is there twice, each has its own minutes and limit.
The page for the play time then shows **Make it one**: points and today's minutes are added up, and the lower limit stays.
Two entries with different names can be joined after you give them the same name with the pencil.

Choose a PIN on every PC. On a PC without one, a child could choose it.

**Grown-ups > Stop play on all PCs** pauses or ends play on every linked PC whose game is open, after a clock of two
minutes, or lets everybody go on. You type the PIN once. A PC with another PIN asks for its own, and a PC
without a PIN follows. This PC only takes part if you click it.

## Today's minutes on your phone

With a NAS that is always on, a page on your phone shows what each child played today, also when all PCs are off. Setting it up takes about ten minutes,
once: [nas/README.md](nas/README.md). Without it, nothing changes.

## 4. Manage the kids' islands from your own PC

![The page to pause or end play](docs/guide/manage-stop-en.png)

**The idea:** the islands stay on the children's PC. Your PC only asks that PC to do something, over
your home network and never over the internet. That PC checks its own PIN every time. So nobody can do anything
with your PC alone, and there is never a second copy that gets out of step.

### Once, for each PC of the children

1. **On the child's PC:** on "who is playing" click **Grown-ups**, type the PIN, then click
   **Let a parent's PC manage this one**. It shows a six-digit code. If Windows asks about the
   firewall, tick **Private networks** only.
2. **On your PC:** **Grown-ups**, your PIN, **Manage another PC**. Click the badge of the child's PC and
   type the code.

### Every time after that

On your PC: **Grown-ups > Manage another PC**, then the badge. The game must be running on the child's PC, but
it does not matter which page is open there. **Every action asks for the PIN of the child's PC.**

| Page | What it does |
| --- | --- |
| Linked PCs | Lets a new PC in with a code, or removes one. A removed PC needs a new code to come back. |
| Deleted islands | Brings an island back within 30 days. With six islands already, you choose one that goes to the bin instead. |
| Copy an island | Saves a copy on your PC as a zip file. The children can go on playing. |
| Stop play | **Pause** or **End**, after a clock of two minutes that the children see and hear. The island is saved first. |

**Pause or End?** After *End* the game closes, and a child can start it again. After *Pause* the island
sleeps until you wake it up, from your PC or with the PIN on that PC, also when somebody starts the game again.
For example, for dinner: *Pause*, and afterwards *Go on playing*.

The copies are in `%APPDATA%\KidsBlocks\from_other_pcs` on your PC. The game never deletes them. There is no page to
put one back yet. By hand: close the game, make a new folder in `%APPDATA%\KidsBlocks\worlds` on the PC that
should have it, and unzip the copy into it, so that `world.json` is directly inside.

## 5. Install it on the PCs, and update it

The game is one installer, `BlockIslandSetup-<version>.exe`.

**The first time, on each PC,** in the Windows account in which the child plays:

1. Copy the installer there and double-click it. Windows warns about an unknown app, because the file is not signed by a company:
   **More info > Run anyway**.
2. Choose the folder, or leave it. No administrator is needed. For **Let the PCs at home see each other**, Windows asks for one,
   because it allows the game in the firewall. Without it, Windows asks when an island is shared, as before.
3. Open the game from the picture on the desktop. An old `BlockIsland.exe` from a zip can be deleted.

Islands, players, points and links are not in that folder but in `%APPDATA%\KidsBlocks`. So they are there right away, also when you came from the zip, and stay
when you install a newer version, or remove the game. To move the game to another folder: remove it in the Windows settings (Apps), and run the installer again.

**After that, one PC is enough:**

![Giving a new version to the other PCs](docs/guide/versions-en.png)

1. Run the new installer on your PC and open the game.
2. **Grown-ups > Version > Give it to the other PCs**, and type the PIN.
3. The linked PCs copy it while the game is open on both, also while a child plays. They install it the next time the game starts there. Who does not want to wait
   clicks the blue arrow on "Who is playing?".

A PC only accepts an installer with the signature of this project, and only a newer one, from a PC it is linked with. How to make an installer: [docs/releases.md](docs/releases.md).

## 6. Tests

These checks run by themselves.

* **Unit tests** (162 tests: points, parent controls, encryption, blocks, the basket, race cars, challenges, the robot, undo, landscapes, weather, meshing, aiming, saving,
  backups, walking, collisions, players and shared play). In Godot's FileSystem panel (bottom left),
  double-click `tests/run_tests.tscn`, then press **F6** (Run Current Scene).
  A window says "All tests passed" in green, and the Output panel lists every
  test; the last line says how many failed.
* **Smoke test** (the full-size game without a window): builds an island,
  builds and removes 100 blocks, undoes, saves, reloads and checks the
  reloaded island is identical. From a terminal:
  `godot --headless --path game -- --smoke` and look for `SMOKE RESULT: PASS`.
* **Menu test**: goes through every menu page with mouse clicks, up to a seventh
  island, does a painting, a model and a robot puzzle, collects with the basket, and drives a lap and two races in a race car. `godot --headless --path game -s res://tests/menu_bot.gd -- --data=<empty folder>`
  and look for `MENU RESULT: PASS`.
* **Play-together test**: runs seven copies of the game that build on one island,
  with one on bad Wi-Fi, and checks that all islands end up identical.
  `python tools/play_together_test.py path\to\godot.exe` (about a minute).
* **Phone page test**: the program for the NAS alone, `python nas/test_block_island.py`, and together with the game, also while the NAS is off:
  `python tools/phone_test.py path/to/godot`
* **Parent test**: runs three copies (a child, a friend who visits, and a parent) and does all four actions
  over the network. `python tools/parent_test.py path\to\godot.exe`

* **Update test**: a new version travels between two copies of the game. Needs Linux and root: `sudo python tools/update_test.py path/to/godot`
* **Windows test**: installs, updates and removes the game on a real Windows computer of GitHub, see `tools/windows_update_test.py`.

All run automatically on GitHub for every push (see the Actions tab).

The hands-on checks for each milestone are in
[docs/acceptance-tests.md](docs/acceptance-tests.md).

## Project layout

```
game/
  challenges/ one small file for each challenge
  core/       pure game logic, no graphics: blocks, chunks, world, commands, terrain, aiming
  render/     block textures (painted in code), chunk meshes, world view
  player/     movement, collisions, controls
  net/        shared play: hosting, visiting, finding islands, pairing
  services/   saving, loading, backups, recycle bin, the list of players, the voice, translations
  ui/         on-screen picture bar, Undo button, loading screen, menu pages
  tests/      automated tests and the tiny test runner
  main.gd     starts everything and connects the parts
docs/         architecture notes and acceptance tests
```

## Licences and credits

All code and textures are original to this project. Textures are painted by
code in `game/render/texture_atlas.gd`, so there are no third-party image
files. See [CREDITS.md](CREDITS.md).
