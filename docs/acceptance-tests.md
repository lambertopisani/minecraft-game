# Acceptance tests

Each milestone is done only when every check below passes, including the
checks of all earlier milestones.

## Milestone 1: playable prototype

Automated (run on every push, and from the editor):

- [ ] Unit tests: open `tests/run_tests.tscn` in Godot and press F6; it shows "All tests passed".
- [ ] Smoke test: `SMOKE RESULT: PASS`.

By hand, on **both** laptops, using the exported `.exe`:

- [ ] **First start.** The loading screen appears, and the island is ready in
      under 10 seconds on the 2022 laptop and under 20 seconds on the 2016
      laptop. (Press F3 in game: the second line shows how long it took.)
- [ ] **Speed.** With F3 on, walk and fly around for 2 minutes. The 2022
      laptop stays at 60 fps or close; the 2016 laptop stays above 30 fps.
      *If the 2016 laptop is below 30, write down the number: we shrink the
      view distance before Milestone 2.*
- [ ] **Walking.** Walk, jump, climb a one-block step without pressing Space,
      fall into water and swim out, walk to the edge of the island and stop
      at the invisible wall.
- [ ] **Flying.** Press F, fly up and down, press F again and land.
- [ ] **Building.** Choose each of the 17 blocks once and place it. Build a
      small 3 x 3 house. Remove a few blocks. The see-through preview always
      shows where the block will go.
- [ ] **Help.** Press H: the picture of the keys appears and you stand still.
      Press H again: it closes and the mouse turns the view again. Press Esc,
      click the Help button, then close the picture with the red cross.
- [ ] **Undo.** Place 10 blocks, then press the Undo button 10 times: all 10
      are gone. Remove a block and undo: it comes back.
- [ ] **Safe by design.** Try to remove the bottom-most rock layer: nothing
      happens. Try to place a block where you are standing: nothing happens.
- [ ] **Saving.** Build something recognisable, close the window with the X,
      start the game again: the build is there and you start where you were.
- [ ] **Backups.** Open `%APPDATA%\KidsBlocks\backups`: there is a zip for
      each time the game was opened (at most 10).
- [ ] **Offline.** Turn Wi-Fi off and start the game: it works the same.
- [ ] **Kid test.** The 7 year old can play for 10 minutes with only a
      demonstration of the controls. Note what the 5 year old struggles with;
      that list drives Milestone 3.
