class_name CameraRig
extends Node3D
## Third-person orbit camera with lock-on, shake and FOV punches.

const MIN_PITCH := -1.15
const MAX_PITCH := 0.42
const FOLLOW_HEIGHT := 1.45
const FOLLOW_RATE := 16.0
const LOCK_RATE := 9.0
const BASE_LENGTH := 5.6
const FIGHT_LENGTH := 6.4

var target: Node3D = null
var lock_target: Node3D = null
var look_enabled := true
var yaw := 0.0
var pitch := -0.34

var spring: SpringArm3D
var camera: Camera3D

var _shake := 0.0
var _snapped := false
var _fov_kick := 0.0
var _base_fov := 62.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	spring = SpringArm3D.new()
	spring.name = "SpringArm"
	spring.spring_length = BASE_LENGTH
	spring.collision_mask = 1 | 8
	spring.margin = 0.1
	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	spring.shape = sphere
	add_child(spring)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = _base_fov
	camera.near = 0.05
	camera.far = 700.0
	camera.current = true
	spring.add_child(camera)

	rotation = Vector3(pitch, yaw, 0.0)
	Events.shake.connect(func(s: float) -> void: shake(s))


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and look_enabled:
		var motion := event as InputEventMouseMotion
		yaw -= motion.relative.x * Inputs.mouse_sensitivity
		pitch = clampf(pitch - motion.relative.y * Inputs.mouse_sensitivity, MIN_PITCH, MAX_PITCH)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and look_enabled:
			get_viewport().gui_release_focus()
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if look_enabled:
		var look := Inputs.stick_look(delta)
		yaw += look.x
		pitch = clampf(pitch - look.y, MIN_PITCH, MAX_PITCH)
		_auto_follow(delta)

	if lock_target != null and is_instance_valid(lock_target):
		var to_target := lock_target.global_position - global_position
		if to_target.length_squared() > 0.0001:
			var want_yaw := atan2(-to_target.x, -to_target.z)
			yaw = lerp_angle(yaw, want_yaw, 1.0 - exp(-LOCK_RATE * delta))
		var want_pitch := -0.26
		if lock_target.has_method("get_camera_height"):
			want_pitch = clampf(-0.16 - float(lock_target.call("get_camera_height")) * 0.04, -0.4, -0.1)
		pitch = lerpf(pitch, want_pitch, 1.0 - exp(-LOCK_RATE * delta))
	elif lock_target != null:
		lock_target = null
		Events.lock_target_changed.emit(null)

	if target != null and is_instance_valid(target):
		var want := target.global_position + Vector3(0.0, FOLLOW_HEIGHT, 0.0)
		if _snapped:
			global_position = global_position.lerp(want, 1.0 - exp(-FOLLOW_RATE * delta))
		else:
			global_position = want
			_snapped = true

	rotation = Vector3(pitch, yaw, 0.0)
	_apply_shake(delta)
	_update_fov(delta)


func _auto_follow(delta: float) -> void:
	if Inputs.mode != "gamepad" or lock_target != null:
		return
	if Inputs.is_looking() or target == null or not (target is CharacterBody3D):
		return
	var v := (target as CharacterBody3D).velocity
	var flat := Vector2(v.x, v.z)
	if flat.length() < 2.5:
		return
	var want := atan2(-v.x, -v.z)
	if absf(angle_difference(yaw, want)) > deg_to_rad(115.0):
		return
	yaw = lerp_angle(yaw, want, 1.0 - exp(-0.8 * delta))


func forward_flat() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()


func right_flat() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw)).normalized()


func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


func fov_punch(amount: float) -> void:
	_fov_kick = maxf(_fov_kick, amount)


func _apply_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake > 0.001:
		_shake = maxf(0.0, _shake - delta * 1.9)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake * 0.22
		camera.v_offset = randf_range(-1.0, 1.0) * _shake * 0.22
	else:
		_shake = 0.0
		camera.h_offset = move_toward(camera.h_offset, 0.0, delta * 2.0)
		camera.v_offset = move_toward(camera.v_offset, 0.0, delta * 2.0)


func _update_fov(delta: float) -> void:
	if _fov_kick > 0.01:
		_fov_kick = move_toward(_fov_kick, 0.0, delta * 14.0)
	elif _fov_kick < 0.0:
		_fov_kick = minf(0.0, _fov_kick + delta * 14.0)
	var target_fov := _base_fov + _fov_kick
	if lock_target != null and is_instance_valid(lock_target):
		target_fov -= 3.0
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-8.0 * delta))
	var want_len := FIGHT_LENGTH if lock_target != null else BASE_LENGTH
	spring.spring_length = lerpf(spring.spring_length, want_len, 1.0 - exp(-4.0 * delta))
