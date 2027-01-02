class_name VayloraFeatBoardGraph
extends Control
## Interactive Path-of-Exile-style Feat Board graph embedded in the species center workspace.
## Nodes live inside the species definition (`feat_nodes`, links = `requires`). The graph
## supports selection, drag-to-move (positions stored as node `pos` [x, y]), Shift+click
## prerequisite linking, toolbar add/delete/auto-layout via the species page, and an automatic
## radial layout (circle 0 at center, outer circles on rings ordered by parent angle).

const D = preload("res://game/content/vaylora_defs.gd")
const WORLD_SIZE := Vector2(1000.0, 680.0)
const KIND_COLORS := {
	"passive": Color("#A78BFA"),
	"ability": Color("#38BDF8"),
	"stat": Color("#34D399"),
	"form": Color("#F59E0B"),
}
const KIND_GLYPHS := {
	"passive": "P",
	"ability": "C",
	"stat": "S",
	"form": "F",
}

var page = null
var selected_id := ""
var _nodes: Array = []
var _positions: Dictionary = {}
var _screen_positions: Dictionary = {}
var _transform_origin := Vector2.ZERO
var _transform_scale := 1.0
var _drag_node := ""
var _drag_offset := Vector2.ZERO
var _drag_screen := Vector2.INF
var _drag_start_screen := Vector2.ZERO
var _drag_moved := false
var _hover_id := ""


func _init() -> void:
	custom_minimum_size = Vector2(0, 430)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK


func setup(p_page, _species_id: String, nodes: Array) -> void:
	page = p_page
	_nodes = nodes.duplicate(true)
	selected_id = ""
	if page != null and page.has_method("get_selected_feat_node_id"):
		selected_id = str(page.get_selected_feat_node_id())
	_recompute_world_positions()
	if page != null and page.has_method("register_feat_graph"):
		page.register_feat_graph(self)
	queue_redraw()


func set_selected_node(node_id: String) -> void:
	selected_id = node_id
	queue_redraw()


func _recompute_world_positions() -> void:
	_positions = auto_layout(_nodes)
	for node_variant in _nodes:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		var node_id := str(node.get("id", ""))
		var raw_pos = node.get("pos")
		if raw_pos is Array and raw_pos.size() >= 2 and (raw_pos[0] is int or raw_pos[0] is float) and (raw_pos[1] is int or raw_pos[1] is float):
			_positions[node_id] = Vector2(float(raw_pos[0]), float(raw_pos[1]))


## Deterministic radial layout: circle 0 nodes at the center, circles 1..N on concentric
## rings. Nodes in a ring are sorted by their parents' angle, so branches radiate outward.
static func auto_layout(nodes: Array) -> Dictionary:
	var result: Dictionary = {}
	var valid: Array = []
	var max_circle := 0
	for node_variant in nodes:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		valid.append(node)
		max_circle = maxi(max_circle, clampi(int(node.get("circle", 0)), 0, 8))
	if valid.is_empty():
		return result
	var by_circle: Dictionary = {}
	for node in valid:
		var circle := clampi(int(node.get("circle", 0)), 0, max_circle)
		if not by_circle.has(circle):
			by_circle[circle] = []
		(by_circle[circle] as Array).append(node)
	var center := WORLD_SIZE * 0.5
	var center_nodes: Array = by_circle.get(0, [])
	if center_nodes.size() <= 1:
		for node in center_nodes:
			result[str(node.get("id", ""))] = center
	else:
		for index in center_nodes.size():
			var angle := -PI * 0.5 + TAU * float(index) / float(center_nodes.size())
			result[str(center_nodes[index].get("id", ""))] = center + Vector2(cos(angle), sin(angle)) * 70.0
	var max_radius := minf(WORLD_SIZE.x * 0.5 - 90.0, WORLD_SIZE.y * 0.5 - 70.0)
	var ring_step := max_radius / float(maxi(1, max_circle))
	if max_circle == 0:
		return result
	for circle in range(1, max_circle + 1):
		var ring_nodes: Array = by_circle.get(circle, [])
		if ring_nodes.is_empty():
			continue
		var items: Array = []
		for node_variant in ring_nodes:
			var node: Dictionary = node_variant
			var desired := -PI * 0.5
			var angle_sum := 0.0
			var angle_count := 0
			var raw_requires = node.get("requires", [])
			if raw_requires is Array:
				for parent_variant in raw_requires:
					var parent_id := str(parent_variant)
					if result.has(parent_id):
						var relative: Vector2 = (result[parent_id] as Vector2) - center
						angle_sum += atan2(relative.y, relative.x)
						angle_count += 1
			if angle_count > 0:
				desired = angle_sum / float(angle_count)
			items.append({"node": node, "angle": desired})
		items.sort_custom(func(a, b): return float(a["angle"]) < float(b["angle"]))
		var count := items.size()
		var base_angle := -PI * 0.5
		if count > 0:
			base_angle = float(items[0]["angle"])
		var radius := ring_step * float(circle)
		for index in count:
			var node: Dictionary = items[index]["node"]
			var angle := base_angle + TAU * float(index) / float(count)
			result[str(node.get("id", ""))] = center + Vector2(cos(angle), sin(angle)) * radius
	return result


func _compute_screen_transform() -> void:
	_screen_positions.clear()
	if _positions.is_empty() or size.x < 2.0 or size.y < 2.0:
		return
	var bounds := Rect2()
	var first := true
	for node_id in _positions:
		var point: Vector2 = _positions[node_id]
		if first:
			bounds = Rect2(point, Vector2.ZERO)
			first = false
		else:
			bounds = bounds.expand(point)
	bounds = bounds.grow(38.0)
	if bounds.size.x < 120.0:
		bounds = bounds.grow_individual((120.0 - bounds.size.x) * 0.5, 0.0, (120.0 - bounds.size.x) * 0.5, 0.0)
	if bounds.size.y < 120.0:
		bounds = bounds.grow_individual(0.0, (120.0 - bounds.size.y) * 0.5, 0.0, (120.0 - bounds.size.y) * 0.5)
	var padding := 18.0
	var available := Vector2(maxf(1.0, size.x - padding * 2.0), maxf(1.0, size.y - padding * 2.0))
	var scale := minf(available.x / maxf(bounds.size.x, 1.0), available.y / maxf(bounds.size.y, 1.0))
	scale = clampf(scale, 0.06, 2.6)
	_transform_scale = scale
	_transform_origin = size * 0.5 - (bounds.position + bounds.size * 0.5) * scale
	for node_variant in _nodes:
		if not (node_variant is Dictionary):
			continue
		var node_id := str((node_variant as Dictionary).get("id", ""))
		if _positions.has(node_id):
			_screen_positions[node_id] = _transform_origin + (_positions[node_id] as Vector2) * scale
	if _drag_node != "" and _drag_screen != Vector2.INF and _screen_positions.has(_drag_node):
		_screen_positions[_drag_node] = _drag_screen


func _screen_pos_of(node_id: String) -> Vector2:
	if node_id == _drag_node and _drag_screen != Vector2.INF:
		return _drag_screen
	return _screen_positions.get(node_id, Vector2.ZERO)


func _node_at(local_pos: Vector2) -> String:
	var best := ""
	var best_distance := INF
	for node_id in _screen_positions:
		var center: Vector2 = _screen_pos_of(str(node_id))
		var distance := center.distance_to(local_pos)
		if distance <= 26.0 and distance < best_distance:
			best = str(node_id)
			best_distance = distance
	return best


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color("#08111F"), true)
	draw_rect(rect, Color("#223652"), false, 1.0)
	var font := get_theme_default_font()
	if _nodes.is_empty():
		var empty_text := "Aucun feat — créez le nœud racine pour commencer l'arbre"
		var empty_size := font.get_string_size(empty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		draw_string(font, Vector2((size.x - empty_size.x) * 0.5, size.y * 0.5), empty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#8094B0"))
		return
	_compute_screen_transform()
	# Subtle rings for progression circles.
	var center_world := WORLD_SIZE * 0.5
	var max_circle := 0
	for node_variant in _nodes:
		if node_variant is Dictionary:
			max_circle = maxi(max_circle, clampi(int((node_variant as Dictionary).get("circle", 0)), 0, 8))
	if max_circle > 0:
		var max_radius := minf(WORLD_SIZE.x * 0.5 - 90.0, WORLD_SIZE.y * 0.5 - 70.0)
		var ring_step := max_radius / float(max_circle)
		for circle in range(1, max_circle + 1):
			var ring_center := _transform_origin + center_world * _transform_scale
			draw_arc(ring_center, ring_step * float(circle) * _transform_scale, 0.0, TAU, 64, Color(0.22, 0.34, 0.52, 0.22), 1.0, true)
	# Links first (under nodes).
	var node_lookup: Dictionary = {}
	for node_variant in _nodes:
		if node_variant is Dictionary:
			var node: Dictionary = node_variant
			node_lookup[str(node.get("id", ""))] = node
	for node_id in node_lookup:
		var node: Dictionary = node_lookup[node_id]
		var raw_requires = node.get("requires", [])
		if not (raw_requires is Array):
			continue
		for parent_variant in raw_requires:
			var parent_id := str(parent_variant)
			if not _screen_positions.has(parent_id):
				continue
			var from: Vector2 = _screen_pos_of(parent_id)
			var to: Vector2 = _screen_pos_of(node_id)
			var active: bool = node_id == selected_id or parent_id == selected_id
			draw_line(from, to, Color("#38BDF8") if active else Color("#36567D"), 2.6 if active else 1.6, true)
	# Nodes.
	for node_id in node_lookup:
		var node: Dictionary = node_lookup[node_id]
		if not _screen_positions.has(node_id):
			continue
		var center: Vector2 = _screen_pos_of(node_id)
		var kind := D.normalize_feat_kind(str(node.get("kind", "ability")))
		var color: Color = KIND_COLORS.get(kind, Color("#38BDF8"))
		var circle := clampi(int(node.get("circle", 0)), 0, 8)
		var is_selected: bool = node_id == selected_id
		var is_hovered: bool = node_id == _hover_id
		var radius := 17.0 + (4.0 if circle == 0 else 0.0) + (2.0 if is_selected else 0.0)
		draw_circle(center + Vector2(0.0, 2.0), radius + 2.0, Color(0.0, 0.0, 0.0, 0.35))
		draw_circle(center, radius, Color("#0E1C32"))
		draw_arc(center, radius, 0.0, TAU, 32, color, 2.6, true)
		if circle == 0:
			draw_arc(center, radius + 3.5, 0.0, TAU, 32, Color(color.r, color.g, color.b, 0.55), 1.4, true)
		if is_selected:
			draw_arc(center, radius + 6.0, 0.0, TAU, 32, Color("#FFFFFF"), 1.8, true)
		elif is_hovered:
			draw_arc(center, radius + 4.0, 0.0, TAU, 32, Color(color.r, color.g, color.b, 0.6), 1.4, true)
		var glyph := str(KIND_GLYPHS.get(kind, "?"))
		var glyph_size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		draw_string(font, center + Vector2(-glyph_size.x * 0.5, 5.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color.lightened(0.35))
		var node_name := VayloraTranslations.display(page.pack if page != null else null, node, node_id)
		if node_name.length() > 22:
			node_name = node_name.substr(0, 21) + "…"
		var label_color := Color("#FFFFFF") if is_selected else Color("#CBD9EC")
		draw_string(font, Vector2(center.x - 72.0, center.y + radius + 16.0), node_name, HORIZONTAL_ALIGNMENT_CENTER, 144.0, 11, label_color)
	# Overlay header + selected summary + legend.
	var selected_node: Dictionary = node_lookup.get(selected_id, {})
	var header := "FEAT BOARD — %d nœud(s)" % _nodes.size()
	draw_string(font, Vector2(12.0, 18.0), header, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#7DD3FC"))
	if not selected_node.is_empty():
		var selected_kind := D.normalize_feat_kind(str(selected_node.get("kind", "ability")))
		var summary := "%s · %s · cercle %d%s" % [
			VayloraTranslations.display(page.pack if page != null else null, selected_node, selected_id),
			D.choice_label(D.FEAT_KIND_CHOICES, selected_kind),
			int(selected_node.get("circle", 0)),
			(" · tier %d" % int(selected_node.get("tier", 1))) if selected_kind == "form" else "",
		]
		draw_string(font, Vector2(12.0, size.y - 12.0), summary, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#E2E8F0"))
	var legend_x := size.x - 250.0
	for kind in ["passive", "ability", "stat", "form"]:
		var legend_color: Color = KIND_COLORS[kind]
		draw_circle(Vector2(legend_x, size.y - 16.0), 5.0, legend_color)
		draw_string(font, Vector2(legend_x + 9.0, size.y - 12.0), str(KIND_GLYPHS[kind]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, legend_color.lightened(0.3))
		legend_x += 30.0
	draw_string(font, Vector2(size.x - 132.0, size.y - 12.0), "Maj+clic : lier", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8094B0"))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event
		if mouse_button.button_index != MOUSE_BUTTON_LEFT:
			return
		if mouse_button.pressed:
			var hit := _node_at(mouse_button.position)
			if mouse_button.shift_pressed:
				if hit != "" and selected_id != "" and hit != selected_id and page != null and page.has_method("feat_toggle_link"):
					page.feat_toggle_link(selected_id, hit)
				accept_event()
				return
			if hit != "":
				if page != null and page.has_method("open_feat_node"):
					page.open_feat_node(hit)
				elif page != null and page.has_method("select_feat_node"):
					page.select_feat_node(hit)
				selected_id = hit
				_drag_node = hit
				_drag_offset = mouse_button.position - _screen_pos_of(hit)
				_drag_screen = _screen_pos_of(hit)
				_drag_start_screen = mouse_button.position
				_drag_moved = false
				queue_redraw()
			else:
				_drag_node = ""
				selected_id = ""
				if page != null and page.has_method("clear_feat_node_selection"):
					page.clear_feat_node_selection()
				queue_redraw()
			accept_event()
			return
		if _drag_node != "":
			var dragged_id := _drag_node
			if _drag_moved and page != null and page.has_method("feat_set_positions") and _transform_scale > 0.0:
				var world_positions: Dictionary = {}
				for node_id in _screen_positions:
					var point: Vector2 = _screen_pos_of(str(node_id))
					world_positions[str(node_id)] = (point - _transform_origin) / _transform_scale
				_drag_node = ""
				_drag_screen = Vector2.INF
				_drag_moved = false
				page.feat_set_positions(world_positions)
				accept_event()
				return
			_drag_node = ""
			_drag_screen = Vector2.INF
			_drag_moved = false
			accept_event()
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		if _drag_node != "" and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_drag_screen = motion.position - _drag_offset
			if motion.position.distance_to(_drag_start_screen) > 3.0:
				_drag_moved = true
			queue_redraw()
		else:
			var hit := _node_at(motion.position)
			if hit != _hover_id:
				_hover_id = hit
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit != "" else Control.CURSOR_ARROW
				queue_redraw()
