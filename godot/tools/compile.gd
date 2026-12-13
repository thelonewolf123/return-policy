extends Node
## Headless compile check: every script under res://scripts and res://tools
## must load and instantiate.

func _ready() -> void:
	var bad := 0
	for f in _walk("res://scripts") + _walk("res://tools"):
		var s = load(f)
		if s == null or (s is GDScript and not s.can_instantiate()):
			print("FAIL ", f)
			bad += 1
	print("COMPILE done, failures: ", bad)
	get_tree().quit(1 if bad > 0 else 0)


func _walk(dir: String) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out += _walk(dir + "/" + d)
	return out
