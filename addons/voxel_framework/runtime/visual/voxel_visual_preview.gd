class_name VoxelVisualPreview
extends Control
## Preview pane used by the generic visual entity creator page: renders the selected
## definition in a `VoxelPreviewStage` so games can see the model/animations while editing
## them in Voxel Studio. (Visual effects are not part of the framework right now.)

var preview_kind: String = "entity"
var snapshot: Dictionary = {}
var definition: Dictionary = {}
var preview_id: String = ""
var display_name_override := ""
var model_name_override := ""
var stage: VoxelPreviewStage
var info_label: Label


static func make(p_kind: String, p_snapshot: Dictionary, p_definition: Dictionary, p_id: String, p_display_name: String = "", p_model_name: String = "") -> VoxelVisualPreview:
	var preview := VoxelVisualPreview.new()
	preview.preview_kind = p_kind
	preview.snapshot = p_snapshot
	preview.definition = p_definition.duplicate(true)
	preview.preview_id = p_id
	preview.display_name_override = p_display_name
	preview.model_name_override = p_model_name
	return preview


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	stage = VoxelPreviewStage.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(stage)
	info_label = Label.new()
	info_label.position = Vector2(16.0, 12.0)
	info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_label.modulate = Color("#DCEBFF")
	info_label.add_theme_font_size_override("font_size", 13)
	add_child(info_label)
	_populate()


func _populate() -> void:
	if stage == null:
		return
	stage.clear_content()
	var display_name: String = display_name_override if display_name_override.strip_edges() != "" else str(definition.get("name", preview_id))
	var model_id := str(definition.get("model", "?"))
	var model_name: String = model_name_override if model_name_override.strip_edges() != "" else model_id
	var entity := VoxelVisualEntity.new()
	stage.get_content_root().add_child(entity)
	var ok := entity.setup_definition(definition, snapshot, {})
	info_label.text = "Entité visuelle · %s\nModèle : %s" % [display_name, model_name]
	if not ok:
		info_label.text += "  (modèle introuvable)"
	var scale_value := maxf(0.25, float(definition.get("scale", 1.0)))
	stage.target = Vector3(0.0, 1.4 * scale_value, 0.0)
	stage.distance = clampf(7.5 / scale_value, 4.0, 16.0)
	stage.yaw = deg_to_rad(32.0)
	stage.pitch = deg_to_rad(-16.0)
	stage._update_camera()
