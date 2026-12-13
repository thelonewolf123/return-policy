class_name RibbonTrail
extends MeshInstance3D
## A glowing ribbon that follows a node (Kai's staff tip, a bolt). It keeps a
## short history of world positions and rebuilds a camera-facing strip each
## frame; alpha and width taper toward the tail. Stops drawing once the
## history drains after `emitting` turns off.

var target: Node3D = null
var color := MiracleDefs.ARCANE
var width := 0.16
## Seconds of history kept.
var length := 0.22
var emitting := true
## Free itself when the target is gone and the ribbon has drained.
var auto_free := false

var _points: Array[Vector3] = []
var _times: Array[float] = []
var _clock := 0.0
var _imesh: ImmediateMesh


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_imesh = ImmediateMesh.new()
	mesh = _imesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = false
	material_override = m
	extra_cull_margin = 64.0


func _process(delta: float) -> void:
	_clock += delta
	var alive := is_instance_valid(target) and target.is_inside_tree()
	if emitting and alive:
		var p := target.global_position
		if _points.is_empty() or _points[_points.size() - 1].distance_squared_to(p) > 0.0004:
			_points.append(p)
			_times.append(_clock)
		else:
			_times[_times.size() - 1] = _clock
	while not _times.is_empty() and _clock - _times[0] > length:
		_points.pop_front()
		_times.pop_front()
	_rebuild()
	if auto_free and not alive and _points.is_empty():
		queue_free()


func _rebuild() -> void:
	_imesh.clear_surfaces()
	if _points.size() < 2:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_position if cam != null else _points[_points.size() - 1] + Vector3(0, 2, 4)
	_imesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _points.size()
	for i in n:
		var p := _points[i]
		var nxt := _points[mini(i + 1, n - 1)]
		var prv := _points[maxi(i - 1, 0)]
		var tangent := (nxt - prv)
		if tangent.length_squared() < 0.000001:
			tangent = Vector3.UP
		var side := tangent.cross(eye - p).normalized() * width
		var t := float(i) / float(n - 1)
		var c := Color(color.r, color.g, color.b, t * t * 0.9)
		var hot := c.lerp(Color(1, 1, 1, c.a), t * 0.5)
		_imesh.surface_set_color(hot)
		_imesh.surface_add_vertex(p + side * t)
		_imesh.surface_set_color(hot)
		_imesh.surface_add_vertex(p - side * t)
	_imesh.surface_end()
