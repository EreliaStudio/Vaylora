class_name VoxelUvEditor
extends Control
## Compact 2D UV editor (0..1 square) for a shape face: shows the face polygon in UV space
## with numbered vertices (matching the 3D face overlay) and supports dragging points.
## Any simple polygon is supported (triangle, quad, convex or concave N-gon); the fill uses
## the face's 3D triangulation indices so diagonals match the mesher/texture split.

signal uv_changed(index: int, uv: Vector2)
signal point_selected(index: int)
signal edit_started
signal edit_finished

const MARGIN := 16.0
const HIT_RADIUS := 12.0

var uvs: PackedVector2Array = PackedVector2Array()
var triangles: PackedInt32Array = PackedInt32Array()
var loop_sizes: PackedInt32Array = PackedInt32Array()
var selected_index := -1

var _dragging := -1


func _ready() -> void:
	custom_minimum_size = Vector2(206, 206)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func set_uvs(new_uvs: PackedVector2Array, selected: int = -1, new_triangles: PackedInt32Array = PackedInt32Array(), new_loop_sizes: PackedInt32Array = PackedInt32Array()) -> void:
	uvs = new_uvs.duplicate()
	triangles = new_triangles.duplicate()
	loop_sizes = new_loop_sizes.duplicate()
	selected_index = selected
	queue_redraw()


func set_selected(index: int) -> void:
	selected_index = index
	queue_redraw()


func update_point(index: int, uv: Vector2) -> void:
	if index >= 0 and index < uvs.size():
		uvs[index] = Vector2(clampf(uv.x, 0.0, 1.0), clampf(uv.y, 0.0, 1.0))
		queue_redraw()


func _area() -> Rect2:
	var side := maxf(24.0, minf(size.x, size.y) - MARGIN * 2.0)
	var origin := Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
	return Rect2(origin, Vector2(side, side))


func _uv_to_local(uv: Vector2) -> Vector2:
	var r := _area()
	return Vector2(r.position.x + uv.x * r.size.x, r.position.y + uv.y * r.size.y)


func _local_to_uv(pos: Vector2) -> Vector2:
	var r := _area()
	return Vector2(
		clampf((pos.x - r.position.x) / maxf(1.0, r.size.x), 0.0, 1.0),
		clampf((pos.y - r.position.y) / maxf(1.0, r.size.y), 0.0, 1.0))


func _loop_ranges() -> Array:
	var ranges: Array = []
	if not loop_sizes.is_empty():
		var total := 0
		var valid := true
		for size in loop_sizes:
			if size < 3:
				valid = false
				break
			total += size
		if valid and total == uvs.size():
			var start := 0
			for size in loop_sizes:
				ranges.append(Vector2i(start, size))
				start += size
			return ranges
	if uvs.size() >= 3:
		ranges.append(Vector2i(0, uvs.size()))
	return ranges


func _is_boundary_edge(a: int, b: int) -> bool:
	for range_variant in _loop_ranges():
		var r: Vector2i = range_variant
		var start := r.x
		var count := r.y
		if a >= start and a < start + count and b >= start and b < start + count:
			var la := a - start
			var lb := b - start
			if (la + 1) % count == lb or (lb + 1) % count == la:
				return true
	return false


func _fill_triangle_indices(poly: PackedVector2Array) -> PackedInt32Array:
	if uvs.size() >= 3:
		var usable := triangles.size() >= 3 and triangles.size() % 3 == 0
		if usable:
			for index in triangles:
				if index < 0 or index >= uvs.size():
					usable = false
					break
		if usable:
			return triangles
		# Fallback triangulation only knows simple polygons; holes rely on C++ triangles.
		if loop_sizes.size() <= 1:
			return Geometry2D.triangulate_polygon(poly)
	return PackedInt32Array()


func _draw() -> void:
	var r := _area()
	var font := get_theme_default_font()
	draw_rect(r, Color("#0B1526"))
	draw_rect(r, Color("#2A3D5A"), false, 1.0)
	for i in range(1, 4):
		var t := float(i) / 4.0
		var grid_color := Color(1.0, 1.0, 1.0, 0.085)
		draw_line(Vector2(r.position.x + t * r.size.x, r.position.y), Vector2(r.position.x + t * r.size.x, r.end.y), grid_color, 1.0)
		draw_line(Vector2(r.position.x, r.position.y + t * r.size.y), Vector2(r.end.x, r.position.y + t * r.size.y), grid_color, 1.0)
	if font != null:
		draw_string(font, Vector2(r.position.x, r.end.y + 13.0), "U  0 → 1", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.66, 0.82))
		draw_string(font, Vector2(r.position.x, r.position.y - 4.0), "V  0 → 1", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.66, 0.82))
	var poly := PackedVector2Array()
	for uv in uvs:
		poly.append(_uv_to_local(uv))
	var fill_indices: PackedInt32Array = _fill_triangle_indices(poly) if uvs.size() >= 3 else PackedInt32Array()
	if not fill_indices.is_empty():
		var fill := Color(0.22, 0.74, 1.0, 0.10)
		for i in range(0, fill_indices.size(), 3):
			draw_colored_polygon(PackedVector2Array([
				poly[fill_indices[i]], poly[fill_indices[i + 1]], poly[fill_indices[i + 2]]]), fill)
		if uvs.size() > 3:
			var diagonal := Color(0.42, 0.82, 1.0, 0.24)
			for i in range(0, fill_indices.size(), 3):
				var tri := [fill_indices[i], fill_indices[i + 1], fill_indices[i + 2]]
				for edge in 3:
					var a: int = tri[edge]
					var b: int = tri[(edge + 1) % 3]
					if _is_boundary_edge(a, b):
						continue
					draw_line(poly[a], poly[b], diagonal, 1.0, true)
	if uvs.size() >= 2:
		for range_variant in _loop_ranges():
			var loop_range: Vector2i = range_variant
			for k in loop_range.y:
				var a := poly[loop_range.x + k]
				var b := poly[loop_range.x + ((k + 1) % loop_range.y)]
				draw_line(a, b, Color(0.25, 0.75, 1.0, 0.65), 1.5, true)
	for i in uvs.size():
		var pos := poly[i]
		var selected := i == selected_index
		var color := Color("#FDE68A") if selected else Color("#7DD3FC")
		draw_circle(pos, 7.0, Color("#061120"))
		draw_circle(pos, 5.0 if not selected else 6.0, color)
		if selected:
			draw_arc(pos, 10.0, 0.0, TAU, 24, Color("#FDE68A"), 2.0, true)
		if font != null:
			var label_offset := Vector2(9.0, -7.0)
			if uvs[i].y < 0.12:
				label_offset.y = 15.0
			elif uvs[i].y > 0.88:
				label_offset.y = -7.0
			if uvs[i].x > 0.88:
				label_offset.x = -19.0
			draw_string(font, pos + label_offset, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#EAF6FF") if not selected else Color("#FDE68A"))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			var best := -1
			var best_dist := HIT_RADIUS
			for i in uvs.size():
				var dist := _uv_to_local(uvs[i]).distance_to(mb.position)
				if dist <= best_dist:
					best_dist = dist
					best = i
			if best >= 0:
				selected_index = best
				_dragging = best
				emit_signal("point_selected", best)
				emit_signal("edit_started")
				queue_redraw()
				accept_event()
		else:
			if _dragging >= 0:
				_dragging = -1
				emit_signal("edit_finished")
				accept_event()
	elif event is InputEventMouseMotion and _dragging >= 0:
		var mm := event as InputEventMouseMotion
		var uv := _local_to_uv(mm.position)
		uvs[_dragging] = uv
		emit_signal("uv_changed", _dragging, uv)
		queue_redraw()
		accept_event()
