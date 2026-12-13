extends Node3D
## Central combat-effect budget and pooling service (autoload: VfxDirector).
##
## Common sparks use pooled GPUParticles3D nodes. Rings, pillars, bolts and
## telegraphs remain lightweight procedural geometry. Authored Effekseer
## effects are used when their compiled .efkefc resources exist; otherwise the
## procedural fallback keeps gameplay readable in headless tests and exports
## that do not include effect-authoring files.

const MAX_PARTICLE_POOL := 28
const MAX_ACTIVE_EFFECTS := 90
const EFFEKSEER_EFFECTS := {
	"thunderclap": "res://assets/effects/thunderclap.efkefc",
	"stonefall": "res://assets/effects/stonefall.efkefc",
	"outburst": "res://assets/effects/outburst.efkefc",
}

var _particle_pool: Array[GPUParticles3D] = []
var _active_effects := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "VfxDirector"


func active_count() -> int:
	return _active_effects


func miracle(effect_id: String, pos: Vector3, effect_scale: float = 1.0) -> bool:
	var path := String(EFFEKSEER_EFFECTS.get(effect_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return false
	if not ClassDB.class_exists("EffekseerEmitter3D"):
		return false
	if _active_effects >= MAX_ACTIVE_EFFECTS:
		return false
	var effect = load(path)
	if effect == null:
		return false
	var emitter := ClassDB.instantiate("EffekseerEmitter3D") as Node3D
	if emitter == null:
		return false
	add_child(emitter)
	emitter.global_position = pos
	emitter.scale = Vector3.ONE * maxf(effect_scale, 0.01)
	emitter.set("effect", effect)
	emitter.set("autoplay", false)
	emitter.set("autofree", true)
	_active_effects += 1
	emitter.tree_exited.connect(_on_transient_exited)
	if emitter.has_signal("finished"):
		emitter.connect("finished", _on_effekseer_finished.bind(emitter))
	if emitter.has_method("play"):
		emitter.call("play")
	return true


func sparks(pos: Vector3, color: Color, count: int = 12, speed: float = 7.0,
		size: float = 0.09, life: float = 0.45, direction: Vector3 = Vector3.UP,
		gravity_y: float = -5.0, spread: float = 180.0, collide: bool = false) -> void:
	var particles := _get_particle()
	if particles == null:
		return
	_active_effects += 1
	particles.global_position = pos
	particles.amount = maxi(count, 1)
	particles.lifetime = maxf(life, 0.05)
	particles.explosiveness = 0.92
	particles.randomness = 0.65
	particles.trail_enabled = true
	particles.trail_lifetime = clampf(life * 0.55, 0.10, 0.30)
	particles.collision_base_size = maxf(size * 0.7, 0.02)
	var pm := particles.process_material as ParticleProcessMaterial
	if pm == null:
		pm = ParticleProcessMaterial.new()
		particles.process_material = pm
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.16
	pm.direction = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	pm.spread = spread
	pm.flatness = 0.62
	pm.initial_velocity_min = speed * 0.45
	pm.initial_velocity_max = speed * 1.15
	pm.gravity = Vector3(0, gravity_y, 0)
	pm.damping_min = 1.0
	pm.damping_max = 3.0
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -720.0
	pm.angular_velocity_max = 720.0
	pm.radial_accel_min = 1.0
	pm.radial_accel_max = 3.5
	pm.particle_flag_align_y = true
	pm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID if collide else ParticleProcessMaterial.COLLISION_DISABLED
	pm.collision_bounce = 0.45
	pm.collision_friction = 0.25
	pm.scale_min = size * 3.2
	pm.scale_max = size * 5.5
	pm.color = color
	particles.material_override = MeshKit.mat(color, 2.4, 1.0, true)
	particles.restart()
	particles.emitting = true


func burst(pos: Vector3, color: Color, count: int = 18, speed: float = 8.0,
		size: float = 0.12, life: float = 0.7) -> void:
	sparks(pos, color, count, speed, size, life, Vector3.UP, -9.0, 180.0, true)


func ring(pos: Vector3, radius: float, color: Color, duration: float = 0.45,
		height: float = 0.06) -> Node3D:
	var root := _make_root()
	if root == null:
		return Node3D.new()
	root.global_position = pos + Vector3.UP * height
	var ring_mesh := MeshKit.torus(radius * 0.82, radius, color, Vector3.ZERO, 0.9, true)
	ring_mesh.scale = Vector3(0.15, 0.4, 0.15)
	root.add_child(ring_mesh)
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring_mesh, "scale", Vector3.ONE, duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tw.tween_property(ring_mesh, "transparency", 1.0, duration)
	tw.chain().tween_callback(root.queue_free)
	return root


func shockwave(pos: Vector3, radius: float, color: Color, duration: float = 0.5) -> void:
	var root := _make_root()
	if root == null:
		return
	root.global_position = pos + Vector3.UP * 0.12
	for i in 3:
		# Thin, see-through bands that race outward and fade, so the wave reads
		# as heat and dust rather than a solid hoop lying on the ground.
		var band := color.lerp(Color(1.0, 0.92, 0.8), 0.35 * float(i))
		var r := MeshKit.torus(radius * (0.66 + 0.16 * i), radius * (0.72 + 0.16 * i), band, Vector3.ZERO, 0.38 - 0.08 * i, true)
		r.scale = Vector3(0.2, 0.12, 0.2)
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(r)
		var tw := r.create_tween()
		tw.set_parallel(true)
		tw.tween_property(r, "scale", Vector3(1.0, 0.18, 1.0), duration + i * 0.06).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
		tw.tween_property(r, "transparency", 1.0, duration + i * 0.06)
	var dust_count := 8
	for i in dust_count:
		var dust := MeshKit.sphere(0.25, Color(0.85, 0.8, 0.7, 0.6), Vector3.ZERO, 5)
		root.add_child(dust)
		var a := TAU * float(i) / float(dust_count)
		var out := Vector3(cos(a), 0.1, sin(a)) * radius * randf_range(0.5, 1.0)
		var tw2 := dust.create_tween()
		tw2.set_parallel(true)
		tw2.tween_property(dust, "position", out, duration).set_ease(Tween.EASE_OUT)
		tw2.tween_property(dust, "scale", Vector3(2.4, 2.4, 2.4), duration)
		tw2.tween_property(dust, "transparency", 1.0, duration)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 5.0
	light.omni_range = radius * 1.6
	root.add_child(light)
	var lt := light.create_tween()
	lt.tween_property(light, "light_energy", 0.0, duration)
	burst(pos + Vector3.UP * 0.3, color, 18, radius * 1.15, 0.11, duration + 0.25)
	var cleanup := root.create_tween()
	cleanup.tween_interval(duration + 0.08)
	cleanup.tween_callback(root.queue_free)


func bolt(from: Vector3, to: Vector3, color: Color, width: float = 0.12, life: float = 0.35) -> void:
	var root := _make_root()
	if root == null:
		return
	root.global_position = from
	var dir := to - from
	if dir.length() < 0.01:
		root.queue_free()
		return
	var prev := Vector3.ZERO
	for i in 5:
		var t := float(i + 1) / 5.0
		var point := dir * t
		point.x += randf_range(-0.6, 0.6) * (1.0 - t) * 3.0
		point.z += randf_range(-0.6, 0.6) * (1.0 - t) * 3.0
		var seg := point - prev
		var mid := (point + prev) * 0.5
		var c := MeshKit.cyl(width, seg.length(), color, mid, 4, 3.0)
		root.add_child(c)
		c.global_position = from + mid
		c.look_at(from + mid + seg, Vector3.UP)
		c.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		var ct := c.create_tween()
		ct.tween_property(c, "transparency", 1.0, life)
		prev = point
	var cleanup := root.create_tween()
	cleanup.tween_interval(life + 0.05)
	cleanup.tween_callback(root.queue_free)


func pillar(pos: Vector3, color: Color, radius: float = 1.4, height: float = 16.0,
		duration: float = 0.55) -> void:
	var root := _make_root()
	if root == null:
		return
	root.global_position = pos
	var core := MeshKit.cyl(radius, height, color, Vector3(0, height * 0.5, 0), 8, 4.0)
	core.scale = Vector3(0.3, 0.01, 0.3)
	root.add_child(core)
	var tw := core.create_tween()
	tw.set_parallel(true)
	tw.tween_property(core, "scale", Vector3.ONE, 0.08).set_ease(Tween.EASE_OUT)
	tw.tween_property(core, "transparency", 1.0, duration).set_delay(duration * 0.35)
	for i in 6:
		var a := TAU * float(i) / 6.0
		bolt(root.global_position + Vector3(cos(a) * radius * 0.9, height, sin(a) * radius * 0.9),
			root.global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), color, 0.09, duration * 0.7)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 9.0
	light.omni_range = 18.0
	root.add_child(light)
	var lt := light.create_tween()
	lt.tween_property(light, "light_energy", 0.0, duration)
	sparks(pos, color, 16, 9.0, 0.12, duration * 0.8, Vector3.UP, -6.0, 180.0, true)
	sparks(pos + Vector3.UP * height * 0.72, color, 26, 7.0, 0.10, duration, Vector3.DOWN, -14.0, 32.0, true)
	var cleanup := root.create_tween()
	cleanup.tween_interval(duration + 0.1)
	cleanup.tween_callback(root.queue_free)


func heal(pos: Vector3, color: Color) -> void:
	sparks(pos + Vector3.UP * 0.35, color, 12, 2.2, 0.09, 0.8, Vector3.UP, 2.0, 28.0, false)
	ring(pos, 1.1, color, 0.55, 0.12)


func death_burst(pos: Vector3, color: Color) -> void:
	burst(pos + Vector3.UP * 0.8, color, 28, 7.5, 0.14, 0.9)
	ring(pos, 2.2, color, 0.6, 0.4)


func telegraph(pos: Vector3, shape: String, size: float, duration: float,
		color: Color = Color(1.0, 0.35, 0.15)) -> Node3D:
	var root := _make_root()
	if root == null:
		return Node3D.new()
	root.global_position = pos + Vector3.UP * 0.05
	var mi: MeshInstance3D
	if shape == "line":
		mi = MeshKit.box(Vector3(1.2, 0.06, size), color, Vector3(0, 0, -size * 0.5), 0.0)
	elif shape == "arc":
		mi = MeshKit.torus(size * 0.4, size, color, Vector3.ZERO, 0.34)
	else:
		return _circle_telegraph(root, size, duration, color)
	root.add_child(mi)
	root.set_meta("warn", mi)
	var tw := mi.create_tween()
	tw.tween_property(mi, "transparency", 0.0, duration * 0.35)
	tw.tween_property(mi, "transparency", 0.85, duration * 0.2)
	tw.tween_interval(maxf(duration * 0.45, 0.01))
	tw.tween_callback(root.queue_free)
	return root


## Circle warning drawn like light on the ground, not a solid slab: a glowing
## rim, a faint see-through fill and a second ring that closes in on the rim
## as the strike lands.
func _circle_telegraph(root: Node3D, size: float, duration: float, color: Color) -> Node3D:
	var rim := MeshKit.torus(maxf(size - 0.28, 0.05), size, color, Vector3.ZERO, 0.9, true)
	rim.scale = Vector3(1, 0.08, 1)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(rim)
	var fill := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = size
	disc.bottom_radius = size
	disc.height = 0.02
	disc.radial_segments = 32
	disc.rings = 1
	fill.mesh = disc
	var fm := MeshKit.mat(color, 0.0, 0.16, true)
	fm.no_depth_test = false
	fill.material_override = fm
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fill)
	var inner := MeshKit.torus(maxf(size * 0.08 - 0.2, 0.02), size * 0.08, color, Vector3.ZERO, 0.75, true)
	inner.scale = Vector3(1, 0.08, 1)
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inner)
	root.set_meta("warn", rim)
	var grow := inner.create_tween()
	grow.tween_property(inner, "scale", Vector3(12.0, 0.08, 12.0), maxf(duration * 0.9, 0.01)) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var tw := root.create_tween()
	tw.tween_interval(maxf(duration * 0.9, 0.01))
	tw.tween_property(rim, "transparency", 1.0, duration * 0.1)
	tw.parallel().tween_property(fill, "transparency", 1.0, duration * 0.1)
	tw.parallel().tween_property(inner, "transparency", 1.0, duration * 0.1)
	tw.tween_callback(root.queue_free)
	return root


func flash(pos: Vector3, color: Color, energy: float = 4.0, light_range: float = 10.0,
		duration: float = 0.25) -> void:
	var root := _make_root()
	if root == null:
		return
	root.global_position = pos
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.shadow_enabled = false
	root.add_child(light)
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_callback(root.queue_free)


const MAX_SMOLDERS := 10
var _smolders: Array[GPUParticles3D] = []


## Smoke column + embers, budgeted: the oldest smolder makes room.
func smolder(pos: Vector3, radius: float = 1.0, life: float = 20.0) -> void:
	_smolders = _smolders.filter(func(p: GPUParticles3D) -> bool: return is_instance_valid(p))
	if _smolders.size() >= MAX_SMOLDERS:
		var oldest: GPUParticles3D = _smolders.pop_front()
		oldest.queue_free()
	var smoke := GPUParticles3D.new()
	smoke.amount = 26
	smoke.lifetime = 4.5
	smoke.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 22, 16))
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3.UP
	pm.spread = 14.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0.5, 0.35, 0.2)
	pm.damping_min = 0.2
	pm.damping_max = 0.6
	pm.scale_min = 1.2
	pm.scale_max = 2.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.6))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, Color(0.16, 0.14, 0.13, 0.55))
	grad.set_color(1, Color(0.35, 0.33, 0.31, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	smoke.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.albedo_texture = _soft_dot()
	quad.material = sm
	smoke.draw_pass_1 = quad
	add_child(smoke)
	smoke.global_position = pos
	_smolders.append(smoke)
	sparks(pos, Color(1.0, 0.5, 0.15), 10, 3.0, 0.06, 1.2, Vector3.UP, 1.5, 40.0, false)
	var tw := smoke.create_tween()
	tw.tween_interval(maxf(life - 4.5, 0.5))
	tw.tween_callback(func() -> void: smoke.emitting = false)
	tw.tween_interval(4.6)
	tw.tween_callback(smoke.queue_free)


var _dot_tex: ImageTexture


func _soft_dot() -> ImageTexture:
	if _dot_tex != null:
		return _dot_tex
	var n := 32
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_dot_tex = ImageTexture.create_from_image(img)
	return _dot_tex


func _make_root() -> Node3D:
	if _active_effects >= MAX_ACTIVE_EFFECTS:
		return null
	_active_effects += 1
	var root := Node3D.new()
	add_child(root)
	root.tree_exited.connect(_on_transient_exited)
	return root


func _on_transient_exited() -> void:
	_active_effects = maxi(_active_effects - 1, 0)


func _on_effekseer_finished(emitter: Node) -> void:
	if is_instance_valid(emitter):
		emitter.queue_free()


func _get_particle() -> GPUParticles3D:
	for particles in _particle_pool:
		if is_instance_valid(particles) and not particles.emitting:
			return particles
	if _particle_pool.size() >= MAX_PARTICLE_POOL or _active_effects >= MAX_ACTIVE_EFFECTS:
		return null
	var particles := GPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.randomness = 0.65
	particles.visibility_aabb = AABB(Vector3(-9, -9, -9), Vector3(18, 18, 18))
	var box := BoxMesh.new()
	box.size = Vector3(0.035, 0.5, 0.035)
	particles.draw_pass_1 = box
	particles.process_material = ParticleProcessMaterial.new()
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.trail_enabled = true
	particles.trail_lifetime = 0.22
	add_child(particles)
	particles.finished.connect(_on_particle_finished.bind(particles))
	_particle_pool.append(particles)
	return particles


func _on_particle_finished(particles: GPUParticles3D) -> void:
	if is_instance_valid(particles):
		particles.emitting = false
	_active_effects = maxi(_active_effects - 1, 0)
