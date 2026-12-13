class_name WorldNav
extends Node3D
## Recast-backed navigation for one authored region.
##
## Godot's NavigationServer3D performs the actual Recast rasterisation and
## Detour path queries. This service only gathers simplified source geometry:
## Terrain3D's generated ground faces plus static-collider proxies from the
## region scene. Baking runs on a worker thread after the scene exists.

signal bake_finished(success: bool)

var nav_ready := false

var _terrain: Terrain3D
var _root: Node
var _bounds := AABB()
var _region: NavigationRegion3D
var _template: NavigationMesh
var _source: NavigationMeshSourceGeometryData3D
var _bake_task := -1


func _ready() -> void:
	add_to_group("world_nav")


func setup(terrain: Terrain3D, root: Node, bounds: AABB) -> void:
	_terrain = terrain
	_root = root
	_bounds = bounds
	_region = NavigationRegion3D.new()
	_region.name = "NavigationRegion3D"
	_region.enabled = true
	_region.use_edge_connections = false
	add_child(_region)
	_template = NavigationMesh.new()
	_template.cell_size = 0.5
	_template.cell_height = 0.25
	_template.agent_height = 2.0
	_template.agent_radius = 0.5
	_template.agent_max_climb = 0.5
	_template.agent_max_slope = 50.0
	_template.region_min_size = 3.0
	_template.region_merge_size = 14.0
	_template.sample_partition_type = NavigationMesh.SAMPLE_PARTITION_WATERSHED
	_template.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	_template.geometry_collision_mask = 1 | 16
	_template.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	_template.filter_baking_aabb = bounds
	var map := get_viewport().find_world_3d().navigation_map if get_viewport() else RID()
	if map.is_valid():
		NavigationServer3D.map_set_cell_size(map, _template.cell_size)
		NavigationServer3D.map_set_cell_height(map, _template.cell_height)


func bake() -> void:
	if _bake_task != -1 or _terrain == null or _root == null or _template == null:
		return
	_source = NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(_template, _source, _root)
	_bake_task = WorkerThreadPool.add_task(_bake_task_main, false, "WorldNavBake")


func rebake() -> void:
	if _bake_task == -1:
		nav_ready = false
		bake()


func is_ready() -> bool:
	return nav_ready and _region != null and _region.navigation_mesh != null \
		and _region.navigation_mesh.get_polygon_count() > 0


func _bake_task_main() -> void:
	var nav_mesh := _template.duplicate() as NavigationMesh
	# Use the parsed source directly (no duplicate): rebake() is guarded by
	# _bake_task, so nothing else touches _source while this task runs, and
	# duplicating parsed collider faces trips a NavigationServer error.
	var source := _source
	if _terrain != null and is_instance_valid(_terrain):
		var faces := _terrain.generate_nav_mesh_source_geometry(_bounds, false)
		if not faces.is_empty():
			source.add_faces(faces, Transform3D.IDENTITY)
	if source != null and source.has_data():
		NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	_finish_bake.call_deferred(nav_mesh)


# Post-process adapted from Terrain3D's navigation baker (MIT): rounding can
# collapse edges and Recast can emit overlapping polygons (Godot #85548),
# which NavigationServer rejects. Remove empty/overlapping polygons here.
func _postprocess_nav_mesh(nav_mesh: NavigationMesh) -> void:
	var vertices := _rounded_vertices(nav_mesh)
	var polygons := _nonempty_polygons(nav_mesh, vertices)
	_remove_overlapping_polygons(nav_mesh, vertices, polygons)
	nav_mesh.clear_polygons()
	nav_mesh.set_vertices(vertices)
	for polygon in polygons:
		nav_mesh.add_polygon(polygon)


func _rounded_vertices(nav_mesh: NavigationMesh) -> PackedVector3Array:
	var vertices := nav_mesh.get_vertices()
	var cell := Vector3(nav_mesh.cell_size, nav_mesh.cell_height, nav_mesh.cell_size) * 1.001
	for i in vertices.size():
		vertices[i] = (vertices[i] / cell).floor() * cell
	return vertices


func _nonempty_polygons(nav_mesh: NavigationMesh, vertices: PackedVector3Array) -> Array[PackedInt32Array]:
	var polygons: Array[PackedInt32Array] = []
	for index in nav_mesh.get_polygon_count():
		var old_polygon := nav_mesh.get_polygon(index)
		var kept := PackedInt32Array()
		var seen: Array[Vector3] = []
		for vertex_index in old_polygon:
			var vertex := vertices[vertex_index]
			if seen.has(vertex):
				continue
			seen.append(vertex)
			kept.append(vertex_index)
		if kept.size() > 2:
			polygons.append(kept)
	return polygons


func _remove_overlapping_polygons(nav_mesh: NavigationMesh, vertices: PackedVector3Array,
		polygons: Array[PackedInt32Array]) -> void:
	var cell := Vector3(nav_mesh.cell_size, nav_mesh.cell_height, nav_mesh.cell_size)
	var edges := {}
	var overlaps := {}
	for polygon_index in polygons.size():
		var polygon := polygons[polygon_index]
		for j in polygon.size():
			var a: Array = [Vector3i(vertices[polygon[j]] / cell), Vector3i(vertices[polygon[(j + 1) % polygon.size()]] / cell)]
			a.sort()
			if not edges.has(a):
				edges[a] = []
			(edges[a] as Array).append(polygon_index)
	for connections in edges.values():
		var list: Array = connections
		if list.size() <= 2:
			continue
		for polygon_index in list:
			overlaps[polygon_index] = int(overlaps.get(polygon_index, 0)) + 1
	var bad: Array = overlaps.keys()
	bad.sort()
	for i in range(bad.size() - 1, -1, -1):
		polygons.remove_at(int(bad[i]))


func _finish_bake(nav_mesh: NavigationMesh) -> void:
	_bake_task = -1
	if nav_mesh != null and nav_mesh.get_polygon_count() > 0:
		_postprocess_nav_mesh(nav_mesh)
	if nav_mesh != null and nav_mesh.get_polygon_count() > 0 and _region != null:
		_region.navigation_mesh = nav_mesh
		nav_ready = true
		bake_finished.emit(true)
	else:
		nav_ready = false
		bake_finished.emit(false)
