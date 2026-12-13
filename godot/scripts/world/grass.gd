class_name Grass
extends MultiMeshInstance3D
## Wind-animated grass that follows the player. One MultiMesh of shader blades
## lives in a square patch around the player; blades keep world positions and
## wrap to the far edge. Ground height and density come from a baked RG
## half-float texture, so the blades always agree with the terrain.

const PATCH := 112.0
const BLADE_SEGMENTS := 5
const BASE_WIDTH := 0.075
const SEED := 0x51A7

const SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

uniform vec2 center;
uniform vec3 player_pos;
uniform float patch;
uniform float half_size;
uniform float grid_step;
uniform float grid_size;
uniform sampler2D height_map : filter_linear, repeat_disable;

uniform vec3 base_color : source_color;
uniform vec3 tip_color : source_color;
uniform vec3 pal_a_low : source_color;
uniform vec3 pal_a_high : source_color;
uniform vec3 pal_b_low : source_color;
uniform vec3 pal_b_high : source_color;

varying float v_t;
varying float v_rand;
varying float v_variation;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	vec2 offset = MODEL_MATRIX[3].xz;
	vec2 world = center + mod(offset - center + patch * 0.5, patch) - patch * 0.5;

	vec2 hm_uv = ((world + vec2(half_size)) / grid_step + 0.5) / grid_size;
	vec4 hm = textureLod(height_map, hm_uv, 0.0);
	float ground_y = hm.r;
	float density = hm.g;

	float rand01 = INSTANCE_CUSTOM.x;
	float blade_height = INSTANCE_CUSTOM.y;
	float yaw = INSTANCE_CUSTOM.z;

	float edge_fade = 1.0 - smoothstep(40.0, 56.0, distance(world, center));
	float alive = step(rand01, density) * step(0.0001, edge_fade);

	vec2 to_blade = world - player_pos.xz;
	float player_dist = length(to_blade);
	vec2 push_dir = player_dist > 0.0001 ? to_blade / player_dist : vec2(0.0, 1.0);
	float push = 1.0 - smoothstep(0.0, 1.6, player_dist);
	push *= push;

	float c = cos(yaw);
	float s = sin(yaw);
	vec2 local_xz = vec2(c * VERTEX.x + s * VERTEX.z, -s * VERTEX.x + c * VERTEX.z);
	NORMAL = normalize(vec3(-s * 0.9, 0.45, c * 0.9));

	float t = UV.y;
	float blade_h = blade_height * density * edge_fade;

	float phase = TIME * 1.6 + world.x * 0.15 + world.y * 0.1;
	float gust = sin(phase) * 0.25 + sin(phase * 2.3 + rand01 * 6.2831) * 0.08;
	gust *= 0.75 + rand01 * 0.6;
	vec2 wind_dir = normalize(vec2(1.0, 0.35));
	vec2 sway = wind_dir * gust * (t * t) * blade_h;
	sway += push_dir * push * (t * t) * blade_h * 1.1;
	float squash = 1.0 - push * 0.55 * t;

	vec3 wp;
	wp.x = world.x + local_xz.x + sway.x;
	wp.z = world.y + local_xz.y + sway.y;
	wp.y = ground_y + 0.02 + t * blade_h * squash;

	vec3 hidden = vec3(world.x, ground_y, world.y);
	wp = mix(hidden, wp, alive);
	VERTEX = wp - MODEL_MATRIX[3].xyz;

	v_t = t;
	v_rand = rand01;
	v_variation = clamp(
		0.5 + 0.32 * sin(world.x * 0.021 + world.y * 0.017)
			+ 0.18 * hash11(rand01 * 91.7 + world.x * 0.37),
		0.0, 1.0
	);
}

void fragment() {
	float t = clamp(v_t, 0.0, 1.0);
	float sel = smoothstep(0.2, 0.85, v_variation);
	vec3 low = mix(pal_a_low, pal_b_low, sel);
	vec3 high = mix(pal_a_high, pal_b_high, sel);
	vec3 col = mix(low, high, smoothstep(0.05, 0.95, pow(t, 0.8)));
	col = mix(base_color, col, smoothstep(0.0, 0.3, t));
	col = mix(col, tip_color, smoothstep(0.55, 1.0, t) * (0.3 + 0.25 * v_rand));
	ALBEDO = col;
	ROUGHNESS = 0.78;
	SPECULAR = 0.25;
	BACKLIGHT = tip_color * 0.14 * t;
}
"""

var _material: ShaderMaterial
var _blade_mesh: ArrayMesh
var _rng := RandomNumberGenerator.new()
var _player: Node3D


func setup(region: SaintsRest, blade_count: int = 30000) -> void:
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("center", Vector2.ZERO)
	_material.set_shader_parameter("player_pos", Vector3(0.0, -1000.0, 0.0))
	_material.set_shader_parameter("patch", PATCH)
	_material.set_shader_parameter("half_size", region.half)
	_material.set_shader_parameter("grid_step", region.cell)
	_material.set_shader_parameter("grid_size", float(region.samples))
	_material.set_shader_parameter("height_map", region.height_texture())
	_material.set_shader_parameter("base_color", Color("#315f26"))
	_material.set_shader_parameter("tip_color", Color("#a8d46a"))
	_material.set_shader_parameter("pal_a_low", Color("#427a30"))
	_material.set_shader_parameter("pal_a_high", Color("#98c25c"))
	_material.set_shader_parameter("pal_b_low", Color("#356b2a"))
	_material.set_shader_parameter("pal_b_high", Color("#82b24e"))
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2000.0, -200.0, -2000.0), Vector3(4000.0, 600.0, 4000.0))

	if _blade_mesh == null:
		_blade_mesh = _make_blade_mesh()
	_build(blade_count)


func _build(count: int) -> void:
	var total := maxi(count, 0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _blade_mesh
	mm.instance_count = total
	_rng.seed = SEED
	var half_patch := PATCH * 0.5
	var buf := PackedFloat32Array()
	buf.resize(total * 16)
	for k in total:
		var o := k * 16
		buf[o] = 1.0
		buf[o + 3] = _rng.randf_range(-half_patch, half_patch)
		buf[o + 5] = 1.0
		buf[o + 10] = 1.0
		buf[o + 11] = _rng.randf_range(-half_patch, half_patch)
		buf[o + 12] = _rng.randf()
		buf[o + 13] = _rng.randf_range(0.20, 0.52)
		buf[o + 14] = _rng.randf_range(0.0, TAU)
	if total > 0:
		mm.buffer = buf
	multimesh = mm


func set_height_map(texture: ImageTexture) -> void:
	if _material != null:
		_material.set_shader_parameter("height_map", texture)


func _process(_delta: float) -> void:
	if _material == null:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player != null:
		var p := _player.global_position
		_material.set_shader_parameter("center", Vector2(roundf(p.x), roundf(p.z)))
		_material.set_shader_parameter("player_pos", p)
	else:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_material.set_shader_parameter("center", Vector2(roundf(cam.global_position.x), roundf(cam.global_position.z)))
		_material.set_shader_parameter("player_pos", Vector3(0.0, -1000.0, 0.0))


func _make_blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in BLADE_SEGMENTS:
		var t := float(i) / float(BLADE_SEGMENTS)
		var half_w := 0.5 * BASE_WIDTH * pow(1.0 - t, 0.7)
		var z := 0.2 * t * t
		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.set_uv(Vector2(0.0, t))
		st.add_vertex(Vector3(-half_w, t, z))
		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.set_uv(Vector2(1.0, t))
		st.add_vertex(Vector3(half_w, t, z))
	st.set_normal(Vector3(0.0, 0.0, 1.0))
	st.set_uv(Vector2(0.5, 1.0))
	st.add_vertex(Vector3(0.0, 1.0, 0.2))
	for i in BLADE_SEGMENTS - 1:
		var a := i * 2
		var b := a + 1
		var c := a + 2
		var d := a + 3
		st.add_index(a)
		st.add_index(b)
		st.add_index(c)
		st.add_index(b)
		st.add_index(d)
		st.add_index(c)
	var apex := BLADE_SEGMENTS * 2
	st.add_index(apex - 2)
	st.add_index(apex - 1)
	st.add_index(apex)
	return st.commit()
