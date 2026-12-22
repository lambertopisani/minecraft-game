# Architecture (short version)

**One rule:** every change to the world is a small *command*
(`{"type": "place", "pos": ..., "block": ...}`) that goes through
`core/commands.gd`. The command code checks the rules, changes the world,
and records the change for Undo. Single-player is "hosting with nobody else
connected", so Milestone 2 sends the same commands over the home network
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
