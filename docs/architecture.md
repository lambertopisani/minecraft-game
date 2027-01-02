# Architecture (short version)

**One rule:** every change to the world is a small *command*
(`{"type": "place", "pos": ..., "block": ...}`) that goes through
`core/commands.gd`. The command code checks the rules, changes the world,
and records the change for Undo. Single-player is "hosting with nobody else
connected", so shared play sends the same requests over the home network
instead of adding a second path.

```
Input (player.gd, hud.gd)
   |  place / remove requests
   v
WorldCommands (core/commands.gd) -- rules, undo
   |  set_block
   v
VoxelWorld (core/world.gd) -- 16 x 16 chunks of 16 x 64 x 16 blocks
   |  block_changed signal            \  dirty chunks
   v                                   v
WorldView (render/world_view.gd)     SaveService (services/save_service.gd)
re-meshes only the changed chunk     writes only changed chunks, every minute
```

**Why a finite island:** 256 x 256 blocks is huge at a child's walking speed,
can't get anyone lost, saves in about 1 MB, and keeps network sync simple.

**Why no physics engine for the player:** the body is a box that is moved one
axis at a time against the block grid (`player/player.gd`). It is simple,
predictable, testable without a window, and cheap on the 2016 laptop.

**Why textures are painted in code:** fully original art with no files to
manage; a new block is one entry in `core/blocks.gd`.

**Why the Compatibility renderer:** it uses OpenGL 3.3, which the 2016
laptop's graphics chip handles well. Faces get fixed brightness (top bright,
bottom dark) instead of real-time lighting, which costs almost nothing.

## Shared play

```
 Visitor PC                                   Host PC (owns the island)
 ----------                                   -------------------------
 player.gd: "place red here"
   |                                          NetHost: paired? near enough?
 NetGuest  ---- place / remove / undo ---->     not too many at once?
                                                |
                                              WorldCommands: same rules as
                                              the host's own player
                                                |
 VoxelWorld.set_block  <---- blocks --------  block_changed, sent to everyone
   |
 WorldView redraws that chunk
```

**Why the visitor waits for the host's answer** instead of drawing the block at
once: at home the answer takes a few hundredths of a second, and this way two
PCs can never show different islands.

| What | How | Why |
| --- | --- | --- |
| Game connection | ENet on UDP 24680, IPv4 only | One fixed port keeps the firewall rule narrow. Home routers hide IPv4 addresses, while IPv6 ones can be reachable from outside. |
| Finding PCs | Every linked PC asks the network on UDP 24681 now and then, the others answer: sharing or not, and a number that changes with the island's picture | Windows lets an answer in without a rule, so only a PC that shares needs firewall permission. |
| Pictures of islands | Fetched over the encrypted connection when the number changes, 256 x 144 | Only linked PCs see what an island looks like and who is there. |
| Can they see me? | A PC that shares asks the others to *knock*: to send it something it did not wait for. It finds others but hears no knock: a firewall blocks it | Otherwise it looks fine on the PC that is the problem. |
| Arriving | The whole island in one compressed message, then only changes | Simple, and always correct after a reconnect. |
| Positions | 15 a second, may get lost | A newer one is on its way; blocks use guaranteed, ordered delivery. |
| Undo | One list per player | Nobody can undo someone else's work. |
| Players' names and pictures | Each PC keeps the whole list; paired PCs swap lists when they meet, the later change wins, and each asks for the photos it lacks | A child finds their picture on any PC, without a server. Only sent after both PCs proved who they are. |
| Colours | Part of the player. If two PCs gave the same one away while apart, whoever picked first keeps it and the other gets a free one, worked out the same way on every PC | Nobody has to ask a server, and no two players on an island look alike. |
| Lost Wi-Fi | Noticed after 4 s, retried every 3 s for a minute; the host keeps the seat for 2 minutes | |

**Without an island.** A linked PC that shares nothing still answers, with a `NetHost` that has no world (the
"doorman" in `services/sharing.gd`). So a PC can be linked and the lists compared at any time.

**Who may join: the family.** A grown-up lets a PC in once, with a six-digit code (one PC, two minutes, five tries). The PC that shows the
code signs an *introduction* of the new one, and introductions spread from PC to PC (`net/family.gd`):

```
 kids' PC ---- linked ---- your PC ---- code ---- dad's PC (new)
                              |
              signs "dad's PC belongs to us, this is its key"
                              |
 kids' PC <--- next time they meet ---            the kids' PC checks your signature,
                                                  so dad's PC needs no code there
```

Each PC has its own key pair. It accepts an introduction only if a PC it already trusts signed it, so nobody can bring himself in.
Removing a PC is signed and spreads the same way; the later of the two counts. The host also ignores
addresses outside home networks, checks every message, and limits how fast
each visitor can send.

**Encryption.** Everything after "is anybody there?" is encrypted with DTLS, the UDP version of what
web shops use. There is no company that signs certificates here, so each PC makes its own (`together.json`):

```
First time                                      Every time after that
Visitor connects, gets the certificate          Visitor accepts only the certificate it knows
Both prove they know the code *and*      -->    Visitor signs with its key, for this
the same certificate                            connection only
```

A PC in the middle would have another certificate, so its proof does not fit. PCs that were linked in an older version
prove it with their old shared secret once, and are in the family from then on, without a new code.

**What remains.** The search for PCs (badge, number of players, sharing or not, version) is not encrypted. While a
code is on the screen, somebody who is on the home Wi-Fi *and* gets between the two PCs could try to work out the six
digits; that is why a code lasts two minutes. Listening alone is not enough. Links from
before encryption are as safe as the day they were made: remove and link again to be sure.

## Parent controls

```
 Parent's PC                                    Child's PC (keeps the islands)
 -----------                                    ------------------------------
 ui/parent_pages.gd: "pause", PIN
   |
 ParentLink  ------ do: action + PIN ------>  ParentHost: linked parent?
   (UDP 24682, encrypted)                       |
                                              ParentDesk: PIN right? then do it
                                                |-- SaveService (bin, copies)
                                                |-- PairingStore (linked PCs)
                                                `-- countdown, saving, freezing
   <------------ did: result ---------------
```

| What | How | Why |
| --- | --- | --- |
| Own connection | UDP 24682, search on 24683, apart from the game | A parent can pause play while no island is open, and does not take one of the five seats. |
| Listening | Only when a parent's PC is linked, or its code is on the screen | A PC nobody manages opens nothing. |
| The PIN | Of the child's PC, checked there for every action. Five wrong tries, then half a minute rest | A child at the parent's PC cannot do anything, and the parent's PC never stores the PIN. |
| "This PC" | The same `ParentDesk` without the network | One set of rules. |
| Pause | Kept in `together.json`; changes from visitors are ignored while frozen | Starting the game again does not get around it. |
| Bringing back a seventh island | Swaps it with one the parent chooses | Never more than six, and nothing is lost. |
| Copies | A zip in `from_other_pcs`, opened and checked before "saved" is said | A damaged backup is worse than none. |

## Animals, day and night

```
 Host PC                                             Visitor PC
 DayClock + AnimalHerd (15 steps a second)
   |  state(): 6 numbers per animal
   +--> AnimalField draws them     ---- nature ----> AnimalField draws them
   |                               <---- pet -------  click on an animal
   +--> heart                      ---- petted ----> heart, for everybody
```

| What | How | Why |
| --- | --- | --- |
| Who decides | Only the PC that owns the island moves animals and time | The same rule as for blocks, so all PCs see the same. |
| Night | One colour multiplied into the materials of blocks, animals and players (`DaySky.tint`) | Blocks have no real lighting. This costs nothing on the 2016 laptop, and night is never too dark. |
| Drawing | A body part is one small mesh, shared by all animals of a kind; one material for all | A few draw calls per animal, none beyond 90 blocks. |
| Saving | `animals` and `time` in `world.json` | Old islands without them get animals the first time they are opened. |
| A new kind | One entry in `core/animals.gd`, one in `LOOKS` in `render/animal_view.gd`, its Spanish name and a recording | Tests find what is missing. |

## Landscapes and weather

```
child picks a picture --> Landscapes.DEFS[...] --> TerrainGen   the land and its plants
                                              --> AnimalHerd   who lives there
                                              --> Weather      what falls from the clouds
```

| What | How | Why |
| --- | --- | --- |
| Landscape | A name in `world.json`; without one it is a meadow | Old islands need no conversion, and their blocks are never made again. |
| A meadow | A test compares it with the land of earlier versions | The same seed keeps giving the same island. |
| Weather | The PC that owns the island picks the kind and sends one number with the animals. Each PC fades clouds, rain and rainbow by itself | Everybody sees the same, for four bytes. |
| Rain and snow | One mesh of 1600 drops, moved by the graphics card (`rain.gdshader`) | Next to no work for the processor of the 2016 laptop. |
| Roofs | A picture with the height of every column (`RainMap`), read chunk by chunk while clouds gather | It must not rain inside a child's house. |
| Six kinds of animals, with rabbits and ducks, on every island that is not calm | Checked by a test | "Pet all six kinds" and "take the rabbit home" work there. On a calm island they are not shown. |

**Race track.** `core/race_track.gd` lays the road, the pit lane, the garages, the grandstand and the lights with normal
blocks when the island is made. `RaceTrack.line()` is the middle of the road in driving order; a test drives along it and
checks that it is closed, level, nine blocks wide and free. Animals stay off the road on a stroll.

**Race cars.**

```
keys --> Driving --> RaceCar (one car: speed, steering, bumps, laps) --> CarView, camera behind it
            |
            v
        RaceCars (who sits in which car, and where) --- host: "cars" ---> RaceCars of every visitor
            ^------------------------ visitor: "ride", "car" ---------------------------'

races: visitor "race", "finish" --> Race (host) --> "race", "places" to everybody
```

| Topic | Choice | Why |
| --- | --- | --- |
| Who gets a car | The PC that owns the island | Two children can click the same car at once. |
| Where a car is | The PC of the driver, 15 times a second | It reacts at once to the keys, also on slow Wi-Fi. |
| Movement | A box against the blocks, one axis at a time, like the player | No physics engine, so nothing can tip over or fly away. |
| Steering | Only the child. The tests have an `Autopilot` | Every child should have the whole experience of driving. |
| Races | `core/race.gd` on the PC that owns the island: who takes part, who finished. `player/racing.gd` on every PC: lights and clock | One list of places, the same podium everywhere. |
| Who was quickest | Each PC measures from its own green light, and the host waits half a second for a quicker time | Slow Wi-Fi delays the start of a child as much as the finish, so it is fair. |
| Laps | The start line counts after at least 7 of 8 parts of the track, in either direction | No warnings and no wrong way. |
| Getting out | Space brakes first | Children press Space to jump, so by accident it only slows down. |
| Saving | Nothing. Cars start in the pit lane | An island from before needs no change. |

**Calm.** `"calm": true` in `core/landscapes.gd` stops the clock at noon and keeps clouds away. Visitors need nothing extra,
because the PC that owns the island tells them the time and the weather anyway.

**To add a landscape:** one entry in `core/landscapes.gd` (name, sentence, animals, ground, weather), its shape and
plants in `SHAPES` in `core/terrain_gen.gd` (and its ground in `_fill_chunks`), a picture from
`tests/landscape_shots.gd` named in `ui/island_pages.gd`, the Spanish texts and the recordings. The page is
full with six, so a seventh needs smaller pictures. Tests find what is missing.

## Challenges and the robot

```
challenges/*.json --> Challenges --> ChallengeRun --> marks on the island, card on the screen
                                          ^
                     every block that changes, wherever it came from
```

| Topic | Choice | Why |
| --- | --- | --- |
| Content | One JSON file per challenge, checked when it is read | More figures without code. See [challenges.md](challenges.md). |
| Blocks | Painting, filling in and the robot all go through `WorldCommands` | The same rules, Undo and network as a normal click. |
| Whose challenge | Each player has their own, on their own PC, saved with the island. Only one that is *together* is shared, by the host | A child can paint while the other builds. |
| Stars and points | In the player's profile, see "Points and cups" | Children swap laptops. |
| Fits the screen | The player is put where all of it is in view, on the side without trees; `G` uses a second camera that backs away by the size of the model. Without a challenge, `BuiltThings` guesses what is being built: the nearest group of blocks that do not grow by themselves | Large models are the fun ones. |
| Robot puzzles | A small board above the land, only on that PC (`RobotMat`) | Nothing on the island changes, and no hill is in the way. |
| Robot on the island | The same cards, on the real blocks (`RobotIsland`). Others see where it is | |

## Points and cups

```
challenge done, race finished,          Rewards (this PC, this child) --> "+20", perhaps a cup
ten minutes played              -->        |
                                        ProfileService: earned {challenge: points}, more {PC: points}, round
                                           ^
                     linked PCs: the highest number of each counts <--> the other PCs
                     back to zero (parent, PIN): a later round wins over everything before
```

| Topic | Choice | Why |
| --- | --- | --- |
| What gives points | `core/points.gd`: challenges 10, 20 or 30 by level and half when done again (once a day), a race 10 and 5 more for winning against others, 10 minutes of play 10, at most 30 a day | Effort counts most. Playing longer, or repeating the shortest challenge, does not. |
| Losing points | Never, only by a grown-up | Nobody fails. |
| Adding up | A number per challenge and per PC, not one total | With one total, two PCs that played apart would lose points or count them twice. |
| Back to zero | Starts a new round (a time). A PC with an older round takes over the new one | Without it, the other laptop would bring the old points back. |
| Known limit | Points earned on a PC after a reset it has not heard of yet are lost when it does | It cannot tell them from the old ones, because clocks of PCs differ. |
| Cups | Bronze 50, silver 150, gold 300, then another gold one every 300 | Pictures, for a child who does not read yet. |

## The basket

```
click on a flower ----------------------------+
"take away" / "place" --> owner of the island |
                             | block_changed  v
                             +----------> Basket (this PC, this child) --> numbers in the bar
```

| Topic | Choice | Why |
| --- | --- | --- |
| Who counts | Only the PC of the child (`player/collecting.gd`). No message changed, so the network version did not either | Siblings on one island can play differently, and the basket works on visits. |
| When | A block leaves the basket when it is asked for and returns if it never appears. Things go in once they are gone from the island | A visitor waits for the host's answer, and the Wi-Fi may drop. |
| Flowers | Not blocks. Their places follow from the owner's PC id and the land (`core/finds.gd`) | Existing islands do not change, nothing is saved, and everybody sees the same ones. |
| Picking | A picked flower disappears only for who picked it | No quarrels about flowers. |
| Known limit | If two children take away the same block at the same moment, both may get it | Only the owner could decide that, and it harms nobody. |

A new block can be collected by taking it away. If it is not found in nature, add it to `Finds.KINDS`; for the
picture of where it comes from, see `FROM` in `ui/basket_view.gd`.

## Menus and islands

```
Who is playing?  -->  Pick an island  -->  Playing
(ProfileService)      (SaveService)        (one island open at a time)
      ^                 |        ^            |
      |                 |        +--- palm ---+
      +---- my face ----+            tree
                        +--> an island on another PC (NetGuest)
```

`main.gd` decides what happens; `ui/together_panel.gd` and `ui/island_pages.gd`
only draw pages and report clicks.

| What | How | Why |
| --- | --- | --- |
| The page over a running game | The island stays open behind it until another one is picked | Looking at the menu does not send visitors home. |
| Pictures of islands | Drawn once when the island is left, from behind the place last built on | All islands look alike from far away; children recognise what they built. |
| Deleting | The folder moves to `recycle_bin` in one step | It is always whole in one place or the other, even after a power cut. |
| Own place for each player | `world.json` holds a position and block per player | Two children can share an island on one PC without losing their spot. |
| Removed players | Their id is remembered and sent like a change | Otherwise the next paired PC would bring them back. |
| Language | `Words.t("English text")` looks up the Spanish | One short list to edit; a test finds what is missing. |
| Voice | Recordings in `game/voices` | The voice of Windows was silent in Spanish on a real PC. Recordings are 0.6 MB, need no setup and sound the same everywhere. |

## Looking from further back

`Player` keeps one camera. With Tab it glides 8 blocks back and 1.6 up, parallel to where the child looks, and stops in front of the first
block. With less than 1.5 blocks of room it stays in the eyes. The line through the aiming dot starts beside the head
(`Player.aim_from`) and not at the camera, so the reach is the same and nothing behind the child can be hit. `main.gd` shows the child's own `Avatar` then.

## Settings and orders for all PCs

```
Settings page --> GameSettings (rules) --> ProfileService (saved) --> list of players --> linked PCs
"All PCs" page --> Sharing.send_order --> family link: ["order", action, PIN] --> ParentDesk.order there
```

| Question | Choice | Why |
|---|---|---|
| Where settings live | In the list of players that linked PCs already swap, each with the time of the choice; the later one wins | No second way to synchronize. |
| When they arrive | A change makes this PC visit every PC it sees at once (`Sharing.spread`), and removing a PC does so too | Nobody needs to open a page there. |
| Who may stop play | A linked PC, with the PIN of the PC that stops. Only pause, end and go on; everything else needs a parent's PC | One click for all, without more power for a child's PC. |
| A PC without a PIN | Does it | The PIN was asked for on the sending PC. |
| Play time | `PlayTime` per player: seconds per PC for today, the highest number per PC counts. Sent every two minutes, when it is up, when the child changes or does nothing for a minute; the page for grown-ups fetches it | Adding up over PCs, in any order, without counting twice. |
| Hours | `PlayHours` per player: a week of times in minutes after midnight, and "open until" and "closed until" in UTC seconds. Strongest first: open, closed, week. Two stamps, one for the week and one for those two; the later choice wins. `ParentDesk.time_left` takes what ends first, minutes or hours | A decision for today ends by itself, without anybody cleaning up. Another device, such as a phone page, can send the same six values without knowing the time zone of the PC. |
| Another day or more minutes | `at_least(seconds)` on both, counted from now. It never takes time away | One button for "the minutes are used up" and "the hours are over". |
| A limit from another PC | The child's PC adds what is missing to a whole warning (`ParentDesk._warn_before_a_new_limit`) | The other PC may not know the latest minutes. |
| The same child twice | `ProfileService.join`: the one with more points stays, the other is removed, and the removal says who stays | No other message, so older versions still understand it: they only see a removed player. |
| Time is up | Only the child on this PC stops; the island goes on for visitors | It is a limit per child, not per island. |
| Speed | `RaceCar.pace` multiplies speed, gas and brakes, and the steering by its root | A lap by the test driver stays on the road at each speed. |
| Network version | 14 | The list of players has the hours. |

## The phone page

```
game open:  PhoneLink --- POST /report, every 5 s, signed ---> nas/block_island.py ---> GET / --- phone
                      <-- answer, signed --------------------   keeps the last word of every PC
```

| Question | Choice | Why |
|---|---|---|
| Who begins | Always the PC, and only while the game is open. No service, no Windows task | A PC that was off needs no special care, and nothing on the PC has to listen. The answer is the place for what a phone will choose later. |
| What is sent | All players with `PlayTime.to_array()` and `PlayHours.to_array()`, who is playing, and removed players | The NAS joins them by the same rules as a linked PC: highest seconds per PC, later stamp for a choice. So reports may come twice, late, or from a PC that knows less. |
| Seconds not in the list yet | Added to the report only (`ParentDesk.uncounted`) | The phone follows within seconds, without more writing on the PC. |
| Who may report | Every report and every answer has an HMAC with a key that all PCs of the family share. A PC gets it once for a code of six digits on the page | A child's browser cannot make up minutes, and later nothing but the NAS can send a choice to a PC. |
| How the other PCs get the key | In the settings of the game (`GameSettings.phone`), over the encrypted family link. Older versions skip it | One PC is linked by hand. The network version stays 14. |
| Where the NAS is | An address that a grown-up types; `PhoneLink` refuses what is not in the home network | Searching with UDP does not get into a Docker container. |
| HTTP without encryption | Yes, for now | Phones warn about certificates that are made at home. Reading along needs access to the Wi-Fi; changing needs the key. |
| Closed or open | No report for 20 seconds: closed since the last one | A PC that loses power cannot say goodbye. |
| Which day it is | The clock of the NAS with the time zone of the PC | A container does not know the time zone. A PC with a wrong clock is named on the page. |
| Versions | Every report has `v` and `build`. Both sides skip what they do not know, and never expect something new | PCs and NAS are updated on different days. |
| Its data | One JSON file in a Docker volume, written at most once a minute, with the one before kept | Not in a shared folder that a child's PC can open; a new program finds it again. |

## New versions

```
dad's PC                                            child's PC
installer --> game, installer kept next to it       "anything newer than 1?"  every 10 s, UDP 24681
Grown-ups + PIN: give it                 ---------> "2, on port 24684"
                                         <--------- fetch, over TLS, a little per frame
                                                    signature right? keep it in KidsBlocks/update
                                                    next start: run it, it swaps the program, the game opens
```

| Question | Choice | Why |
|---|---|---|
| What travels | The whole installer, 35 MB | One file for the first time and for updates, and a running program cannot replace itself on Windows. |
| Who may give a version | A linked PC, after a grown-up said so there with the PIN. A PC that got it may pass it on | One click for the family. |
| What is trusted | Only the RSA signature behind the installer (`Updates.read_build`), checked when it arrives and again before it runs. The version is part of what is signed and must be newer | Not even a linked PC can make another one run something else, or go back to an old version. |
| Where the secret key is | Not in the repository, see [releases.md](releases.md) | The repository can be public. |
| Between different versions | The question, the answer and the download never change, and do not depend on `NetProtocol.VERSION` | An old game has to understand a newer one just here. |
| TCP | Only in `net/updates.gd`, only with addresses of the home network; a test checks it | Large files are what TCP is good at. |
| Per Windows account | Installed in `%LOCALAPPDATA%`, without an administrator | A child's account can update itself. |
| If it does not install | The program is swapped as the last step, so the old one still works. After two tries it stays with that one, and says so on the page on both PCs | An antivirus program must not lock a child out. |
| Old islands | `tests/old_data` has the saved folder of older versions, and a test opens them | Nobody is there to help when an update arrives by itself. |
