class_name VoxelPreviewStage
extends Control
## Reusable 3D preview viewport with lighting, orbit camera, zoom and click picking.
## Used by every page of the in-game creator.

signal clicked(screen_position: Vector2)
signal pointer_released(screen_position: Vector2)
signal pointer_moved(screen_position: Vector2)
signal camera_changed()

const ThemeBuilder = preload("res://addons/voxel_framework/runtime/theme.gd")

var container: SubViewportContainer
var viewport: SubViewport
var camera: Camera3D
var pivot: Node3D
var light: DirectionalLight3D
var fill_light: DirectionalLight3D
var world_env: WorldEnvironment

var yaw := deg_to_rad(35.0)
var pitch := deg_to_rad(-22.0)
var distance := 5.5
var target := Vector3(0.0, 0.8, 0.0)

var _orbiting := false
var _last_mouse := Vector2.ZERO


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	container = SubViewportContainer.new()
	container.stretch = true
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)

	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	container.add_child(viewport)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#0A1120")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#8FA8CC")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	environment.glow_intensity = 0.25
	world_env = WorldEnvironment.new()
	world_env.environment = environment
	viewport.add_child(world_env)

	light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48.0, 38.0, 0.0)
	light.light_color = Color("#FFF4E0")
	light.light_energy = 1.25
	light.shadow_enabled = true
	viewport.add_child(light)

	fill_light = DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-20.0, -140.0, 0.0)
	fill_light.light_color = Color("#6EA8FF")
	fill_light.light_energy = 0.45
	viewport.add_child(fill_light)

	camera = Camera3D.new()
	camera.fov = 38.0
	camera.near = 0.03
	camera.far = 200.0
	viewport.add_child(camera)

	pivot = Node3D.new()
	pivot.name = "PreviewRoot"
	viewport.add_child(pivot)

	_update_camera()


func set_preview_environment(mode: String) -> void:
	if world_env == null or world_env.environment == null:
		return
	var environment := world_env.environment
	match mode:
		"day":
			environment.background_color = Color("#0A1120")
			environment.ambient_light_color = Color("#8FA8CC")
			environment.ambient_light_energy = 0.55
			environment.glow_intensity = 0.25
			if light != null:
				light.light_energy = 1.25
			if fill_light != null:
				fill_light.light_energy = 0.45
		"dark":
			environment.background_color = Color("#02050A")
			environment.ambient_light_color = Color("#1B2638")
			environment.ambient_light_energy = 0.18
			environment.glow_intensity = 0.65
			if light != null:
				light.light_energy = 0.12
			if fill_light != null:
				fill_light.light_energy = 0.05
		_:
			environment.background_color = Color("#0A1120")
			environment.ambient_light_color = Color("#8FA8CC")
			environment.ambient_light_energy = 0.35
			environment.glow_intensity = 0.45
			if light != null:
				light.light_energy = 0.75
			if fill_light != null:
				fill_light.light_energy = 0.25


func clear_content() -> void:
	if pivot == null:
		return
	for child in pivot.get_children():
		pivot.remove_child(child)
		child.queue_free()


func get_content_root() -> Node3D:
	return pivot


func set_mesh(mesh: Mesh) -> void:
	clear_content()
	if mesh == null:
		return
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	pivot.add_child(instance)
	frame_default()


func frame_default() -> void:
	target = Vector3(0.0, 0.8, 0.0)
	distance = 4.8
	_update_camera()


func frame_aabb(aabb: AABB, margin: float = 1.15) -> void:
	if not aabb.has_volume():
		frame_default()
		return
	target = aabb.get_center()
	var half_fov_y := deg_to_rad(camera.fov * 0.5)
	var aspect := clampf(size.x / maxf(1.0, size.y), 0.25, 4.0)
	var half_fov_x := atan(tan(half_fov_y) * aspect)
	var limiting := minf(half_fov_x, half_fov_y)
	var radius: float = maxf(0.35, aabb.size.length() * 0.5)
	distance = radius / sin(limiting) * margin
	_update_camera()


func _update_camera() -> void:
	if camera == null:
		return
	var dir := Vector3(
		cos(pitch) * sin(yaw),
		sin(pitch),
		cos(pitch) * cos(yaw))
	camera.position = target + dir * distance
	camera.look_at(target, Vector3.UP)
	emit_signal("camera_changed")


func orbit(delta_yaw: float, delta_pitch: float) -> void:
	yaw -= delta_yaw
	pitch = clampf(pitch - delta_pitch, deg_to_rad(-85.0), deg_to_rad(85.0))
	_update_camera()


func zoom(factor: float) -> void:
	distance = clampf(distance * (1.0 + factor * 0.12), 0.8, 40.0)
	_update_camera()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom(-1.0)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom(1.0)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_orbiting = mb.pressed
			_last_mouse = mb.position
			if mb.pressed:
				grab_focus()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				emit_signal("clicked", mb.position)
			else:
				emit_signal("pointer_released", mb.position)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbiting:
			orbit(mm.relative.x * 0.008, mm.relative.y * 0.008)
			accept_event()
		else:
			emit_signal("pointer_moved", mm.position)
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		zoom(-(mg.factor - 1.0) * 4.0)
		accept_event()


func project(point_in_world: Vector3) -> Vector2:
	return camera.unproject_position(pivot.to_global(point_in_world))


## Projects a screen/control click onto a local-space plane and returns the hit in the
## preview content's local space: {hit: bool, point: Vector3, world: Vector3}.
func screen_to_plane(screen_position: Vector2, plane_origin_local: Vector3, plane_normal_local: Vector3) -> Dictionary:
	if camera == null or pivot == null:
		return {"hit": false}
	var xform := pivot.global_transform
	var origin_world := xform * plane_origin_local
	var normal_world := (xform.basis * plane_normal_local).normalized()
	if normal_world.length_squared() < 1.0e-8:
		return {"hit": false}
	var ray_origin := camera.project_ray_origin(screen_position)
	var ray_dir := camera.project_ray_normal(screen_position)
	var denom := ray_dir.dot(normal_world)
	if absf(denom) < 1.0e-5:
		return {"hit": false}
	var t := (origin_world - ray_origin).dot(normal_world) / denom
	if t < 0.0:
		return {"hit": false}
	var world_point := ray_origin + ray_dir * t
	return {"hit": true, "point": pivot.to_local(world_point), "world": world_point}


func make_slot_markers(slots: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "SlotMarkers"
	var sphere := SphereMesh.new()
	sphere.radius = 0.1
	sphere.height = 0.2
	sphere.radial_segments = 12
	sphere.rings = 6
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("#FBBF24")
	gold.emission_enabled = true
	gold.emission = Color("#FBBF24")
	gold.emission_energy_multiplier = 0.6
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for slot_variant in slots:
		if not (slot_variant is Dictionary):
			continue
		var slot: Dictionary = slot_variant
		var marker := MeshInstance3D.new()
		marker.mesh = sphere
		marker.material_override = gold
		var pos = slot.get("position", Vector3.ZERO)
		if pos is Vector3:
			marker.position = pos
		else:
			marker.position = VoxelContentPack.v3(pos)
		root.add_child(marker)
		var label := Label3D.new()
		label.text = str(slot.get("name", "slot"))
		label.position = marker.position + Vector3(0.0, 0.26, 0.0)
		label.pixel_size = 0.0045
		label.font_size = 32
		label.modulate = Color("#FDE68A")
		label.outline_size = 6
		label.outline_modulate = Color("#061120")
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		root.add_child(label)
	return root
