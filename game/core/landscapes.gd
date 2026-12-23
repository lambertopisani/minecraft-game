class_name Landscapes
extends RefCounted
## Registry of the kinds of islands a child can choose from. How the land is shaped
## is in core/terrain_gen.gd.
##
## animals: how many of each kind live there. Every landscape that is not calm has six kinds, among
## them rabbits and ducks, because the challenges with animals count on that.
## ground: the blocks animals are put on.
## weather: what falls from the clouds, and how often clouds bring it (0 to 1).
## calm: an island only to build on. No animals, always a clear day.

const MEADOW := "meadow"
const BEACH := "beach"
const SNOW := "snow"
const DESERT := "desert"
const RACE_TRACK := "race_track"
const PLAIN := "plain"

## In the order of the page where a child picks one.
const ALL: Array[String] = [MEADOW, BEACH, SNOW, DESERT, RACE_TRACK, PLAIN]

const DEFS := {
	MEADOW: {
		"name": "Meadow", "say": "Let's make a green island!",
		"animals": {Animals.SHEEP: 4, Animals.COW: 3, Animals.PIG: 3, Animals.CHICKEN: 5, Animals.RABBIT: 5, Animals.DUCK: 4},
		"ground": [Blocks.GRASS],
		"weather": {"falls": Weather.RAIN, "often": 0.7},
	},
	BEACH: {
		"name": "Beach", "say": "Let's make a beach island!",
		"animals": {Animals.TURTLE: 6, Animals.CRAB: 7, Animals.PIG: 2, Animals.CHICKEN: 3, Animals.RABBIT: 2, Animals.DUCK: 4},
		"ground": [Blocks.SAND, Blocks.GRASS],
		"weather": {"falls": Weather.RAIN, "often": 0.5},
	},
	SNOW: {
		"name": "Snow", "say": "Let's make a snow island!",
		"animals": {Animals.PENGUIN: 8, Animals.FOX: 5, Animals.SHEEP: 3, Animals.COW: 2, Animals.RABBIT: 4, Animals.DUCK: 2},
		"ground": [Blocks.SNOW],
		"weather": {"falls": Weather.SNOW, "often": 0.8},
	},
	DESERT: {
		"name": "Desert", "say": "Let's make a desert island!",
		"animals": {Animals.CAMEL: 6, Animals.LIZARD: 8, Animals.SHEEP: 2, Animals.CHICKEN: 2, Animals.RABBIT: 3, Animals.DUCK: 3},
		"ground": [Blocks.SAND, Blocks.GRASS],
		"weather": {"falls": Weather.RAIN, "often": 0.25},
	},
	RACE_TRACK: {
		"name": "Race track", "say": "Let's make a race track island!",
		"animals": {Animals.RABBIT: 4, Animals.DUCK: 4, Animals.SHEEP: 3, Animals.COW: 2, Animals.CHICKEN: 3, Animals.FOX: 2},
		"ground": [Blocks.GRASS],
		"weather": {"falls": Weather.RAIN, "often": 0.4},
	},
	PLAIN: {
		"name": "Just building", "say": "Let's make an island just for building!",
		"animals": {},
		"ground": [Blocks.GRASS],
		"weather": {"falls": Weather.RAIN, "often": 0.0},
		"calm": true,
	},
}


## The landscape of a saved island. Islands from before there was a choice are meadows.
static func of(meta: Dictionary) -> String:
	var name = meta.get("landscape")
	return name if name is String and DEFS.has(name) else MEADOW


static func is_calm(landscape: String) -> bool:
	return DEFS[landscape].get("calm", false)
