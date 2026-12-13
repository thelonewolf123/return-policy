class_name MeshKit
extends RefCounted
## Small builders for the flat-shaded low-poly look. Everything in the game is
## assembled from these primitives, so the whole art direction lives here.

static func mat(color: Color, emission: float = 0.0, alpha: float = 1.0, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = 1.0
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func mesh_node(mesh: Mesh, color: Color, pos: Vector3 = Vector3.ZERO, emission: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(color, emission)
	mi.position = pos
	return mi


static func box(size: Vector3, color: Color, pos: Vector3 = Vector3.ZERO, emission: float = 0.0) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mesh_node(b, color, pos, emission)


static func prism(size: Vector3, color: Color, pos: Vector3 = Vector3.ZERO, emission: float = 0.0) -> MeshInstance3D:
	var p := PrismMesh.new()
	p.size = size
	return mesh_node(p, color, pos, emission)


static func cyl(radius: float, height: float, color: Color, pos: Vector3 = Vector3.ZERO, segments: int = 8, emission: float = 0.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = segments
	c.rings = 1
	return mesh_node(c, color, pos, emission)


static func cone(radius: float, height: float, color: Color, pos: Vector3 = Vector3.ZERO, segments: int = 6, emission: float = 0.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = segments
	c.rings = 1
	return mesh_node(c, color, pos, emission)


static func sphere(radius: float, color: Color, pos: Vector3 = Vector3.ZERO, segments: int = 8, emission: float = 0.0) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = maxi(segments, 4)
	s.rings = maxi(segments / 2, 2)
	return mesh_node(s, color, pos, emission)


static func torus(inner: float, outer: float, color: Color, pos: Vector3 = Vector3.ZERO, alpha: float = 1.0, unshaded: bool = false) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 16
	t.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = t
	mi.material_override = mat(color, 0.0, alpha, unshaded)
	mi.position = pos
	return mi


static func capsule(radius: float, height: float, color: Color, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	c.radial_segments = 8
	c.rings = 4
	return mesh_node(c, color, pos)


static func add(parent: Node, child: Node) -> Node:
	parent.add_child(child)
	return child


static func look_at_flat(node: Node3D, target: Vector3) -> void:
	var d := target - node.global_position
	d.y = 0.0
	if d.length_squared() > 0.001:
		node.rotation.y = atan2(-d.x, -d.z)


## Grounded PBR material (specular on, plausible roughness) for the realistic
## world pass. `mat()` stays the flat/unlit helper for VFX and UI meshes.
static func pbr(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


static var _textured_cache := {}


## World-space triplanar PBR material from one of the generated terrain sets
## (`grass`, `dirt`, `rock`, `sand` under res://assets/textures/terrain/).
static func textured(set_id: String, tint: Color = Color.WHITE, uv_scale: float = 0.35) -> StandardMaterial3D:
	var key := "%s|%s|%f" % [set_id, tint.to_html(), uv_scale]
	if _textured_cache.has(key):
		return _textured_cache[key]
	var m := StandardMaterial3D.new()
	var base := "res://assets/textures/terrain/%s" % set_id
	if ResourceLoader.exists(base + "_albedo_height.png"):
		m.albedo_texture = load(base + "_albedo_height.png")
	if ResourceLoader.exists(base + "_normal_rough.png"):
		var nr: Texture2D = load(base + "_normal_rough.png")
		m.normal_enabled = true
		m.normal_texture = nr
		m.normal_scale = 1.0
		m.roughness_texture = nr
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	m.albedo_color = tint
	m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * uv_scale
	_textured_cache[key] = m
	return m


## Box mesh with an explicit material (no flat colour helper).
static func box_mat(size: Vector3, material: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = material
	mi.position = pos
	return mi
