class_name BlackSun
extends Node3D
## Void Miracle: a black hole hung 22 m over the aim point, 25 m across.
##
## It grows in over a second, then for 4.5 s absorbs everything within 50 m
## (horizontal): enemies are dragged up into the core and die there (bosses
## resist and only drift), destructible props and trees are torn loose and
## fly in, ground chunks stream up, and the ground itself is carved into a
## wide persistent bowl in a few steps. Then it collapses and detonates.
##
## The node sits on the ground at the aim point; the sun hangs at HEIGHT.

const HEIGHT := 22.0
const RADIUS := 12.5
const PULL_RADIUS := 50.0
const GROW_TIME := 1.0
const HOLD_TIME := 4.5
const COLLAPSE_TIME := 0.6
const BOWL_DEPTH := 14.0
const BOWL_STEPS := 4
const CORE_KILL := 4.5
const BLAST_RADIUS := 22.0
const TICK := 0.5
const BOSS_TICK_DAMAGE := 90.0
const MAX_FLYERS := 70

## Kept for older callers.
const PULL_TIME := GROW_TIME + HOLD_TIME

const LENS_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.45, 0.3, 1.0, 1.0);
uniform float strength = 0.09;
uniform float fade = 1.0;
void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// Bend the background outward around the horizon: an Einstein-ring smear.
	vec2 off = NORMAL.xy * strength * pow(f, 0.6) * fade;
	vec3 bg = textureLod(screen_tex, SCREEN_UV + off, 1.5 * f).rgb;
	float dark = smoothstep(0.42, 0.78, f) * fade;
	vec3 col = mix(bg * (1.0 - 0.5 * f * fade), vec3(0.0), dark);
	float rim = pow(1.0 - f, 2.5);
	float photon = smoothstep(0.05, 0.0, abs(f - 0.5)) * fade;
	col += tint.rgb * rim * 1.2 * fade + vec3(1.0, 0.86, 0.7) * photon * 1.6;
	ALBEDO = col;
}
"""

const DISK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.45, 0.3, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float spin = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float band = smoothstep(0.40, 0.47, r) * smoothstep(1.0, 0.62, r);
	float swirl = 0.5 + 0.5 * sin(a * 5.0 - r * 22.0 + spin);
	swirl = mix(swirl, 0.5 + 0.5 * sin(a * 11.0 + r * 9.0 - spin * 1.7), 0.35);
	float hot = smoothstep(0.78, 0.44, r);
	vec3 col = mix(tint.rgb, vec3(1.0, 0.82, 0.62), hot * 0.85);
	float v = band * (0.35 + 0.65 * swirl) * intensity;
	ALBEDO = col * v * 2.6;
	ALPHA = clamp(v, 0.0, 1.0);
}
"""

const HALO_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.45, 0.3, 1.0, 1.0);
uniform float intensity = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0),
		vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, length(MODEL_MATRIX[2].xyz), 0), vec4(0, 0, 0, 1));
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float ring = smoothstep(0.06, 0.0, abs(r - 0.47));
	float glow = smoothstep(1.0, 0.45, r) * 0.35;
	vec3 col = mix(tint.rgb, vec3(1.0, 0.9, 0.78), ring);
	ALBEDO = col * (ring * 2.4 + glow) * intensity;
	ALPHA = clamp((ring + glow) * intensity, 0.0, 1.0);
}
"""

var damage := 320.0
var color := Color(0.38, 0.22, 0.8)
var source: Node = null

var ground_at := Vector3.ZERO
var _age := 0.0
var _tick := 0.0
var _shake := 0.0
var _chunk_timer := 0.0
var _hum_timer := 0.0
var _steps_done := 0
var _done := false
var _collapsing := false
var _sun: Node3D
var _lens_mat: ShaderMaterial
var _disk_mat: ShaderMaterial
var _halo_mat: ShaderMaterial
var _disk: MeshInstance3D
var _light: OmniLight3D
var _inflow: GPUParticles3D
var _flyers: Array[Dictionary] = []
var _sunlight: DirectionalLight3D = null
var _chunk_mesh: BoxMesh
var _chunk_mat: StandardMaterial3D


func setup(at: Vector3, dmg: float, c: Color, owner_node: Node) -> void:
	position = at
	ground_at = at
	damage = dmg
	color = c
	source = owner_node


func core_position() -> Vector3:
	return ground_at + Vector3.UP * HEIGHT


func _ready() -> void:
	add_to_group("black_sun")
	ground_at = global_position
	_sun = Node3D.new()
	_sun.position = Vector3(0, HEIGHT, 0)
	_sun.scale = Vector3.ONE * 0.02
	add_child(_sun)
	var horizon := MeshKit.sphere(RADIUS * 0.6, Color(0, 0, 0), Vector3.ZERO, 24, 0.0)
	horizon.material_override = MeshKit.mat(Color(0, 0, 0), 0.0, 1.0, true)
	_sun.add_child(horizon)
	var lens := MeshInstance3D.new()
	var lens_mesh := SphereMesh.new()
	lens_mesh.radius = RADIUS
	lens_mesh.height = RADIUS * 2.0
	lens_mesh.radial_segments = 32
	lens_mesh.rings = 16
	lens.mesh = lens_mesh
	_lens_mat = _shader_mat(LENS_SHADER, -1)
	lens.material_override = _lens_mat
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sun.add_child(lens)
	_disk = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(RADIUS * 3.6, RADIUS * 3.6)
	_disk.mesh = plane
	_disk_mat = _shader_mat(DISK_SHADER, 1)
	_disk.material_override = _disk_mat
	_disk.rotation = Vector3(0.32, 0.0, 0.12)
	_disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sun.add_child(_disk)
	var halo := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(RADIUS * 2.7, RADIUS * 2.7)
	halo.mesh = quad
	_halo_mat = _shader_mat(HALO_SHADER, 2)
	halo.material_override = _halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sun.add_child(halo)
	_light = OmniLight3D.new()
	_light.light_color = color.lerp(Color(1.0, 0.8, 0.6), 0.3)
	_light.light_energy = 0.0
	_light.omni_range = 70.0
	_light.position = Vector3(0, HEIGHT, 0)
	add_child(_light)
	_build_inflow()
	_chunk_mesh = BoxMesh.new()
	_chunk_mat = MeshKit.mat(Color("#6b6255"))
	for l in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		_sunlight = l as DirectionalLight3D
		break
	if _sunlight != null and not _sunlight.has_meta("_bs_energy"):
		_sunlight.set_meta("_bs_energy", _sunlight.light_energy)
	var tw := _sun.create_tween()
	tw.tween_property(_sun, "scale", Vector3.ONE, GROW_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	Audio.play("void", core_position(), 0.05)
	Audio.play("cast_big", core_position(), 0.05)
	Vfx.flash(core_position(), color, 12.0, 80.0, 0.6)
	Game.shake(0.8)


func _shader_mat(code: String, priority: int) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = priority
	m.set_shader_parameter("tint", color.lerp(Color(0.6, 0.45, 1.0), 0.3))
	return m


func _build_inflow() -> void:
	_inflow = GPUParticles3D.new()
	_inflow.amount = 220
	_inflow.lifetime = 2.2
	_inflow.visibility_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 70, 120))
	_inflow.position = Vector3(0, HEIGHT, 0)
	_inflow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = 42.0
	pm.direction = Vector3.ZERO
	pm.spread = 180.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3.ZERO
	pm.radial_accel_min = -34.0
	pm.radial_accel_max = -22.0
	pm.tangential_accel_min = 6.0
	pm.tangential_accel_max = 14.0
	pm.scale_min = 0.6
	pm.scale_max = 1.8
	pm.color = color.lerp(Color(1, 0.9, 0.8), 0.35)
	pm.particle_flag_align_y = true
	_inflow.process_material = pm
	var streak := BoxMesh.new()
	streak.size = Vector3(0.08, 1.4, 0.08)
	streak.material = MeshKit.mat(color.lerp(Color.WHITE, 0.4), 3.0, 0.8, true)
	_inflow.draw_pass_1 = streak
	_inflow.emitting = true
	add_child(_inflow)


func _process(delta: float) -> void:
	if _disk_mat != null:
		_disk_mat.set_shader_parameter("spin", _age * 2.6)
	if _disk != null:
		_disk.rotate_y(delta * 0.35)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	var grow := clampf(_age / GROW_TIME, 0.0, 1.0)
	var hold_t := _age - GROW_TIME
	var collapse_t := _age - GROW_TIME - HOLD_TIME
	var power := grow if collapse_t <= 0.0 else clampf(1.0 - collapse_t / COLLAPSE_TIME, 0.0, 1.0)
	_light.light_energy = (6.0 + 2.0 * sin(_age * 7.0)) * power
	_halo_mat.set_shader_parameter("intensity", power)
	_disk_mat.set_shader_parameter("intensity", power)
	_lens_mat.set_shader_parameter("fade", maxf(power, 0.05))
	if _sunlight != null and is_instance_valid(_sunlight):
		var base := float(_sunlight.get_meta("_bs_energy", 1.0))
		_sunlight.light_energy = base * lerpf(1.0, 0.4, power)
	_shake -= delta
	if _shake <= 0.0:
		_shake = 0.25
		Game.shake(0.22 + 0.25 * power)
	_hum_timer -= delta
	if hold_t > 0.0 and _hum_timer <= 0.0:
		_hum_timer = 2.4
		Audio.play("void", core_position(), 0.05)
	if hold_t >= 0.0 and collapse_t < 0.0:
		_absorb_tick(delta, hold_t)
	_update_flyers(delta)
	if collapse_t >= 0.0 and not _collapsing:
		_collapsing = true
		_inflow.emitting = false
		var tw := _sun.create_tween()
		tw.tween_property(_sun, "scale", Vector3.ONE * 0.05, COLLAPSE_TIME).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
		Audio.play("collapse", core_position(), 0.0)
	if collapse_t >= COLLAPSE_TIME:
		_detonate()


func _absorb_tick(delta: float, hold_t: float) -> void:
	var core := core_position()
	var flat := Vector2(ground_at.x, ground_at.z)
	var ground := get_tree().get_first_node_in_group("ground_damage")
	# Progressive bowl + ring-by-ring tearing of props and trees, centre first.
	var want_steps := mini(BOWL_STEPS, int(floor(hold_t / (HOLD_TIME / float(BOWL_STEPS)) + 0.35)) + 1)
	while _steps_done < want_steps:
		var k := _steps_done
		_steps_done += 1
		if ground != null and ground.has_method("bowl"):
			ground.call("bowl", ground_at, PULL_RADIUS, BOWL_DEPTH / float(BOWL_STEPS), false)
			if _steps_done == BOWL_STEPS:
				ground.call("record_bowl", ground_at, PULL_RADIUS, BOWL_DEPTH)
		if ground != null and ground.has_method("absorb_ring"):
			var r0 := PULL_RADIUS * float(k) / float(BOWL_STEPS)
			var r1 := PULL_RADIUS * float(k + 1) / float(BOWL_STEPS)
			var pieces: Array = ground.call("absorb_ring", ground_at, r0, r1)
			for piece in pieces:
				_add_flyer(piece as Node3D, 1.0)
		Game.shake(0.9)
		Audio.play("crumble", ground_at, 0.1)
	# Ground chunks rip up and stream into the core.
	_chunk_timer -= delta
	while _chunk_timer <= 0.0:
		_chunk_timer += 0.06
		_spawn_ground_chunk(ground)
	_tick -= delta
	var do_tick := _tick <= 0.0
	if do_tick:
		_tick = TICK
	for node in get_tree().get_nodes_in_group("enemies"):
		if not SpellHit.is_alive(node):
			continue
		var e := node as Node3D
		var d := Vector2(e.global_position.x, e.global_position.z).distance_to(flat)
		if d > PULL_RADIUS:
			continue
		var closeness := 1.0 - d / PULL_RADIUS
		if node is Thornwarden or node.is_in_group("boss"):
			# Too heavy to lift: it drifts toward the centre and takes a beating.
			var to := Vector3(ground_at.x - e.global_position.x, 0.0, ground_at.z - e.global_position.z)
			if to.length() > 2.0:
				e.global_position += to.normalized() * (0.6 + 1.4 * closeness) * delta
			if do_tick:
				e.call("take_hit", BOSS_TICK_DAMAGE, core, false, 0.0)
			continue
		if node.has_method("absorb"):
			node.call("absorb", core, 0.6 + closeness)
		elif node.has_method("pull"):
			node.call("pull", ground_at, 1.0)
		if do_tick:
			e.call("take_hit", damage * 0.05 * (0.5 + closeness), core, false, 0.0)
			SpellHit.mark(e, 1, source)
		if SpellHit.is_alive(e) and e.global_position.distance_to(core) < CORE_KILL + SpellHit.hit_radius_of(e):
			# Swallowed: nothing comes back out.
			e.call("take_hit", 99999.0, core, true, 0.0)
			Vfx.burst(self, e.global_position, color.lerp(Color.WHITE, 0.5), 16, 6.0, 0.1, 0.5)
			var tw := e.create_tween()
			tw.tween_property(e, "scale", Vector3.ONE * 0.05, 0.4)


func _spawn_ground_chunk(ground: Node) -> void:
	if _flyers.size() >= MAX_FLYERS:
		return
	var a := randf() * TAU
	var r := sqrt(randf()) * PULL_RADIUS
	var at := ground_at + Vector3(cos(a) * r, 0.0, sin(a) * r)
	if ground != null and ground.has_method("ground_height"):
		at.y = float(ground.call("ground_height", at))
	var chunk := MeshInstance3D.new()
	chunk.mesh = _chunk_mesh
	chunk.material_override = _chunk_mat
	var s := randf_range(0.3, 1.4) * (1.0 - r / PULL_RADIUS * 0.5)
	chunk.scale = Vector3(s, s * randf_range(0.5, 1.0), s * randf_range(0.6, 1.2))
	add_child(chunk)
	chunk.global_position = at + Vector3.UP * 0.2
	_add_flyer(chunk, 0.0)
	if randf() < 0.25:
		Vfx.sparks(self, at, Color(0.55, 0.5, 0.42), 6, 4.0, 0.12, 0.6)


func _add_flyer(node: Node3D, delay: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != self:
		var xf := node.global_transform
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		add_child(node)
		node.global_transform = xf
	_flyers.append({"node": node, "vel": Vector3.UP * randf_range(2.0, 6.0),
		"spin": Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2)),
		"delay": delay * randf_range(0.0, 0.6), "s0": node.scale})


func _update_flyers(delta: float) -> void:
	var core := core_position()
	var keep: Array[Dictionary] = []
	for f in _flyers:
		var node: Node3D = f["node"]
		if not is_instance_valid(node):
			continue
		f["delay"] = float(f["delay"]) - delta
		if float(f["delay"]) > 0.0:
			node.position.y += delta * 0.6
			keep.append(f)
			continue
		var to := core - node.global_position
		var dist := to.length()
		var vel: Vector3 = f["vel"]
		var pull := clampf(900.0 / maxf(dist * dist, 1.0), 6.0, 60.0)
		vel += to / maxf(dist, 0.01) * pull * delta
		# A bit of swirl, like matter falling into a disk.
		vel += to.cross(Vector3.UP).normalized() * 4.0 * delta
		vel *= 1.0 - 0.6 * delta
		f["vel"] = vel
		node.global_position += vel * delta
		node.rotation += (f["spin"] as Vector3) * delta
		if dist < RADIUS * 0.75:
			var k := clampf(dist / (RADIUS * 0.75), 0.0, 1.0)
			node.scale = (f["s0"] as Vector3) * maxf(k, 0.02)
		if dist < 2.0:
			node.queue_free()
			continue
		keep.append(f)
	_flyers = keep


func _detonate() -> void:
	_done = true
	var at := ground_at
	var ground := get_tree().get_first_node_in_group("ground_damage")
	if _steps_done < BOWL_STEPS and ground != null and ground.has_method("bowl"):
		# Cut short: finish the remaining carving in one go and record it.
		ground.call("bowl", ground_at, PULL_RADIUS,
			BOWL_DEPTH * float(BOWL_STEPS - _steps_done) / float(BOWL_STEPS), false)
		ground.call("record_bowl", ground_at, PULL_RADIUS, BOWL_DEPTH)
	if ground != null and ground.has_method("ground_height"):
		at.y = float(ground.call("ground_height", at))
	SpellHit.area(get_tree(), at, BLAST_RADIUS, damage, core_position(), 3.0, 2, source, false)
	Vfx.shockwave(self, at, 30.0, color, 0.9)
	Vfx.burst(self, core_position(), color.lerp(Color.WHITE, 0.4), 40, 18.0, 0.18, 0.9)
	Vfx.pillar(self, at, color, 3.0, HEIGHT + 6.0, 0.6)
	Vfx.flash(core_position(), Color(0.85, 0.75, 1.0), 18.0, 120.0, 0.8)
	Audio.play("explosion", at, 0.0)
	Game.shake(1.6)
	Game.hit_stop(0.08)
	_restore_sunlight()
	for f in _flyers:
		if is_instance_valid(f["node"]):
			(f["node"] as Node).queue_free()
	_flyers.clear()
	queue_free()


func _restore_sunlight() -> void:
	if _sunlight != null and is_instance_valid(_sunlight) and _sunlight.has_meta("_bs_energy"):
		_sunlight.light_energy = float(_sunlight.get_meta("_bs_energy"))
		_sunlight.remove_meta("_bs_energy")


func _exit_tree() -> void:
	_restore_sunlight()
