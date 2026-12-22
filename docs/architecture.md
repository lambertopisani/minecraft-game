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
| Finding islands | The visitor asks the network on UDP 24681, the host answers | Windows lets an answer in without a rule, so only the host needs firewall permission. |
| Arriving | The whole island in one compressed message, then only changes | Simple, and always correct after a reconnect. |
| Positions | 15 a second, may get lost | A newer one is on its way; blocks use guaranteed, ordered delivery. |
| Undo | One list per player | Nobody can undo someone else's work. |
| Players' names and pictures | Each PC keeps the whole list; paired PCs swap lists when they meet, the later change wins, and each asks for the photos it lacks | A child finds their picture on any PC, without a server. Only sent after both PCs proved who they are. |
| Lost Wi-Fi | Noticed after 4 s, retried every 3 s for a minute; the host keeps the seat for 2 minutes | |

**Who may join.** Only PCs a grown-up paired. Pairing uses a six-digit code (one
PC, two minutes, five tries). Both PCs turn it into a long shared secret and
from then on prove they know it without sending it. The host also ignores
addresses outside home networks, checks every message, and limits how fast
each visitor can send.

**Known limit.** Messages are not encrypted yet. Someone already on the home
Wi-Fi who records the pairing itself could work out the secret from the short
code. Encryption (DTLS) is planned for Milestone 5.
