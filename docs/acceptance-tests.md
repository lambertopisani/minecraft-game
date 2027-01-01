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
- [ ] **Kid test.** The older child can play for 10 minutes with only a
      demonstration of the controls. Note what the younger child struggles with;
      that list drives Milestone 3.

## Milestone 2: playing together

Automated (run on every push):

- [ ] Unit tests and smoke test, as above.
- [ ] Play-together test: `PLAY TOGETHER RESULT: PASS`. Covers five players
      building at once, a sixth turned away, a new PC that is linked, 20 seconds without Wi-Fi, identical
      islands at the end, and going home when the host closes.

By hand, with the 2022 laptop as host and the same `.exe` on every PC:

- [ ] **Linking.** Follow "Play together" in the README. A PC that is not linked
      sees a lock on the island and cannot get in without a code.
- [ ] **Joining.** From pressing P to standing on the island takes under 15
      seconds, without typing an address.
- [ ] **Building together.** Three PCs build at the same time for 10 minutes. Then
      stand at the same spot on each: everything looks the same.
- [ ] **Speed.** With F3 on, the host and the 2016 laptop stay above 30 fps
      while three people play. Write the numbers down.
- [ ] **Pictures.** Press X, C, V, B and N: the others see each one above your head.
- [ ] **Names.** Each child types their own name and picks a face on one PC.
      Everybody sees the name above their character. Start the game on another
      linked PC while the game is open here: their picture is already there.
- [ ] **Photos.** Add a photo to one player (pencil, tick, camera, PIN). It appears
      on the other linked PCs without adding it again.
- [ ] **Undo.** Two players build; one presses Undo. Only their own block goes.
- [ ] **Lost Wi-Fi.** Turn a visitor's Wi-Fi off for 20 seconds and on again. The
      Wi-Fi picture appears, then the game continues in the same place.
- [ ] **Host closes.** Close the game on the host. Visitors return to their own
      islands, unchanged. Open the host again: everything built together is there.
- [ ] **Offline.** Unplug the router's internet cable (keep the Wi-Fi on):
      playing together still works.
- [ ] **Kid test.** After one demonstration, each child can visit and go home alone.

## Milestone 3: menus for children

Automated (run on every push):

- [ ] Unit tests, smoke test and play-together test, as above.
- [ ] Menu test: `MENU RESULT: PASS`. Clicks through every page: new players, six
      islands, a seventh, the hold-to-confirm, bringing an island back, and
      removing a player. It fails on a button smaller than 80 pixels.

By hand:

- [ ] **Old island.** The island from before this version is on the first page, with
      everything that was built.
- [ ] **Voice.** Starting the game, you hear "¿Quién va a jugar?". The yellow speaker
      repeats it. For a younger child, choosing a block says its name.
- [ ] **Language.** The Español button on "who is playing" changes the words and the voice to
      English and back, and the choice is still there after a restart.
- [ ] **Kid test.** The younger child starts the game, builds and stops (red button) without help.
- [ ] **Seventh island.** The younger child makes a 7th island and chooses which one goes,
      by pictures only. A quick click on the green tick deletes nothing.
- [ ] **Own place.** Two children take turns on one PC and island. Each goes on where they were.
- [ ] **A new PC.** On a PC where nobody has played, Link PC on the first page shows the
      players of the other PC once the code is typed, without adding anybody.
- [ ] **Visiting from the menu.** Start the game on a linked PC while the host plays: its
      picture is on the islands page, and one click goes there.
- [ ] **Leaving with visitors.** The host picks another island while somebody visits: the
      game asks first.
- [ ] **Removing a player.** Remove a test player on one PC. It disappears from a linked PC
      the next time they meet.
- [ ] **Speed.** On the 2016 laptop the islands page opens within a second, and F3 stays above 30.

## Milestone 4, first part: animals, day and night

Automated (run on every push):

- [ ] Unit tests cover animals (safe places, sleeping, following, steps and walls, saving) and the clock.
- [ ] Play-together test: five PCs see the same animals and time, and the heart of a petted animal.

By hand, with the new `.exe` on every PC (older versions cannot play with it):

- [ ] **Old island.** Everything that was built is still there, and there are animals now.
- [ ] **Petting.** The younger child finds an animal, pets it and brings it home without help.
- [ ] **Building near animals.** Holding the mouse button to build still works when one walks by.
- [ ] **Night.** Play for 12 minutes: it gets dark slowly, animals sleep, building is still easy to see,
      and nobody finds it scary. Five minutes later it is day.
- [ ] **Together.** Two PCs see the same animal in the same place. A visitor pets it and it follows the visitor.
- [ ] **Saving.** Close the game and open the island again: a moved animal is where it was left.
- [ ] **Speed.** On the 2016 laptop F3 stays above 30, by day and by night.

## Milestone 4, second part: challenges and the robot

Automated (run on every push):

- [ ] Unit tests read every challenge file, finish every model and painting, and solve every robot puzzle.
- [ ] Menu test: starts a model, sees all of it, paints, keeps a painting and solves a robot puzzle.
- [ ] Play-together test: five players share the plane (some build, some paint), two stand on the
      circles, a visitor paints a picture, and others see a visitor's robot.

By hand, with the new `.exe` on every PC (older versions cannot play with it):

- [ ] **Painting.** The younger child opens the star, picks a picture and paints it without help.
- [ ] **Model.** The older child builds the plane layer by layer, and finds the eye button.
- [ ] **Anything for anyone.** Each child opens one painting and one model.
- [ ] **Large models.** With the castle, the eye button shows all of it.
- [ ] **Colours.** With *Follow the leader* on, a wrong colour does not count and can be painted over.
- [ ] **Together.** On two PCs, one builds the plane and the other paints it. Both get the star.
- [ ] **Robot.** Each child solves one puzzle. Then the robot puts blocks on the island.
- [ ] **Speed.** On the 2016 laptop F3 stays above 30 with a painting and with the castle.

## Milestone 4, third part: landscapes and weather

Automated (run on every push):

- [ ] Unit tests build every landscape, let its animals live on it for two minutes, and check the order of the
      weather, saving it, and that rain stops at a roof. Meadows are still the same land as before.
- [ ] Menu test: makes an island of every landscape. Play-together test: it snows for everybody at once.

By hand, with the new `.exe` on every PC (older versions cannot play with it):

- [ ] **Window.** The game starts maximized, with the taskbar and the title bar visible.
- [ ] **Old island.** It looks as it did, with everything that was built.
- [ ] **Picking.** The younger child makes a snow island without help.
- [ ] **Weather.** Within about ten minutes on a meadow it rains, and then there is a rainbow opposite the sun. Inside a house it stays dry.
- [ ] **Together.** On two PCs the rain starts at the same time.
- [ ] **Speed.** On the 2016 laptop F3 stays above 30, maximized, on each landscape, while it rains or snows.

## Milestone 4, fourth part: race track, and just building

Automated (run on every push):

- [ ] Unit tests drive along the race track (closed, level, wide, nothing in the way), and finish every new model and painting.
- [ ] Menu test: makes both kinds of island. On the one just for building it stays day, no clouds come, and there are no animals.

By hand, with the new `.exe` on every PC (older versions cannot play with it):

- [ ] **Old island.** It looks as it did, with everything that was built.
- [ ] **Race track.** Walk once around the track, climb the grandstand, and take a block away and put it back with Undo.
- [ ] **Race car.** The older child builds the race car. The younger child paints the helmet, and their own team's car.
- [ ] **Together.** On two PCs, one builds the race car and the other paints it. Both get the star.
- [ ] **Just building.** After 12 minutes it is still day, with no rain and no animals. A visitor sees the same.
- [ ] **Speed.** On the 2016 laptop F3 stays above 30 at the start line of the race track, maximized.

## Race cars

Automated (run on every push):

- [ ] Unit tests: every car can drive a lap, and never steers by itself; the quickest wins a race, whoever is heard first; walls, steps, water and other cars never trap it.
- [ ] Menu test: gets into a car, drives a lap, a race for fun and a race with a winner, and gets out with the button.
- [ ] Play-together test: five players, two want the same car, one gets it. Four race, and everybody sees the same podium.

By hand, with the new `.exe` on every PC:

- [ ] **Old race track.** An island with a race track from before has six cars, and everything that was built.
- [ ] **Alone.** The younger child gets in, steers a lap and gets out without help.
- [ ] **Race for fun.** Two PCs, key 1. Both get a star, and nobody a place.
- [ ] **Race with a winner.** Two PCs, key 2. The lights turn green at the same time, and both see the same podium.
- [ ] **Speed.** On the 2016 laptop F3 stays above 30 while driving a whole lap, maximized.

## The basket: collecting things to build with

Automated (run on every push):

- [ ] Unit tests: what goes in and out of the basket, Undo, lost answers, saving, and flowers on every landscape.
- [ ] Menu test: picks a flower, builds until it is used up, opens a model, and goes back to all blocks.
- [ ] Play-together test: five players collect at once and see the same flowers.

By hand:

- [ ] **Old island.** With the basket white, everything is as before.
- [ ] **Collecting.** The younger child turns the basket on, picks a flower and builds with it without help.
- [ ] **Used up.** The child understands the picture that shows where to find more.
- [ ] **Two ways.** On one island, one child collects while the other has all blocks.
- [ ] **Going along.** Take away snow on a snow island, and place it on a meadow.
- [ ] **Speed.** On the 2016 laptop F3 stays above 30 while collecting.

## Milestone 5: parent controls and encryption

Automated (run on every push):

- [ ] Unit tests cover encryption (an impostor, a removed PC and a link from before encryption), the PIN,
      the recycle bin, copies, pausing and ending.
- [ ] Parent test: three copies of the game do all four actions over the network.
- [ ] Play-together test: seven copies play with encryption.

By hand, with the new `.exe` on every PC (older versions cannot play with it):

- [ ] **Old links.** PCs that were linked before still visit each other without a new code.
- [ ] **Link your PC** with a child's PC. Close and start both games: no code is needed again.
- [ ] **Wrong PIN.** An action with a wrong PIN does nothing.
- [ ] **Bring back.** Delete a test island on the child's PC and bring it back from yours.
- [ ] **Copy.** Copy an island while a child plays on it. The file is there, and the child noticed nothing.
- [ ] **Pause.** The children see and hear the clock, and the island sleeps after two minutes. Start the game again: it
      still sleeps. Wake it up from your PC. Everything built is there.
- [ ] **End.** The game closes on the child's PC, and everything built is there the next time.
- [ ] **Remove a PC.** It cannot visit any more. Link it again with a new code.
- [ ] **Speed.** On the 2016 laptop F3 stays above 30 while two PCs play, now that messages are encrypted.

## Points and cups

Automated (run on every push):

- [ ] Unit tests cover what everything is worth, the cups, repeating, the daily limit for playing, stars from before, two PCs
      that played apart, and a reset that reaches three PCs.
- [ ] Play-together test: five copies know the same points for everybody. Parent test: one child, then everybody, back to zero.

By hand, with the new `.exe` on every PC (older versions cannot play with it):

- [ ] **Old stars.** Children who had stars before start with the points for them.
- [ ] **Earning.** A child finishes a painting, sees "+10" or "+20" and understands the jewels on the cards.
- [ ] **A cup.** At 50 points the bronze cup appears, with a voice.
- [ ] **Two PCs.** Points from one laptop are there on the other, after a visit.
- [ ] **Back to zero.** From your PC, put one child back to zero. The other child keeps everything, and the old points do not come back
      after the next visit.
- [ ] **Speed.** On the 2016 laptop F3 stays above 30.

## Linking once and sharing with one button

Automated (the first on every push; the second needs Linux and root, see `tools/sharing_test.py`):

- [ ] Unit tests cover the family: one code links with every PC, a forged introduction gets nothing, a removed PC is removed
      everywhere, old links still work, colours are never the same twice.
- [ ] Sharing test: `SHARING RESULT: PASS`. Four PCs with their own network card find each other, two islands are shared at
      once, and a PC behind a firewall says that nobody can see it.

By hand, with the new `.exe` on every PC (older versions cannot play with it):

- [ ] **No new codes.** PCs that were linked before see each other's islands without a code.
- [ ] **One code.** Link a third PC with one of them. It sees the islands of both.
- [ ] **Share.** A child presses P and clicks Share island. No PIN. The others hear it and see the picture within a few seconds.
- [ ] **Two islands.** Two PCs share at the same time, and both pictures are there on a third.
- [ ] **Stop.** The same child clicks again. The picture disappears on the others.
- [ ] **Colours.** Each child picks one. A taken one cannot be clicked. On an island everybody looks different.
- [ ] **Public Wi-Fi.** Set the Wi-Fi of a test PC to Public and share there. After some seconds it says that the others cannot see the
      island. Set it back to Private.
- [ ] **Speed.** On the 2016 laptop F3 stays above 30 while two other PCs share.

## Settings, and stopping all PCs at once

Automatic: `test_settings.gd`, `test_play_time.gd`, `test_play_hours.gd`, `test_race_cars.gd`, the menu bot and `tools/sharing_test.py`.

- [ ] **Speed.** Choose "Very fast" on one PC. A few seconds later the cars on another PC are faster too, and a child can still stay on the road.
- [ ] **Laps and points.** One lap ends a race after one lap. With "The same for all", both children get 30 for a castle.
- [ ] **One child, one entry.** In a new Windows account, type the name of a child instead of linking, then link the PC. The page for the play time offers to make it one; afterwards every PC shows the child once, with the minutes of both.
- [ ] **Play time.** Give one child 15 minutes. After 13 a clock appears, after 15 the island sleeps for that child only. The same child has no time left on another linked PC, and a brother or sister can play.
- [ ] **Hours.** Give a child a time that ends in five minutes. The clock appears after three, and the island then says when they may play again. "All day" on another PC wakes it up within seconds.
- [ ] **More minutes.** Lock, PIN, 5. The clock appears after three minutes.
- [ ] **From further back.** On the 2016 laptop, Tab stays above 30 (F3). A child can build a wall that way, and knows what it is from far away.
- [ ] **All PCs.** "Pause in 2 minutes" shows the clock on every other PC, also for a visitor. "Go on playing" wakes them up.
- [ ] **Another PIN.** A PC with its own PIN says so, and follows after a click and its PIN.

## Installer and new versions

Automatic: `test_updates.gd`, `test_old_data.gd`, `tools/update_test.py` and, on Windows, `tools/windows_update_test.py`.

- [ ] **From the zip.** Install on a PC that played with the zip. The same islands, players and links are there.
- [ ] **Antivirus.** The installer runs, or say what the antivirus program does.
- [ ] **Together.** After installing on two PCs, both see each other's shared island.
- [ ] **Update.** Run a newer installer on one PC, give it to the others. A laptop has it after its next start, and nobody touched the laptop's Windows.
- [ ] **While playing.** On the 2016 laptop nothing stutters while the new version arrives (F3).
