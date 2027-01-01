extends Control
## Vaylora content creator entry point. Loads the data-only pack (seeding starter Vaylora
## content when empty), installs every creator page on the embedded Voxel Studio and opens
## the Studio directly. Closing the Studio shows a small launcher with content counts.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const ThemeBuilder = preload("res://addons/voxel_framework/runtime/theme.gd")

var pack: VoxelContentPack
var snapshot: Dictionary = {}
var studio: VoxelStudio
var _launcher: Control
var _counts_box: VBoxContainer
var _status_label: Label


func _ready() -> void:
	theme = ThemeBuilder.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pack = VoxelContentPack.load_or_create(VoxelContentPack.DEFAULT_DIR, "res://starter_pack")
	VayloraContent.install(pack, true)
	snapshot = pack.build_snapshot(true)
	studio = VoxelStudio.new()
	studio.name = "VoxelStudio"
	add_child(studio)
	studio.setup(pack, snapshot)
	VayloraCreator.install(studio, pack)
	studio.pack_saved.connect(_on_pack_saved)
	studio.closed.connect(_on_studio_closed)
	studio.opened.connect(_on_studio_opened)
	_build_launcher()
	studio.open_studio.call_deferred()


func _build_launcher() -> void:
	var background := ColorRect.new()
	background.color = Color("#070D18")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := Ui.panel()
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)
	var box := Ui.vbox(12)
	panel.add_child(box)
	box.add_child(Ui.title("Vaylora — Content Creator"))
	box.add_child(Ui.wrapped_muted("Tout le contenu de Vaylora est data-only (JSON du pack) et s'édite dans le Studio intégré : attaques, passifs, espèces à Feat Boards, créatures uniques, IA, combats à 9 équipes, arènes, villes, biomes et régions. L'accueil du Studio regroupe les pages par catégories (Accueil, Combat, Créatures, Monde, Visuels)."))
	box.add_child(Ui.divider())
	_counts_box = Ui.vbox(4)
	box.add_child(_counts_box)
	box.add_child(Ui.divider())
	_status_label = Ui.wrapped_muted("Pack : %s" % pack.pack_dir)
	box.add_child(_status_label)
	var buttons := Ui.hbox(8)
	var open_button := Ui.button("Accueil du Studio", true)
	open_button.name = "OpenStudioButton"
	open_button.tooltip_text = "Ouvrir le Studio sur la page d'accueil (catégories de contenu)"
	open_button.pressed.connect(func() -> void: VayloraCreator.open_home(studio))
	buttons.add_child(open_button)
	var resume_button := Ui.button("Reprendre l'édition")
	resume_button.name = "ResumeStudioButton"
	resume_button.tooltip_text = "Rouvrir le Studio sur la dernière page éditée"
	resume_button.pressed.connect(func() -> void: studio.open_studio())
	buttons.add_child(resume_button)
	var save_button := Ui.button("Sauvegarder le pack")
	save_button.pressed.connect(func() -> void:
		VayloraContent.ensure_types(pack)
		pack.save()
		_status_label.text = "Pack sauvegardé : %s" % pack.pack_dir
	)
	buttons.add_child(save_button)
	box.add_child(buttons)
	_launcher = background
	_refresh_counts()


func _refresh_counts() -> void:
	if _counts_box == null:
		return
	Ui.clear(_counts_box)
	for type_id in VayloraDefs.ALL_TYPES:
		var spec: Dictionary = VayloraDefs.TYPE_SPECS[type_id]
		var count := pack.get_content_defs(type_id).size()
		var row := Ui.hbox(8)
		var label := Ui.label(str(spec["plural"]), "BodyLabel")
		label.custom_minimum_size.x = 180
		row.add_child(label)
		row.add_child(Ui.badge(str(count), Color("#38BDF8")))
		_counts_box.add_child(row)


func _on_pack_saved(saved_pack: VoxelContentPack) -> void:
	pack = saved_pack
	snapshot = pack.build_snapshot(true)
	_refresh_counts()
	_status_label.text = "Pack sauvegardé (%s)." % pack.pack_dir


func _on_studio_opened() -> void:
	if _launcher != null:
		_launcher.visible = false


func _on_studio_closed() -> void:
	if _launcher != null:
		_launcher.visible = true
	_refresh_counts()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F7:
			if studio.is_open():
				studio.close_studio()
			else:
				studio.open_studio()
			get_viewport().set_input_as_handled()
