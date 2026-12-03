extends Node3D

const MAP_FILE := "res://generated/nairobi_cbd.json"
const GROUND_SIZE := 3400.0
const JOYSTICK_RADIUS := 64.0

var building_count := 0
var road_count := 0
var player: CharacterBody3D
var camera_pivot: Node3D
var camera: Camera3D
var joystick_base: Panel
var joystick_knob: Panel
var joystick_vector := Vector2.ZERO
var joystick_touch := -1
var camera_touch := -1
var last_camera_touch := Vector2.ZERO
var camera_yaw := 0.0
var camera_pitch := -0.12

func _ready() -> void:
	_build_lighting()
	_build_ground()
	_load_nairobi_tile()
	_create_player()
	_create_mobile_controls()

func _physics_process(_delta: float) -> void:
	if player == null:
		return
	var input_vector := joystick_vector
	if input_vector.length() < 0.05 and InputMap.has_action("move_left") and InputMap.has_action("move_right") and InputMap.has_action("move_forward") and InputMap.has_action("move_back"):
		input_vector = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_direction := Vector3(input_vector.x, 0.0, -input_vector.y)
	move_direction = move_direction.rotated(Vector3.UP, camera_yaw)
	if move_direction.length() > 1.0:
		move_direction = move_direction.normalized()
	var speed := 5.0
	player.velocity.x = move_direction.x * speed
	player.velocity.z = move_direction.z * speed
	if not player.is_on_floor():
		player.velocity.y -= 18.0 * get_physics_process_delta_time()
	else:
		player.velocity.y = 0.0
	if move_direction.length() > 0.1:
		player.rotation.y = lerp_angle(player.rotation.y, atan2(-move_direction.x, -move_direction.z), 0.18)
	player.move_and_slide()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < get_viewport().get_visible_rect().size.x * 0.45 and joystick_touch == -1:
				joystick_touch = event.index
				_update_joystick(event.position)
			elif camera_touch == -1:
				camera_touch = event.index
				last_camera_touch = event.position
		else:
			if event.index == joystick_touch:
				joystick_touch = -1
				joystick_vector = Vector2.ZERO
				_update_joystick_knob()
			if event.index == camera_touch:
				camera_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == joystick_touch:
			_update_joystick(event.position)
		elif event.index == camera_touch:
			_rotate_camera(event.position - last_camera_touch)
			last_camera_touch = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if event.position.x < get_viewport().get_visible_rect().size.x * 0.45:
				joystick_touch = -2
				_update_joystick(event.position)
			else:
				camera_touch = -2
				last_camera_touch = event.position
		else:
			joystick_touch = -1
			camera_touch = -1
			joystick_vector = Vector2.ZERO
			_update_joystick_knob()
	elif event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and camera_touch == -2:
			_rotate_camera(event.relative)
			last_camera_touch = event.position

func _update_joystick(screen_position: Vector2) -> void:
	if joystick_base == null:
		return
	var center := joystick_base.global_position + joystick_base.size * 0.5
	var offset := screen_position - center
	if offset.length() > JOYSTICK_RADIUS:
		offset = offset.normalized() * JOYSTICK_RADIUS
	joystick_vector = Vector2(offset.x, offset.y) / JOYSTICK_RADIUS
	joystick_vector.y = -joystick_vector.y
	_update_joystick_knob(offset)

func _update_joystick_knob(offset := Vector2.ZERO) -> void:
	if joystick_knob != null:
		joystick_knob.position = Vector2(44, 44) + offset

func _rotate_camera(delta: Vector2) -> void:
	camera_yaw -= delta.x * 0.004
	camera_pitch = clampf(camera_pitch - delta.y * 0.003, -0.65, 0.25)
	if camera_pivot != null:
		camera_pivot.rotation = Vector3(camera_pitch, camera_yaw, 0.0)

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
	var floor_body := StaticBody3D.new()
	floor_body.name = "GroundCollision"
	var floor_collision := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(GROUND_SIZE, 0.3, GROUND_SIZE)
	floor_collision.shape = floor_shape
	floor_collision.position.y = -0.18
	floor_body.add_child(floor_collision)
	add_child(floor_body)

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

func _create_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = Vector3(0.0, 1.1, 0.0)
	add_child(player)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	collision.shape = capsule
	collision.position.y = 0.9
	player.add_child(collision)
	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.36
	body_mesh.height = 1.75
	body.mesh = body_mesh
	body.position.y = 0.9
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = Color(0.12, 0.30, 0.62)
	body_material.roughness = 0.8
	body.material_override = body_material
	player.add_child(body)
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position.y = 2.8
	player.add_child(camera_pivot)
	camera = Camera3D.new()
	camera.name = "ThirdPersonCamera"
	camera.position = Vector3(0.0, 1.0, 6.8)
	camera.fov = 72.0
	camera.far = 4000.0
	camera_pivot.add_child(camera)
	camera.look_at(Vector3(0.0, 0.0, 0.0), Vector3.UP)
	camera.current = true
	camera_pivot.rotation = Vector3(camera_pitch, camera_yaw, 0.0)

func _create_mobile_controls() -> void:
	var layer := CanvasLayer.new()
	layer.name = "MobileControls"
	add_child(layer)
	var base := Panel.new()
	base.name = "JoystickBase"
	base.position = Vector2(28.0, get_viewport().get_visible_rect().size.y - 178.0)
	base.size = Vector2(150.0, 150.0)
	var base_style := StyleBoxFlat.new()
	base_style.bg_color = Color(0.05, 0.07, 0.09, 0.42)
	base_style.corner_radius_top_left = 75
	base_style.corner_radius_top_right = 75
	base_style.corner_radius_bottom_left = 75
	base_style.corner_radius_bottom_right = 75
	base.add_theme_stylebox_override("panel", base_style)
	layer.add_child(base)
	joystick_base = base
	var knob := Panel.new()
	knob.name = "JoystickKnob"
	knob.position = Vector2(44.0, 44.0)
	knob.size = Vector2(62.0, 62.0)
	var knob_style := StyleBoxFlat.new()
	knob_style.bg_color = Color(0.72, 0.80, 0.88, 0.72)
	knob_style.corner_radius_top_left = 31
	knob_style.corner_radius_top_right = 31
	knob_style.corner_radius_bottom_left = 31
	knob_style.corner_radius_bottom_right = 31
	knob.add_theme_stylebox_override("panel", knob_style)
	base.add_child(knob)
	joystick_knob = knob
	var hint := Label.new()
	hint.text = "DRAG RIGHT SIDE TO LOOK AROUND"
	hint.position = Vector2(0.0, get_viewport().get_visible_rect().size.y - 42.0)
	hint.size = Vector2(get_viewport().get_visible_rect().size.x, 28.0)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.75))
	layer.add_child(hint)

func _add_status_label(buildings: int, roads: int) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var label := Label.new()
	label.position = Vector2(16, 14)
	label.text = "TEN CITY  |  NAIROBI CBD\n" + str(buildings) + " building footprints  •  " + str(roads) + " road features\n© OpenStreetMap contributors"
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(label)
