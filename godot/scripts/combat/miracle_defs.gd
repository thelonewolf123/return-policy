class_name MiracleDefs
extends RefCounted
## Data-only spell definitions. Execution lives in Player and the small
## combat nodes beside it, so HUD, shrines, saves and tests all read the same
## costs and colours.
##
## Magic-fighter rework: Miracles cost Mana (fast regen) instead of Fury, and
## Kai starts the game owning all four. Fury now charges Ascension instead.

## Kai's own arcane hue. Miracles keep their god's hue; nothing else is violet.
const ARCANE := Color(0.72, 0.5, 1.0)

const MIRACLES := {
	"thunderclap": {"name": "Thunderclap", "cost": 30.0, "cd": 3.0, "damage": 110.0,
		"color": Color(0.55, 0.82, 1.0), "desc": "A pillar of lightning on your target."},
	"stonefall": {"name": "Stonefall", "cost": 25.0, "cd": 5.0, "damage": 55.0,
		"color": Color(0.85, 0.75, 0.55), "desc": "A wall of rock that blocks shots and launches."},
	"black_sun": {"name": "Black Sun", "cost": 40.0, "cd": 8.0, "damage": 140.0,
		"color": Color(0.38, 0.22, 0.8), "desc": "A singularity that drags enemies in, then detonates."},
	"meteor": {"name": "Meteor", "cost": 55.0, "cd": 11.0, "damage": 240.0,
		"color": Color(1.0, 0.55, 0.82), "desc": "A delayed, enormous impact. Mind the shadow."},
	"outburst": {"name": "Outburst", "cost": 0.0, "cd": 1.2, "damage": 0.0,
		"color": Color(1.0, 0.55, 0.25), "desc": "The shockwave that opens Ascension."},
}

## The kit Kai is handed on arrival. The goddess misfiled his paperwork.
const STARTING_KIT := ["thunderclap", "stonefall", "black_sun", "meteor"]

## Basic spell-fighting numbers, shared by Player, tests and the HUD.
const BOLT_DAMAGE := 16.0
const BOLT_SPEED := 34.0
const BOLT_MANA := 5.0
const BLAST_MIN_DAMAGE := 45.0
const BLAST_MAX_DAMAGE := 150.0
const BLAST_MANA := 20.0
const BLAST_CHARGE_TIME := 0.9
const MARKS_TO_RUPTURE := 5
const RUPTURE_DAMAGE := 60.0
const EMPOWER_MULT := 1.5


static func has(id: String) -> bool:
	return MIRACLES.has(id)


static func get_def(id: String) -> Dictionary:
	return MIRACLES.get(id, {})
