class_name Animals
extends RefCounted
## Registry of the animals. What they look like is in render/animal_view.gd.
##
## half: half the width of the body. speed: blocks per second when strolling.
## swims: at home in the water; ducks also start there. How many of each live on an
## island is in core/landscapes.gd.

const SHEEP := 0
const COW := 1
const PIG := 2
const CHICKEN := 3
const RABBIT := 4
const DUCK := 5
const TURTLE := 6
const CRAB := 7
const PENGUIN := 8
const FOX := 9
const CAMEL := 10
const LIZARD := 11

const KINDS: Array[Dictionary] = [
	{"name": "Sheep", "half": 0.42, "height": 1.15, "speed": 1.1, "swims": false},
	{"name": "Cow", "half": 0.48, "height": 1.35, "speed": 0.9, "swims": false},
	{"name": "Pig", "half": 0.4, "height": 0.95, "speed": 1.1, "swims": false},
	{"name": "Chicken", "half": 0.25, "height": 0.85, "speed": 1.3, "swims": false},
	{"name": "Rabbit", "half": 0.25, "height": 0.8, "speed": 2.0, "swims": false},
	{"name": "Duck", "half": 0.25, "height": 0.75, "speed": 1.1, "swims": true, "in_water": true},
	{"name": "Turtle", "half": 0.42, "height": 0.7, "speed": 0.6, "swims": true},
	{"name": "Crab", "half": 0.32, "height": 0.55, "speed": 1.4, "swims": true},
	{"name": "Penguin", "half": 0.28, "height": 1.05, "speed": 0.9, "swims": true},
	{"name": "Fox", "half": 0.32, "height": 0.95, "speed": 1.7, "swims": false},
	{"name": "Camel", "half": 0.48, "height": 1.9, "speed": 1.0, "swims": false},
	{"name": "Lizard", "half": 0.28, "height": 0.45, "speed": 1.8, "swims": false},
]


static func display_name(kind: int) -> String:
	return KINDS[kind]["name"]
