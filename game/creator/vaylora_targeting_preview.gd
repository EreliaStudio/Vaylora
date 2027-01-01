class_name VayloraTargetingPreview
extends Control
## Small tactical grid preview for an attack: shows the selected range shape
## (single/line/diagonal/circle/cone/cross), LoS requirement, and the area-of-effect shape
## around a sample target tile.

const D = preload("res://game/content/vaylora_defs.gd")
const GRID_RADIUS := 5
const CENTER := Vector2i(5, 5)

var _radius := 0
var _range_shape := "single"
var _range_min := 0
var _range_max := 1
var _line_of_sight := false
var _area_shape := "none"
var _area_radius := 0
var _target := Vector2i(5, 4)
var _range_tiles: Array = []
var _area_tiles: Array = []


func _init() -> void:
	custom_minimum_size = Vector2(0, 205)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(data: Dictionary, _pack: VoxelContentPack = null) -> void:
	_range_shape = str(data.get("range_shape", data.get("pattern", "single")))
	_range_min = clampi(int(data.get("range_min", 0)), 0, 12)
	_range_max = clampi(int(data.get("range_max", 1)), 0, 12)
	_line_of_sight = bool(data.get("line_of_sight", false))
	_area_shape = str(data.get("area_shape", "none"))
	_area_radius = clampi(int(data.get("area_radius", 0)), 0, 6)
	_compute_tiles()
	queue_redraw()


func _in_grid(offset: Vector2i) -> bool:
	return absi(offset.x) <= GRID_RADIUS and absi(offset.y) <= GRID_RADIUS


func _range_contains(offset: Vector2i) -> bool:
	if offset == Vector2i.ZERO or not _in_grid(offset):
		return false
	var distance := absi(offset.x) + absi(offset.y)
	if distance < _range_min or distance > _range_max:
		return false
	match _range_shape:
		"line":
			return offset.x == 0 or offset.y == 0
		"diagonal":
			return absi(offset.x) == absi(offset.y)
		"cone":
			return offset.y <= 0 and absi(offset.x) <= absi(offset.y)
		"cross":
			return offset.x == 0 or offset.y == 0 or absi(offset.x) == absi(offset.y)
		_:
			return true


func _area_contains(offset: Vector2i) -> bool:
	if _area_shape == "none" or _area_radius <= 0:
		return false
	var distance := absi(offset.x) + absi(offset.y)
	if distance > _area_radius:
		return false
	match _area_shape:
		"circle":
			return true
		"line":
			return offset.x == 0 or offset.y == 0
		"diagonal":
			return absi(offset.x) == absi(offset.y)
		"cone":
			return offset.y <= 0 and absi(offset.x) <= absi(offset.y)
		"cross":
			return offset.x == 0 or offset.y == 0 or absi(offset.x) == absi(offset.y)
	return false


func _compute_tiles() -> void:
	_range_tiles.clear()
	_area_tiles.clear()
	for dy in range(-GRID_RADIUS, GRID_RADIUS + 1):
		for dx in range(-GRID_RADIUS, GRID_RADIUS + 1):
			var offset := Vector2i(dx, dy)
			if _range_contains(offset):
				_range_tiles.append(offset)
	# Pick a readable sample target: prefer a ranged tile straight ahead/up.
	_target = CENTER
	if not _range_tiles.is_empty():
		var best := CENTER
		var best_score := -INF
		for tile_variant in _range_tiles:
			var offset: Vector2i = tile_variant
			var score := float(-offset.y) * 1.5 - absf(float(offset.x)) * 0.5
			if score > best_score:
				best_score = score
				best = CENTER + offset
		_target = best
	if _area_shape != "none" and _area_radius > 0:
		for dy in range(-_area_radius, _area_radius + 1):
			for dx in range(-_area_radius, _area_radius + 1):
				var offset := Vector2i(dx, dy)
				if offset == Vector2i.ZERO:
					_area_tiles.append(CENTER + offset)
					continue
				if _area_contains(offset):
					var absolute := _target + offset
					if absolute.x >= 0 and absolute.y >= 0 and absolute.x <= GRID_RADIUS * 2 and absolute.y <= GRID_RADIUS * 2:
						_area_tiles.append(absolute)


func get_range_tiles() -> Array:
	return _range_tiles.duplicate()


func get_area_tiles() -> Array:
	return _area_tiles.duplicate()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#08111F"), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#223652"), false, 1.0)
	var font := get_theme_default_font()
	var footer := 24.0
	var grid_size := float(GRID_RADIUS * 2 + 1)
	var cell := minf((size.x - 24.0) / grid_size, (size.y - footer - 14.0) / grid_size)
	cell = maxf(cell, 8.0)
	var grid_pixel := cell * grid_size
	var origin := Vector2((size.x - grid_pixel) * 0.5, (size.y - footer - grid_pixel) * 0.5)
	for y in range(GRID_RADIUS * 2 + 1):
		for x in range(GRID_RADIUS * 2 + 1):
			var tile_rect := Rect2(origin + Vector2(x * cell, y * cell), Vector2(cell - 1.0, cell - 1.0))
			draw_rect(tile_rect, Color("#0D1A2E"), true)
			draw_rect(tile_rect, Color("#1A2C46"), false, 1.0)
	for offset_variant in _range_tiles:
		var offset: Vector2i = offset_variant
		var tile_rect := Rect2(origin + Vector2((CENTER.x + offset.x) * cell, (CENTER.y + offset.y) * cell), Vector2(cell - 1.0, cell - 1.0))
		draw_rect(tile_rect, Color(0.22, 0.74, 0.97, 0.26), true)
		draw_rect(tile_rect, Color(0.22, 0.74, 0.97, 0.55), false, 1.0)
	for tile_variant in _area_tiles:
		var tile: Vector2i = tile_variant
		var tile_rect := Rect2(origin + Vector2(tile.x * cell, tile.y * cell), Vector2(cell - 1.0, cell - 1.0))
		draw_rect(tile_rect, Color(0.96, 0.62, 0.04, 0.42), true)
		draw_rect(tile_rect, Color(0.96, 0.62, 0.04, 0.85), false, 1.5)
	# LoS line / marker
	var caster_center := origin + Vector2(CENTER.x + 0.5, CENTER.y + 0.5) * cell
	var target_center := origin + Vector2(_target.x + 0.5, _target.y + 0.5) * cell
	if _line_of_sight:
		draw_dashed_line(caster_center, target_center, Color(0.22, 0.74, 0.97, 0.8), 1.5, 4.0, true)
	if _target != CENTER:
		draw_arc(target_center, maxf(4.0, cell * 0.32), 0.0, TAU, 24, Color("#F472B6"), 2.0, true)
	draw_circle(caster_center, maxf(4.0, cell * 0.34), Color("#34D399"))
	# Footer info
	var info := "Portée : %s %d–%d · %s · Zone : %s %d" % [
		D.choice_label(D.RANGE_SHAPE_CHOICES, _range_shape),
		_range_min,
		_range_max,
		"LoS requise" if _line_of_sight else "sans LoS",
		D.choice_label(D.AREA_SHAPE_CHOICES, _area_shape),
		_area_radius,
	]
	draw_string(font, Vector2(10.0, size.y - 8.0), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#CBE3F7"))
