class_name VayloraPrefabMap
extends Control
## Lightweight top-down preview of a Studio prefab (blocks + markers) used by arena and
## town creator pages. Draws projected X/Z blocks with height shading and marker diamonds.

var prefab_data: Dictionary = {}
var pack: VoxelContentPack
var highlight_marker := ""
var _blocks: Array = []
var _markers: Array = []
var _bounds_min := Vector2.ZERO
var _bounds_max := Vector2.ZERO
var _has_bounds := false


func _init() -> void:
	custom_minimum_size = Vector2(260, 190)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS


func setup(data: Dictionary, p_pack: VoxelContentPack, marker_tag: String = "") -> void:
	prefab_data = data if data != null else {}
	pack = p_pack
	highlight_marker = marker_tag
	_blocks.clear()
	_markers.clear()
	_has_bounds = false
	var raw_blocks = prefab_data.get("blocks", [])
	if raw_blocks is Array:
		for block in raw_blocks:
			if block is Dictionary:
				_blocks.append(block)
	var raw_markers = prefab_data.get("markers", [])
	if raw_markers is Array:
		for marker in raw_markers:
			if marker is Dictionary:
				_markers.append(marker)
	if _blocks.is_empty():
		queue_redraw()
		return
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for block in _blocks:
		var pos = block.get("pos", [])
		if not (pos is Array) or pos.size() < 3:
			continue
		var point := Vector2(float(pos[0]), float(pos[2]))
		minimum.x = minf(minimum.x, point.x)
		minimum.y = minf(minimum.y, point.y)
		maximum.x = maxf(maximum.x, point.x)
		maximum.y = maxf(maximum.y, point.y)
	if minimum.x != INF:
		_bounds_min = minimum
		_bounds_max = maximum
		_has_bounds = true
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _voxel_color(registry_id: int, y: float) -> Color:
	var voxel_id := ""
	if pack != null:
		for id in pack.voxel_defs:
			if int(pack.voxel_defs[id].get("registry_id", -1)) == registry_id:
				voxel_id = str(id)
				break
	var base := Color("#6B7C93")
	if voxel_id.contains("grass"):
		base = Color("#4E9A57")
	elif voxel_id.contains("moss"):
		base = Color("#4D7F57")
	elif voxel_id.contains("sand"):
		base = Color("#C8B37A")
	elif voxel_id.contains("brick"):
		base = Color("#A45A4B")
	elif voxel_id.contains("plank"):
		base = Color("#B08A58")
	elif voxel_id.contains("window"):
		base = Color("#5CC8D8")
	elif voxel_id.contains("leaves"):
		base = Color("#3E7D4A")
	elif voxel_id.contains("wall"):
		base = Color("#56657A")
	elif voxel_id.contains("wood") or voxel_id.contains("post"):
		base = Color("#8E6A42")
	elif voxel_id.contains("stone") or voxel_id.contains("slab"):
		base = Color("#8A97A8")
	elif voxel_id.contains("dirt"):
		base = Color("#7A5B3E")
	elif voxel_id == "" and registry_id > 0:
		base = Color.from_hsv(float((registry_id * 37) % 100) / 100.0, 0.35, 0.72)
	var shade := clampf(0.72 + y * 0.12, 0.6, 1.45)
	return Color(base.r * shade, base.g * shade, base.b * shade, 1.0)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color("#0A1424"), true)
	draw_rect(rect, Color("#223652"), false, 1.0)
	var font := get_theme_default_font()
	var font_size := 11
	if not _has_bounds:
		var empty_text := "Aucun prefab à afficher" if prefab_data.is_empty() else "Prefab sans blocs"
		draw_string(font, Vector2(16, size.y * 0.5), empty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size + 1, Color("#8094B0"))
		return
	var world_w := _bounds_max.x - _bounds_min.x + 1.0
	var world_d := _bounds_max.y - _bounds_min.y + 1.0
	var padding := 16.0
	var top_reserve := 8.0
	var cell := minf((size.x - padding * 2.0) / maxf(world_w, 1.0), (size.y - padding * 2.0 - top_reserve) / maxf(world_d, 1.0))
	cell = clampf(cell, 3.0, 26.0)
	var map_size := Vector2(world_w * cell, world_d * cell)
	var origin := Vector2((size.x - map_size.x) * 0.5, (size.y - map_size.y) * 0.5 + top_reserve * 0.5)
	var sorted: Array = _blocks.duplicate()
	sorted.sort_custom(func(a, b):
		var pa = a.get("pos", [0, 0, 0])
		var pb = b.get("pos", [0, 0, 0])
		if float(pa[1]) != float(pb[1]):
			return float(pa[1]) < float(pb[1])
		if float(pa[2]) != float(pb[2]):
			return float(pa[2]) < float(pb[2])
		return float(pa[0]) < float(pb[0])
	)
	for block in sorted:
		var pos = block.get("pos", [])
		if not (pos is Array) or pos.size() < 3:
			continue
		var x := float(pos[0]) - _bounds_min.x
		var y := float(pos[1])
		var z := float(pos[2]) - _bounds_min.y
		var cell_rect := Rect2(origin + Vector2(x * cell, z * cell), Vector2(cell - 1.0, cell - 1.0))
		var color := _voxel_color(int(block.get("id", 0)), y)
		draw_rect(cell_rect, color, true)
		if cell >= 10.0 and y > 0.0:
			draw_rect(cell_rect, Color(1, 1, 1, 0.10), false, 1.0)
	for marker in _markers:
		var pos = marker.get("position", [])
		if not (pos is Array) or pos.size() < 3:
			continue
		var mx := float(pos[0]) - _bounds_min.x
		var mz := float(pos[2]) - _bounds_min.y
		var center := origin + Vector2(mx * cell + cell * 0.5, mz * cell + cell * 0.5)
		var tag := str(marker.get("tag", ""))
		var is_highlight := highlight_marker != "" and tag == highlight_marker
		var marker_color := Color("#F59E0B") if not is_highlight else Color("#22D3EE")
		var radius := 5.0 if not is_highlight else 7.0
		var points := PackedVector2Array([
			center + Vector2(0, -radius),
			center + Vector2(radius, 0),
			center + Vector2(0, radius),
			center + Vector2(-radius, 0),
		])
		draw_colored_polygon(points, marker_color)
		if is_highlight:
			draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), Color.WHITE, 1.5)
		if tag != "" and cell >= 9.0:
			draw_string(font, center + Vector2(7, 4), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#E2E8F0"))
