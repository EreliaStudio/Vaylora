class_name VayloraBiomeHeightMap
extends Control
## Top-down sample of the biome height generation: Perlin layers quantized into
## `height_step`-voxel plateaus (5 by default). Colored cells show the level; bright edge
## lines mark level transitions where stairs/slopes are needed.

var _biome: Dictionary = {}
var _pack: VoxelContentPack
var _world_seed := 1337
var _levels: Array = []
var _level_heights: Array = []
var _rows := 22
var _cols := 56


func _init() -> void:
	custom_minimum_size = Vector2(0, 190)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(biome: Dictionary, p_pack: VoxelContentPack, world_seed: int = 1337) -> void:
	_biome = biome.duplicate(true) if biome != null else {}
	_pack = p_pack
	_world_seed = world_seed
	_refresh_samples()
	queue_redraw()


func _refresh_samples() -> void:
	_levels = VayloraContent.sample_biome_level_grid(_biome, _cols, _rows, 4.0, 0.0, 0.0, _world_seed)
	_level_heights = VayloraContent.biome_level_heights(_biome)


func get_levels() -> Array:
	return _levels


func get_level_heights() -> Array:
	return _level_heights


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#08111F"), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#223652"), false, 1.0)
	var font := get_theme_default_font()
	if _levels.is_empty():
		draw_string(font, Vector2(14, size.y * 0.5), "Aucune couche de Perlin à échantillonner", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#8094B0"))
		return
	var footer := 24.0
	var map_height := maxf(20.0, size.y - footer)
	var rows := _levels.size()
	var cols := (_levels[0] as Array).size() if rows > 0 else 0
	if cols <= 0:
		return
	var cell_w := size.x / float(cols)
	var cell_h := map_height / float(rows)
	var step := maxi(1, int(_biome.get("height_step", 5)))
	var base_color := VoxelContentPack.color_of(_biome.get("grass_tint", [0.42, 0.72, 0.35, 1.0]))
	var max_seen := 0
	for row in rows:
		for column in cols:
			max_seen = maxi(max_seen, int(_levels[row][column]))
	var levels_count := maxi(1, int(_biome.get("height_levels", 4)))
	for row in rows:
		for column in cols:
			var level := int(_levels[row][column])
			var ratio := float(level) / float(maxi(1, max_seen))
			var cell_color := base_color.lerp(Color("#C8B489"), clampf(ratio * 0.9, 0.0, 1.0))
			cell_color = cell_color.darkened((1.0 - ratio) * 0.28)
			var cell_rect := Rect2(float(column) * cell_w, float(row) * cell_h, cell_w + 1.0, cell_h + 1.0)
			draw_rect(cell_rect, cell_color, true)
			# Highlight level transitions (stairs/slopes edges).
			if column + 1 < cols and int(_levels[row][column + 1]) != level:
				var x := float(column + 1) * cell_w
				draw_line(Vector2(x, float(row) * cell_h), Vector2(x, float(row + 1) * cell_h), Color("#FDE68A"), 1.5, true)
			if row + 1 < rows and int(_levels[row + 1][column]) != level:
				var y := float(row + 1) * cell_h
				draw_line(Vector2(float(column) * cell_w, y), Vector2(float(column + 1) * cell_w, y), Color("#FDE68A"), 1.5, true)
	# Footer: level heights / legend.
	var heights_text := " / ".join(PackedStringArray(_level_heights.map(func(h): return str(h))))
	var info := "Perlin → %d palier(s) de %d voxels · hauteurs : %s" % [levels_count, step, heights_text]
	draw_string(font, Vector2(10, size.y - 8), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#CBE3F7"))
	draw_line(Vector2(size.x - 96, size.y - 11), Vector2(size.x - 74, size.y - 11), Color("#FDE68A"), 1.5)
	draw_string(font, Vector2(size.x - 68, size.y - 8), "transitions", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8094B0"))
