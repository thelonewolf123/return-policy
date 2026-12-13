class_name RuneCircle
extends MeshInstance3D
## A glowing magic circle drawn by shader on a flat quad: concentric rings,
## rotating rune ticks and a hexagram. Used under Kai's feet while channelling.

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.72, 0.5, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float spin = 0.0;

float ring(float r, float at, float w) { return smoothstep(w, 0.0, abs(r - at)); }

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float v = ring(r, 0.96, 0.018) + ring(r, 0.86, 0.012) + ring(r, 0.52, 0.014) * 0.8;
	// rune ticks between the two outer rings, rotating
	float ticks = step(0.5, fract((a + spin) * 24.0 / 6.2831853)) * step(0.87, r) * step(r, 0.95);
	float glyph = step(0.75, fract((a - spin * 0.7) * 9.0 / 6.2831853 + sin(r * 40.0) * 0.08)) * step(0.6, r) * step(r, 0.84);
	v += ticks * 0.55 + glyph * 0.35;
	// hexagram: two triangles from three rotated line bands
	float hex = 0.0;
	for (int i = 0; i < 6; i++) {
		float th = float(i) * 1.0471976 + spin * 0.5;
		vec2 n = vec2(cos(th), sin(th));
		hex += smoothstep(0.012, 0.0, abs(dot(p, n) - 0.43)) * step(r, 0.86);
	}
	v += hex * 0.6;
	v *= smoothstep(1.0, 0.94, r);
	ALBEDO = tint.rgb * v * intensity * 2.2;
	ALPHA = clamp(v * intensity, 0.0, 1.0);
}
"""

var radius := 1.2
var _mat: ShaderMaterial
var _spin := 0.0
var strength := 0.0
var target_strength := 0.0


func _ready() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(radius * 2.0, radius * 2.0)
	mesh = quad
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func set_color(c: Color) -> void:
	if _mat != null:
		_mat.set_shader_parameter("tint", c)


func _process(delta: float) -> void:
	strength = move_toward(strength, target_strength, delta * 4.0)
	visible = strength > 0.01
	if not visible:
		return
	_spin += delta * (0.8 + strength * 1.6)
	_mat.set_shader_parameter("spin", _spin)
	_mat.set_shader_parameter("intensity", strength)
	scale = Vector3.ONE * (0.75 + 0.25 * strength)
