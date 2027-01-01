class_name VoxelLightManager
extends Node3D
## Client-side pooled dynamic voxel lights (OmniLight3D / SpotLight3D) deriving light
## positions from loaded VoxelWorld chunks + voxel `light` profiles. Purely visual:
## budget = max_lights, max_shadow_lights, distance culling = max_distance, deterministic
## per-cell flicker. No network traffic and no gameplay queries.

@export var enabled := true
@export var max_lights := 32
@export var max_shadow_lights := 4
@export var max_distance := 64.0
@export var camera_path: NodePath
@export var world_path: NodePath

var world: VoxelWorld:
	set(value):
		_bind_world(value)

var camera: Camera3D

var _bound_world: VoxelWorld
var _chunk_lights: Dictionary = {}
var _chunk_versions: Dictionary = {}
var _profile_cache: Dictionary = {}
var _active: Array = []
var _pool: Array[Light3D] = []
var _time := 0.0


func _ready() -> void:
	if world == null and not world_path.is_empty():
		world = get_node_or_null(world_path) as VoxelWorld
	if camera == null and not camera_path.is_empty():
		camera = get_node_or_null(camera_path) as Camera3D
	if world == null:
		_find_world()
	if world != null:
		_scan_all_chunks()
	refresh()


func _exit_tree() -> void:
	_bind_world(null)


func _find_world() -> void:
	var node := get_parent()
	while node != null:
		if node is VoxelWorld:
			world = node
			return
		if node.has_node("VoxelWorld"):
			var candidate = node.get_node("VoxelWorld")
			if candidate is VoxelWorld:
				world = candidate
				return
		node = node.get_parent()


func _bind_world(new_world: VoxelWorld) -> void:
	if _bound_world == new_world:
		return
	if _bound_world != null and is_instance_valid(_bound_world):
		_disconnect_world(_bound_world)
	_chunk_lights.clear()
	_chunk_versions.clear()
	_profile_cache.clear()
	_bound_world = new_world
	if _bound_world != null:
		_connect_world(_bound_world)
		if is_inside_tree():
			_scan_all_chunks()
	refresh()


func _connect_world(w: VoxelWorld) -> void:
	if not w.chunk_loaded.is_connected(_on_chunk_changed):
		w.chunk_loaded.connect(_on_chunk_changed)
	if not w.chunk_remeshed.is_connected(_on_chunk_changed):
		w.chunk_remeshed.connect(_on_chunk_changed)
	if not w.chunk_unloaded.is_connected(_on_chunk_unloaded):
		w.chunk_unloaded.connect(_on_chunk_unloaded)
	if not w.edits_applied.is_connected(_on_edits_applied):
		w.edits_applied.connect(_on_edits_applied)
	if not w.voxel_changed.is_connected(_on_voxel_changed):
		w.voxel_changed.connect(_on_voxel_changed)


func _disconnect_world(w: VoxelWorld) -> void:
	if w.chunk_loaded.is_connected(_on_chunk_changed):
		w.chunk_loaded.disconnect(_on_chunk_changed)
	if w.chunk_remeshed.is_connected(_on_chunk_changed):
		w.chunk_remeshed.disconnect(_on_chunk_changed)
	if w.chunk_unloaded.is_connected(_on_chunk_unloaded):
		w.chunk_unloaded.disconnect(_on_chunk_unloaded)
	if w.edits_applied.is_connected(_on_edits_applied):
		w.edits_applied.disconnect(_on_edits_applied)
	if w.voxel_changed.is_connected(_on_voxel_changed):
		w.voxel_changed.disconnect(_on_voxel_changed)


func _scan_all_chunks() -> void:
	_chunk_lights.clear()
	_chunk_versions.clear()
	if _bound_world == null:
		return
	for chunk_coord in _bound_world.get_loaded_chunks():
		_rescan_chunk(chunk_coord)


func _on_chunk_changed(chunk_coord: Vector3i) -> void:
	_rescan_chunk(chunk_coord)
	refresh()


func _on_chunk_unloaded(chunk_coord: Vector3i) -> void:
	_chunk_lights.erase(chunk_coord)
	refresh()


func _on_edits_applied(edits: Array) -> void:
	if _bound_world == null:
		return
	var chunk_size := maxi(1, int(_bound_world.chunk_size))
	var touched: Dictionary = {}
	for edit_variant in edits:
		if not (edit_variant is Dictionary):
			continue
		var cell = (edit_variant as Dictionary).get("cell", null)
		if not (cell is Vector3i):
			continue
		var c: Vector3i = cell
		var key := Vector3i(floori(float(c.x) / chunk_size), floori(float(c.y) / chunk_size), floori(float(c.z) / chunk_size))
		touched[key] = true
	for key in touched:
		_rescan_chunk(key)
	refresh()


func _on_voxel_changed(cell: Vector3i, _id: int) -> void:
	if _bound_world == null:
		return
	var chunk_size := maxi(1, int(_bound_world.chunk_size))
	var key := Vector3i(floori(float(cell.x) / chunk_size), floori(float(cell.y) / chunk_size), floori(float(cell.z) / chunk_size))
	_rescan_chunk(key)
	refresh()


func _cached_light_profile(registry: VoxelRegistry, voxel_id: int) -> Dictionary:
	if _profile_cache.has(voxel_id):
		return _profile_cache[voxel_id]
	var definition: VoxelDefinition = registry.get_definition(voxel_id)
	var light: Dictionary = definition.get_light() if definition != null else {}
	var profile: Dictionary = _normalize_profile(light) if not light.is_empty() else {}
	_profile_cache[voxel_id] = profile
	return profile


func _rescan_chunk(chunk_coord: Vector3i) -> void:
	if _bound_world == null:
		_chunk_lights.erase(chunk_coord)
		_chunk_versions.erase(chunk_coord)
		return
	var registry: VoxelRegistry = _bound_world.get_registry()
	if registry == null:
		_chunk_lights.erase(chunk_coord)
		_chunk_versions.erase(chunk_coord)
		return
	# A remesh triggered only by a neighbour does not change the volume: skip the full
	# export/scan when the chunk volume_version is unchanged.
	var chunk_info: Dictionary = _bound_world.get_chunk_info(chunk_coord)
	if not bool(chunk_info.get("loaded", false)):
		_chunk_lights.erase(chunk_coord)
		_chunk_versions.erase(chunk_coord)
		return
	var volume_version := int(chunk_info.get("volume_version", 0))
	if _chunk_versions.get(chunk_coord, -1) == volume_version and _chunk_lights.has(chunk_coord):
		return
	_chunk_versions[chunk_coord] = volume_version
	var exported: Dictionary = _bound_world.export_chunk_volume(chunk_coord)
	if not bool(exported.get("loaded", false)):
		_chunk_lights.erase(chunk_coord)
		return
	var size: Vector3i = exported.get("size", Vector3i.ZERO)
	var ids: PackedInt32Array = exported.get("ids", PackedInt32Array())
	var orientations: PackedByteArray = exported.get("orientations", PackedByteArray())
	var voxel_size := float(_bound_world.voxel_size)
	var entries: Array = []
	if size.x > 0 and size.y > 0 and size.z > 0:
		for z in size.z:
			for y in size.y:
				for x in size.x:
					var index := x + y * size.x + z * size.x * size.y
					var id := int(ids[index])
					if id == 0:
						continue
					var profile := _cached_light_profile(registry, id)
					if profile.is_empty():
						continue
					var orientation: int = (int(orientations[index]) & 7) if index < orientations.size() else 0
					var cell := Vector3i(chunk_coord.x * size.x + x, chunk_coord.y * size.y + y, chunk_coord.z * size.z + z)
					var local_offset: Vector3 = _transform_vector(profile["offset"], orientation, true)
					var world_pos := Vector3((float(cell.x) + local_offset.x) * voxel_size, (float(cell.y) + local_offset.y) * voxel_size, (float(cell.z) + local_offset.z) * voxel_size)
					var direction := _transform_vector(profile["direction"], orientation, false)
					entries.append({
						"cell": cell,
						"voxel_id": id,
						"orientation": orientation,
						"position": world_pos,
						"direction": direction,
						"profile": profile,
					})
	_chunk_lights[chunk_coord] = entries


static func _transform_vector(value: Vector3, orientation: int, point: bool) -> Vector3:
	var turns := orientation & 3
	var result := value
	for _i in turns:
		var x := result.x
		result.x = result.z
		result.z = (1.0 - x) if point else -x
	if (orientation & 4) != 0:
		result.y = (1.0 - result.y) if point else -result.y
	return result


static func _normalize_profile(light: Dictionary) -> Dictionary:
	var color_value = light.get("color", [1.0, 1.0, 1.0, 1.0])
	var offset_value = light.get("offset", [0.5, 0.5, 0.5])
	var flicker_value = light.get("flicker", {})
	var flicker: Dictionary = flicker_value if flicker_value is Dictionary else {}
	var direction_value = light.get("direction", [0, -1, 0])
	return {
		"type": str(light.get("type", "omni")),
		"color": VoxelContentPack.color_of(color_value, Color.WHITE),
		"energy": maxf(0.0, float(light.get("energy", 1.0))),
		"range": maxf(0.01, float(light.get("range", 8.0))),
		"attenuation": maxf(0.0, float(light.get("attenuation", 1.0))),
		"offset": VoxelContentPack.v3(offset_value, Vector3(0.5, 0.5, 0.5)),
		"shadow": bool(light.get("shadow", true)),
		"priority": int(light.get("priority", 0)),
		"flicker_amplitude": maxf(0.0, float(flicker.get("amplitude", 0.0))),
		"flicker_speed": maxf(0.0, float(flicker.get("speed", 0.0))),
		"direction": VoxelContentPack.v3(direction_value, Vector3(0, -1, 0)),
		"angle": clampf(float(light.get("angle", 45.0)), 1.0, 180.0),
		"angle_attenuation": maxf(0.0, float(light.get("angle_attenuation", 1.0))),
	}


static func _cell_phase(cell: Vector3i) -> float:
	var h := (cell.x * 73856093) ^ (cell.y * 19349663) ^ (cell.z * 83492791)
	h = absi(h) % 10000
	return float(h) / 10000.0 * TAU


func _flicker_multiplier(entry: Dictionary, now: float) -> float:
	var amplitude: float = float(entry["profile"]["flicker_amplitude"])
	var speed: float = float(entry["profile"]["flicker_speed"])
	if amplitude <= 0.0 or speed <= 0.0:
		return 1.0
	var phase := _cell_phase(entry["cell"])
	return maxf(0.0, 1.0 + amplitude * sin(speed * now + phase))


func _camera_position() -> Vector3:
	if camera != null and is_instance_valid(camera):
		return camera.global_position
	if not camera_path.is_empty():
		var node := get_node_or_null(camera_path)
		if node is Camera3D:
			camera = node
			return (node as Camera3D).global_position
	if is_inside_tree():
		var active := get_viewport().get_camera_3d()
		if active != null:
			return active.global_position
	if _bound_world != null:
		return _bound_world.get_stream_center()
	return global_position


## Recomputes culled/prioritized active lights and applies current parameters. Public for
## deterministic tests (camera move, world edits) and called each frame.
func refresh() -> void:
	if not enabled or _bound_world == null:
		_apply_active([])
		return
	var camera_pos := _camera_position()
	var candidates: Array = []
	for chunk_coord in _chunk_lights:
		var entries: Array = _chunk_lights[chunk_coord]
		for entry in entries:
			var profile: Dictionary = entry["profile"]
			var distance := camera_pos.distance_to(entry["position"])
			if distance > max_distance:
				continue
			candidates.append({"entry": entry, "distance": distance, "normalized": distance / maxf(0.01, float(profile["range"]))})
	candidates.sort_custom(func(a, b):
		var pa := int(a["entry"]["profile"]["priority"])
		var pb := int(b["entry"]["profile"]["priority"])
		if pa != pb:
			return pa > pb
		if absf(float(a["normalized"]) - float(b["normalized"])) > 1.0e-6:
			return float(a["normalized"]) < float(b["normalized"])
		var ca: Vector3i = a["entry"]["cell"]
		var cb: Vector3i = b["entry"]["cell"]
		if ca.x != cb.x:
			return ca.x < cb.x
		if ca.y != cb.y:
			return ca.y < cb.y
		return ca.z < cb.z
	)
	var active: Array = []
	var shadow_used := 0
	for candidate in candidates:
		if active.size() >= maxi(0, max_lights):
			break
		var entry: Dictionary = candidate["entry"]
		var with_shadow := false
		if bool(entry["profile"]["shadow"]) and shadow_used < maxi(0, max_shadow_lights):
			with_shadow = true
			shadow_used += 1
		active.append({"entry": entry, "shadow": with_shadow})
	_apply_active(active)


func _apply_active(active: Array) -> void:
	_active = active
	var desired_count := active.size()
	for i in desired_count:
		var item: Dictionary = active[i]
		var entry: Dictionary = item["entry"]
		var profile: Dictionary = entry["profile"]
		var want_spot := str(profile["type"]) == "spot"
		var node: Light3D = null
		if i < _pool.size() and is_instance_valid(_pool[i]):
			node = _pool[i]
			if want_spot and not (node is SpotLight3D):
				node.queue_free()
				node = null
			elif not want_spot and not (node is OmniLight3D):
				node.queue_free()
				node = null
		if node == null:
			node = SpotLight3D.new() if want_spot else OmniLight3D.new()
			node.name = "VoxelLight_%d" % i
			add_child(node)
			while _pool.size() <= i:
				_pool.append(null)
			_pool[i] = node
		node.visible = true
		var world_pos: Vector3 = entry["position"]
		var local_pos := world_pos - global_position
		if want_spot:
			var spot := node as SpotLight3D
			var direction: Vector3 = (entry["direction"] as Vector3).normalized()
			if direction.length_squared() < 1.0e-8:
				direction = Vector3.DOWN
			spot.position = local_pos
			var up: Vector3 = Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.95 else Vector3(0, 0, 1)
			spot.transform = Transform3D(Basis.looking_at(direction, up), local_pos)
			spot.spot_range = float(profile["range"])
			spot.spot_attenuation = float(profile["attenuation"])
			spot.spot_angle = float(profile["angle"])
			spot.spot_angle_attenuation = float(profile["angle_attenuation"])
		else:
			var omni := node as OmniLight3D
			omni.position = local_pos
			omni.omni_range = float(profile["range"])
			omni.omni_attenuation = float(profile["attenuation"])
		node.light_color = (profile["color"] as Color)
		node.light_energy = float(profile["energy"]) * _flicker_multiplier(entry, _time)
		node.shadow_enabled = bool(item["shadow"])
	for i in range(desired_count, _pool.size()):
		var node := _pool[i]
		if node != null and is_instance_valid(node):
			node.visible = false
			node.shadow_enabled = false


func advance_time(seconds: float) -> void:
	_time += seconds
	for i in _active.size():
		if i >= _pool.size() or _pool[i] == null or not is_instance_valid(_pool[i]):
			continue
		var item: Dictionary = _active[i]
		var entry: Dictionary = item["entry"]
		var profile: Dictionary = entry["profile"]
		_pool[i].light_energy = float(profile["energy"]) * _flicker_multiplier(entry, _time)


func _process(delta: float) -> void:
	if not enabled:
		return
	advance_time(delta)
	refresh()


func get_active_light_count() -> int:
	var count := 0
	for item in _active:
		if item != null:
			count += 1
	return count


func get_shadow_light_count() -> int:
	var count := 0
	for item in _active:
		if bool((item as Dictionary).get("shadow", false)):
			count += 1
	return count


func get_debug_lights() -> Array:
	var result: Array = []
	for item_variant in _active:
		var item: Dictionary = item_variant
		var entry: Dictionary = item["entry"]
		var profile: Dictionary = entry["profile"]
		result.append({
			"cell": entry["cell"],
			"position": entry["position"],
			"type": profile["type"],
			"shadow": bool(item["shadow"]),
			"energy": float(profile["energy"]) * _flicker_multiplier(entry, _time),
			"priority": int(profile["priority"]),
		})
	return result
