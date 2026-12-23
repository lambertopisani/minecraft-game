# Challenges: how they work and how to add one

**The idea:** a challenge is one small file in `game/challenges/`. The game finds the
file, draws its picture and checks when it is done. A new challenge therefore needs no
code: copy a file, change it, start the game.

```
game/challenges/build_boat.json
        |
   Challenges       reads and checks every file, sorts them onto three pages
        |
   ChallengeRun     one child doing it: where it is, what is done, what comes next
        |
   ChallengeMarks (see-through blocks)   ChallengeTracker (picture and count)
```

Nothing has a clock or a wrong ending. Finishing gives a star and points (see "Level"). A challenge only looks at what is on the
island, so taking blocks away again is fine.

## Example: a small flag

`game/challenges/build_flag.json`:

```json
{
  "age": ["little", "big"],
  "order": 14,
  "level": { "little": 2, "big": 1 },
  "area": "engineering",
  "say": { "en": "Build a flag!", "es": "¡Haz una bandera!" },
  "goal": {
    "type": "build",
    "colours": { "S": "stone", "R": "red" },
    "layers": [["S.."], ["S.."], ["SRR"], ["SRR"]]
  }
}
```

`layers` goes from the ground up. A layer is a list of rows, the back row first, and every
letter is a block. A dot is empty. The picture on the card is drawn from this too.

| Field | Meaning |
| --- | --- |
| `age` | `little`, `big` or both. Paintings and models are always shown to everybody. |
| `order` | The place on its page, lowest first. |
| `level` | How difficult it is, 1 to 3: a number, or one for `little` and one for `big`. See below. |
| `area` | `maths`, `science`, `engineering`, `programming`, `creativity` or `together`. |
| `say` | What the voice says, in both languages. |
| `together` | `true` if it is for two or more players. |
| `goal` | What to do, see below. |

## Kinds of goal

| `type` | Other fields | Example |
| --- | --- | --- |
| `paint` | `colours` and `picture` (rows of letters, at most 12 by 12), or `canvas` for an empty one; `own_colours: true` if any colour is right for everybody | `paint_heart` |
| `build` | `colours`, `layers`; `paint: true` if one builds and another paints | `build_plane`, `plane_together` |
| `place` | `blocks`: how many of each | `three_red` |
| `pattern` | `row`, `times` | `red_yellow_row` |
| `tower` | `height` | `tower_five` |
| `bridge` | `length`, over water | `small_bridge` |
| `fence` | `inside`: two numbers | `garden_fence` |
| `pet` | `kinds`: how many kinds of animals | `pet_three` |
| `bring` | `animal`, to the flower | `rabbit_home` |
| `plates` | `count`: players who stand on circles at the same time | `two_circles` |
| `robot` | `map`, `facing`, `cards`, perhaps `slots`; also `solution` (and `loop`, `times`) for the test | `robot_loop` |

In a robot `map`, `R` is the robot, `F` the flower, `#` a rock, a number is how many blocks
have to stand there, and a dot is floor.

## Colours: free, or follow the leader

This is a setting of each player (lock on "who is playing"). With **free colours**, any block
counts in a model and any paint in a painting. With **follow the leader**, the colour has to
be the one that is shown. `plane_together` always asks for the colours shown, because
otherwise nobody could tell which blocks were painted already.

## Level: what it is worth

The first time gives 10 points per level, again gives half of that, once a day.

| Level | Models | Paintings | Others, for example |
| --- | --- | --- | --- |
| 1 | up to 45 blocks (older child: 75) | up to 55 squares (older child: all) | three red blocks |
| 2 | up to 110 blocks (older child: all larger ones) | larger ones | a fence, a robot with a loop |
| 3 | larger ones | | the robot puzzles that need some thinking |

Points reward effort, so the younger child never gets less than the older one for the same thing.
Changing a level later does not change points that were earned before.

## After adding one

1. Run the unit tests. They say what is wrong with a file, and which recording is missing.
2. Record the sentence: `tools/voices/make_voices.py`.
