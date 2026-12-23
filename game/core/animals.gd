class_name Animals
extends RefCounted
## Registry of the animals. What they look like is in render/animal_view.gd.
##
## half: half the width of the body. speed: blocks per second when strolling.
## count: how many live on a new island.

const SHEEP := 0
const COW := 1
const PIG := 2
const CHICKEN := 3
const RABBIT := 4
const DUCK := 5

const KINDS: Array[Dictionary] = [
	{"name": "Sheep", "half": 0.42, "height": 1.15, "speed": 1.1, "swims": false, "count": 4},
	{"name": "Cow", "half": 0.48, "height": 1.35, "speed": 0.9, "swims": false, "count": 3},
	{"name": "Pig", "half": 0.4, "height": 0.95, "speed": 1.1, "swims": false, "count": 3},
	{"name": "Chicken", "half": 0.25, "height": 0.85, "speed": 1.3, "swims": false, "count": 5},
	{"name": "Rabbit", "half": 0.25, "height": 0.8, "speed": 2.0, "swims": false, "count": 5},
	{"name": "Duck", "half": 0.25, "height": 0.75, "speed": 1.1, "swims": true, "count": 4},
]


static func display_name(kind: int) -> String:
	return KINDS[kind]["name"]
