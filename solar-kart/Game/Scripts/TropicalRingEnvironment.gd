extends Node3D

## Coastal setting for Tropical Ring. The existing trackside props remain in
## place; this replaces the endless grass plane with a readable island edge.

const GRASS := preload("res://Game/Assets/enviroment/Tropical/Materials/mat_grass.tres")
const SAND := preload("res://Game/Assets/enviroment/Tropical/Materials/mat_sand.tres")
const SEGMENTS := 192
const SEA_LEVEL := -20.0

var _center := Vector3.ZERO

func _ready() -> void:
	var ground := get_parent().get_node_or_null("Ground") as MeshInstance3D
	if ground == null:
		push_warning("TropicalRingEnvironment: Scenery/Ground was not found")
		return
	_center = ground.position
	ground.visible = false
	_build_ocean()
	_build_island()
	_build_shoreline()

func _shore_radius(angle: float) -> float:
	# A few broad bays keep the island silhouette natural without noisy edges.
	return 705.0 + 23.0 * sin(angle * 3.0 + 0.4) + 12.0 * sin(angle * 5.0 - 1.1) + 7.0 * sin(angle * 9.0 + 2.0)

func _point(angle: float, radius: float, height: float) -> Vector3:
	return _center + Vector3(cos(angle) * radius, height, sin(angle) * radius)

func _uv(point: Vector3) -> Vector2:
	# Match the world-sized tiling of the old ground plane.
	return Vector2(point.x / 4000.0 + 0.5, point.z / 4000.0 + 0.5)

func _push_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca := Color.WHITE, cb := Color.WHITE, cc := Color.WHITE) -> void:
	# Godot's upward-facing XZ surface winding is clockwise when seen from above.
	if (b - a).cross(c - a).y > 0.0:
		var old_b := b
		b = c
		c = old_b
		var old_cb := cb
		cb = cc
		cc = old_cb
	for item in [[a, ca], [b, cb], [c, cc]]:
		st.set_color(item[1])
		st.set_uv(_uv(item[0]))
		st.add_vertex(item[0])

func _finish_mesh(st: SurfaceTool, material: Material, node_name: String) -> void:
	st.generate_normals()
	var mesh := st.commit()
	if mesh == null:
		return
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

func _build_ocean() -> void:
	var sea := MeshInstance3D.new()
	sea.name = "OpenOcean"
	var plane := PlaneMesh.new()
	plane.size = Vector2(5000.0, 5000.0)
	sea.mesh = plane
	sea.position = Vector3(_center.x, SEA_LEVEL, _center.z)
	sea.material_override = _ocean_material()
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)

func _ocean_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, fog_disabled;

uniform vec3 deep_blue : source_color = vec3(0.008, 0.2, 0.38);
uniform vec3 tropical_blue : source_color = vec3(0.025, 0.78, 0.68);
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float swell_a = sin(world_xz.x * 0.021 + TIME * 0.42 + sin(world_xz.y * 0.013));
	float swell_b = sin(world_xz.y * 0.028 - TIME * 0.31 + world_xz.x * 0.008);
	float shimmer = smoothstep(-0.25, 0.8, swell_a * 0.55 + swell_b * 0.45);
	ALBEDO = mix(deep_blue, tropical_blue, shimmer * 0.62);
	ROUGHNESS = 0.34;
	METALLIC = 0.08;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material

func _build_island() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(_center.x, -0.12, _center.z)
	for i in SEGMENTS:
		var a0 := TAU * float(i) / float(SEGMENTS)
		var a1 := TAU * float(i + 1) / float(SEGMENTS)
		var edge0 := _point(a0, _shore_radius(a0) - 58.0, -0.12)
		var edge1 := _point(a1, _shore_radius(a1) - 58.0, -0.12)
		_push_triangle(st, center, edge0, edge1)
		var r0 := _point(a0, _shore_radius(a0) - 58.0, -0.12)
		var r1 := _point(a1, _shore_radius(a1) - 58.0, -0.12)
		var r2 := _point(a1, _shore_radius(a1) - 32.0, -0.12)
		var r3 := _point(a0, _shore_radius(a0) - 32.0, -0.12)
		_push_triangle(st, r0, r1, r2)
		_push_triangle(st, r0, r2, r3)
	_finish_mesh(st, GRASS, "IslandGrass")

func _build_shoreline() -> void:
	# Wide, walkable beach shelf around the island.
	var beach := SurfaceTool.new()
	beach.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGMENTS:
		var a0 := TAU * float(i) / float(SEGMENTS)
		var a1 := TAU * float(i + 1) / float(SEGMENTS)
		var inner0 := _point(a0, _shore_radius(a0) - 32.0, -0.12)
		var inner1 := _point(a1, _shore_radius(a1) - 32.0, -0.12)
		var outer0 := _point(a0, _shore_radius(a0), -0.12)
		var outer1 := _point(a1, _shore_radius(a1), -0.12)
		_push_triangle(beach, inner0, inner1, outer1)
		_push_triangle(beach, inner0, outer1, outer0)
	var sand_material := SAND.duplicate() as StandardMaterial3D
	sand_material.uv1_scale = Vector3(250.0, 250.0, 1.0)
	_finish_mesh(beach, sand_material, "SandyBeach")

	# Low faceted volcanic rock shelf drops into the sea. Vertex colors give
	# each coastal segment subtle variation at very low geometry cost.
	var cliffs := SurfaceTool.new()
	cliffs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGMENTS:
		var a0 := TAU * float(i) / float(SEGMENTS)
		var a1 := TAU * float(i + 1) / float(SEGMENTS)
		var r0 := _shore_radius(a0)
		var r1 := _shore_radius(a1)
		var top0 := _point(a0, r0, -0.12)
		var top1 := _point(a1, r1, -0.12)
		var mid0 := _point(a0, r0 + 22.0, -7.0 + 2.2 * sin(a0 * 13.0))
		var mid1 := _point(a1, r1 + 22.0, -7.0 + 2.2 * sin(a1 * 13.0))
		var foot0 := _point(a0, r0 + 48.0, SEA_LEVEL + 0.4)
		var foot1 := _point(a1, r1 + 48.0, SEA_LEVEL + 0.4)
		var light := Color(0.43, 0.39, 0.31)
		var shade := Color(0.25, 0.29, 0.28)
		var deep := Color(0.16, 0.22, 0.24)
		if i % 5 == 0:
			light = Color(0.5, 0.43, 0.32)
			shade = Color(0.31, 0.31, 0.27)
		_push_triangle(cliffs, top0, mid0, mid1, light, shade, light)
		_push_triangle(cliffs, top0, mid1, top1, light, light, shade)
		_push_triangle(cliffs, mid0, foot0, foot1, shade, deep, shade)
		_push_triangle(cliffs, mid0, foot1, mid1, shade, shade, deep)
	var rock_material := StandardMaterial3D.new()
	rock_material.vertex_color_use_as_albedo = true
	rock_material.vertex_color_is_srgb = true
	rock_material.roughness = 1.0
	rock_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_finish_mesh(cliffs, rock_material, "CoastalCliffs")

	# Broken pale-aqua surf line, intentionally thin so it reads as coastline
	# detail without competing with the road markings.
	var foam := SurfaceTool.new()
	foam.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foam_mat := StandardMaterial3D.new()
	foam_mat.vertex_color_use_as_albedo = true
	foam_mat.vertex_color_is_srgb = true
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in SEGMENTS:
		if i % 4 == 0:
			continue
		var a0 := TAU * float(i) / float(SEGMENTS)
		var a1 := TAU * float(i + 1) / float(SEGMENTS)
		var r0 := _shore_radius(a0) + 44.0
		var r1 := _shore_radius(a1) + 44.0
		var inner0 := _point(a0, r0, SEA_LEVEL + 0.55)
		var inner1 := _point(a1, r1, SEA_LEVEL + 0.55)
		var outer0 := _point(a0, r0 + 5.0, SEA_LEVEL + 0.55)
		var outer1 := _point(a1, r1 + 5.0, SEA_LEVEL + 0.55)
		var foam_color := Color(0.62, 0.94, 0.92, 0.64) if i % 8 < 4 else Color(0.31, 0.77, 0.83, 0.54)
		_push_triangle(foam, inner0, inner1, outer1, foam_color, foam_color, foam_color)
		_push_triangle(foam, inner0, outer1, outer0, foam_color, foam_color, foam_color)
	_finish_mesh(foam, foam_mat, "SurfFoam")
