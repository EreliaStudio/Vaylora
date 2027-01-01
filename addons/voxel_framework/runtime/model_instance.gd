class_name VoxelModelInstance
extends Node3D
## Runtime instance of a VoxelModel: builds the part hierarchy through articulation
## slots and plays Sparkle-style transform animations (rotation at joints, translation
## and scale on elements). Geometry is baked once per part; animations never remesh.

signal animation_finished(animation_id: String)

var model: VoxelModel
var parts: Dictionary = {}
var animations: Dictionary = {}
var current_animation: VoxelAnimation
var current_animation_id := ""
var animation_time := 0.0
var animation_speed := 1.0
var playing := false

var _elements: Dictionary = {}
var _joints: Dictionary = {}
var _track_cache: Array = []


func setup(p_model: VoxelModel, p_parts: Dictionary, p_animations: Dictionary = {}, mesh_cache: Dictionary = {}) -> void:
	clear()
	model = p_model
	parts = p_parts
	animations = p_animations
	if model == null:
		return
	var nodes: Array = model.get_nodes()
	var created: Dictionary = {}
	var pending: Array = []
	for i in nodes.size():
		pending.append(i)
	var guard := 0
	while not pending.is_empty() and guard < 1024:
		guard += 1
		var progressed := false
		for i in range(pending.size() - 1, -1, -1):
			var index: int = pending[i]
			var node: Dictionary = nodes[index]
			var parent_index := int(node.get("parent", -1))
			if parent_index < 0 or created.has(parent_index):
				_create_node(index, node, nodes, created, mesh_cache)
				pending.remove_at(i)
				progressed = true
		if not progressed:
			break


func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_elements.clear()
	_joints.clear()
	_track_cache.clear()
	model = null
	parts = {}
	animations = {}
	current_animation = null
	current_animation_id = ""
	animation_time = 0.0
	playing = false


## Convenience helper for games sharing models through the content pack snapshot:
## builds an instance from `snapshot["models"][model_id]` using the shared parts/animations.
func setup_from_snapshot(snapshot: Dictionary, model_id: String, mesh_cache: Dictionary = {}) -> bool:
	var models: Dictionary = snapshot.get("models", {})
	var model_resource = models.get(model_id)
	if not (model_resource is VoxelModel):
		clear()
		return false
	setup(model_resource, snapshot.get("parts", {}), snapshot.get("animations", {}), mesh_cache)
	return true


func _make_material(part_def: VoxelModelPart, part_id: String, cache: Dictionary) -> StandardMaterial3D:
	var cache_key := "@material:" + part_id
	if cache.has(cache_key):
		return cache[cache_key]
	var material := StandardMaterial3D.new()
	material.roughness = 0.85
	material.metallic = 0.0
	var texture: Texture2D = part_def.get_texture()
	if texture != null:
		material.albedo_texture = texture
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		material.albedo_color = Color.WHITE
	else:
		material.albedo_color = part_def.get_base_color()
	if part_id != "":
		cache[cache_key] = material
	return material


func _find_slot(part_def: VoxelModelPart, slot_name: String) -> Dictionary:
	var slots: Array = part_def.get_slots()
	for slot_variant in slots:
		if slot_variant is Dictionary and str(slot_variant.get("name", "")) == slot_name:
			return slot_variant
	return {"name": slot_name, "position": Vector3.ZERO, "rotation": Vector3.ZERO}


func _create_node(index: int, node: Dictionary, nodes: Array, created: Dictionary, mesh_cache: Dictionary) -> void:
	var node_name := str(node.get("name", "node_%d" % index))
	var part_id := str(node.get("part_id", ""))
	var parent_index := int(node.get("parent", -1))
	var base_pos: Vector3 = node.get("position", Vector3.ZERO)
	var base_rot: Vector3 = node.get("rotation", Vector3.ZERO)
	var base_scale: Vector3 = node.get("scale", Vector3.ONE)

	var element := Node3D.new()
	element.name = "Element_" + node_name
	element.position = base_pos
	element.rotation_degrees = base_rot
	element.scale = base_scale

	var part_def: VoxelModelPart = parts.get(part_id)
	if parent_index < 0:
		add_child(element)
	else:
		var parent_node: Dictionary = nodes[parent_index]
		var parent_name := str(parent_node.get("name", ""))
		var parent_part_id := str(parent_node.get("part_id", ""))
		var slot_name := str(node.get("slot", ""))
		var key := "%s::%s" % [parent_name, slot_name]
		var joint: Node3D = null
		if _joints.has(key):
			joint = _joints[key]["node"]
		else:
			var parent_part: VoxelModelPart = parts.get(parent_part_id)
			var slot_pos := Vector3.ZERO
			var slot_rot := Vector3.ZERO
			if parent_part != null:
				var slot := _find_slot(parent_part, slot_name)
				slot_pos = slot.get("position", Vector3.ZERO)
				slot_rot = slot.get("rotation", Vector3.ZERO)
			joint = Node3D.new()
			joint.name = "Joint_%s_%s" % [parent_name, slot_name]
			joint.position = slot_pos
			joint.rotation_degrees = slot_rot
			_joints[key] = {
				"node": joint,
				"base_rot": slot_rot,
				"base_pos": slot_pos,
				"owner": created[parent_index]["element"],
			}
			(created[parent_index]["element"] as Node3D).add_child(joint)
		joint.add_child(element)

	if part_def != null:
		var mesh: ArrayMesh = mesh_cache.get(part_id)
		if mesh == null:
			mesh = part_def.build_mesh()
			mesh_cache[part_id] = mesh
		if mesh != null and mesh.get_surface_count() > 0:
			var mesh_instance := MeshInstance3D.new()
			mesh_instance.name = "Mesh_" + node_name
			mesh_instance.mesh = mesh
			mesh_instance.material_override = _make_material(part_def, part_id, mesh_cache)
			element.add_child(mesh_instance)

	_elements[node_name] = {
		"element": element,
		"base_pos": base_pos,
		"base_rot": base_rot,
		"base_scale": base_scale,
		"index": index,
		"parent": parent_index,
		"part_id": part_id,
		"node": node,
	}
	created[index] = _elements[node_name]


func _reset_pose() -> void:
	for node_name in _elements:
		var entry: Dictionary = _elements[node_name]
		var element: Node3D = entry["element"]
		element.position = entry["base_pos"]
		element.rotation_degrees = entry["base_rot"]
		element.scale = entry["base_scale"]
	for key in _joints:
		var joint_entry: Dictionary = _joints[key]
		var joint: Node3D = joint_entry["node"]
		joint.position = joint_entry["base_pos"]
		joint.rotation_degrees = joint_entry["base_rot"]


func _prepare_tracks(animation: VoxelAnimation) -> void:
	_track_cache.clear()
	if animation == null:
		return
	for track_variant in animation.get_tracks():
		if not (track_variant is Dictionary):
			continue
		var track: Dictionary = track_variant
		var keys: Array = (track.get("keys", []) as Array).duplicate()
		keys.sort_custom(func(a, b): return float(a.get("time", 0.0)) < float(b.get("time", 0.0)))
		_track_cache.append({
			"target": str(track.get("target", "rotation")),
			"node": str(track.get("node", "")),
			"slot": str(track.get("slot", "")),
			"keys": keys,
		})


static func _ease(u: float, interpolation: String) -> float:
	match interpolation:
		"step":
			return 0.0
		"quadratic":
			return u * u
		"cubic":
			return u * u * u
		"logarithmic":
			return log(1.0 + u * 9.0) / log(10.0)
		_:
			return u


static func _sample_keys(keys: Array, time: float) -> Vector3:
	if keys.is_empty():
		return Vector3.ZERO
	var first: Dictionary = keys[0]
	if time <= float(first.get("time", 0.0)):
		return first.get("value", Vector3.ZERO)
	var last: Dictionary = keys[keys.size() - 1]
	if time >= float(last.get("time", 0.0)):
		return last.get("value", Vector3.ZERO)
	for i in range(1, keys.size()):
		var k1: Dictionary = keys[i]
		if time <= float(k1.get("time", 0.0)):
			var k0: Dictionary = keys[i - 1]
			var t0 := float(k0.get("time", 0.0))
			var t1 := float(k1.get("time", 0.0))
			var u := 0.0 if absf(t1 - t0) < 1.0e-6 else (time - t0) / (t1 - t0)
			u = _ease(clampf(u, 0.0, 1.0), str(k1.get("interpolation", "linear")))
			var v0: Vector3 = k0.get("value", Vector3.ZERO)
			var v1: Vector3 = k1.get("value", Vector3.ZERO)
			return v0.lerp(v1, u)
	return last.get("value", Vector3.ZERO)


func _apply_pose_at(time: float) -> void:
	_reset_pose()
	for track_variant in _track_cache:
		var track: Dictionary = track_variant
		var value := _sample_keys(track["keys"], time)
		var target := str(track["target"])
		var node_name := str(track["node"])
		if target == "rotation":
			var key := "%s::%s" % [node_name, str(track["slot"])]
			if _joints.has(key):
				var joint: Node3D = _joints[key]["node"]
				joint.rotation_degrees = (_joints[key]["base_rot"] as Vector3) + value
		elif _elements.has(node_name):
			var entry: Dictionary = _elements[node_name]
			var element: Node3D = entry["element"]
			if target == "translation":
				element.position = (entry["base_pos"] as Vector3) + value
			elif target == "scale":
				element.scale = (entry["base_scale"] as Vector3) * value


func play(animation_id: String, restart: bool = true) -> bool:
	if not animations.has(animation_id):
		return false
	var animation: VoxelAnimation = animations[animation_id]
	return play_animation(animation, restart)


func play_animation(animation: VoxelAnimation, restart: bool = true) -> bool:
	if animation == null:
		return false
	if restart or current_animation != animation:
		animation_time = 0.0
	current_animation = animation
	current_animation_id = str(animation.get_animation_id())
	_prepare_tracks(animation)
	playing = true
	_apply_pose_at(animation_time)
	return true


func stop_animation() -> void:
	playing = false
	current_animation = null
	current_animation_id = ""
	_track_cache.clear()
	_reset_pose()


func seek(time: float) -> void:
	if current_animation == null:
		return
	var duration: float = maxf(0.001, current_animation.get_duration())
	animation_time = fposmod(time, duration) if current_animation.get_loop() else clampf(time, 0.0, duration)
	_apply_pose_at(animation_time)


func _process(delta: float) -> void:
	if not playing or current_animation == null:
		return
	var duration: float = maxf(0.001, current_animation.get_duration())
	animation_time += delta * animation_speed
	if animation_time >= duration:
		if current_animation.get_loop():
			animation_time = fposmod(animation_time, duration)
			emit_signal("animation_finished", current_animation_id)
		else:
			animation_time = duration
			playing = false
			_apply_pose_at(animation_time)
			emit_signal("animation_finished", current_animation_id)
			return
	_apply_pose_at(animation_time)


func get_slot_transform(node_name: String, slot_name: String) -> Transform3D:
	var key := "%s::%s" % [node_name, slot_name]
	if _joints.has(key):
		return (_joints[key]["node"] as Node3D).global_transform
	return global_transform


func get_joint_node(node_name: String, slot_name: String) -> Node3D:
	var key := "%s::%s" % [node_name, slot_name]
	if _joints.has(key):
		return _joints[key]["node"]
	return null


func get_element_node(node_name: String) -> Node3D:
	if _elements.has(node_name):
		return _elements[node_name]["element"]
	return null
