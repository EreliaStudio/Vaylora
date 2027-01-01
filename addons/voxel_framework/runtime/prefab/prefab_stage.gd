class_name PrefabStage
extends Node3D
## Empty prefab building stage: a 1x1 grid at y=0, voxel cells above it
## (cells x,z in [-GRID_HALF, GRID_HALF-1], y in [0, MAX_Y-1]) rendered with batched
## MultiMeshes, plus editor-only tagged markers with 3D gizmos and labels.
## No terrain, no streaming, no collision: the prefab creator flies around this stage.

signal changed()

const GRID_HALF := 24
const MAX_Y := 48
## Visual layer used by all prefab-editor geometry so the studio's own sun (cull_mask 2)
## lights it independently from the game world's lights (layer 1).
const RENDER_LAYER := 2
const RAY_DISTANCE := 96.0
const TAG_COLORS := {
	"anchor": Color("#38BDF8"),
	"connection": Color("#FBBF24"),
	"spawn": Color("#34D399"),
	"chest": Color("#FB923C"),
	"trigger": Color("#C084FC"),
	"door": Color("#C084FC"),
	"exit": Color("#C084FC"),
	"light": Color("#FDE68A"),
}

var registry: VoxelRegistry
var cells: Dictionary = {}
var markers: Array = []
var show_markers := true
var auto_rebuild := true

var _next_marker_id := 1
var _block_root: Node3D
var _marker_root: Node3D
var _grid_root: Node3D
var _multimeshes: Dictionary = {}
var _mesh_cache: Dictionary = {}


func _ready() -> void:
	_ensure_initialized()


func _ensure_initialized() -> void:
	if _block_root != null:
		return
	_block_root = Node3D.new()
	_block_root.name = "Blocks"
	add_child(_block_root)
	_marker_root = Node3D.new()
	_marker_root.name = "Markers"
	add_child(_marker_root)
	_build_grid()


func setup(p_registry: VoxelRegistry) -> void:
	_ensure_initialized()
	registry = p_registry
	_mesh_cache.clear()
	if registry != null:
		for cell_variant in cells.keys():
			if registry.get_definition(int(cells[cell_variant]["id"])) == null:
				cells.erase(cell_variant)
	_rebuild_blocks()
	_rebuild_markers()
	changed.emit()


# ---------------------------------------------------------------------------
# Grid
# ---------------------------------------------------------------------------

func _build_grid() -> void:
	_grid_root = Node3D.new()
	_grid_root.name = "Grid"
	add_child(_grid_root)

	var plane_mesh := PlaneMesh.new()
	plane_mesh.size = Vector2(GRID_HALF * 2.0, GRID_HALF * 2.0)
	var plane := MeshInstance3D.new()
	plane.name = "GridPlane"
	plane.mesh = plane_mesh
	plane.position = Vector3(0.0, -0.01, 0.0)
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plane.layers = RENDER_LAYER
	var plane_material := StandardMaterial3D.new()
	plane_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plane_material.albedo_color = Color("#0C1829")
	plane.material_override = plane_material
	_grid_root.add_child(plane)

	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var base_color := Color("#2A4568")
	var major_color := Color("#426C9C")
	var axis_color := Color("#38BDF8")
	var line_y := 0.006
	for i in range(-GRID_HALF, GRID_HALF + 1):
		var color := axis_color if i == 0 else (major_color if i % 8 == 0 else base_color)
		vertices.append(Vector3(-GRID_HALF, line_y, i))
		colors.append(color)
		vertices.append(Vector3(GRID_HALF, line_y, i))
		colors.append(color)
		vertices.append(Vector3(i, line_y, -GRID_HALF))
		colors.append(color)
		vertices.append(Vector3(i, line_y, GRID_HALF))
		colors.append(color)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var line_mesh := ArrayMesh.new()
	line_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var line_material := StandardMaterial3D.new()
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.vertex_color_use_as_albedo = true
	line_material.albedo_color = Color.WHITE
	var lines := MeshInstance3D.new()
	lines.name = "GridLines"
	lines.mesh = line_mesh
	lines.material_override = line_material
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lines.layers = RENDER_LAYER
	_grid_root.add_child(lines)


# ---------------------------------------------------------------------------
# Blocks
# ---------------------------------------------------------------------------

func in_bounds(cell: Vector3i) -> bool:
	return cell.x >= -GRID_HALF and cell.x < GRID_HALF and cell.z >= -GRID_HALF and cell.z < GRID_HALF and cell.y >= 0 and cell.y < MAX_Y


func get_voxel(cell: Vector3i) -> Dictionary:
	return cells.get(cell, {})


func block_count() -> int:
	return cells.size()


func set_voxel(cell: Vector3i, id: int, turns: int = 0, flip: bool = false) -> bool:
	_ensure_initialized()
	if not in_bounds(cell) or id <= 0:
		return false
	if registry != null and registry.get_definition(id) == null:
		return false
	cells[cell] = {"id": id, "turns": posmod(turns, 4), "flip": flip}
	if auto_rebuild:
		_rebuild_blocks()
	changed.emit()
	return true


func remove_voxel(cell: Vector3i) -> bool:
	_ensure_initialized()
	if not cells.has(cell):
		return false
	cells.erase(cell)
	if auto_rebuild:
		_rebuild_blocks()
	changed.emit()
	return true


func clear_blocks() -> void:
	_ensure_initialized()
	if cells.is_empty():
		return
	cells.clear()
	_rebuild_blocks()
	changed.emit()


func _block_mesh(def_id: int, orientation: int) -> ArrayMesh:
	var key := "%d:%d" % [def_id, orientation]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	if registry == null:
		return null
	var definition := registry.get_definition(def_id)
	if definition == null:
		return null
	var mesh: ArrayMesh = registry.build_definition_mesh(definition, orientation)
	_mesh_cache[key] = mesh
	return mesh


func _rebuild_blocks() -> void:
	_ensure_initialized()
	if _block_root == null:
		return
	var groups: Dictionary = {}
	if registry != null:
		for cell_variant in cells.keys():
			var data: Dictionary = cells[cell_variant]
			var orient := (int(data["turns"]) & 3) | (4 if bool(data["flip"]) else 0)
			var key := "%d:%d" % [int(data["id"]), orient]
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(cell_variant)
	for key_variant in _multimeshes.keys():
		if not groups.has(key_variant):
			(_multimeshes[key_variant] as MultiMeshInstance3D).visible = false
	for key_variant in groups:
		var key := str(key_variant)
		var cell_list: Array = groups[key_variant]
		var parts := key.split(":")
		var mesh := _block_mesh(int(parts[0]), int(parts[1]))
		if mesh == null:
			continue
		var inst: MultiMeshInstance3D
		if _multimeshes.has(key):
			inst = _multimeshes[key]
		else:
			inst = MultiMeshInstance3D.new()
			inst.name = "Blocks_" + key.replace(":", "_")
			inst.layers = RENDER_LAYER
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = mesh
			inst.multimesh = multi
			_block_root.add_child(inst)
			_multimeshes[key] = inst
		var mm: MultiMesh = inst.multimesh
		mm.mesh = mesh
		mm.instance_count = cell_list.size()
		mm.visible_instance_count = cell_list.size()
		for i in cell_list.size():
			var cell: Vector3i = cell_list[i]
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(cell.x, cell.y, cell.z)))
		inst.visible = true


# ---------------------------------------------------------------------------
# Raycast (voxel DDA + y=0 grid plane)
# ---------------------------------------------------------------------------

func raycast(origin: Vector3, direction: Vector3, max_distance: float = RAY_DISTANCE) -> Dictionary:
	_ensure_initialized()
	var dir := direction.normalized()
	if dir.length_squared() < 0.5:
		return {"hit": false, "kind": "none"}
	var originals := [origin.x, origin.y, origin.z]
	var dirs := [dir.x, dir.y, dir.z]
	var c := [floori(origin.x), floori(origin.y), floori(origin.z)]
	var st := [0, 0, 0]
	var td := [INF, INF, INF]
	var tm := [INF, INF, INF]
	for axis in 3:
		if dirs[axis] > 1.0e-7:
			st[axis] = 1
		elif dirs[axis] < -1.0e-7:
			st[axis] = -1
		if st[axis] != 0:
			td[axis] = absf(1.0 / dirs[axis])
			var boundary := float(c[axis] + (1 if st[axis] > 0 else 0))
			tm[axis] = (boundary - originals[axis]) / dirs[axis]
	var start_cell := Vector3i(c[0], c[1], c[2])
	if cells.has(start_cell):
		return {
			"hit": true, "kind": "voxel", "cell": start_cell, "normal": Vector3i.ZERO,
			"distance": 0.0, "position": origin, "target_cell": start_cell,
		}
	var t := 0.0
	for _guard in 4096:
		var axis := 0
		if tm[1] < tm[0]:
			axis = 1
		if tm[2] < tm[axis]:
			axis = 2
		t = tm[axis]
		if t > max_distance:
			break
		tm[axis] += td[axis]
		c[axis] += st[axis]
		var cell := Vector3i(c[0], c[1], c[2])
		if cells.has(cell):
			var n := [0, 0, 0]
			n[axis] = -st[axis]
			var normal := Vector3i(n[0], n[1], n[2])
			return {
				"hit": true, "kind": "voxel", "cell": cell, "normal": normal, "distance": t,
				"position": origin + dir * t, "target_cell": cell + normal,
			}
	# No voxel hit: intersect the y=0 grid plane (blocks sit in cells y >= 0).
	if origin.y > 0.0001 and dir.y < -1.0e-6:
		var plane_t := -origin.y / dir.y
		if plane_t >= 0.0 and plane_t <= max_distance:
			var p := origin + dir * plane_t
			if absf(p.x) <= float(GRID_HALF) and absf(p.z) <= float(GRID_HALF):
				var grid_cell := Vector3i(clampi(floori(p.x), -GRID_HALF, GRID_HALF - 1), 0, clampi(floori(p.z), -GRID_HALF, GRID_HALF - 1))
				return {
					"hit": true, "kind": "grid", "cell": grid_cell, "normal": Vector3i(0, 1, 0),
					"distance": plane_t, "position": p, "target_cell": grid_cell,
				}
	return {"hit": false, "kind": "none"}


func marker_position_for_hit(hit: Dictionary) -> Vector3:
	if not bool(hit.get("hit", false)):
		return Vector3.ZERO
	if str(hit.get("kind", "")) == "voxel":
		var cell: Vector3i = hit["cell"]
		var normal: Vector3i = hit["normal"]
		if normal == Vector3i.ZERO:
			normal = Vector3i(0, 1, 0)
		return Vector3(cell.x + 0.5, cell.y + 0.5, cell.z + 0.5) + Vector3(normal.x, normal.y, normal.z) * 0.5
	if str(hit.get("kind", "")) == "grid":
		var cell: Vector3i = hit["cell"]
		return Vector3(float(cell.x) + 0.5, 0.0, float(cell.z) + 0.5)
	return Vector3.ZERO


# ---------------------------------------------------------------------------
# Tagged markers (editor metadata, invisible to the player in game)
# ---------------------------------------------------------------------------

static func tag_color(tag: String) -> Color:
	var lower := tag.to_lower()
	for key_variant in TAG_COLORS.keys():
		var key := str(key_variant)
		if lower == key or lower.begins_with(key):
			return TAG_COLORS[key_variant]
	return Color("#F472B6")


func marker_count() -> int:
	return markers.size()


func add_marker(position: Vector3, tag: String, text: String) -> Dictionary:
	_ensure_initialized()
	var clean_tag := tag.strip_edges()
	if clean_tag == "":
		clean_tag = "marker"
	var marker := {"id": _next_marker_id, "tag": clean_tag, "text": text, "position": position}
	_next_marker_id += 1
	markers.append(marker)
	_rebuild_markers()
	changed.emit()
	return marker


func get_marker(marker_id: int) -> Dictionary:
	for marker in markers:
		if int(marker["id"]) == marker_id:
			return marker
	return {}


func update_marker(marker_id: int, tag: String, text: String) -> bool:
	_ensure_initialized()
	for i in markers.size():
		var marker: Dictionary = markers[i]
		if int(marker["id"]) == marker_id:
			var clean_tag := tag.strip_edges()
			if clean_tag == "":
				clean_tag = "marker"
			markers[i] = {"id": marker_id, "tag": clean_tag, "text": text, "position": marker["position"]}
			_rebuild_markers()
			changed.emit()
			return true
	return false


func remove_marker(marker_id: int) -> bool:
	_ensure_initialized()
	for i in markers.size():
		if int(markers[i]["id"]) == marker_id:
			markers.remove_at(i)
			_rebuild_markers()
			changed.emit()
			return true
	return false


func clear_markers() -> void:
	_ensure_initialized()
	if markers.is_empty():
		return
	markers.clear()
	_next_marker_id = 1
	_rebuild_markers()
	changed.emit()


func set_markers_visible(enabled: bool) -> void:
	show_markers = enabled
	_rebuild_markers()


func _rebuild_markers() -> void:
	_ensure_initialized()
	if _marker_root == null:
		return
	for child in _marker_root.get_children():
		_marker_root.remove_child(child)
		child.queue_free()
	if not show_markers:
		return
	for marker_variant in markers:
		var marker: Dictionary = marker_variant
		var tag := str(marker["tag"])
		var text := str(marker["text"]).strip_edges()
		var color := tag_color(tag)
		var node := Node3D.new()
		node.name = "Marker_%d" % int(marker["id"])
		node.position = marker["position"]
		_marker_root.add_child(node)

		var diamond := SphereMesh.new()
		diamond.radius = 0.14
		diamond.height = 0.34
		diamond.radial_segments = 12
		diamond.rings = 6
		var gizmo := MeshInstance3D.new()
		gizmo.mesh = diamond
		gizmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gizmo.layers = RENDER_LAYER
		var gizmo_material := StandardMaterial3D.new()
		gizmo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gizmo_material.albedo_color = color
		gizmo.material_override = gizmo_material
		node.add_child(gizmo)

		var tag_label := Label3D.new()
		tag_label.text = tag
		tag_label.position = Vector3(0.0, 0.62, 0.0)
		tag_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag_label.font_size = 48
		tag_label.outline_size = 12
		tag_label.outline_modulate = Color(0.02, 0.05, 0.09, 0.95)
		tag_label.modulate = color.lightened(0.25)
		tag_label.pixel_size = 0.0075
		tag_label.no_depth_test = true
		tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		tag_label.layers = RENDER_LAYER
		node.add_child(tag_label)

		if text != "":
			var text_label := Label3D.new()
			text_label.text = text
			text_label.position = Vector3(0.0, 0.32, 0.0)
			text_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			text_label.font_size = 32
			text_label.outline_size = 10
			text_label.outline_modulate = Color(0.02, 0.05, 0.09, 0.92)
			text_label.modulate = Color("#DCE8F8")
			text_label.pixel_size = 0.006
			text_label.no_depth_test = true
			text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			text_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			text_label.layers = RENDER_LAYER
			node.add_child(text_label)


# ---------------------------------------------------------------------------
# Serialization
# ---------------------------------------------------------------------------

func blocks_data() -> Array:
	var result: Array = []
	for cell_variant in cells.keys():
		var cell: Vector3i = cell_variant
		var data: Dictionary = cells[cell_variant]
		result.append({
			"pos": [cell.x, cell.y, cell.z],
			"id": int(data["id"]),
			"turns": int(data["turns"]),
			"flip": bool(data["flip"]),
		})
	result.sort_custom(func(a, b): return PrefabStore._block_less(a, b))
	return result


func markers_data() -> Array:
	var result: Array = []
	for marker_variant in markers:
		var marker: Dictionary = marker_variant
		var pos: Vector3 = marker["position"]
		result.append({
			"id": int(marker["id"]),
			"tag": str(marker["tag"]),
			"text": str(marker["text"]),
			"position": [pos.x, pos.y, pos.z],
		})
	return result


func to_data(prefab_name: String) -> Dictionary:
	return PrefabStore.make_data(prefab_name, blocks_data(), markers_data())


func from_data(data: Dictionary) -> Array:
	_ensure_initialized()
	var errors: Array = []
	cells.clear()
	markers.clear()
	_next_marker_id = 1
	var blocks_variant = data.get("blocks", [])
	if blocks_variant is Array:
		for block_variant in blocks_variant:
			if not (block_variant is Dictionary):
				continue
			var block: Dictionary = block_variant
			var pos = block.get("pos", [])
			if not (pos is Array) or pos.size() < 3:
				errors.append("Bloc avec position invalide ignoré.")
				continue
			var cell := Vector3i(int(round(float(pos[0]))), int(round(float(pos[1]))), int(round(float(pos[2]))))
			var id := int(block.get("id", 0))
			if id <= 0 or (registry != null and registry.get_definition(id) == null):
				errors.append("Voxel %d inconnu pour le bloc %s ignoré." % [id, str(cell)])
				continue
			if not in_bounds(cell):
				errors.append("Bloc hors de la grille %s ignoré." % str(cell))
				continue
			cells[cell] = {"id": id, "turns": posmod(int(block.get("turns", 0)), 4), "flip": bool(block.get("flip", false))}
	var max_id := 0
	var used_marker_ids: Dictionary = {}
	var markers_variant = data.get("markers", [])
	if markers_variant is Array:
		for marker_variant in markers_variant:
			if not (marker_variant is Dictionary):
				continue
			var marker: Dictionary = marker_variant
			var pos_arr = marker.get("position", [])
			if not (pos_arr is Array) or pos_arr.size() < 3:
				errors.append("Marqueur avec position invalide ignoré.")
				continue
			var marker_id := int(marker.get("id", 0))
			if marker_id <= 0 or used_marker_ids.has(marker_id):
				marker_id = max_id + 1
			used_marker_ids[marker_id] = true
			max_id = maxi(max_id, marker_id)
			var tag := str(marker.get("tag", "marker")).strip_edges()
			if tag == "":
				tag = "marker"
			markers.append({
				"id": marker_id,
				"tag": tag,
				"text": str(marker.get("text", "")),
				"position": Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2])),
			})
	_next_marker_id = max_id + 1
	_rebuild_blocks()
	_rebuild_markers()
	changed.emit()
	return errors


func clear_all() -> void:
	_ensure_initialized()
	cells.clear()
	markers.clear()
	_next_marker_id = 1
	_rebuild_blocks()
	_rebuild_markers()
	changed.emit()
