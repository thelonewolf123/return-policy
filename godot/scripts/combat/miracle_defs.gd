class_name MiracleDefs
extends RefCounted
## Data-only Miracle definitions. Execution lives in Player/MiracleRunner paths
## so HUD, shrines, saves and tests all read the same costs and colours.

const MIRACLES := {
	"thunderclap": {"name": "Thunderclap", "cost": 30.0, "cd": 4.5, "color": Color(0.55, 0.82, 1.0), "desc": "A pillar of lightning."},
	"stonefall": {"name": "Stonefall", "cost": 25.0, "cd": 6.0, "color": Color(0.85, 0.75, 0.55), "desc": "Summon a wall of rock."},
	"outburst": {"name": "Outburst", "cost": 0.0, "cd": 1.2, "color": Color(1.0, 0.55, 0.25), "desc": "Spend all Fury in a shockwave."},
}


static func has(id: String) -> bool:
	return MIRACLES.has(id)


static func get_def(id: String) -> Dictionary:
	return MIRACLES.get(id, {})
