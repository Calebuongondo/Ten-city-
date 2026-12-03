extends Node3D

const MAP_FILE := "res://generated/nairobi_cbd.json"
const GROUND_SIZE := 3400.0

var building_count := 0
var road_count := 0

func _ready() -> void:
	_build_lighting()
	_build_ground()
	_load_nairobi_tile()

func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -28.0, 0.0)
	sun.light_energy = 1.15
	add_child(sun)

	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.20, 0.36, 0.55)
	sky_material.sky_horizon_color = Color(0.72, 0.79, 0.84)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.65
	world.environment = environment
	add_child(world)

func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	ground.mesh = plane
	ground.position.y = -0.18
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.29, 0.34, 0.27)
	material.roughness = 1.0
	ground.material_override = material
	add_child(ground)

func _load_nairobi_tile() -> void:
	if not FileAccess.file_exists(MAP_FILE):
		push_error("Nairobi map data not found: " + MAP_FILE)
		return

	var file := FileAccess.open(MAP_FILE, FileAccess.READ)
	if file == null:
		push_error("Could not open Nairobi map data.")
		return

	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Nairobi map JSON is invalid.")
		return

	var buildings: Array = parsed.get("buildings", [])
	var roads: Array = parsed.get("roads", [])

	var building_tool := SurfaceTool.new()
	building_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var road_tool := SurfaceTool.new()
	road_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	for building in buildings:
		_add_building(building_tool, building)
		building_count += 1

	for road in roads:
		_add_road(road_tool, road)
		road_count += 1

	_add_mesh(building_tool, Color(0.57, 0.55, 0.49), "Nairobi Buildings")
	_add_mesh(road_tool, Color(0.105, 0.11, 0.12), "Nairobi Roads")
	_create_camera()

	print("TEN CITY loaded Nairobi CBD: ", building_count, " buildings and ", road_count, " road features.")
	_add_status_label(building_count, road_count)

func _add_building(tool: SurfaceTool, data: Dictionary) -> void:
	var raw_points = data.get("footprint_xz", [])
	if raw_points.size() < 4:
		return

	var points := PackedVector2Array()
	for raw_point in raw_points:
		points.append(Vector2(float(raw_point[0]), float(raw_point[1])))
	if points.size() > 2 and points[0].is_equal_approx(points[points.size() - 1]):
		points.remove_at(points.size() - 1)
	if points.size() < 3:
		return

	var height := clampf(float(data.get("height_m", 9.0)), 3.0, 180.0)
	var triangles := Geometry2D.triangulate_polygon(points)
	for i in range(0, triangles.size(), 3):
		var a := points[triangles[i]]
		var b := points[triangles[i + 1]]
		var c := points[triangles[i + 2]]
		_add_triangle(tool, Vector3(a.x, height, a.y), Vector3(b.x, height, b.y), Vector3(c.x, height, c.y), Vector3.UP)

	for i in range(points.size()):
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var a0 := Vector3(a.x, 0.02, a.y)
		var b0 := Vector3(b.x, 0.02, b.y)
		var a1 := Vector3(a.x, height, a.y)
		var b1 := Vector3(b.x, height, b.y)
		var edge := b - a
		var normal := Vector3(edge.y, 0.0, -edge.x).normalized()
		_add_triangle(tool, a0, b0, b1, normal)
		_add_triangle(tool, a0, b1, a1, normal)

func _add_road(tool: SurfaceTool, data: Dictionary) -> void:
	var raw_points = data.get("centerline_xz", [])
	if raw_points.size() < 2:
		return
	var half_width := clampf(float(data.get("width_m", 4.0)) * 0.5, 1.0, 9.0)
	for i in range(raw_points.size() - 1):
		var a := Vector2(float(raw_points[i][0]), float(raw_points[i][1]))
		var b := Vector2(float(raw_points[i + 1][0]), float(raw_points[i + 1][1]))
		var direction := b - a
		if direction.length_squared() < 0.01:
			continue
		var side := Vector2(-direction.normalized().y, direction.normalized().x) * half_width
		var p1 := a + side
		var p2 := a - side
		var p3 := b - side
		var p4 := b + side
		_add_triangle(tool, Vector3(p1.x, 0.035, p1.y), Vector3(p2.x, 0.035, p2.y), Vector3(p3.x, 0.035, p3.y), Vector3.UP)
		_add_triangle(tool, Vector3(p1.x, 0.035, p1.y), Vector3(p3.x, 0.035, p3.y), Vector3(p4.x, 0.035, p4.y), Vector3.UP)

func _add_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	tool.set_normal(normal)
	tool.add_vertex(a)
	tool.set_normal(normal)
	tool.add_vertex(b)
	tool.set_normal(normal)
	tool.add_vertex(c)

func _add_mesh(tool: SurfaceTool, color: Color, node_name: String) -> void:
	var mesh := tool.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	add_child(instance)

func _create_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "NairobiOverviewCamera"
	camera.position = Vector3(0.0, 1750.0, 2200.0)
	camera.far = 6500.0
	camera.fov = 62.0
	add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	camera.current = true

func _add_status_label(buildings: int, roads: int) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var label := Label.new()
	label.position = Vector2(16, 14)
	label.text = "TEN CITY  |  NAIROBI CBD\n" + str(buildings) + " building footprints  •  " + str(roads) + " road features\n© OpenStreetMap contributors"
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(label)
