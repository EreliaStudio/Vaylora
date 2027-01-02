extends SceneTree
## Vaylora creator tests: studio page registration, single-view forms, Feat Board graph, CRUD, nested list editors,
## 9-team encounter composer, prefab picker, references, validation feedback and save flow.

var _passed := 0
var _failed := 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[creator] ok   ", label)
	else:
		_failed += 1
		print("[creator] FAIL ", label)


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file_name in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file_name))
	for sub in dir.get_directories():
		_remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


func _initialize() -> void:
	call_deferred("_run")


func _find_button(root: Node, node_name: String) -> BaseButton:
	var node := root.find_child(node_name, true, false)
	if node == null or not (node is BaseButton):
		return null
	return node


func _find_control(root: Node, node_name: String) -> Control:
	var node := root.find_child(node_name, true, false)
	if node == null or not (node is Control):
		return null
	return node


func _find_option(root: Node, node_name: String) -> OptionButton:
	var node := root.find_child(node_name, true, false)
	if node == null or not (node is OptionButton):
		return null
	return node


func _find_spinbox(root: Node, node_name: String) -> SpinBox:
	var node := root.find_child(node_name, true, false)
	if node == null or not (node is SpinBox):
		return null
	return node


func _first_spinbox(root: Node) -> SpinBox:
	if root is SpinBox:
		return root
	for child in root.get_children():
		var found := _first_spinbox(child)
		if found != null:
			return found
	return null


func _first_line_edit(root: Node) -> LineEdit:
	if root is LineEdit:
		return root
	for child in root.get_children():
		var found := _first_line_edit(child)
		if found != null:
			return found
	return null


func _select_option(option: OptionButton, wanted_id: String) -> bool:
	if option == null:
		return false
	for index in option.item_count:
		if str(option.get_item_metadata(index)) == wanted_id:
			option.select(index)
			option.item_selected.emit(index)
			return true
	return false


func _option_label_for(option: OptionButton, wanted_id: String) -> String:
	if option == null:
		return ""
	for index in option.item_count:
		if str(option.get_item_metadata(index)) == wanted_id:
			return option.get_item_text(index)
	return ""


func _first_option_button(root: Node) -> OptionButton:
	if root is OptionButton:
		return root
	for child in root.get_children():
		var found := _first_option_button(child)
		if found != null:
			return found
	return null


func _count_labels_with_variation(root: Node, variation: String) -> int:
	var count := 0
	if root is Label and (root as Label).theme_type_variation == variation:
		count += 1
	for child in root.get_children():
		count += _count_labels_with_variation(child, variation)
	return count


func _first_checkbox(root: Node) -> CheckBox:
	if root is CheckBox:
		return root
	for child in root.get_children():
		var found := _first_checkbox(child)
		if found != null:
			return found
	return null


func _run() -> void:
	var pack_dir := "user://vaylora_test_creator_pack"
	var prefab_dir := "user://vaylora_test_creator_prefabs"
	VayloraDefs.prefab_dir = prefab_dir
	_remove_tree(pack_dir)
	_remove_tree(prefab_dir)
	var pack := VoxelContentPack.load_or_create(pack_dir, "res://starter_pack")
	VayloraContent.install(pack, true)
	var snapshot := pack.build_snapshot(true)
	var studio := VoxelStudio.new()
	root.add_child(studio)
	studio.setup(pack, snapshot)
	_check(VayloraCreator.install(studio, pack), "VayloraCreator.install registers pages on the studio")
	_check(VayloraCreator.install(studio, pack), "VayloraCreator.install is idempotent")
	var custom_ids: Array = studio.get_custom_content_page_ids()
	_check(custom_ids == ["home", "entities", "abilities", "statuses", "species", "creatures", "ai_profiles", "encounters", "arenas", "towns", "biomes", "regions"], "all Vaylora pages + home hub, visual entities and unified Passifs & Statuts page are registered in order")
	_check(VayloraPages.ability_page_spec().get("title", "") == "Attaques" and VayloraDefs.TYPE_SPECS[VayloraDefs.TYPE_ABILITY]["plural"] == "Attaques" and VayloraPages.status_page_spec().get("title", "") == "Passifs & Statuts" and VayloraDefs.TYPE_SPECS[VayloraDefs.TYPE_STATUS]["plural"] == "Passifs & Statuts" and VayloraDefs.TYPE_SPECS[VayloraDefs.TYPE_STATUS]["folder"] == "statuses" and not VayloraDefs.ALL_TYPES.has("passive") and not VayloraDefs.ALL_TYPES.has("visual_effect"), "ability page is Attaques and passives/statuses are unified on the Passifs & Statuts page while visual effects stay WIP/removed")
	studio.open_studio()
	await process_frame
	var editor: VoxelCreator = studio.get_pack_editor()
	_check(studio.is_open() and editor != null and studio.get_active_document_id() == "pack", "studio opens on the content document")
	_check(editor.current_page_id == "home" and editor.get_page("home") is VayloraHubPage and editor.get_page("home").visible, "studio opens on the Vaylora home hub page by default")
	var group_ids: Array = []
	var group_titles: Array = []
	for group in editor.get_page_groups():
		group_ids.append(str(group["id"]))
		group_titles.append(str(group["title"]))
	_check(group_ids == ["home", "assets", "creatures", "combat", "world"] and group_titles == ["Accueil", "Visuels", "Créatures", "Combat", "Monde"], "creator navigation groups pages into Accueil / Visuels / Créatures / Combat / Monde")
	_check(editor._nav_row.get_child_count() == 5 and editor._group_buttons["home"] is Button and editor._group_buttons["home"].get_node_or_null("GroupMenu") == null and editor._group_buttons["combat"] is Button and editor._group_buttons["combat"].get_node_or_null("GroupMenu") is PopupMenu and editor._group_buttons["creatures"].get_node_or_null("GroupMenu") is PopupMenu and editor._group_buttons["world"].get_node_or_null("GroupMenu") is PopupMenu and editor._group_buttons["assets"].get_node_or_null("GroupMenu") is PopupMenu and str(editor._page_label.text) == "Accueil" and not editor._page_label.visible, "grouped navigation renders direct single-page buttons and popup menus for multi-page groups and hides the duplicate Accueil page title")
	var hub_page: VayloraHubPage = editor.get_page("home")
	_check(hub_page.is_built and hub_page._body.find_child("HubCategories", true, false) != null and hub_page._body.find_child("HubHero", true, false) == null and hub_page._body.find_child("HubValidationErrors", true, false) == null, "home hub renders category cards directly without hero panel or validation card")
	var hub_grid: Control = hub_page._body.find_child("HubCategories", true, false)
	_check(hub_page._body.find_child("HubRow_abilities", true, false) != null and hub_page._body.find_child("HubRow_statuses", true, false) != null and hub_page._body.find_child("HubRow_passives", true, false) == null and hub_page._body.find_child("HubRow_species", true, false) != null and hub_page._body.find_child("HubRow_creatures", true, false) != null and hub_page._body.find_child("HubRow_encounters", true, false) != null and hub_page._body.find_child("HubRow_entities", true, false) != null and hub_page._body.find_child("HubRow_voxel", true, false) != null and hub_page._body.find_child("HubRow_model", true, false) != null and hub_page._body.find_child("HubNew_shape", true, false) != null and _count_labels_with_variation(hub_grid, "MutedLabel") == 0, "home hub lists every content page including built-in resources as standard rows without subtitles, summaries or category total badges")
	var assets_card := hub_page._body.find_child("HubCategory_assets", true, false)
	var creatures_card := hub_page._body.find_child("HubCategory_creatures", true, false)
	var combat_card := hub_page._body.find_child("HubCategory_combat", true, false)
	var world_card := hub_page._body.find_child("HubCategory_world", true, false)
	_check(assets_card != null and creatures_card != null and combat_card != null and world_card != null and assets_card.get_parent() == combat_card.get_parent() and assets_card.get_index() == 0 and combat_card.get_index() == 1 and creatures_card.get_parent() == world_card.get_parent() and creatures_card.get_index() == 0 and world_card.get_index() == 1 and VayloraPages.species_page_spec().get("title", "") == "Espèce" and VayloraPages.creature_page_spec().get("title", "") == "Créature" and VayloraDefs.TYPE_SPECS[VayloraDefs.TYPE_CREATURE]["plural"] == "Créature" and VayloraDefs.TYPE_SPECS[VayloraDefs.TYPE_SPECIES]["plural"] == "Espèce", "home categories follow Visuels / Créatures / Combat / Monde and use Espèce / Créature vocabulary")
	_check(hub_page._body.get_child_count() == 1 and hub_page._body.get_child(0) == hub_grid, "home hub only shows the compact category grid when the pack is valid")
	var hub_rows_have_single_label := true
	for row_node in hub_page._body.find_children("HubRow_*", "", true, false):
		var row_label_count := 0
		for row_child in row_node.get_children():
			if row_child is Label:
				row_label_count += 1
		if row_label_count != 1:
			hub_rows_have_single_label = false
	_check(hub_rows_have_single_label, "home hub rows omit entry counters")
	var hub_new_abilities: Button = hub_page._body.find_child("HubNew_abilities", true, false)
	_check(hub_new_abilities != null and hub_new_abilities.text == "Nouveau", "home hub row action is labelled Nouveau instead of a plus symbol")
	var hub_open_abilities: Button = hub_page._body.find_child("HubOpen_abilities", true, false)
	hub_open_abilities.pressed.emit()
	await process_frame
	_check(editor.current_page_id == "abilities" and editor.get_page("abilities").visible and str(editor._page_label.text) == "Attaques" and (editor._group_buttons["combat"] as BaseButton).button_pressed, "home hub Ouvrir button opens the target page and highlights its navigation group")
	var combat_popup: PopupMenu = editor._group_buttons["combat"].get_node("GroupMenu") as PopupMenu
	editor._populate_group_menu("combat", combat_popup)
	_check(combat_popup.item_count == 2 and str(combat_popup.get_item_metadata(0)) == "abilities" and str(combat_popup.get_item_metadata(1)) == "statuses" and combat_popup.is_item_checked(0) and not combat_popup.is_item_checked(1), "multi-page group popup lists its pages in order with the active page checked")
	editor._on_group_menu_pressed(1, combat_popup)
	await process_frame
	_check(editor.current_page_id == "statuses" and str(editor._page_label.text) == "Passifs & Statuts" and (editor._group_buttons["combat"] as Button).button_pressed, "selecting a group popup entry opens the Passifs & Statuts page and keeps the group highlighted")
	editor.open_page("home")
	await process_frame
	var hub_new_traits: Button = hub_page._body.find_child("HubNew_statuses", true, false)
	hub_new_traits.pressed.emit()
	await process_frame
	_check(editor.current_page_id == "statuses" and pack.get_content_defs("status").size() == 8 and editor.get_page("statuses").get_selected_id() == "status", "home hub Nouveau button opens Passifs & Statuts and creates a new entry")
	editor.get_page("statuses")._on_delete()
	_check(pack.get_content_defs("status").size() == 7, "deleting the hub-created entry restores the seeded passives and statuses")
	editor.open_page("home")
	await process_frame

	var expected_types := {
		"abilities": "ability",
		"statuses": "status",
		"species": "species",
		"creatures": "creature",
		"ai_profiles": "ai_profile",
		"encounters": "encounter",
		"arenas": "arena",
		"towns": "town",
		"biomes": "biome",
		"regions": "region",
	}

	# ------------------------------------------------------------------
	# 1. Every page builds, selects an entry, uses the expected layout and validates clean.
	# ------------------------------------------------------------------
	for page_id in expected_types:
		editor.open_page(page_id)
		await process_frame
		var page = editor.get_page(page_id)
		var type_id: String = expected_types[page_id]
		_check(page is VayloraFormPage and page.content_type == type_id and page.is_built, "page %s is a built VayloraFormPage bound to %s" % [page_id, type_id])
		_check(page.get_selected_id() != "" and pack.has_content(type_id, page.get_selected_id()), "page %s selects an existing entry" % page_id)
		if page_id == "species":
			_check(page._preview_host != null and page._preview_host.get_child_count() == 1, "page %s keeps its Feat Board graph workspace" % page_id)
		else:
			_check(page._form_layout and page._form_scroll != null and page._preview_host == null and page._right_panel != null and not page._right_panel.visible and page._fields_box.visible, "page %s uses the full-width form layout without preview" % page_id)
			_check(not page._section_cards.is_empty() and page._section_nav_bar != null and page._section_nav_buttons.size() == page._section_order.size() and page._section_cards.size() == page._section_order.size(), "page %s groups fields into collapsible section cards with a section nav bar" % page_id)
		if page_id == "creatures":
			var species_ref := page._field_nodes["species"]["node"] as OptionButton
			var ai_ref := page._field_nodes["ai_profile"]["node"] as OptionButton
			_check(_option_label_for(species_ref, "flameling") == "Flamillon (flameling)" and _option_label_for(ai_ref, "wild_instinct") == "Instinct sauvage (wild_instinct)", "top-level content references show resolved translation names with ids instead of raw ids")
		if page_id == "species":
			var species_hint := str(page._field_nodes["visual_entity"]["field"].get("hint", ""))
			var species_hint_visible := false
			for hint_child in page._field_nodes["visual_entity"]["wrapper"].get_children():
				if hint_child is Label and hint_child.theme_type_variation == "MutedLabel" and hint_child.text == species_hint:
					species_hint_visible = true
			_check(not species_hint_visible and page._field_nodes["visual_entity"]["node"].tooltip_text == species_hint, "species inspector shows hints as tooltips only (no descriptive paragraphs)")
		_check(str(page._validation_label.text) == "✓ Valide", "page %s shows a valid badge" % page_id)
		_check(page._browser_panel != null and page._browser_panel.visible and page._browser_search != null and page._browser_rows != null and page._entry_header != null and page._document_bar == null and page._id_label.get_parent() == page._entry_meta_row and page._validation_label.get_parent() == page._entry_meta_row, "page %s exposes the visible content browser and entry header (old document bar removed)" % page_id)
		var entry_count := pack.get_content_defs(type_id).size()
		var selected_def: Dictionary = pack.get_content_def(type_id, page.get_selected_id())
		_check(page._entry_rows.size() == entry_count and page._browser_rows.get_child_count() == entry_count and page._entry_title_label.text == VayloraDefs.display_name(selected_def, page.get_selected_id()) and page._entry_position_label.text.ends_with("/ %d" % entry_count), "page %s content browser lists every entry and the header shows name and position" % page_id)
	for page_id in ["abilities", "statuses", "species", "creatures", "ai_profiles", "encounters", "arenas", "towns", "biomes", "regions"]:
		_check(editor.get_page_ids().has(page_id), "creator exposes custom page %s" % page_id)

	# ------------------------------------------------------------------
	# 1a. Content browser: search, prev/next, browser toggle, header actions, validation chrome.
	# ------------------------------------------------------------------
	editor.open_page("abilities")
	await process_frame
	var nav_page: VayloraFormPage = editor.get_page("abilities")
	nav_page.select_entry("ember_spit")
	await process_frame
	_check(nav_page._entry_title_label.text == "Crachat de braise" and nav_page._id_label.text == "ID : ember_spit" and nav_page._validation_label.text == "✓ Valide" and nav_page._entry_position_label.text.ends_with("/ 10"), "entry header shows name, id, valid badge and position")
	_check(nav_page._entry_rows.has("ember_spit") and nav_page._entry_rows["ember_spit"]["button"].button_pressed and nav_page._entry_rows["ember_spit"]["badge"].text == "✓", "selected entry row is highlighted with a validation check")
	_check(nav_page._entry_new_button != null and nav_page._entry_duplicate_button != null and nav_page._entry_delete_button != null and nav_page._entry_prev_button != null and nav_page._entry_next_button != null and _find_button(nav_page, "BrowserNew") != null, "entry header exposes prev/next, new, duplicate and delete actions and the browser has a new button")
	nav_page._browser_search.text = "braise"
	nav_page._browser_search.text_changed.emit("braise")
	_check(nav_page._browser_visible_ids() == ["ember_spit"] and nav_page._entry_rows.size() == 1 and nav_page._browser_count_badge.text == "1/10", "content browser search filters entries by name or id and shows the filtered count")
	nav_page._browser_search.text = "zzz"
	nav_page._browser_search.text_changed.emit("zzz")
	_check(nav_page._browser_visible_ids().is_empty() and nav_page._browser_rows.get_child_count() == 1 and nav_page._browser_rows.get_child(0) is Label, "empty search result shows an empty message")
	nav_page._browser_search.text = ""
	nav_page._browser_search.text_changed.emit("")
	_check(nav_page._entry_rows.size() == 10 and nav_page._browser_count_badge.text == "10", "clearing the search restores every entry")
	nav_page._browser_search.text = "zzz"
	nav_page._browser_search.text_changed.emit("zzz")
	_find_button(nav_page, "BrowserNew").pressed.emit()
	await process_frame
	var browser_created_id := nav_page.get_selected_id()
	_check(browser_created_id != "ember_spit" and nav_page._browser_search.text == "" and nav_page._browser_query == "" and nav_page._browser_visible_ids().has(browser_created_id), "creating a new entry clears the search filter so the new entry is visible and selected")
	nav_page._on_delete()
	_check(pack.get_content_defs("ability").size() == 10, "deleting the browser-created attack restores the seeded count")
	nav_page.select_entry("ember_spit")
	_find_button(nav_page, "EntryNext").pressed.emit()
	var next_id := nav_page.get_selected_id()
	_check(next_id != "ember_spit" and pack.has_content("ability", next_id) and nav_page._entry_rows[next_id]["button"].button_pressed, "entry header next button selects the following entry and updates list selection")
	_find_button(nav_page, "EntryPrev").pressed.emit()
	_check(nav_page.get_selected_id() == "ember_spit", "entry header previous button returns to the previous entry")
	_find_button(nav_page, "EntryToggleList").pressed.emit()
	_check(not nav_page._browser_panel.visible, "entry header toggle hides the content browser")
	_find_button(nav_page, "EntryToggleList").pressed.emit()
	_check(nav_page._browser_panel.visible, "entry header toggle shows the content browser again")
	nav_page.select_entry("ember_spit")
	nav_page.set_field_value("name_key", "Bad Key")
	_check(nav_page._validation_label.text.begins_with("⚠") and nav_page._error_banner_panel.visible and nav_page._error_banner.text.contains("nom") and nav_page._entry_rows["ember_spit"]["badge"].text == "⚠", "invalid translation key shows a header badge, an error banner and a warning badge in the list")
	nav_page.set_field_value("name_key", "content.ability.ember_spit.name")
	_check(nav_page._validation_label.text == "✓ Valide" and not nav_page._error_banner_panel.visible and nav_page._entry_rows["ember_spit"]["badge"].text == "✓" and nav_page._entry_title_label.text == "Crachat de braise" and VayloraTranslations.translate(pack, "content.ability.ember_spit.name", "fr") == "Crachat de braise", "fixing the translation key clears validation and the header/list resolve the translation from locale files")

	# ------------------------------------------------------------------
	# 1b. Attacks + Passifs: targeting, area, effects list (timing + values).
	# ------------------------------------------------------------------
	editor.open_page("abilities")
	await process_frame
	var attack_page: VayloraFormPage = editor.get_page("abilities")
	attack_page.select_entry("ember_spit")
	_check(attack_page._field_nodes.has("range_shape") and attack_page._field_nodes.has("area_shape") and attack_page._field_nodes.has("line_of_sight") and attack_page._field_nodes.has("effects") and attack_page._field_nodes.has("precision") and attack_page._field_nodes.has("max_precision") and not attack_page._field_nodes.has("pattern") and not attack_page._field_nodes.has("power"), "attack page exposes attack precision, max precision, range shape, LoS, area shape and effects list fields")
	_check(str(attack_page._field_nodes["precision"]["field"].get("label", "")) == "Précision" and attack_page._field_nodes["precision"]["field"].get("min", 0) == 0 and attack_page._field_nodes["precision"]["field"].get("max", 0) == 999 and attack_page.set_field_value("precision", 20) and int(pack.get_content_def("ability", "ember_spit").get("precision", 0)) == 20 and pack.validate_content_entry("ability", "ember_spit").is_empty(), "attack precision field is editable and validated")
	attack_page.set_field_value("precision", 14)
	var max_precision_check := attack_page._field_nodes["max_precision"]["node"] as CheckBox
	_check(max_precision_check != null and max_precision_check.text == "Précision maximale (ne rate jamais)" and not max_precision_check.button_pressed and not bool(pack.get_content_def("ability", "ember_spit").get("max_precision", true)) and attack_page.set_field_value("max_precision", true) and bool(pack.get_content_def("ability", "ember_spit").get("max_precision", false)) and pack.validate_content_entry("ability", "ember_spit").is_empty(), "attack page exposes an editable max precision (never misses) checkbox defaulting off")
	attack_page.set_field_value("max_precision", false)
	attack_page.select_entry("light_pulse")
	_check((attack_page._field_nodes["max_precision"]["node"] as CheckBox).button_pressed and bool(pack.build_content("ability", "light_pulse").get("max_precision", false)), "seeded light_pulse attack has max precision checked")
	attack_page.select_entry("ember_spit")
	_check(not attack_page._field_nodes.has("visual_casting") and not attack_page._field_nodes.has("visual_cast") and not attack_page._field_nodes.has("visual_projectile") and not attack_page._field_nodes.has("visual_target_hit") and not attack_page._field_nodes.has("visual_target_instant"), "attack page exposes no work-in-progress visual effect slots")
	_check(attack_page._field_nodes.has("description") and str(attack_page._field_nodes["description"]["type"]) == "auto_description", "attack page replaces the manual description with an automatic description field")
	var attack_desc_label := _find_control(attack_page, "AutoDescription_description") as Label
	_check(not attack_page._field_nodes.has("element") and attack_page._field_nodes.has("target_type") and attack_desc_label != null and attack_desc_label.text == "À l'impact : inflige (30 + 1 × Puissance) dégâts magiques, puis applique Brûlure pendant 2 tours." and not pack.get_content_def("ability", "ember_spit").has("descriptions") and not pack.get_content_def("ability", "ember_spit").has("description"), "attack page has no element field and its automatic decimal-multiplier formula description renders from effects + translation catalog without stored localized text or RNG chance")
	var ember_stored: Dictionary = pack.get_content_def("ability", "ember_spit")
	_check(not ember_stored.has("description_formats") and not ember_stored.has("description_params") and str(ember_stored.get("name_key", "")) == "content.ability.ember_spit.name" and pack.translations.get_text("effect.damage", "fr") == "inflige {0} dégâts {1}" and pack.translations.get_text("description.sentence", "fr") == "{0} : {1}." and not attack_page._field_nodes.has("caster_reference"), "attack content stores only the name key and effects; parameterized description templates live in locales/fr.json and en.json")
	var locale_option := _find_control(attack_page, "AutoDescriptionLocale") as OptionButton
	_check(locale_option != null and locale_option.item_count == 2 and _select_option(locale_option, "en"), "automatic description exposes a FR/EN language selector")
	attack_desc_label = _find_control(attack_page, "AutoDescription_description") as Label
	_check(attack_desc_label != null and attack_desc_label.text == "On hit: deals (30 + 1 × Power) magical damage, then applies Burn for 2 turns." and VayloraDefs.render_description(ember_stored, "en", true, {}, pack.translations) == attack_desc_label.text, "switching the description language resolves the English translation from locales/en.json")
	_check(attack_page.set_auto_description_locale("fr") and _select_option(_find_control(attack_page, "AutoDescriptionLocale") as OptionButton, "fr"), "description language can be switched back to French")
	attack_desc_label = _find_control(attack_page, "AutoDescription_description") as Label
	_check(attack_desc_label != null and attack_desc_label.text.begins_with("À l'impact :"), "French description is restored after locale switch")
	_check(not attack_page.set_field_value("description", "Description manuelle interdite") and not pack.get_content_def("ability", "ember_spit").has("description") and (_find_control(attack_page, "AutoDescription_description") as Label).text.contains("inflige (30 + 1 × Puissance) dégâts"), "attack auto description cannot be overwritten manually and stores no description text")
	_check(attack_page._section_order == ["GÉNÉRAL", "PORTÉE ET ZONE", "EFFETS", "DESCRIPTION"] and attack_page._field_nodes["range_shape"]["wrapper"].get_child(0) is HBoxContainer and attack_page._field_nodes["range_shape"].has("label_node"), "attack page uses compact label-left rows grouped into named section cards without empty identity section")
	_check(attack_page._field_nodes["description"]["label_node"].tooltip_text.contains("automatiquement") and _find_button(attack_page, "SectionHeader_description") != null, "field hints moved to tooltip indicators and section cards expose collapse headers")
	var range_row: HBoxContainer = attack_page._field_nodes["range_shape"]["wrapper"].get_child(0)
	var los_check := attack_page._field_nodes["line_of_sight"]["node"] as CheckBox
	var range_shape_option := attack_page._field_nodes["range_shape"]["node"] as OptionButton
	_check(los_check != null and range_shape_option != null and los_check.get_parent() == range_row and range_row.get_child(range_row.get_child_count() - 1) == los_check and range_shape_option.get_index() < los_check.get_index() and attack_page._field_nodes["line_of_sight"]["wrapper"] == attack_page._field_nodes["range_shape"]["wrapper"], "line of sight checkbox sits at the end of the range shape row after its combo box")
	var range_min_spin := attack_page._field_nodes["range_min"]["node"] as SpinBox
	var range_max_spin := attack_page._field_nodes["range_max"]["node"] as SpinBox
	var range_pair_row = range_min_spin.get_parent() if range_min_spin != null else null
	_check(range_min_spin != null and range_max_spin != null and range_pair_row is HBoxContainer and range_pair_row == range_max_spin.get_parent() and attack_page._field_nodes["range_min"]["wrapper"] == attack_page._field_nodes["range_max"]["wrapper"] and attack_page._field_nodes["range_min"]["label_node"] != null and attack_page._field_nodes["range_min"]["label_node"].text == "Portée", "range min and max share one row labelled Portée with two spin boxes")
	_check(attack_page.set_field_value("range_min", 1) and attack_page.set_field_value("range_max", 4) and int(pack.get_content_def("ability", "ember_spit").get("range_min", 0)) == 1 and int(pack.get_content_def("ability", "ember_spit").get("range_max", 0)) == 4 and pack.validate_content_entry("ability", "ember_spit").is_empty(), "paired range bounds remain individually editable and validated")
	attack_page.set_field_value("range_min", 2)
	attack_page.set_field_value("range_max", 5)
	var area_shape_option := attack_page._field_nodes["area_shape"]["node"] as OptionButton
	var area_radius_spin := attack_page._field_nodes["area_radius"]["node"] as SpinBox
	var area_extra_box = attack_page._field_nodes["area_radius"].get("inline_extra_box")
	_check(area_shape_option != null and area_radius_spin != null and area_extra_box is HBoxContainer and area_shape_option.get_parent() == area_extra_box.get_parent() and not area_extra_box.visible and not area_radius_spin.is_visible_in_tree(), "area shape row shows Zone d'effet and hides Taille when no area shape is selected")
	_check(_select_option(area_shape_option, "circle") and area_extra_box.visible and area_radius_spin.is_visible_in_tree() and str(pack.get_content_def("ability", "ember_spit").get("area_shape", "")) == "circle" and (_find_control(attack_page, "AutoDescription_description") as Label) != null, "selecting an area shape reveals the Taille spin box on the same row")
	attack_page.set_field_value("area_shape", "none")
	area_shape_option = attack_page._field_nodes["area_shape"]["node"] as OptionButton
	area_extra_box = attack_page._field_nodes["area_radius"].get("inline_extra_box")
	_check(not area_extra_box.visible and not area_radius_spin.is_visible_in_tree() and str(pack.get_content_def("ability", "ember_spit").get("area_shape", "")) == "none", "clearing the area shape hides Taille again")
	_check(attack_page.set_field_value("area_shape", "circle") and attack_page.set_field_value("area_radius", 1) and pack.validate_content_entry("ability", "ember_spit").is_empty() and attack_page.set_field_value("area_shape", "none") and attack_page.set_field_value("area_radius", 0) and pack.validate_content_entry("ability", "ember_spit").is_empty(), "inline area shape and radius fields keep validating together")
	attack_page._set_section_expanded("DESCRIPTION", false)
	var description_body: VBoxContainer = attack_page._section_cards["DESCRIPTION"]["body"]
	_check(not description_body.visible and _find_button(attack_page, "SectionHeader_description").text.begins_with("▸"), "section headers collapse and expand their card body")
	attack_page._scroll_to_section("DESCRIPTION")
	await process_frame
	_check(description_body.visible and _find_button(attack_page, "SectionHeader_description").text.begins_with("▾"), "section nav button expands the target section")
	attack_page._toggle_all_sections()
	var all_collapsed := true
	for title in attack_page._section_order:
		if bool(attack_page._section_cards[title]["expanded"]):
			all_collapsed = false
	_check(all_collapsed, "toggle-all collapses every section card")
	attack_page._toggle_all_sections()
	var all_expanded := true
	for title in attack_page._section_order:
		if not bool(attack_page._section_cards[title]["expanded"]):
			all_expanded = false
	_check(all_expanded and attack_page._form_scroll.scroll_vertical >= 0, "toggle-all expands every section card again")
	_check(attack_page._form_layout and attack_page._preview_host == null and attack_page._form_scroll != null, "attack page has no preview pane; fields live in the full-width form")
	_check(attack_page.set_field_value("range_shape", "diagonal") and attack_page.set_field_value("line_of_sight", true) and attack_page.set_field_value("area_shape", "diagonal") and attack_page.set_field_value("area_radius", 2), "attack range/LoS/area fields are editable")
	_check(str(pack.get_content_def("ability", "ember_spit").get("range_shape", "")) == "diagonal" and bool(pack.get_content_def("ability", "ember_spit").get("line_of_sight", false)) and str(pack.get_content_def("ability", "ember_spit").get("area_shape", "")) == "diagonal" and int(pack.get_content_def("ability", "ember_spit").get("area_radius", 0)) == 2 and pack.validate_content_entry("ability", "ember_spit").is_empty(), "diagonal range and diagonal area-of-effect are stored and validate")
	attack_page.set_field_value("range_shape", "single")
	attack_page.set_field_value("line_of_sight", false)
	attack_page.set_field_value("area_shape", "none")
	attack_page.set_field_value("area_radius", 0)
	var effects_root: VBoxContainer = attack_page._field_nodes["effects"]["custom"]["root"]
	_check((pack.get_content_def("ability", "ember_spit")["effects"] as Array).size() == 2 and _find_option(effects_root, "EffectTiming_0") != null and _find_option(effects_root, "EffectType_0") != null and _find_control(effects_root, "EffectSourceType_0_0") is OptionButton and _find_control(effects_root, "EffectSourceType_0_1") is OptionButton and _find_control(effects_root, "EffectSourceValue_0_0") is SpinBox and _find_control(effects_root, "EffectSourceValue_0_1") is SpinBox and _find_option(effects_root, "EffectSourceStat_0_1") != null and _find_control(effects_root, "EffectPower_0") == null and _find_control(effects_root, "EffectRatioStat_0_0") == null and _find_control(effects_root, "EffectRatioValue_0_0") == null and _find_control(effects_root, "EffectHits_0") is SpinBox and _find_control(effects_root, "EffectAccuracy_0") == null and _find_control(effects_root, "EffectScaling_0") == null and _find_option(effects_root, "EffectDamageType_0") != null and _find_option(effects_root, "EffectDamageType_0").item_count == 2 and _find_button(effects_root, "EffectAddSource_0") != null and _find_option(effects_root, "EffectTarget_0") == null and not (pack.get_content_def("ability", "ember_spit")["effects"][0] as Dictionary).has("accuracy") and not (pack.get_content_def("ability", "ember_spit")["effects"][0] as Dictionary).has("target"), "effects editor renders timing, type, physical/magical damage type and a flat/ratio calculation-source list without scaling_stat, accuracy or passive targets")
	var add_source_button := _find_button(effects_root, "EffectAddSource_0")
	var source_stat_option := _find_option(effects_root, "EffectSourceStat_0_1")
	_check(add_source_button != null and add_source_button.text == "Ajouter une source" and add_source_button.theme_type_variation == "PrimaryButton" and add_source_button.size_flags_horizontal == Control.SIZE_SHRINK_CENTER and add_source_button.custom_minimum_size.y >= 36.0 and source_stat_option != null and add_source_button.get_parent() == source_stat_option.get_parent().get_parent() and add_source_button.get_index() > source_stat_option.get_parent().get_index(), "source add button is a centered larger light-blue primary button labelled Ajouter une source placed after the source list")
	var add_effect_button := _find_button(effects_root, "EffectAdd")
	_check(add_effect_button != null and add_effect_button.theme_type_variation == "PrimaryButton" and add_effect_button.size_flags_horizontal == Control.SIZE_SHRINK_CENTER and add_effect_button.custom_minimum_size.y >= 36.0 and add_effect_button.get_index() == effects_root.get_child_count() - 1, "add effect button is a centered larger light-blue primary button placed after the effects list")
	var damage_type_option := _find_option(effects_root, "EffectDamageType_0")
	_check(damage_type_option != null and damage_type_option.get_item_text(0) == "Physique" and damage_type_option.get_item_text(1) == "Magique" and _select_option(damage_type_option, "physical") and str(pack.get_content_def("ability", "ember_spit")["effects"][0].get("damage_type", "")) == "physical" and (_find_control(attack_page, "AutoDescription_description") as Label).text.contains("dégâts physiques") and pack.validate_content_entry("ability", "ember_spit").is_empty(), "damage type dropdown offers Physique/Magique only and regenerates the description")
	effects_root = attack_page._field_nodes["effects"]["custom"]["root"]
	damage_type_option = _find_option(effects_root, "EffectDamageType_0")
	_select_option(damage_type_option, "magical")
	effects_root = attack_page._field_nodes["effects"]["custom"]["root"]
	var flat_source_spin := _find_spinbox(effects_root, "EffectSourceValue_0_0")
	var ratio_value_spin := _find_spinbox(effects_root, "EffectSourceValue_0_1")
	_check(flat_source_spin != null and is_equal_approx(flat_source_spin.value, 30.0) and ratio_value_spin != null and is_equal_approx(ratio_value_spin.value, 1.0) and _find_option(effects_root, "EffectSourceStat_0_1") != null and VoxelCreatorUi.option_value(_find_option(effects_root, "EffectSourceStat_0_1")) == "puissance" and VoxelCreatorUi.option_value(_find_option(effects_root, "EffectSourceType_0_0")) == "flat" and VoxelCreatorUi.option_value(_find_option(effects_root, "EffectSourceType_0_1")) == "ratio", "damage effect exposes a flat 30 source and a decimal 1.0 Puissance ratio source")
	_find_button(effects_root, "EffectAddSource_0").pressed.emit()
	effects_root = attack_page._field_nodes["effects"]["custom"]["root"]
	var ember_sources: Array = pack.get_content_def("ability", "ember_spit")["effects"][0].get("sources", [])
	_check(ember_sources.size() == 3 and str(ember_sources[2].get("type", "")) == "ratio" and str(ember_sources[2].get("stat", "")) == "force" and is_equal_approx(float(ember_sources[2].get("value", 0.0)), 0.5) and pack.validate_content_entry("ability", "ember_spit").is_empty() and (_find_control(attack_page, "AutoDescription_description") as Label).text.contains("+ 0,5 × Force"), "add source button appends a second ratio source and updates the description")
	ratio_value_spin = _find_spinbox(effects_root, "EffectSourceValue_0_2")
	ratio_value_spin.set_value_no_signal(0.8)
	ratio_value_spin.value_changed.emit(0.8)
	_check(is_equal_approx(float(pack.get_content_def("ability", "ember_spit")["effects"][0]["sources"][2].get("value", 0.0)), 0.8) and (_find_control(attack_page, "AutoDescription_description") as Label).text.contains("+ 0,8 × Force"), "editing a ratio source decimal value updates the effect and description live")
	_find_button(attack_page._field_nodes["effects"]["custom"]["root"], "EffectSourceRemove_0_2").pressed.emit()
	effects_root = attack_page._field_nodes["effects"]["custom"]["root"]
	_check((pack.get_content_def("ability", "ember_spit")["effects"][0].get("sources", []) as Array).size() == 2 and pack.validate_content_entry("ability", "ember_spit").is_empty() and (_find_control(attack_page, "AutoDescription_description") as Label).text.contains("+ 1 × Puissance") and not (_find_control(attack_page, "AutoDescription_description") as Label).text.contains("Force"), "remove source button removes the secondary ratio source")
	_check(_find_button(effects_root, "EffectMoveUp_0") != null and _find_button(effects_root, "EffectMoveUp_0").disabled and _find_button(effects_root, "EffectMoveDown_1") != null and _find_button(effects_root, "EffectMoveDown_1").disabled and _find_button(effects_root, "EffectDuplicate_0") != null, "effect cards expose up/down move and duplicate buttons with boundary disabling")
	_find_button(effects_root, "EffectMoveDown_0").pressed.emit()
	var reordered_attack: Dictionary = pack.get_content_def("ability", "ember_spit")
	_check(str(reordered_attack["effects"][0].get("type", "")) == "status" and str(reordered_attack["effects"][1].get("type", "")) == "damage" and _find_control(attack_page, "AutoDescription_description").text.contains("applique Brûlure") and _find_control(attack_page, "AutoDescription_description").text.find("applique Brûlure") < _find_control(attack_page, "AutoDescription_description").text.find("inflige (30"), "move down reorders attack effects and regenerates description order")
	_find_button(attack_page._field_nodes["effects"]["custom"]["root"], "EffectMoveUp_1").pressed.emit()
	_check(str(pack.get_content_def("ability", "ember_spit")["effects"][0].get("type", "")) == "damage", "move up restores attack effect order")
	_find_button(attack_page._field_nodes["effects"]["custom"]["root"], "EffectDuplicate_0").pressed.emit()
	_check((pack.get_content_def("ability", "ember_spit")["effects"] as Array).size() == 3 and str(pack.get_content_def("ability", "ember_spit")["effects"][1].get("type", "")) == "damage", "duplicate effect inserts a deep copy after the source effect")
	_find_button(attack_page._field_nodes["effects"]["custom"]["root"], "EffectRemove_1").pressed.emit()
	effects_root = attack_page._field_nodes["effects"]["custom"]["root"]
	var flat_spin := _find_control(effects_root, "EffectSourceValue_0_0") as SpinBox
	flat_spin.set_value_no_signal(50.0)
	flat_spin.value_changed.emit(50.0)
	_check(int(pack.get_content_def("ability", "ember_spit")["effects"][0]["sources"][0].get("value", 0)) == 50 and pack.validate_content_entry("ability", "ember_spit").is_empty(), "editing a flat source value updates the attack definition")
	attack_desc_label = _find_control(attack_page, "AutoDescription_description") as Label
	_check(attack_desc_label != null and attack_desc_label.text.contains("inflige (50 + 1 × Puissance) dégâts magiques") and VayloraDefs.render_description(pack.get_content_def("ability", "ember_spit"), "en", true, {}, pack.translations).contains("(50 + 1 × Power) magical damage") and not pack.get_content_def("ability", "ember_spit").has("description") and not pack.get_content_def("ability", "ember_spit").has("descriptions"), "editing an attack effect regenerates fr/en descriptions live from effects + catalog without storing text")
	flat_spin = _find_control(attack_page._field_nodes["effects"]["custom"]["root"], "EffectSourceValue_0_0") as SpinBox
	flat_spin.set_value_no_signal(30.0)
	flat_spin.value_changed.emit(30.0)
	_find_button(attack_page._field_nodes["effects"]["custom"]["root"], "EffectAdd").pressed.emit()
	_check((pack.get_content_def("ability", "ember_spit")["effects"] as Array).size() == 3 and pack.validate_content_entry("ability", "ember_spit").is_empty(), "add effect button appends a valid default effect")
	var new_effect_type := _find_option(attack_page._field_nodes["effects"]["custom"]["root"], "EffectType_2")
	_check(new_effect_type != null and _select_option(new_effect_type, "status"), "effect type dropdown switches the effect and its fields")
	_check(str(pack.get_content_def("ability", "ember_spit")["effects"][2].get("type", "")) == "status" and str(pack.get_content_def("ability", "ember_spit")["effects"][2].get("timing", "")) == "on_hit" and not (pack.get_content_def("ability", "ember_spit")["effects"][2] as Dictionary).has("chance") and _find_control(attack_page._field_nodes["effects"]["custom"]["root"], "EffectChance_2") == null and pack.validate_content_entry("ability", "ember_spit").is_empty(), "switching effect type keeps timing, resets type-specific defaults and exposes no application chance control")
	var status_option := _find_option(attack_page._field_nodes["effects"]["custom"]["root"], "EffectStatusId_2")
	_check(status_option != null and status_option.item_count == 6, "attack status effect offers a dropdown of existing status definitions including phantom")
	if status_option != null:
		_select_option(status_option, "chilled")
	var timing_option := _find_option(attack_page._field_nodes["effects"]["custom"]["root"], "EffectTiming_2")
	_check(timing_option != null and _select_option(timing_option, "on_cast"), "effect timing dropdown edits the application moment")
	_check(str(pack.get_content_def("ability", "ember_spit")["effects"][2].get("status_id", "")) == "chilled" and str(pack.get_content_def("ability", "ember_spit")["effects"][2].get("timing", "")) == "on_cast" and pack.validate_content_entry("ability", "ember_spit").is_empty() and (_find_control(attack_page, "AutoDescription_description") as Label).text.contains("Gel"), "effect status dropdown value and timing are stored on the effect and reflected in the description")
	var effect_duration_unit := _find_option(attack_page._field_nodes["effects"]["custom"]["root"], "EffectDurationUnit_2")
	var effect_duration_spin := _find_spinbox(attack_page._field_nodes["effects"]["custom"]["root"], "EffectDuration_2")
	_check(effect_duration_unit != null and effect_duration_unit.item_count == 2 and VoxelCreatorUi.option_value(effect_duration_unit) == "turns" and effect_duration_spin != null and is_equal_approx(effect_duration_spin.max_value, 20.0) and effect_duration_spin.suffix == "" and effect_duration_unit.get_item_text(0) == "Tours" and effect_duration_unit.get_item_text(1) == "Secondes", "timed effects expose a turns/seconds duration unit combo with a turn-based duration spin")
	_check(_select_option(effect_duration_unit, "seconds") and str(pack.get_content_def("ability", "ember_spit")["effects"][2].get("duration_unit", "")) == "seconds" and is_equal_approx(float(pack.get_content_def("ability", "ember_spit")["effects"][2].get("duration", 0.0)), 1.0) and is_equal_approx(effect_duration_spin.max_value, 999.0) and is_equal_approx(effect_duration_spin.step, 0.1) and (_find_control(attack_page, "AutoDescription_description") as Label).text.contains("Gel pendant 1 seconde"), "switching an effect duration to seconds updates its spin, data and description")
	effect_duration_spin.set_value_no_signal(2.5)
	effect_duration_spin.value_changed.emit(2.5)
	_check(is_equal_approx(float(pack.get_content_def("ability", "ember_spit")["effects"][2].get("duration", 0.0)), 2.5) and (_find_control(attack_page, "AutoDescription_description") as Label).text.contains("Gel pendant 2,5 secondes") and pack.validate_content_entry("ability", "ember_spit").is_empty(), "seconds effect duration accepts decimals and regenerates the description")
	_find_button(attack_page._field_nodes["effects"]["custom"]["root"], "EffectRemove_2").pressed.emit()
	_check((pack.get_content_def("ability", "ember_spit")["effects"] as Array).size() == 2 and pack.validate_content_entry("ability", "ember_spit").is_empty(), "remove effect button removes the effect and restores the attack")
	attack_page._on_new()
	var new_attack_id := attack_page.get_selected_id()
	var new_attack_effect: Dictionary = (pack.get_content_def("ability", new_attack_id).get("effects", []) as Array)[0]
	var new_attack_sources: Array = new_attack_effect.get("sources", [])
	_check(new_attack_id == "ability" and pack.validate_content_entry("ability", new_attack_id).is_empty() and int(pack.get_content_def("ability", new_attack_id).get("precision", 0)) == 10 and str(new_attack_effect.get("damage_type", "")) == "physical" and new_attack_sources.size() == 2 and str(new_attack_sources[0].get("type", "")) == "flat" and int(new_attack_sources[0].get("value", 0)) == 20 and str(new_attack_sources[1].get("type", "")) == "ratio" and str(new_attack_sources[1].get("stat", "")) == "force" and is_equal_approx(float(new_attack_sources[1].get("value", 0.0)), 1.0), "new attack defaults to precision 10 and a valid physical damage effect with flat 20 and 1.0 Force ratio sources")
	attack_page._on_delete()
	_check(pack.get_content_defs("ability").size() == 10, "deleting the default attack restores the seeded attacks")

	# ------------------------------------------------------------------
	# 1b. Passifs & Statuts (unified content): Type combo + inline duration, descriptions, effects, restrictions.
	# ------------------------------------------------------------------
	editor.open_page("statuses")
	await process_frame
	var trait_page: VayloraFormPage = editor.get_page("statuses")
	trait_page.select_entry("ember_instinct")
	_check(trait_page._field_nodes.has("name_key") and str(trait_page._field_nodes["name_key"]["type"]) == "translation_key" and trait_page._field_nodes.has("kind") and str(trait_page._field_nodes["kind"]["type"]) == "trait_kind" and trait_page._field_nodes.has("description") and not trait_page._field_nodes.has("description_key") and trait_page._field_nodes.has("icon") and not trait_page._field_nodes.has("color") and trait_page._field_nodes.has("stacking") and trait_page._field_nodes.has("max_stacks") and trait_page._field_nodes.has("tick_phase") and trait_page._field_nodes.has("cleansable") and trait_page._field_nodes.has("effects") and trait_page._field_nodes.has("restrictions") and not trait_page._field_nodes.has("name") and not trait_page._field_nodes.has("names") and not trait_page._field_nodes.has("descriptions") and not trait_page._field_nodes.has("cooldown") and not trait_page._field_nodes.has("duration_unit") and not trait_page._field_nodes.has("default_duration") and not trait_page._field_nodes.has("visual_caster") and trait_page._section_order == ["GÉNÉRAL", "DESCRIPTION", "COMPORTEMENT", "APPARENCE", "EFFETS", "RESTRICTIONS"], "Passifs & Statuts page exposes name key, kind, automatic description, icon-only appearance, behaviour, effects and restrictions without manual description or color fields")
	var trait_tag := _find_control(trait_page, "EntryTag") as Label
	var trait_kind_option := _find_option(trait_page, "TraitKindOption")
	var duration_box := trait_page._field_nodes["kind"]["custom"]["duration_box"] as Control
	var duration_spin := _find_control(trait_page, "TraitDuration") as SpinBox
	var duration_unit_option := _find_option(trait_page, "TraitDurationUnit")
	_check(trait_kind_option != null and trait_kind_option.item_count == 2 and trait_kind_option.get_item_text(0) == "Passif" and trait_kind_option.get_item_text(1) == "Statut" and VoxelCreatorUi.option_value(trait_kind_option) == "passive" and trait_tag != null and trait_tag.visible and trait_tag.text == "Passif" and duration_box != null and not duration_box.visible and str(pack.get_content_def("status", "ember_instinct").get("duration_unit", "")) == "infinite" and int(pack.get_content_def("status", "ember_instinct").get("default_duration", -1)) == 0 and bool(pack.build_content("status", "ember_instinct").get("permanent", false)), "Type combo offers Passif/Statut; selected Passif shows the Passif header tag, hides duration controls and stores infinite duration")
	_check(trait_kind_option.get_parent() == duration_spin.get_parent().get_parent() and duration_spin.get_parent() == duration_box and duration_unit_option != null and duration_unit_option.get_parent() == duration_box and duration_unit_option.item_count == 2 and duration_unit_option.get_item_text(0) == "Tours" and duration_unit_option.get_item_text(1) == "Secondes", "Durée label, spinbox and Tours/Secondes combo live on the same row as the Type combo")
	_check(not trait_page._field_nodes.has("description_key") and trait_page._field_nodes["description"]["wrapper"].visible and not trait_page._section_cards["COMPORTEMENT"]["panel"].visible and trait_page._field_nodes["icon"]["wrapper"].visible, "passive hides the Comportement section and shows the automatic description and icon field, with no manual description key or color picker")
	var passive_desc_label := _find_control(trait_page, "AutoDescription_description") as Label
	_check(passive_desc_label != null and passive_desc_label.text == "Après avoir infligé des dégâts : accorde +1 MP pendant 1 tour." and VayloraDefs.render_description(pack.get_content_def("status", "ember_instinct"), "en", true, {}, pack.translations) == "After dealing damage: grants +1 MP for 1 turn." and not pack.get_content_def("status", "ember_instinct").has("descriptions") and not pack.get_content_def("status", "ember_instinct").has("description"), "automatic passive description renders in French and English from effects + catalog keys without stored localized text")
	var passive_locale := _find_control(trait_page, "AutoDescriptionLocale") as OptionButton
	_check(passive_locale != null and _select_option(passive_locale, "en") and (_find_control(trait_page, "AutoDescription_description") as Label).text == "After dealing damage: grants +1 MP for 1 turn.", "passive description language selector switches to English")
	_select_option(_find_control(trait_page, "AutoDescriptionLocale") as OptionButton, "fr")
	var trait_effects_root: VBoxContainer = trait_page._field_nodes["effects"]["custom"]["root"]
	_check((pack.get_content_def("status", "ember_instinct")["effects"] as Array).size() == 1 and str(pack.get_content_def("status", "ember_instinct")["effects"][0].get("timing", "")) == "on_damage_dealt" and str(pack.get_content_def("status", "ember_instinct")["effects"][0].get("target", "")) == "self" and not (pack.get_content_def("status", "ember_instinct")["effects"][0] as Dictionary).has("chance") and _find_control(trait_effects_root, "EffectChance_0") == null, "unified effects carry their own application timing and target with no application chance")
	var trait_type_option := _find_option(trait_effects_root, "EffectType_0")
	var expected_effect_labels: Array = ["Infliger des dégâts", "Appliquer un soin", "Appliquer un statut", "Retirer un statut", "Modifier la jauge de readiness", "Donner un bouclier", "Don de statistique", "Malus de statistique", "Repousser la cible", "Attirer la cible", "Échanger les positions"]
	var trait_type_labels_ok := trait_type_option != null and trait_type_option.item_count == expected_effect_labels.size()
	if trait_type_labels_ok:
		for label_index in expected_effect_labels.size():
			if trait_type_option.get_item_text(label_index) != expected_effect_labels[label_index]:
				trait_type_labels_ok = false
	_check(trait_type_labels_ok and VayloraDefs.EFFECT_TYPE_CHOICES.size() == expected_effect_labels.size(), "effect type combo uses the same explicit action-labelled list for attacks and Passifs & Statuts (Don de statistique, Infliger des dégâts, Appliquer/Retirer un statut)")
	var trait_effect_target := _find_option(trait_effects_root, "EffectTarget_0")
	_check(trait_effect_target != null and trait_effect_target.item_count == 5 and VoxelCreatorUi.option_value(trait_effect_target) == "self", "unified effects editor exposes the target combo with 5 choices")
	_check(_select_option(trait_effect_target, "trigger_target") and str(pack.get_content_def("status", "ember_instinct")["effects"][0].get("target", "")) == "trigger_target" and pack.validate_content_entry("status", "ember_instinct").is_empty() and (_find_control(trait_page, "AutoDescription_description") as Label).text.contains("(sur la cible du déclencheur)"), "changing a passive effect target updates the definition, validation and description")
	trait_effect_target = _find_option(trait_page._field_nodes["effects"]["custom"]["root"], "EffectTarget_0")
	_select_option(trait_effect_target, "self")
	trait_effects_root = trait_page._field_nodes["effects"]["custom"]["root"]
	var trait_timing := _find_option(trait_effects_root, "EffectTiming_0")
	_check(trait_timing != null and _select_option(trait_timing, "on_turn_end") and str(pack.get_content_def("status", "ember_instinct")["effects"][0].get("timing", "")) == "on_turn_end" and pack.validate_content_entry("status", "ember_instinct").is_empty(), "unified timing dropdown edits the application moment of an effect")
	passive_desc_label = _find_control(trait_page, "AutoDescription_description") as Label
	_check(passive_desc_label != null and passive_desc_label.text.begins_with("À la fin du tour :") and VayloraDefs.render_description(pack.get_content_def("status", "ember_instinct"), "fr", true, {}, pack.translations).begins_with("À la fin du tour :"), "editing a passive timing regenerates its automatic description live")
	trait_timing = _find_option(trait_page._field_nodes["effects"]["custom"]["root"], "EffectTiming_0")
	_select_option(trait_timing, "on_damage_dealt")
	# Switch Type to Statut: inline duration appears and status fields/sections become visible.
	_check(_select_option(trait_kind_option, "status") and str(pack.get_content_def("status", "ember_instinct").get("kind", "")) == "status" and duration_box.visible and str(pack.get_content_def("status", "ember_instinct").get("duration_unit", "")) == "turns" and int(pack.get_content_def("status", "ember_instinct").get("default_duration", 0)) == 2 and trait_tag.text == "Statut" and not trait_page._field_nodes.has("description_key") and trait_page._field_nodes["description"]["wrapper"].visible and trait_page._section_cards["COMPORTEMENT"]["panel"].visible and pack.validate_content_entry("status", "ember_instinct").is_empty(), "switching Type to Statut reveals inline Durée controls and Comportement while keeping the automatic description; header tag becomes Statut")
	_check(duration_spin != null and is_equal_approx(duration_spin.value, 2.0) and is_equal_approx(duration_spin.min_value, 1.0) and is_equal_approx(duration_spin.max_value, 20.0) and is_equal_approx(duration_spin.step, 1.0) and VoxelCreatorUi.option_value(duration_unit_option) == "turns", "Statut turns mode starts at 2 with integer-only spin steps 1..20")
	_check(trait_page.set_field_value("default_duration", 2.6) and int(pack.get_content_def("status", "ember_instinct").get("default_duration", 0)) == 3 and is_equal_approx(duration_spin.value, 3.0) and pack.validate_content_entry("status", "ember_instinct").is_empty(), "turns duration only stores integers (decimals are rounded)")
	_check(_select_option(duration_unit_option, "seconds") and str(pack.get_content_def("status", "ember_instinct").get("duration_unit", "")) == "seconds" and is_equal_approx(duration_spin.max_value, 999.0) and is_equal_approx(duration_spin.step, 0.1) and pack.validate_content_entry("status", "ember_instinct").is_empty(), "switching the duration unit to Secondes updates spin bounds/step for decimals")
	duration_spin.set_value_no_signal(12.5)
	duration_spin.value_changed.emit(12.5)
	_check(is_equal_approx(float(pack.get_content_def("status", "ember_instinct").get("default_duration", 0.0)), 12.5) and pack.validate_content_entry("status", "ember_instinct").is_empty(), "Secondes duration accepts decimal values")
	_check(_select_option(duration_unit_option, "turns") and str(pack.get_content_def("status", "ember_instinct").get("duration_unit", "")) == "turns" and int(pack.get_content_def("status", "ember_instinct").get("default_duration", 0)) == 13 and is_equal_approx(duration_spin.value, 13.0) and is_equal_approx(duration_spin.step, 1.0) and pack.validate_content_entry("status", "ember_instinct").is_empty(), "switching back to Tours rounds 12.5 to 13 and restores integer steps")
	_check(_select_option(trait_kind_option, "passive") and not duration_box.visible and str(pack.get_content_def("status", "ember_instinct").get("kind", "")) == "passive" and str(pack.get_content_def("status", "ember_instinct").get("duration_unit", "")) == "infinite" and int(pack.get_content_def("status", "ember_instinct").get("default_duration", -1)) == 0 and trait_tag.text == "Passif" and not trait_page._section_cards["COMPORTEMENT"]["panel"].visible and pack.validate_content_entry("status", "ember_instinct").is_empty(), "switching Type back to Passif hides Durée and restores infinite duration and permanent fields")

	# Status entry: single translation key inputs, inline duration, unified effects, restrictions.
	trait_page.select_entry("burn")
	_check(trait_page._entry_title_label.text == "Brûlure" and trait_page._entry_rows["burn"]["name_label"].text == "Brûlure" and not pack.get_content_def("status", "burn").has("name") and not pack.get_content_def("status", "burn").has("names") and not pack.get_content_def("status", "burn").has("descriptions") and not pack.get_content_def("status", "burn").has("description_key") and trait_tag.text == "Statut" and VoxelCreatorUi.option_value(trait_kind_option) == "status" and duration_box.visible and VoxelCreatorUi.option_value(duration_unit_option) == "turns" and is_equal_approx(duration_spin.value, 2.0) and trait_page._field_nodes["description"]["wrapper"].visible and not trait_page._field_nodes.has("description_key"), "status entry uses a name key and automatic effect-driven description, Statut tag, inline turns duration 2 and no manual description field")
	var name_key_edit := _find_control(trait_page, "TranslationKey_name_key") as LineEdit
	_check(name_key_edit != null and name_key_edit.text == "content.status.burn.name" and _find_control(trait_page, "TranslationKey_description_key") == null, "Passifs & Statuts entries expose a name key editor only (automatic description, no manual key)")
	name_key_edit.text = "content.status.burn.scald"
	name_key_edit.text_changed.emit("content.status.burn.scald")
	name_key_edit.focus_exited.emit()
	_check(str(pack.get_content_def("status", "burn").get("name_key", "")) == "content.status.burn.scald" and pack.translations.has_key("content.status.burn.scald") and pack.translations.get_text("content.status.burn.scald", "fr") == "" and pack.translations.get_text("content.status.burn.scald", "en") == "" and pack.validate_content_entry("status", "burn").is_empty(), "editing a translation key stores the key and auto-adds it with an empty value to fr.json and en.json")
	pack.translations.set_translation("content.status.burn.scald", "fr", "Brûlure test")
	pack.translations.set_translation("content.status.burn.scald", "en", "Scald")
	_check(VayloraContent.def_name(pack, "status", "burn") == "Brûlure test" and VayloraDefs.display_name(pack.get_content_def("status", "burn"), "burn", "en", pack.translations) == "Scald" and str(pack.build_content("status", "burn").get("name_key", "")) == "content.status.burn.scald", "translations resolved from locale files update display names while the builder keeps the key")
	trait_page.set_field_value("name_key", "content.status.burn.name")
	_check(str(pack.get_content_def("status", "burn").get("name_key", "")) == "content.status.burn.name" and trait_page._entry_title_label.text == "Brûlure", "restoring the name key resolves the original translation")
	var burn_auto_label := _find_control(trait_page, "AutoDescription_description") as Label
	_check(burn_auto_label != null and burn_auto_label.text == "À la fin du tour : inflige 8 dégâts magiques (sans critique)." and VayloraDefs.render_description(pack.get_content_def("status", "burn"), "en", true, {}, pack.translations) == "At turn end: deals 8 magical damage (no crits)." and VayloraDefs.render_description(pack.build_content("status", "burn"), "fr", true, {}, pack.translations) == burn_auto_label.text and pack.validate_content_entry("status", "burn").is_empty(), "status description is generated automatically from effects and translations for both content and built entry")
	var burn_source_spin := _find_control(trait_page._field_nodes["effects"]["custom"]["root"], "EffectSourceValue_0_0") as SpinBox
	if burn_source_spin != null:
		burn_source_spin.set_value_no_signal(12.0)
		burn_source_spin.value_changed.emit(12.0)
	_check(burn_source_spin != null and (_find_control(trait_page, "AutoDescription_description") as Label).text == "À la fin du tour : inflige 12 dégâts magiques (sans critique)." and pack.validate_content_entry("status", "burn").is_empty(), "editing a status damage source updates its automatic description with the new damage value")
	if burn_source_spin != null:
		burn_source_spin.set_value_no_signal(8.0)
		burn_source_spin.value_changed.emit(8.0)
	var status_effects_root: VBoxContainer = trait_page._field_nodes["effects"]["custom"]["root"]
	var status_timing_option := _find_option(status_effects_root, "EffectTiming_0")
	_check((pack.get_content_def("status", "burn")["effects"] as Array).size() == 1 and status_timing_option != null and status_timing_option.item_count == 18 and status_timing_option.get_item_text(0) == "À l'application" and VoxelCreatorUi.option_value(status_timing_option) == "on_turn_end" and _find_option(status_effects_root, "EffectDamageType_0") != null and _find_option(status_effects_root, "EffectTarget_0") != null and _find_option(status_effects_root, "EffectTarget_0").item_count == 5 and _find_option(status_effects_root, "EffectSourceType_0_0") != null and _find_spinbox(status_effects_root, "EffectSourceValue_0_0") != null and _find_button(status_effects_root, "EffectAddSource_0") != null and VayloraDefs.is_choice(VayloraDefs.TRAIT_EFFECT_TIMING_CHOICES, "before_attack_received"), "unified effects editor uses the full timing list (incl. before_attack_received), per-effect targets and declarative damage source fields")
	_check(_select_option(status_timing_option, "on_apply") and str(pack.get_content_def("status", "burn")["effects"][0].get("timing", "")) == "on_apply" and pack.validate_content_entry("status", "burn").is_empty(), "unified effect timing can be switched to on_apply")
	status_effects_root = trait_page._field_nodes["effects"]["custom"]["root"]
	status_timing_option = _find_option(status_effects_root, "EffectTiming_0")
	_select_option(status_timing_option, "on_turn_end")
	status_effects_root = trait_page._field_nodes["effects"]["custom"]["root"]
	_find_button(status_effects_root, "EffectAdd").pressed.emit()
	var burn_effects: Array = pack.get_content_def("status", "burn")["effects"]
	_check(burn_effects.size() == 2 and str(burn_effects[1].get("type", "")) == "damage" and str(burn_effects[1].get("timing", "")) == "on_apply" and str(burn_effects[1].get("target", "")) == "self" and str(burn_effects[1].get("damage_type", "")) == "physical" and (burn_effects[1].get("sources", []) as Array).size() == 2 and pack.validate_content_entry("status", "burn").is_empty(), "adding a unified effect defaults to an on_apply self-targeted physical damage effect with flat and ratio sources")
	var burn_effect_1_type := _find_option(trait_page._field_nodes["effects"]["custom"]["root"], "EffectType_1")
	_check(burn_effect_1_type != null and _select_option(burn_effect_1_type, "remove_status"), "effect type dropdown can switch to Retirer un statut")
	var burn_remove_status := _find_option(trait_page._field_nodes["effects"]["custom"]["root"], "EffectStatusId_1")
	var burn_remove_duration := _find_spinbox(trait_page._field_nodes["effects"]["custom"]["root"], "EffectDuration_1")
	_check(str(pack.get_content_def("status", "burn")["effects"][1].get("type", "")) == "remove_status" and str(pack.get_content_def("status", "burn")["effects"][1].get("status_id", "")) == "burn" and burn_remove_status != null and burn_remove_duration != null and (_find_control(trait_page, "AutoDescription_description") as Label).text.contains("retire Brûlure pendant 1 tour") and pack.validate_content_entry("status", "burn").is_empty(), "Retirer un statut exposes the status list and duration, stores remove_status and renders its translated description")
	_find_button(trait_page._field_nodes["effects"]["custom"]["root"], "EffectRemove_1").pressed.emit()
	_check((pack.get_content_def("status", "burn")["effects"] as Array).size() == 1 and pack.validate_content_entry("status", "burn").is_empty(), "removing the added remove-status effect restores the seeded status")
	trait_page.select_entry("rooted")
	var prevents_move_check := _find_control(trait_page, "Flag_restrictions_prevents_move") as CheckBox
	var prevents_action_check := _find_control(trait_page, "Flag_restrictions_prevents_action") as CheckBox
	_check(prevents_move_check != null and prevents_move_check.button_pressed and prevents_action_check != null and not prevents_action_check.button_pressed and _find_control(trait_page, "Flag_restrictions_guaranteed_evasion") != null and not (_find_control(trait_page, "Flag_restrictions_guaranteed_evasion") as CheckBox).button_pressed, "restriction flags render and reflect authored values")
	trait_page.select_entry("phantom")
	var guaranteed_evasion_check := _find_control(trait_page, "Flag_restrictions_guaranteed_evasion") as CheckBox
	_check(guaranteed_evasion_check != null and guaranteed_evasion_check.button_pressed and guaranteed_evasion_check.text == "Esquive garantie (esquive toutes les attaques)" and not (_find_control(trait_page, "Flag_restrictions_prevents_move") as CheckBox).button_pressed and pack.validate_content_entry("status", "phantom").is_empty(), "phantom status has the guaranteed evasion restriction flag checked")
	trait_page.select_entry("rooted")
	trait_page.select_entry("guard")
	prevents_action_check = _find_control(trait_page, "Flag_restrictions_prevents_action") as CheckBox
	if prevents_action_check != null:
		prevents_action_check.button_pressed = true
		prevents_action_check.toggled.emit(true)
	_check(bool(pack.get_content_def("status", "guard")["restrictions"].get("prevents_action", false)) and pack.validate_content_entry("status", "guard").is_empty(), "toggling a restriction flag updates the status definition")
	trait_page.set_field_value("restrictions", {"prevents_move": false, "prevents_action": false, "guaranteed_evasion": false})
	_check(not bool(pack.get_content_def("status", "guard")["restrictions"].get("prevents_action", true)) and not bool(pack.get_content_def("status", "guard")["restrictions"].get("guaranteed_evasion", true)) and pack.validate_content_entry("status", "guard").is_empty(), "restriction flags reset to false through set_field_value")
	trait_page._on_new()
	var new_trait_id := trait_page.get_selected_id()
	_check(new_trait_id == "status" and not pack.get_content_def("status", new_trait_id).has("name") and not pack.get_content_def("status", new_trait_id).has("names") and str(pack.get_content_def("status", new_trait_id).get("name_key", "")) == "content.status.status.name" and not pack.get_content_def("status", new_trait_id).has("description_key") and pack.translations.has_key("content.status.status.name") and not pack.translations.has_key("content.status.status.description") and str(pack.get_content_def("status", new_trait_id).get("kind", "")) == "status" and str(pack.get_content_def("status", new_trait_id).get("duration_unit", "")) == "turns" and is_equal_approx(float(pack.get_content_def("status", new_trait_id).get("default_duration", 0.0)), 2.0) and pack.get_content_def("status", new_trait_id).get("restrictions", {}) == {"prevents_move": false, "prevents_action": false, "guaranteed_evasion": false} and pack.validate_content_entry("status", new_trait_id).is_empty() and (trait_page._field_nodes["description"]["wrapper"] as Control).visible, "new unified entry auto-generates its name key, starts valid as a Statut and shows the automatic description")
	_check(_select_option(trait_kind_option, "passive") and str(pack.get_content_def("status", new_trait_id).get("kind", "")) == "passive" and str(pack.get_content_def("status", new_trait_id).get("duration_unit", "")) == "infinite" and bool(pack.build_content("status", new_trait_id).get("permanent", false)) and pack.validate_content_entry("status", new_trait_id).is_empty(), "the new entry can be switched to Passif with infinite permanent duration")
	trait_page._on_delete()
	_check(pack.get_content_defs("status").size() == 7, "deleting the new entry restores the seeded passives and statuses")

	# ------------------------------------------------------------------
	# 2. Species page: Feat Board graph + node-mode inspector + rewards + capture/CRUD.
	# ------------------------------------------------------------------
	editor.open_page("species")
	await process_frame
	var species_page: VayloraFormPage = editor.get_page("species")
	species_page.select_entry("flameling")
	var original_flameling: Dictionary = pack.get_content_def("species", "flameling").duplicate(true)
	_check(species_page._field_nodes.has("force") and species_page._field_nodes.has("puissance") and species_page._field_nodes.has("defense") and species_page._field_nodes.has("resistance") and species_page._field_nodes.has("esquive") and species_page._field_nodes.has("precision") and species_page._field_nodes.has("crit_chance") and not species_page._field_nodes.has("element") and not species_page._field_nodes.has("role") and not species_page._field_nodes.has("rarity") and str(species_page._field_nodes["force"]["field"].get("label", "")) == "Force" and str(species_page._field_nodes["puissance"]["field"].get("label", "")) == "Puissance" and str(species_page._field_nodes["resistance"]["field"].get("label", "")) == "Résistance" and str(species_page._field_nodes["esquive"]["field"].get("label", "")) == "Esquive" and str(species_page._field_nodes["precision"]["field"].get("label", "")) == "Précision" and str(species_page._field_nodes["crit_chance"]["field"].get("label", "")).contains("(%)"), "species page uses Force/Puissance/Défense/Résistance/Esquive/Précision stats and percent crit chance without element, role or rarity")
	_check(VayloraDefs.is_choice(VayloraDefs.CAPTURE_TYPE_CHOICES, "damaged_by_damage_type") and not VayloraDefs.is_choice(VayloraDefs.CAPTURE_TYPE_CHOICES, "damaged_by_element") and VayloraDefs.choice_label(VayloraDefs.CAPTURE_TYPE_CHOICES, "damaged_by_damage_type") == "Touché par un type de dégâts", "capture condition choices replace damaged_by_element with damaged_by_damage_type")
	_check(species_page.get_selected_id() == "flameling" and species_page._field_nodes.has("feat_nodes") and species_page._field_nodes["feat_nodes"]["type"] == "feat_board", "species page exposes the embedded Feat Board graph field")
	_check(species_page._field_nodes.has("capture_conditions") and species_page._field_nodes["capture_conditions"]["type"] == "list", "species page exposes capture conditions list field")
	var feat_root: VBoxContainer = species_page._field_nodes["feat_nodes"]["custom"]["root"]
	_check(_find_control(feat_root, "FeatNodeSelector") != null and _find_button(feat_root, "FeatInspectorAddNode") != null and _find_button(feat_root, "FeatInspectorDeleteNode") != null, "Feat Board species-mode inspector has node selector, add and delete buttons")
	_check(species_page._feat_node_mode_box != null and not species_page._feat_node_mode and not species_page._feat_node_mode_box.visible and species_page._fields_box.visible, "species page starts in species mode with the node-mode inspector hidden")
	var feat_graph := species_page._preview_host.find_child("FeatBoardGraph", true, false) as VayloraFeatBoardGraph
	_check(feat_graph != null and feat_graph._nodes.size() == 4 and feat_graph.selected_id == "root" and _find_button(species_page._preview_host, "FeatAddNode") != null and _find_button(species_page._preview_host, "FeatAutoLayout") != null, "species preview renders the Feat Board graph with toolbar and root selected")
	var auto_positions := VayloraFeatBoardGraph.auto_layout(pack.get_content_def("species", "flameling").get("feat_nodes", []))
	_check(auto_positions.size() == 4 and auto_positions.has("root") and auto_positions["root"] == VayloraFeatBoardGraph.WORLD_SIZE * 0.5 and auto_positions["flare_wings"].distance_to(VayloraFeatBoardGraph.WORLD_SIZE * 0.5) > auto_positions["ember_heart"].distance_to(VayloraFeatBoardGraph.WORLD_SIZE * 0.5), "Feat Board auto layout places root at center and evolutions on outer rings")
	# Graph add -> node mode inspector (name, 4-type combo, timing conditions, rewards).
	_find_button(species_page._preview_host, "FeatAddNode").pressed.emit()
	var flameling := pack.get_content_def("species", "flameling")
	_check((flameling.get("feat_nodes", []) as Array).size() == 5 and species_page.get_selected_feat_node_id() == "feat_1" and pack.validate_content_entry("species", "flameling").is_empty(), "graph add-node button appends a valid linked feat and selects it")
	var added_node: Dictionary = flameling["feat_nodes"][4]
	_check(str(added_node.get("id", "")) == "feat_1" and added_node.get("requires", []) == ["root"] and int(added_node.get("circle", 0)) == 1 and str(added_node.get("kind", "")) == "stat" and int(added_node.get("tier", 0)) == 1 and (added_node.get("rewards", []) as Array).size() == 1 and str(added_node["rewards"][0].get("stat", "")) == "hp", "new feat defaults to a circle parent+1 stat node with one valid stat reward")
	_check(species_page._feat_node_mode and not species_page._fields_box.visible and species_page._feat_node_mode_box.visible, "selecting a node switches the right inspector to node mode")
	var node_box: VBoxContainer = species_page._feat_node_mode_box
	_check(_find_button(node_box, "FeatBackToSpecies") != null and _find_button(node_box, "FeatNodeDelete") != null and _find_control(node_box, "FeatNodeField_name_key") != null and _find_control(node_box, "FeatNodeField_kind") != null and _find_control(node_box, "FeatNodeField_rewards") != null and _find_control(node_box, "FeatNodeField_feat_conditions") != null, "node-mode inspector shows name key, type combo, unlock conditions and rewards sections")
	var kind_option := _first_option_button(_find_control(node_box, "FeatNodeField_kind"))
	_check(kind_option != null and kind_option.item_count == 4 and kind_option.get_item_text(0) == "Passif" and kind_option.get_item_text(1) == "Capacité" and kind_option.get_item_text(2) == "Statistique" and kind_option.get_item_text(3) == "Nouvelle forme", "node type combo box offers the 4 display types Passif / Capacité / Statistique / Nouvelle forme")
	var node_name_edit := _first_line_edit(_find_control(node_box, "FeatNodeField_name_key"))
	if node_name_edit != null:
		node_name_edit.text = "content.species.flameling.feat.feat_1.title"
		node_name_edit.text_changed.emit("content.species.flameling.feat.feat_1.title")
		node_name_edit.focus_exited.emit()
	_check(str(pack.get_content_def("species", "flameling")["feat_nodes"][4].get("name_key", "")) == "content.species.flameling.feat.feat_1.title" and pack.translations.has_key("content.species.flameling.feat.feat_1.title") and pack.validate_content_entry("species", "flameling").is_empty(), "node name key input edits the selected feat key and auto-adds the key to locale files")
	var nested_add := _find_button(node_box, "NestedAddList_feat_conditions")
	_check(nested_add != null, "selected Feat node embeds a nested unlock-conditions list editor")
	nested_add.pressed.emit()
	flameling = pack.get_content_def("species", "flameling")
	_check((flameling["feat_nodes"][4].get("feat_conditions", []) as Array).size() == 2 and pack.validate_content_entry("species", "flameling").is_empty(), "nested add-condition button appends an unlock condition to the selected node")
	# Rewards editor + kind change + tier locking.
	node_box = species_page._feat_node_mode_box
	kind_option = _first_option_button(_find_control(node_box, "FeatNodeField_kind"))
	_check(_select_option(kind_option, "form") and str(pack.get_content_def("species", "flameling")["feat_nodes"][4].get("kind", "")) == "form", "node type combo box changes the graph display type")
	node_box = species_page._feat_node_mode_box
	var tier_spin := _first_spinbox(_find_control(node_box, "FeatNodeField_tier"))
	if tier_spin != null:
		tier_spin.set_value_no_signal(2.0)
		tier_spin.value_changed.emit(2.0)
	_check(int(pack.get_content_def("species", "flameling")["feat_nodes"][4].get("tier", 0)) == 2, "node tier field edits the form tier")
	node_box = species_page._feat_node_mode_box
	_find_button(node_box, "FeatAddReward").pressed.emit()
	_check((pack.get_content_def("species", "flameling")["feat_nodes"][4].get("rewards", []) as Array).size() == 2 and _has_error_in(pack.validate_content_entry("species", "flameling"), "espèce de nouvelle forme obligatoire"), "adding a form reward defaults to an unset form and is flagged")
	node_box = species_page._feat_node_mode_box
	var form_option := _find_option(node_box, "FeatRewardForm_1")
	_check(form_option != null and _select_option(form_option, "solarion") and pack.validate_content_entry("species", "flameling").is_empty(), "form reward dropdown selects a target species")
	var form_nodes: Array = pack.get_content_def("species", "flameling")["feat_nodes"]
	var locked_forms := VayloraContent.locked_form_node_ids(form_nodes, ["feat_1"])
	_check(locked_forms.has("flare_wings") and not locked_forms.has("feat_1"), "unlocking a tier 2 form node locks form nodes with tier <= 2")
	node_box = species_page._feat_node_mode_box
	_find_button(node_box, "FeatNodeDelete").pressed.emit()
	_check((pack.get_content_def("species", "flameling").get("feat_nodes", []) as Array).size() == 4 and species_page.get_selected_feat_node_id() == "root" and not species_page._feat_node_mode and species_page._fields_box.visible and pack.validate_content_entry("species", "flameling").is_empty(), "deleting a node from node mode restores species mode and a valid species")
	# Node mode on an existing node: inspect multi rewards and switch reward type.
	_check(species_page.open_feat_node("ember_heart") and species_page._feat_node_mode and not species_page._fields_box.visible, "opening an existing node switches the inspector to node mode")
	node_box = species_page._feat_node_mode_box
	var reward_count_before := (pack.get_content_def("species", "flameling")["feat_nodes"][1].get("rewards", []) as Array).size()
	_check(reward_count_before == 2 and _find_option(node_box, "FeatRewardStat_0") != null and _find_spinbox(node_box, "FeatRewardModifier_0") != null, "node-mode rewards list renders one card per stat reward with stat and modifier controls")
	var feat_stat_option := _find_option(node_box, "FeatRewardStat_0")
	_check(feat_stat_option != null and feat_stat_option.item_count == 11 and VoxelCreatorUi.option_value(feat_stat_option) == "hp", "Feat Board stat rewards offer the 11 target stats (Force, Puissance, Résistance, Esquive, Précision, crit chance...)")
	var reward_type_option := _find_option(node_box, "FeatRewardType_0")
	_check(reward_type_option != null and _select_option(reward_type_option, "ability") and _has_error_in(pack.validate_content_entry("species", "flameling"), "attaque obligatoire"), "switching a reward type to ability requires an attack")
	node_box = species_page._feat_node_mode_box
	var reward_ability_option := _find_option(node_box, "FeatRewardAbility_0")
	_check(reward_ability_option != null and _select_option(reward_ability_option, "strike") and pack.validate_content_entry("species", "flameling").is_empty() and str(pack.get_content_def("species", "flameling")["feat_nodes"][1]["rewards"][0].get("ability", "")) == "strike", "reward ability dropdown selects an attack and validates")
	node_box = species_page._feat_node_mode_box
	_find_button(node_box, "FeatRemoveReward_0").pressed.emit()
	_check((pack.get_content_def("species", "flameling")["feat_nodes"][1].get("rewards", []) as Array).size() == 1, "remove reward button removes the reward")
	node_box = species_page._feat_node_mode_box
	_find_button(node_box, "FeatBackToSpecies").pressed.emit()
	_check(not species_page._feat_node_mode and species_page._fields_box.visible and not species_page._feat_node_mode_box.visible, "Back to species button returns to the species inspector")
	pack.set_content_def("species", "flameling", original_flameling.duplicate(true))
	species_page.refresh()
	species_page.select_entry("flameling")
	# Link editing: unlink, validation error, relink; cycle prevention; shift-click helper toggle.
	_check(species_page.feat_unlink_nodes("flare_wings", "ember_heart") and not pack.validate_content_entry("species", "flameling").is_empty(), "unlinking a prerequisite reports the missing-parent validation error")
	_check(species_page.feat_link_nodes("flare_wings", "ember_heart") and pack.validate_content_entry("species", "flameling").is_empty(), "relinking a prerequisite restores validity")
	_check(not species_page.feat_link_nodes("root", "ember_heart") and pack.validate_content_entry("species", "flameling").is_empty(), "cycle-creating prerequisite links are refused")
	_check(species_page.feat_toggle_link("ember_heart", "fast_ember") and (pack.get_content_def("species", "flameling")["feat_nodes"][1]["requires"] as Array).has("fast_ember"), "toggle-link adds a prerequisite link between feats")
	_check(species_page.feat_toggle_link("ember_heart", "fast_ember") and not (pack.get_content_def("species", "flameling")["feat_nodes"][1]["requires"] as Array).has("fast_ember") and pack.validate_content_entry("species", "flameling").is_empty(), "toggle-link again removes the prerequisite link")
	# Manual positions and auto-layout reset.
	var moved_positions := {"root": Vector2(500.0, 340.0), "ember_heart": Vector2(600.0, 300.0), "fast_ember": Vector2(400.0, 300.0), "flare_wings": Vector2(650.0, 220.0)}
	_check(species_page.feat_set_positions(moved_positions) and pack.get_content_def("species", "flameling")["feat_nodes"][0].get("pos", []) == [500.0, 340.0] and pack.validate_content_entry("species", "flameling").is_empty(), "manual graph positions are stored as node pos pairs in the species")
	_check(pack.build_content("species", "flameling").get("feat_index", {}).get("root", {}).get("pos", []) == [500.0, 340.0], "species builder keeps manual feat positions")
	_check(species_page.feat_auto_layout() and not pack.get_content_def("species", "flameling")["feat_nodes"][0].has("pos") and pack.validate_content_entry("species", "flameling").is_empty(), "auto-layout clears manual positions")
	# Node selection via page API updates the graph selection and summary selector.
	_check(species_page.select_feat_node("flare_wings") and species_page.get_selected_feat_node_id() == "flare_wings" and _find_control(species_page._field_nodes["feat_nodes"]["custom"]["root"], "FeatNodeSelector") != null, "selecting a feat updates the graph selection and species-mode selector")
	# Prerequisite dropdown rows in node mode.
	_check(species_page.open_feat_node("flare_wings") and _find_button(species_page._feat_node_mode_box, "FeatRemoveRequire_0") != null, "node-mode inspector exposes prerequisite link rows")
	_find_button(species_page._feat_node_mode_box, "FeatRemoveRequire_0").pressed.emit()
	_check((pack.get_content_def("species", "flameling")["feat_nodes"][3]["requires"] as Array).is_empty(), "prerequisite remove button unlinks the feat")
	species_page._feat_node_mode = true
	species_page._sync_feat_inspector_mode()
	_find_button(species_page._feat_node_mode_box, "FeatAddRequire").pressed.emit()
	_check((pack.get_content_def("species", "flameling")["feat_nodes"][3]["requires"] as Array).size() == 1 and pack.validate_content_entry("species", "flameling").is_empty(), "prerequisite add button relinks a valid parent")
	species_page.close_feat_node()
	species_page.select_feat_node("root")

	var cap_root: VBoxContainer = species_page._field_nodes["capture_conditions"]["custom"]["root"]
	_check(cap_root.get_child_count() == 2, "capture conditions render 1 card + add button")
	var add_cap := _find_button(cap_root, "AddList_capture_conditions")
	add_cap.pressed.emit()
	_check((pack.get_content_def("species", "flameling").get("capture_conditions", []) as Array).size() == 2, "add capture condition button appends a condition")
	var added_capture_key := str((pack.get_content_def("species", "flameling")["capture_conditions"][1] as Dictionary).get("description_key", ""))
	_check(added_capture_key == "content.species.flameling.capture.1.description" and pack.translations.has_key(added_capture_key), "new nested species capture condition auto-generates its indexed description key")
	_check(not pack.validate_content_entry("species", "flameling").is_empty(), "new capture condition with empty value is flagged")
	var remove_cap := _find_button(cap_root, "RemoveList_capture_conditions_1")
	remove_cap.pressed.emit()
	_check((pack.get_content_def("species", "flameling").get("capture_conditions", []) as Array).size() == 1 and pack.validate_content_entry("species", "flameling").is_empty(), "remove capture condition restores validity")
	_check(species_page.set_field_value("hp", 75) and int(pack.get_content_def("species", "flameling").get("hp", 0)) == 75, "set_field_value edits species stats")
	_check(species_page.set_field_value("name_key", "Bad Key") and species_page._error_banner.text.contains("nom") and species_page._validation_label.tooltip_text.contains("nom") and species_page._validation_label.text.begins_with("⚠"), "validation chrome reports invalid species name key in the banner and badge tooltip")
	species_page.set_field_value("name_key", "content.species.flameling.name")
	species_page.set_field_value("hp", 68)
	_check(pack.validate_content_entry("species", "flameling").is_empty() and species_page._preview_host.get_child_count() == 1, "fixing species fields clears validation and refreshes preview")

	species_page._on_new()
	var new_species_id := species_page.get_selected_id()
	_check(new_species_id == "species" and str(pack.get_content_def("species", new_species_id).get("name_key", "")) == "content.species.species.name" and pack.translations.has_key("content.species.species.name") and not pack.get_content_def("species", new_species_id).has("name"), "new species button creates a default entry with auto-generated translation key in locale files")
	var new_species: Dictionary = pack.get_content_def("species", new_species_id)
	_check((new_species.get("feat_nodes", []) as Array).size() == 1 and str(new_species["feat_nodes"][0].get("id", "")) == "root", "new species ships with a root Feat node")
	_check((new_species.get("capture_conditions", []) as Array).size() == 1 and str((new_species["capture_conditions"][0] as Dictionary).get("description_key", "")) == "content.species.species.capture.0.description" and pack.translations.has_key("content.species.species.capture.0.description"), "new species ships with a starter capture condition whose description key is auto-generated")
	_check(not pack.validate_content_entry("species", new_species_id).is_empty(), "new species requires a base ability before validating")
	_check(species_page.set_field_value("base_ability", "strike") and pack.validate_content_entry("species", new_species_id).is_empty(), "selecting a base ability makes the new species valid")
	species_page._on_duplicate()
	var species_copy_id := species_page.get_selected_id()
	_check(species_copy_id == "species_copie" and str(pack.get_content_def("species", species_copy_id).get("name_key", "")) == "content.species.species_copie.name" and pack.translations.has_key("content.species.species_copie.name") and not pack.get_content_def("species", species_copy_id).has("name"), "duplicate species deep-copies the entry with a new auto-generated translation key")
	species_page.select_entry(new_species_id)
	species_page._on_delete()
	species_page.select_entry(species_copy_id)
	species_page._on_delete()
	_check(species_page.get_selected_id() == "flameling" and pack.get_content_defs("species").size() == 4 and pack.has_content("species", "flameling"), "deleting new species entries restores the seeded count")
	species_page.select_entry("flameling")

	# ------------------------------------------------------------------
	# 3. Encounter page: 9-team composer UI + CRUD.
	# ------------------------------------------------------------------
	editor.open_page("encounters")
	await process_frame
	var encounter_page: VayloraFormPage = editor.get_page("encounters")
	encounter_page.select_entry("champion_ignis")
	var original_champion: Dictionary = pack.get_content_def("encounter", "champion_ignis").duplicate(true)
	_check(encounter_page._field_nodes.has("teams") and encounter_page._field_nodes["teams"]["type"] == "team_picker", "encounter page exposes the 9-team composer field")
	var teams_root: VBoxContainer = encounter_page._field_nodes["teams"]["custom"]["root"]
	_check(teams_root.find_child("TeamsCopyFirstAll", true, false) != null and teams_root.find_child("TeamsClearAll", true, false) != null, "team composer has copy-all and clear-all actions")
	_check(_find_button(teams_root, "TeamAdd_8") != null and _find_button(teams_root, "TeamAdd_8").disabled, "team add button is disabled when the team already has 6 creatures")
	_check(_find_button(teams_root, "TeamAdd_0") != null and not _find_button(teams_root, "TeamAdd_0").disabled, "team add button is enabled below 6 creatures")
	_check(_find_button(teams_root, "TeamClear_0") != null and _find_button(teams_root, "TeamCopyFirst_1") != null, "team cards expose clear and copy-from-team-1 actions")
	_check((encounter_page._field_nodes["teams"]["custom"]["state"] as Array).size() == 9, "team composer state always contains exactly 9 teams")

	_find_button(teams_root, "TeamClear_0").pressed.emit()
	_check((pack.get_content_def("encounter", "champion_ignis")["teams"][0]["creatures"] as Array).is_empty(), "clear team button empties the selected team")
	_check(not pack.validate_content_entry("encounter", "champion_ignis").is_empty(), "empty champion team 1 is flagged by validation")
	teams_root = encounter_page._field_nodes["teams"]["custom"]["root"]
	_find_button(teams_root, "TeamAdd_0").pressed.emit()
	_check((pack.get_content_def("encounter", "champion_ignis")["teams"][0]["creatures"] as Array).size() == 1, "add member button appends a slot to team 1")
	var member_option := _find_control(teams_root, "TeamMember_0_0") as OptionButton
	_check(member_option != null and _select_option(member_option, "flameling_ace"), "team member dropdown lists creatures and stores the chosen creature")
	_check(pack.get_content_def("encounter", "champion_ignis")["teams"][0]["creatures"] == ["flameling_ace"] and pack.validate_content_entry("encounter", "champion_ignis").is_empty(), "selecting a creature makes the champion valid again")
	teams_root = encounter_page._field_nodes["teams"]["custom"]["root"]
	_find_button(teams_root, "TeamsCopyFirstAll").pressed.emit()
	var copied_champion: Dictionary = pack.get_content_def("encounter", "champion_ignis")
	var all_single := true
	for index in 9:
		if (copied_champion["teams"][index]["creatures"] as Array) != ["flameling_ace"]:
			all_single = false
	_check(all_single and pack.validate_content_entry("encounter", "champion_ignis").is_empty(), "copy-team-1-to-all-9 fills all 9 teams and keeps the champion valid")
	teams_root = encounter_page._field_nodes["teams"]["custom"]["root"]
	_find_button(teams_root, "TeamAdd_0").pressed.emit()
	_check(pack.get_content_def("encounter", "champion_ignis")["teams"][0]["creatures"] == ["flameling_ace", ""] and not pack.validate_content_entry("encounter", "champion_ignis").is_empty(), "adding an empty member slot is flagged until a creature is chosen")
	teams_root = encounter_page._field_nodes["teams"]["custom"]["root"]
	var second_option := _find_control(teams_root, "TeamMember_0_1") as OptionButton
	_check(second_option != null and _select_option(second_option, "solarion_alpha"), "second member slot can select another creature")
	_check(pack.get_content_def("encounter", "champion_ignis")["teams"][0]["creatures"] == ["flameling_ace", "solarion_alpha"] and pack.validate_content_entry("encounter", "champion_ignis").is_empty(), "second distinct creature validates")
	teams_root = encounter_page._field_nodes["teams"]["custom"]["root"]
	_find_button(teams_root, "TeamClear_8").pressed.emit()
	_check(pack.validate_content_entry("encounter", "champion_ignis").has("Équipe 9 (8 badges) : équipe vide (les 9 équipes sont requises pour ce type de combat)."), "clearing the 9th team reports the champion-specific required team error")
	teams_root = encounter_page._field_nodes["teams"]["custom"]["root"]
	_find_button(teams_root, "TeamCopyFirst_8").pressed.emit()
	_check(pack.get_content_def("encounter", "champion_ignis")["teams"][8]["creatures"] == ["flameling_ace", "solarion_alpha"] and pack.validate_content_entry("encounter", "champion_ignis").is_empty(), "copy team 1 into team 9 restores validity")
	_check(encounter_page.team_copy(0, 1) and pack.get_content_def("encounter", "champion_ignis")["teams"][1]["creatures"] == ["flameling_ace", "solarion_alpha"], "page.team_copy programmatic helper copies a team")
	for creature_id in ["flameling_wild", "flameling_scout", "tidepup_healer", "tidepup_controller"]:
		encounter_page.team_add_member(0, creature_id)
	_check((pack.get_content_def("encounter", "champion_ignis")["teams"][0]["creatures"] as Array).size() == 6, "team composer fills up to 6 creatures")
	_check(not encounter_page.team_add_member(0, "mosspod_guard"), "team composer refuses a 7th creature")
	pack.set_content_def("encounter", "champion_ignis", original_champion)
	encounter_page.refresh()
	encounter_page.select_entry("champion_ignis")

	encounter_page._on_new()
	var new_encounter_id := encounter_page.get_selected_id()
	_check(new_encounter_id == "encounter" and (pack.get_content_def("encounter", new_encounter_id).get("teams", []) as Array).size() == 9, "new encounter starts with 9 empty teams")
	_check(not pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "new wild encounter requires team 1")
	_check(encounter_page.set_field_value("can_flee", false) and not pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "wild encounter rejects can_flee = false")
	encounter_page.set_field_value("can_flee", true)
	_check(encounter_page.team_add_member(0, "flameling_wild") and pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "wild encounter validates with team 1 composed and flee allowed")
	encounter_page.set_field_value("kind", "trainer")
	_check(not pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "switching to trainer requires a trainer name")
	encounter_page.set_field_value("trainer_name_key", "content.encounter.test_trainer.name")
	_check(pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "trainer encounter validates with only team 1 composed")
	encounter_page.set_field_value("kind", "champion")
	_check(not pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "switching to champion requires arena, badge, no-flee and 9 teams")
	encounter_page.set_field_value("arena", "arena_ember_hall")
	encounter_page.set_field_value("badge_id", "badge_ember")
	encounter_page.set_field_value("can_flee", false)
	_check(not pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "champion still requires teams 2–9")
	for index in range(1, 9):
		encounter_page.team_copy(0, index)
	_check(pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "champion validates once all 9 teams are composed")
	encounter_page.set_field_value("badge_id", "badge_wrong")
	_check(not pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "champion badge must match the arena badge")
	encounter_page.set_field_value("badge_id", "badge_ember")
	encounter_page.team_clear(4)
	_check(not pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "clearing one champion team makes the encounter invalid")
	_check(encounter_page.team_fill_empty_from_first() and pack.validate_content_entry("encounter", new_encounter_id).is_empty(), "team_fill_empty_from_first fills only empty tiers")
	encounter_page._on_duplicate()
	var encounter_copy_id := encounter_page.get_selected_id()
	_check(encounter_copy_id == "encounter_copie" and pack.get_content_defs("encounter").size() == 9, "duplicate encounter creates a copy")
	encounter_page.select_entry(new_encounter_id)
	encounter_page._on_delete()
	encounter_page.select_entry(encounter_copy_id)
	encounter_page._on_delete()
	_check(pack.get_content_defs("encounter").size() == 7 and pack.validate_content_entry("encounter", "champion_ignis").is_empty(), "deleting new encounters restores the seeded pack")
	encounter_page.select_entry("champion_ignis")

	# ------------------------------------------------------------------
	# 4. Creature page: unique creature configuration references the species Feat Board.
	# ------------------------------------------------------------------
	editor.open_page("creatures")
	await process_frame
	var creature_page: VayloraFormPage = editor.get_page("creatures")
	creature_page.select_entry("flameling_scout")
	_check(creature_page._field_nodes.has("mod_force") and creature_page._field_nodes.has("mod_puissance") and creature_page._field_nodes.has("mod_defense") and creature_page._field_nodes.has("mod_resistance") and creature_page._field_nodes.has("mod_esquive") and creature_page._field_nodes.has("mod_precision") and creature_page._field_nodes.has("mod_crit_chance") and not creature_page._field_nodes.has("mod_attack"), "creature page exposes Force/Puissance/Défense/Résistance/Esquive/Précision and crit chance modifiers")
	_check(creature_page._field_nodes["feat_nodes"]["type"] == "string_list" and pack.validate_content_entry("creature", "flameling_scout").is_empty(), "creature page edits unlocked Feat nodes as a string list")
	var creature_root: VBoxContainer = creature_page._field_nodes["feat_nodes"]["custom"]["root"]
	_find_button(creature_root, "AddString_feat_nodes").pressed.emit()
	_check((pack.get_content_def("creature", "flameling_scout")["feat_nodes"] as Array).size() == 2 and not pack.validate_content_entry("creature", "flameling_scout").is_empty(), "adding an empty feat node is flagged")
	var feat_line := _find_control(creature_page._field_nodes["feat_nodes"]["custom"]["root"], "StringItem_feat_nodes_1") as LineEdit
	_check(feat_line != null, "unlocked feat text row exists")
	if feat_line != null:
		feat_line.text = "fast_ember"
		feat_line.text_changed.emit("fast_ember")
	_check(pack.get_content_def("creature", "flameling_scout")["feat_nodes"] == ["ember_heart", "fast_ember"] and pack.validate_content_entry("creature", "flameling_scout").is_empty(), "editing the feat row updates the creature and clears validation")
	_find_button(creature_page._field_nodes["feat_nodes"]["custom"]["root"], "RemoveString_feat_nodes_1").pressed.emit()
	_check(pack.get_content_def("creature", "flameling_scout")["feat_nodes"] == ["ember_heart"], "removing the feat row restores the creature")
	_check(creature_page.set_field_value("species", "solarion") and _has_error_in(pack.validate_content_entry("creature", "flameling_scout"), "Nœud de feat introuvable dans l'espèce solarion : ember_heart"), "changing species revalidates unlocked feat nodes against the new Feat Board")
	creature_page.set_field_value("feat_nodes", [])
	_check(pack.validate_content_entry("creature", "flameling_scout").is_empty(), "clearing incompatible feat nodes makes the creature valid")
	creature_page.set_field_value("species", "flameling")
	creature_page.set_field_value("feat_nodes", ["ember_heart"])
	creature_page._on_new()
	var new_creature_id := creature_page.get_selected_id()
	_check(new_creature_id == "creature" and not pack.validate_content_entry("creature", new_creature_id).is_empty(), "new creature requires species and AI profile")
	creature_page.set_field_value("species", "flameling")
	creature_page.set_field_value("ai_profile", "wild_instinct")
	_check(pack.validate_content_entry("creature", new_creature_id).is_empty(), "new creature validates once species and AI are chosen")
	creature_page._on_delete()
	_check(creature_page.get_selected_id() == "flameling_ace" and pack.get_content_defs("creature").size() == 10, "deleting the new creature restores the seeded count")

	# ------------------------------------------------------------------
	# 5. AI profile page: ability-rule list editor + CRUD.
	# ------------------------------------------------------------------
	editor.open_page("ai_profiles")
	await process_frame
	var ai_page: VayloraFormPage = editor.get_page("ai_profiles")
	ai_page.select_entry("controller")
	var ai_root: VBoxContainer = ai_page._field_nodes["ability_rules"]["custom"]["root"]
	_check(ai_root.get_child_count() == 5, "AI ability rules render 4 cards + add button")
	_find_button(ai_root, "AddList_ability_rules").pressed.emit()
	_check((pack.get_content_def("ai_profile", "controller")["ability_rules"] as Array).size() == 5, "add rule appends a default rule")
	_check(not pack.validate_content_entry("ai_profile", "controller").is_empty(), "new rule without ability is flagged")
	var rules_root: VBoxContainer = ai_page._field_nodes["ability_rules"]["custom"]["root"]
	var new_rule_card: Node = rules_root.get_child(4)
	var ability_option := _first_option_button(new_rule_card)
	_check(ability_option != null and _select_option(ability_option, "strike"), "rule ability dropdown selects strike")
	_check(pack.validate_content_entry("ai_profile", "controller").is_empty(), "selecting an ability makes the new rule valid")
	rules_root = ai_page._field_nodes["ability_rules"]["custom"]["root"]
	_find_button(rules_root, "MoveDownList_ability_rules_0").pressed.emit()
	_check(str(pack.get_content_def("ai_profile", "controller")["ability_rules"][1].get("ability", "")) == "time_snare", "move down reorders AI ability rules")
	_find_button(ai_page._field_nodes["ability_rules"]["custom"]["root"], "MoveUpList_ability_rules_1").pressed.emit()
	_check(str(pack.get_content_def("ai_profile", "controller")["ability_rules"][0].get("ability", "")) == "time_snare", "move up restores AI ability rule order")
	_find_button(ai_page._field_nodes["ability_rules"]["custom"]["root"], "RemoveList_ability_rules_4").pressed.emit()
	_check((pack.get_content_def("ai_profile", "controller")["ability_rules"] as Array).size() == 4 and pack.validate_content_entry("ai_profile", "controller").is_empty(), "removing the new rule restores the AI profile")
	ai_page._on_new()
	_check(ai_page.get_selected_id() == "ai" and pack.validate_content_entry("ai_profile", "ai").is_empty(), "new AI profile defaults to a valid aggressive profile")
	ai_page._on_delete()
	_check(pack.get_content_defs("ai_profile").size() == 4, "deleting the new AI profile restores the seeded count")

	# ------------------------------------------------------------------
	# 6. Arena page: prefab picker + validation.
	# ------------------------------------------------------------------
	editor.open_page("arenas")
	await process_frame
	var arena_page: VayloraFormPage = editor.get_page("arenas")
	var arena_town_ref := arena_page._field_nodes["town"]["node"] as OptionButton
	var arena_biome_ref := arena_page._field_nodes["biome"]["node"] as OptionButton
	var arena_champion_ref := arena_page._field_nodes["champion"]["node"] as OptionButton
	_check(_option_label_for(arena_town_ref, "hearthvale") == "Braiseval (hearthvale)" and _option_label_for(arena_biome_ref, "verdant_meadow") == "Prairies de Verdant (verdant_meadow)" and _option_label_for(arena_champion_ref, "champion_ignis") == "Champion Ignis (champion_ignis)", "arena references display resolved names for town, biome and champion")
	arena_page.select_entry("arena_ember_hall")
	var prefab_option := _find_control(arena_page, "PrefabOption_interior_prefab") as OptionButton
	_check(prefab_option != null and prefab_option.item_count == PrefabStore.list_prefabs(VayloraDefs.prefab_dir).size() + 1, "arena prefab picker lists all Studio prefabs")
	_check(VoxelCreatorUi.option_value(prefab_option) == "arena_ember_hall_interior", "arena prefab picker selects the seeded interior prefab")
	_check(arena_page._form_layout and arena_page._preview_host == null, "arena page uses the form layout without a prefab map preview")
	var refresh_prefab := _find_button(arena_page, "RefreshPrefab_interior_prefab")
	_check(refresh_prefab != null, "arena prefab picker has a refresh button")
	var create_prefab := _find_button(arena_page, "CreatePrefab_interior_prefab")
	_check(create_prefab != null, "arena interior prefab picker offers direct Studio prefab creation")
	if create_prefab != null:
		create_prefab.pressed.emit()
		await process_frame
		var created_doc_id := ""
		for doc in studio.get_open_documents():
			if str(doc.get("kind", "")) == "prefab":
				created_doc_id = str(doc.get("id", ""))
		_check(created_doc_id != "" and arena_page.get_selected_id() == "arena_ember_hall", "prefab create button opens a new Studio prefab document")
		if created_doc_id != "":
			studio.close_document(created_doc_id)
			await process_frame
		studio.open_studio()
		await process_frame
		editor = studio.get_pack_editor()
		arena_page = editor.get_page("arenas")
		arena_page.select_entry("arena_ember_hall")
	if refresh_prefab != null:
		refresh_prefab.pressed.emit()
		prefab_option = _find_control(arena_page, "PrefabOption_interior_prefab") as OptionButton
		_check(VoxelCreatorUi.option_value(prefab_option) == "arena_ember_hall_interior", "refresh keeps the selected prefab")
	_check(arena_page.set_field_value("interior_prefab", "missing_prefab") and _has_error_in(pack.validate_content_entry("arena", "arena_ember_hall"), "Prefab intérieur introuvable : missing_prefab"), "missing prefab reference is reported by validation")
	prefab_option = _find_control(arena_page, "PrefabOption_interior_prefab") as OptionButton
	_check(VoxelCreatorUi.option_value(prefab_option) == "missing_prefab", "stale prefab reference stays visible in the picker")
	arena_page.set_field_value("interior_prefab", "arena_ember_hall_interior")
	_check(pack.validate_content_entry("arena", "arena_ember_hall").is_empty(), "selecting an existing prefab restores arena validity")
	arena_page._on_new()
	var new_arena_id := arena_page.get_selected_id()
	_check(new_arena_id == "arena" and pack.validate_content_entry("arena", new_arena_id).has("Prefab intérieur obligatoire."), "new arena requires an interior prefab")
	arena_page.set_field_value("interior_prefab", "arena_ember_hall_interior")
	_check(pack.validate_content_entry("arena", new_arena_id).is_empty(), "new arena validates with an interior prefab")
	arena_page._on_delete()
	_check(pack.get_content_defs("arena").size() == 1 and arena_page.get_selected_id() == "arena_ember_hall", "deleting the new arena restores the seeded arena")

	# ------------------------------------------------------------------
	# 7. Town page: services, prefab picker and connection list.
	# ------------------------------------------------------------------
	pack.set_content_def("town", "harbor_test", {
		"name_key": "content.town.harbor_test.name", "biome": "", "arena": "", "prefab": "", "spawn_marker": "spawn",
		"heal": true, "reserve": true, "connections": [], "theme_color": [0.4, 0.6, 0.9, 1], "music": "", "order_index": 2,
	})
	editor.open_page("towns")
	await process_frame
	var town_page: VayloraFormPage = editor.get_page("towns")
	town_page.refresh()
	town_page.select_entry("hearthvale")
	var town_prefab_option := _find_control(town_page, "PrefabOption_prefab") as OptionButton
	_check(town_prefab_option != null and VoxelCreatorUi.option_value(town_prefab_option) == "town_hearthvale_square", "town prefab picker selects the town prefab")
	_check(town_page._form_layout and town_page._preview_host == null, "town page uses the form layout without a prefab map preview")
	var conn_root: VBoxContainer = town_page._field_nodes["connections"]["custom"]["root"]
	_find_button(conn_root, "AddRef_connections").pressed.emit()
	_check(pack.get_content_def("town", "hearthvale")["connections"] == ["harbor_test"] and pack.validate_content_entry("town", "hearthvale").is_empty(), "connection picker adds an available town and validates")
	_find_button(town_page._field_nodes["connections"]["custom"]["root"], "RemoveRef_connections_0").pressed.emit()
	_check((pack.get_content_def("town", "hearthvale")["connections"] as Array).is_empty(), "connection remove button removes the reference")
	town_page._on_new()
	_check(town_page.get_selected_id() == "town" and pack.validate_content_entry("town", "town").is_empty(), "new town defaults to a valid town")
	town_page._on_delete()
	pack.delete_content("town", "harbor_test")
	_check(pack.get_content_defs("town").size() == 1 and pack.validate().is_empty(), "removing the test town restores a clean pack")

	# ------------------------------------------------------------------
	# 8. Biome page: sub-biomes + nested wild encounter tables.
	# ------------------------------------------------------------------
	editor.open_page("biomes")
	await process_frame
	var biome_page: VayloraFormPage = editor.get_page("biomes")
	biome_page.select_entry("verdant_meadow")
	_check(biome_page._field_nodes.has("strata") and biome_page._field_nodes["strata"]["type"] == "list" and biome_page._field_nodes.has("perlin_layers") and biome_page._field_nodes["perlin_layers"]["type"] == "list" and biome_page._field_nodes.has("height_step") and biome_page._field_nodes.has("base_height") and biome_page._field_nodes.has("height_levels"), "biome page exposes geological strata, Perlin layers and height tier fields")
	_check(biome_page._field_nodes["stairs_voxels"]["type"] == "content_ref_list" and biome_page._field_nodes["slope_voxels"]["type"] == "content_ref_list" and biome_page._field_nodes.has("road_blocks") and biome_page._field_nodes.has("road_width"), "biome page exposes stairs/slopes voxel lists and road block settings")
	var biome_sampling: Dictionary = pack.build_content("biome", "verdant_meadow")
	var sampled_grid := VayloraContent.sample_biome_level_grid(biome_sampling, 56, 22, 4.0, 0.0, 0.0, 1337)
	_check(biome_page._form_layout and biome_page._preview_host == null and sampled_grid.size() == 22 and VayloraContent.biome_level_heights(biome_sampling) == [8, 13, 18, 23], "biome page uses the form layout and height sampling still exposes 5-voxel tiers")
	var strata_root: VBoxContainer = biome_page._field_nodes["strata"]["custom"]["root"]
	_check(strata_root.get_child_count() == 4, "biome renders 3 strata cards + add button")
	var strata_title := strata_root.get_child(0).get_child(0).get_child(0).get_child(0) as Label
	var road_title := biome_page._field_nodes["road_blocks"]["custom"]["root"].get_child(0).get_child(0).get_child(0).get_child(0) as Label
	_check(strata_title != null and strata_title.text == "Strate 1 — Humus" and road_title != null and road_title.text == "Bloc de route 1 — Planches", "list card headers resolve translation keys and content reference names instead of raw keys")
	_find_button(strata_root, "AddList_strata").pressed.emit()
	var added_strata_key := str((pack.get_content_def("biome", "verdant_meadow")["strata"][3] as Dictionary).get("name_key", ""))
	_check(added_strata_key == "content.biome.verdant_meadow.stratum.3.name" and pack.translations.has_key(added_strata_key), "adding a stratum auto-generates its indexed translation key")
	_check((pack.get_content_def("biome", "verdant_meadow")["strata"] as Array).size() == 4 and not pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "adding a stratum without a voxel is flagged")
	_find_button(biome_page._field_nodes["strata"]["custom"]["root"], "RemoveList_strata_3").pressed.emit()
	_check((pack.get_content_def("biome", "verdant_meadow")["strata"] as Array).size() == 3 and pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "removing the extra stratum restores validity")
	_check(biome_page.set_field_value("height_step", 0) and not pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "invalid height step is rejected")
	biome_page.set_field_value("height_step", 5)
	var biome_root: VBoxContainer = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	_check(biome_root.get_child_count() == 3, "biome renders 2 sub-biome cards + add button")
	var sub_biome_title := biome_root.get_child(0).get_child(0).get_child(0).get_child(0) as Label
	_check(sub_biome_title != null and sub_biome_title.text == "Sous-biome 1 — Prairies communes", "sub-biome card header resolves its translation key name")
	_find_button(biome_root, "AddList_sub_biomes").pressed.emit()
	var verdant := pack.get_content_def("biome", "verdant_meadow")
	_check((verdant.get("sub_biomes", []) as Array).size() == 3, "add sub-biome appends a default sub-biome")
	var added_sub_key := str((verdant["sub_biomes"][2] as Dictionary).get("name_key", ""))
	var added_sub_desc_key := str((verdant["sub_biomes"][2] as Dictionary).get("description_key", ""))
	_check(added_sub_key == "content.biome.verdant_meadow.sub_biome.sub_biome.name" and added_sub_desc_key == "content.biome.verdant_meadow.sub_biome.sub_biome.description" and pack.translations.has_key(added_sub_key) and pack.translations.has_key(added_sub_desc_key), "adding a sub-biome auto-generates its name and description translation keys")
	_check(not pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "sub-biome without wild encounters is flagged")
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	var new_sub_card: Node = biome_root.get_child(2)
	var nested_wild_add := _find_button(new_sub_card, "NestedAddList_wild_encounters")
	_check(nested_wild_add != null, "sub-biome embeds a nested wild encounters list editor")
	nested_wild_add.pressed.emit()
	verdant = pack.get_content_def("biome", "verdant_meadow")
	_check((verdant["sub_biomes"][2].get("wild_encounters", []) as Array).size() == 1, "nested add wild encounter appends an entry")
	_check(not pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "wild encounter without encounter reference is flagged")
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	new_sub_card = biome_root.get_child(2)
	var nested_wild_root := _find_button(new_sub_card, "NestedAddList_wild_encounters").get_parent()
	var nested_wild_card: Node = nested_wild_root.get_child(0)
	var encounter_option := _first_option_button(nested_wild_card)
	_check(encounter_option != null and _select_option(encounter_option, "wild_flameling"), "wild encounter dropdown selects a wild encounter")
	_check(pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "new sub-biome with a valid wild encounter validates")
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	new_sub_card = biome_root.get_child(2)
	nested_wild_root = _find_button(new_sub_card, "NestedAddList_wild_encounters").get_parent()
	nested_wild_card = nested_wild_root.get_child(0)
	encounter_option = _first_option_button(nested_wild_card)
	_select_option(encounter_option, "trainer_lyra")
	_check(_has_error_in(pack.validate_content_entry("biome", "verdant_meadow"), "n'est pas de type sauvage"), "sub-biome wild table rejects non-wild encounters")
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	new_sub_card = biome_root.get_child(2)
	nested_wild_root = _find_button(new_sub_card, "NestedAddList_wild_encounters").get_parent()
	nested_wild_card = nested_wild_root.get_child(0)
	_select_option(_first_option_button(nested_wild_card), "wild_flameling")
	_check(pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "switching back to a wild encounter clears the error")
	# Sub-biome prefabs and wild-bush prefabs.
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	new_sub_card = biome_root.get_child(2)
	var nested_prefab_add := _find_button(new_sub_card, "NestedAddList_prefabs")
	_check(nested_prefab_add != null, "sub-biome embeds a nested prefab list editor")
	nested_prefab_add.pressed.emit()
	verdant = pack.get_content_def("biome", "verdant_meadow")
	_check((verdant["sub_biomes"][2].get("prefabs", []) as Array).size() == 1 and not pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "new sub-biome prefab entry requires an existing prefab")
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	new_sub_card = biome_root.get_child(2)
	var prefabs_root := _find_button(new_sub_card, "NestedAddList_prefabs").get_parent()
	var prefab_card: Node = prefabs_root.get_child(0)
	var biome_prefab_option := _first_option_button(prefab_card)
	_check(biome_prefab_option != null and _select_option(biome_prefab_option, "wild_bush_thicket"), "sub-biome prefab dropdown selects a Studio prefab")
	_check(pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "sub-biome with a non-bush prefab validates")
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	new_sub_card = biome_root.get_child(2)
	prefabs_root = _find_button(new_sub_card, "NestedAddList_prefabs").get_parent()
	prefab_card = prefabs_root.get_child(0)
	var bush_checkbox := _first_checkbox(prefab_card)
	_check(bush_checkbox != null, "prefab entry exposes the wild-bush checkbox")
	if bush_checkbox != null:
		bush_checkbox.button_pressed = true
		bush_checkbox.toggled.emit(true)
	verdant = pack.get_content_def("biome", "verdant_meadow")
	_check(bool(verdant["sub_biomes"][2]["prefabs"][0].get("has_wild_bushes", false)) and _has_error_in(pack.validate_content_entry("biome", "verdant_meadow"), "combat sauvage de buisson"), "wild bush prefab requires at least one wild bush encounter")
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	new_sub_card = biome_root.get_child(2)
	prefabs_root = _find_button(new_sub_card, "NestedAddList_prefabs").get_parent()
	prefab_card = prefabs_root.get_child(0)
	var nested_bush_add := _find_button(prefab_card, "NestedAddList_bush_wild_encounters")
	_check(nested_bush_add != null, "wild bush prefab exposes the bush encounter list")
	nested_bush_add.pressed.emit()
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	new_sub_card = biome_root.get_child(2)
	prefabs_root = _find_button(new_sub_card, "NestedAddList_prefabs").get_parent()
	prefab_card = prefabs_root.get_child(0)
	var bush_root := _find_button(prefab_card, "NestedAddList_bush_wild_encounters").get_parent()
	var bush_entry_card: Node = bush_root.get_child(0)
	var bush_encounter_option := _first_option_button(bush_entry_card)
	_check(bush_encounter_option != null and _select_option(bush_encounter_option, "wild_flameling"), "bush encounter dropdown selects a wild encounter")
	_check(pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "sub-biome with a wild bush prefab and encounter validates")
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	new_sub_card = biome_root.get_child(2)
	prefabs_root = _find_button(new_sub_card, "NestedAddList_prefabs").get_parent()
	prefab_card = prefabs_root.get_child(0)
	bush_root = _find_button(prefab_card, "NestedAddList_bush_wild_encounters").get_parent()
	bush_entry_card = bush_root.get_child(0)
	_select_option(_first_option_button(bush_entry_card), "trainer_lyra")
	_check(_has_error_in(pack.validate_content_entry("biome", "verdant_meadow"), "n'est pas de type sauvage"), "bush encounter table rejects non-wild encounters")
	biome_root = biome_page._field_nodes["sub_biomes"]["custom"]["root"]
	new_sub_card = biome_root.get_child(2)
	prefabs_root = _find_button(new_sub_card, "NestedAddList_prefabs").get_parent()
	prefab_card = prefabs_root.get_child(0)
	bush_root = _find_button(prefab_card, "NestedAddList_bush_wild_encounters").get_parent()
	bush_entry_card = bush_root.get_child(0)
	_select_option(_first_option_button(bush_entry_card), "wild_flameling")
	_check(pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "switching bush encounter back to wild restores validity")
	_find_button(biome_page._field_nodes["sub_biomes"]["custom"]["root"], "RemoveList_sub_biomes_2").pressed.emit()
	_check((pack.get_content_def("biome", "verdant_meadow").get("sub_biomes", []) as Array).size() == 2 and pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "removing the test sub-biome restores the biome")
	_check(biome_page.set_field_value("surface_voxel", "missing_voxel") and not pack.validate_content_entry("biome", "verdant_meadow").is_empty(), "biome surface voxel reference is validated")
	biome_page.set_field_value("surface_voxel", "grass")
	biome_page._on_new()
	_check(biome_page.get_selected_id() == "biome" and not pack.validate_content_entry("biome", "biome").is_empty(), "new biome starts with a sub-biome that still needs a wild encounter")
	biome_page._on_delete()
	_check(pack.get_content_defs("biome").size() == 2 and pack.validate().is_empty(), "deleting the new biome restores the seeded biomes")

	# ------------------------------------------------------------------
	# 9. Region page: reference lists + CRUD.
	# ------------------------------------------------------------------
	editor.open_page("regions")
	await process_frame
	var region_page: VayloraFormPage = editor.get_page("regions")
	region_page.select_entry("vaylora_heartlands")
	_check(region_page._field_nodes["biomes"]["type"] == "content_ref_list" and region_page._field_nodes["towns"]["type"] == "content_ref_list", "region page uses reference list fields")
	_find_button(region_page._field_nodes["biomes"]["custom"]["root"], "RemoveRef_biomes_1").pressed.emit()
	_check(pack.get_content_def("region", "vaylora_heartlands")["biomes"] == ["verdant_meadow"] and pack.validate_content_entry("region", "vaylora_heartlands").is_empty(), "removing an optional biome reference keeps the region valid")
	_find_button(region_page._field_nodes["biomes"]["custom"]["root"], "AddRef_biomes").pressed.emit()
	_check((pack.get_content_def("region", "vaylora_heartlands")["biomes"] as Array).size() == 2 and pack.validate_content_entry("region", "vaylora_heartlands").is_empty(), "adding the available biome restores the region")
	region_page._on_new()
	var new_region_id := region_page.get_selected_id()
	_check(new_region_id == "region" and not pack.validate_content_entry("region", new_region_id).is_empty(), "new region requires a start town and at least one town")
	region_page.set_field_value("start_town", "hearthvale")
	_check(not pack.validate_content_entry("region", new_region_id).is_empty(), "region still requires listing the start town")
	_find_button(region_page._field_nodes["towns"]["custom"]["root"], "AddRef_towns").pressed.emit()
	_check(pack.validate_content_entry("region", new_region_id).is_empty(), "region validates once the start town is in its town list")
	region_page._on_delete()
	_check(pack.get_content_defs("region").size() == 1, "deleting the new region restores the seeded count")

	# ------------------------------------------------------------------
	# 9b. Built-in framework pages resolve locale names and auto-key new entries.
	# ------------------------------------------------------------------
	editor.open_page("voxel")
	await process_frame
	var voxel_page = editor.get_page("voxel")
	var voxel_menu: PopupMenu = voxel_page._document_bar.open_button.get_popup()
	voxel_page._document_bar._populate(voxel_menu)
	var voxel_menu_labels: Array = []
	for index in voxel_menu.item_count:
		voxel_menu_labels.append(voxel_menu.get_item_text(index))
	var voxel_menu_ok := false
	var voxel_menu_raw := false
	for label_variant in voxel_menu_labels:
		if str(label_variant).ends_with("Pierre"):
			voxel_menu_ok = true
		if str(label_variant).contains("content.voxel"):
			voxel_menu_raw = true
	_check(voxel_menu_ok and not voxel_menu_raw, "built-in Ouvrir menu resolves voxel translation keys to display names")
	voxel_page._select("stone", true)
	var shape_select := voxel_page._shape_select as OptionButton
	var material_select := voxel_page._material_select as OptionButton
	_check(_option_label_for(shape_select, "cube") == "Cube" and _option_label_for(material_select, "starter") == "Starter Atlas", "built-in voxel shape and material selectors resolve translation keys")
	var voxel_count_before := pack.voxel_defs.size()
	voxel_page._on_new()
	var new_voxel_id: String = str(voxel_page._selected_id)
	var new_voxel_name := str((pack.voxel_defs[new_voxel_id] as Dictionary).get("name", ""))
	_check(new_voxel_name == "content.voxel.%s.name" % new_voxel_id and pack.translations.has_key(new_voxel_name), "new built-in voxel stores an auto-generated translation key")
	voxel_page._on_duplicate()
	var dup_voxel_id: String = str(voxel_page._selected_id)
	var dup_voxel_name := str((pack.voxel_defs[dup_voxel_id] as Dictionary).get("name", ""))
	_check(dup_voxel_name == "content.voxel.%s.name" % dup_voxel_id and dup_voxel_name != new_voxel_name and pack.translations.has_key(dup_voxel_name), "duplicated built-in voxel gets its own translation key")
	voxel_page._on_delete()
	voxel_page._select(new_voxel_id, true)
	voxel_page._on_delete()
	_check(pack.voxel_defs.size() == voxel_count_before, "deleting the test built-in voxels restores the pack")
	editor.open_page("entities")
	await process_frame
	var entity_page = editor.get_page("entities")
	entity_page.select_entry("flameling_visual")
	await process_frame
	var entity_preview = entity_page._preview_host.get_child(0) if entity_page._preview_host.get_child_count() > 0 else null
	_check(entity_preview is VoxelVisualPreview and (entity_preview as VoxelVisualPreview).info_label.text.contains("Flamillon (visuel)") and (entity_preview as VoxelVisualPreview).info_label.text.contains("Golem de pierre") and not (entity_preview as VoxelVisualPreview).info_label.text.contains("content."), "visual entity preview resolves entity and model translation keys")
	var entity_model_select := entity_page._field_nodes["model"]["node"] as OptionButton
	_check(_option_label_for(entity_model_select, "golem") == "Golem de pierre (golem)" and str(entity_page._field_nodes["description"]["field"].get("label", "")) == "Clé de description", "entity model reference displays the resolved model name and the description field is labelled as a key")
	var entity_count_before := pack.get_content_defs("entity").size()
	entity_page._on_new()
	var new_entity_id: String = entity_page.get_selected_id()
	var new_entity_def: Dictionary = pack.get_content_def("entity", new_entity_id)
	_check(new_entity_id != "" and str(new_entity_def.get("name", "")) == "content.entity.%s.name" % new_entity_id and str(new_entity_def.get("description", "")) == "content.entity.%s.description" % new_entity_id and pack.translations.has_key(str(new_entity_def.get("name", ""))) and pack.translations.has_key(str(new_entity_def.get("description", ""))), "new visual entity auto-generates its name and description translation keys")
	entity_page._on_delete()
	_check(pack.get_content_defs("entity").size() == entity_count_before and pack.validate().is_empty(), "deleting the test entity restores the visual entity catalogue")

	# ------------------------------------------------------------------
	# 10. Save from creator + studio lifecycle.
	# ------------------------------------------------------------------
	_check(editor.save_pack(), "VoxelCreator.save_pack succeeds from a Vaylora page")
	_check(FileAccess.file_exists(pack_dir.path_join("species/flameling.json")) and FileAccess.file_exists(pack_dir.path_join("encounters/champion_ignis.json")) and FileAccess.file_exists(pack_dir.path_join("biomes/verdant_meadow.json")) and FileAccess.file_exists(pack_dir.path_join("regions/vaylora_heartlands.json")), "saving persists every Vaylora custom folder")
	_check(pack.validate().is_empty() and not editor.dirty, "pack validates and creator is clean after save")
	studio.close_studio()
	await process_frame
	_check(not studio.is_open(), "studio closes cleanly")
	studio.queue_free()
	for _frame in 3:
		await process_frame

	_remove_tree(pack_dir)
	_remove_tree(prefab_dir)
	print("[creator] RESULT passed=%d failed=%d" % [_passed, _failed])
	print("[creator] %s" % ("PASS" if _failed == 0 else "FAIL"))
	quit(0 if _failed == 0 else 1)


func _has_error_in(errors: Array, needle: String) -> bool:
	for error in errors:
		if str(error).contains(needle):
			return true
	return false
