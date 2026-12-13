class_name QuestTracker
extends RefCounted
## Derives chapter one's current objective from the saved run state. Pure: the
## mini map and the world map ask it every frame, nothing here holds state.
##
## The order mirrors the story code: Astraea's intro sends Kai to Pell
## (main.gd sets `met_pell` after his first talk), Pell sends him to the bell
## shrine (`saint_rest_thunder`), then the stone shrine (`saint_rest_stone`),
## then the boss arena (`thornwarden_defeated` / `chapter_1_complete` are set in
## main.gd `_on_boss_ended`), after which "the road north opens".

const PELL_ID := "pell"
const THUNDER_SHRINE := "saint_rest_thunder"
const STONE_SHRINE := "saint_rest_stone"

# Positions are the ones main.gd spawns at (y is filled in by the caller).
const PELL_POS := Vector3(5, 0, 46)
const THUNDER_POS := Vector3(-22, 0, 30)
const STONE_POS := Vector3(30, 0, -128)
const ARENA_POS := Vector3(0, 0, -190)
const NORTH_ROAD_POS := Vector3(0, 0, -300)


static func current_objective(state: Dictionary) -> Dictionary:
	if state.is_empty():
		return {}
	var flags: Dictionary = state.get("flags", {}) if state.get("flags") is Dictionary else {}
	var shrines: Array = state.get("shrines", []) if state.get("shrines") is Array else []
	var defeated := bool(flags.get("thornwarden_defeated", false)) or bool(flags.get("chapter_1_complete", false))
	if defeated:
		return _obj("north_road", "Follow the road north", NORTH_ROAD_POS)
	var thunder := shrines.has(THUNDER_SHRINE)
	var stone := shrines.has(STONE_SHRINE)
	if not bool(flags.get("met_pell", false)) and not thunder and not stone:
		return _obj("talk_pell", "Talk to Pell", PELL_POS)
	if not thunder:
		return _obj("attune_thunder", "Attune the Shrine of the First Bell", THUNDER_POS)
	if not stone:
		return _obj("attune_stone", "Attune the Shrine of the Foundation", STONE_POS)
	return _obj("thornwarden", "Enter the arena and defeat the Thornwarden", ARENA_POS)


static func _obj(id: String, text: String, pos: Vector3) -> Dictionary:
	return {"id": id, "text": text, "pos": pos}
