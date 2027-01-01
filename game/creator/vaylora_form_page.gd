class_name VayloraFormPage
extends VoxelCreatorSchemaPage
## Vaylora creator page: extends the generic declarative schema page with nested list
## editors used by Vaylora content (Feat Board nodes, capture conditions, AI ability rules,
## sub-biomes + wild tables, reference lists and the 9-team encounter composer).
## Standard field types are delegated to VoxelCreatorSchemaPage unchanged.

const D = preload("res://game/content/vaylora_defs.gd")

const CUSTOM_FIELD_TYPES := ["content_ref_list", "string_list", "list", "team_picker", "prefab_ref", "feat_board"]

var _feat_selected_node_id := ""
var _active_feat_graph = null


func prepare_pack(p_pack: VoxelContentPack) -> void:
	VayloraContent.ensure_types(p_pack)
	super.prepare_pack(p_pack)


# ---------------------------------------------------------------------------
# Defaults / write / coerce overrides
# ---------------------------------------------------------------------------

func _default_for_field(field: Dictionary) -> Variant:
	var field_type := str(field.get("type", "string"))
	match field_type:
		"content_ref_list", "string_list":
			var raw = field.get("default", [])
			return (raw as Array).duplicate(true) if raw is Array else []
		"list", "feat_board":
			var raw_list = field.get("default", [])
			return (raw_list as Array).duplicate(true) if raw_list is Array else []
		"team_picker":
			return _normalize_team_state(field.get("default", []), field)
		"prefab_ref":
			return str(field.get("default", ""))
	return super._default_for_field(field)


func _build_field_control(key: String, field: Dictionary, entry: Dictionary) -> Control:
	var field_type := str(field.get("type", "string"))
	match field_type:
		"content_ref_list", "string_list", "list", "team_picker", "feat_board":
			var root := Ui.vbox(6)
			root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			entry["custom"] = {
				"type": field_type,
				"root": root,
				"state": _default_for_field(field),
			}
			return root
		"prefab_ref":
			var prefab_row := Ui.hbox(4)
			prefab_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var prefab_option := OptionButton.new()
			prefab_option.focus_mode = Control.FOCUS_NONE
			prefab_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			prefab_option.name = "PrefabOption_%s" % key
			prefab_row.add_child(prefab_option)
			var refresh_button := Ui.button("", false, false, true)
			refresh_button.custom_minimum_size = Vector2(32, 30)
			refresh_button.name = "RefreshPrefab_%s" % key
			Icons.apply_icon(refresh_button, "open", "Actualiser la liste des prefabs", 16)
			prefab_row.add_child(refresh_button)
			var create_button: Button = null
			if bool(field.get("allow_create", false)):
				create_button = Ui.button("", false, false, true)
				create_button.custom_minimum_size = Vector2(32, 30)
				create_button.name = "CreatePrefab_%s" % key
				Icons.apply_icon(create_button, "new", "Créer ce prefab dans le Studio", 16)
				prefab_row.add_child(create_button)
			entry["custom"] = {
				"type": "prefab_ref",
				"root": prefab_row,
				"option": prefab_option,
				"refresh": refresh_button,
				"create": create_button,
			}
			prefab_option.item_selected.connect(func(_choice: int) -> void:
				_store_field_value(key, VoxelCreatorUi.option_value(prefab_option), false)
			)
			refresh_button.pressed.connect(func() -> void:
				var data := get_selected_data()
				_populate_prefab_option(entry, str(data.get(key, "")))
				refresh_preview()
			)
			if create_button != null:
				create_button.pressed.connect(func() -> void:
					var prefix := str(field.get("new_prefab_prefix", "prefab_"))
					var suffix := _selected_id if _selected_id != "" else "nouveau"
					var suggested := VoxelContentPack.slug(prefix + suffix, "prefab")
					if VayloraCreator.request_new_prefab(suggested):
						notify_changed("Prefab « %s » créé — construisez-le puis enregistrez-le, revenez ici et actualisez la liste." % suggested, true)
				)
			return prefab_row
	return super._build_field_control(key, field, entry)


func _write_control(entry: Dictionary, value: Variant) -> void:
	var field: Dictionary = entry.get("field", {})
	var field_type := str(field.get("type", "string"))
	if not CUSTOM_FIELD_TYPES.has(field_type):
		super._write_control(entry, value)
		return
	if not entry.has("custom"):
		return
	if field_type == "prefab_ref":
		_populate_prefab_option(entry, str(value) if value != null else "")
		return
	var state = value
	match field_type:
		"content_ref_list", "string_list":
			state = _normalize_string_array(value)
		"list", "feat_board":
			state = (value as Array).duplicate(true) if value is Array else []
		"team_picker":
			state = _normalize_team_state(value, field)
	entry["custom"]["state"] = state
	_rebuild_custom(entry)


func _set_control_enabled(entry: Dictionary, enabled: bool) -> void:
	var field: Dictionary = entry.get("field", {})
	var field_type := str(field.get("type", "string"))
	if not CUSTOM_FIELD_TYPES.has(field_type):
		super._set_control_enabled(entry, enabled)
		return
	if not entry.has("custom"):
		return
	var root: Control = entry["custom"].get("root")
	if root != null and not enabled:
		# Rebuilding controls already applies each widget's intentional disabled state
		# (add buttons at max items, up/down at bounds...). Only the no-selection state
		# needs to disable every control recursively.
		_set_enabled_recursive(root, false)


func _coerce_value(entry: Dictionary, value: Variant) -> Variant:
	var field: Dictionary = entry.get("field", {})
	var field_type := str(field.get("type", "string"))
	match field_type:
		"content_ref_list", "string_list":
			return _normalize_string_array(value)
		"list", "feat_board":
			return (value as Array).duplicate(true) if value is Array else []
		"team_picker":
			return _normalize_team_state(value, field)
		"prefab_ref":
			return str(value).strip_edges() if value != null else ""
	return super._coerce_value(entry, value)


# ---------------------------------------------------------------------------
# Custom field rebuild dispatcher
# ---------------------------------------------------------------------------

func _rebuild_custom(entry: Dictionary) -> void:
	var custom: Dictionary = entry.get("custom", {})
	if custom.is_empty():
		return
	var root: VBoxContainer = custom.get("root")
	if root == null:
		return
	Ui.clear(root)
	match str(custom.get("type", "")):
		"content_ref_list":
			_populate_content_ref_list(entry, root)
		"string_list":
			_populate_string_list(entry, root)
		"list":
			_populate_list_editor(entry, root)
		"team_picker":
			_populate_team_picker(entry, root)
		"feat_board":
			_populate_feat_board_editor(entry, root)


func _commit_custom(entry: Dictionary) -> void:
	var key := str((entry.get("field", {}) as Dictionary).get("key", ""))
	var custom: Dictionary = entry.get("custom", {})
	if custom.is_empty():
		return
	var state = custom.get("state")
	var snapshot = state.duplicate(true) if (state is Array or state is Dictionary) else state
	_store_field_value(key, snapshot, false)


func _normalize_string_array(value) -> Array:
	var result: Array = []
	if value is Array:
		for item in value:
			result.append(str(item).strip_edges())
	return result


func _normalize_team_state(value, field: Dictionary) -> Array:
	var count := maxi(1, int(field.get("count", D.TEAM_COUNT)))
	var source: Array = value if value is Array else []
	var result: Array = []
	for index in count:
		var creatures: Array = []
		if index < source.size() and source[index] is Dictionary:
			var raw_members = (source[index] as Dictionary).get("creatures", [])
			if raw_members is Array:
				for member in raw_members:
					creatures.append(str(member))
		result.append({"creatures": creatures})
	return result


# ---------------------------------------------------------------------------
# prefab_ref (lists Studio prefabs from VayloraDefs.prefab_dir)
# ---------------------------------------------------------------------------

func _populate_prefab_option(entry: Dictionary, current_value: String) -> void:
	var custom: Dictionary = entry.get("custom", {})
	var option: OptionButton = custom.get("option")
	if option == null:
		return
	_populate_prefab_choice_list(option, current_value)


func _populate_prefab_choice_list(option: OptionButton, current_value: String) -> void:
	option.clear()
	option.clip_text = true
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	option.add_item("(aucun)")
	option.set_item_metadata(0, "")
	var prefabs := PrefabStore.list_prefabs(D.prefab_dir)
	for prefab_variant in prefabs:
		if not (prefab_variant is Dictionary):
			continue
		var prefab: Dictionary = prefab_variant
		var prefab_id := str(prefab.get("id", ""))
		if prefab_id == "":
			continue
		var label := "%s (%s)" % [str(prefab.get("name", prefab_id)), prefab_id]
		option.add_item(label)
		option.set_item_tooltip(option.item_count - 1, "%d blocs · %d marqueurs" % [int(prefab.get("blocks", 0)), int(prefab.get("markers", 0))])
		option.set_item_metadata(option.item_count - 1, prefab_id)
	var wanted := current_value.strip_edges()
	VoxelCreatorUi.option_select(option, wanted)
	if wanted != "" and VoxelCreatorUi.option_value(option) != wanted:
		option.add_item("%s (introuvable)" % wanted)
		option.set_item_metadata(option.item_count - 1, wanted)
		VoxelCreatorUi.option_select(option, wanted)


# ---------------------------------------------------------------------------
# Feat Board graph field (embedded in species definitions)
# ---------------------------------------------------------------------------

func _default_feat_node(node_id: String, node_name: String, circle: int, kind: String, requires: Array = [], description: String = "") -> Dictionary:
	return {
		"id": node_id,
		"name": node_name,
		"circle": circle,
		"kind": kind,
		"description": description,
		"requires": requires.duplicate(),
		"ability": "",
		"stat": "hp",
		"modifier": 0.0,
		"evolution_species": "",
		"feat_conditions": [],
	}


func _feat_find_node(nodes: Array, node_id: String) -> Dictionary:
	for node_variant in nodes:
		if node_variant is Dictionary and str((node_variant as Dictionary).get("id", "")) == node_id:
			return node_variant
	return {}


func _feat_would_create_cycle(nodes: Array, child_id: String, parent_id: String) -> bool:
	# Adding child -> parent (child requires parent) cycles if parent already depends on child.
	var stack: Array = [parent_id]
	var visited: Dictionary = {}
	while not stack.is_empty():
		var current := str(stack.pop_back())
		if current == child_id:
			return true
		if current == "" or visited.has(current):
			continue
		visited[current] = true
		var node := _feat_find_node(nodes, current)
		if node.is_empty():
			continue
		var reqs = node.get("requires", [])
		if reqs is Array:
			for req_variant in reqs:
				stack.append(str(req_variant))
	return false


func _feat_node_children(nodes: Array, node_id: String) -> Array:
	var children: Array = []
	for node_variant in nodes:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		var reqs = node.get("requires", [])
		if reqs is Array and reqs.has(node_id):
			children.append(str(node.get("id", "")))
	return children


func _populate_feat_board_editor(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Array = entry["custom"]["state"]
	for index in state.size():
		if not (state[index] is Dictionary):
			state[index] = {}
	var wanted_ids: Array = []
	for node_variant in state:
		if node_variant is Dictionary:
			wanted_ids.append(str((node_variant as Dictionary).get("id", "")))
	if not wanted_ids.has(_feat_selected_node_id):
		_feat_selected_node_id = ""
		for node_variant in state:
			if node_variant is Dictionary and int((node_variant as Dictionary).get("circle", 0)) == 0:
				_feat_selected_node_id = str((node_variant as Dictionary).get("id", ""))
				break
		if _feat_selected_node_id == "" and not wanted_ids.is_empty():
			_feat_selected_node_id = str(wanted_ids[0])
	var summary_row := Ui.hbox(6)
	var count_label := Ui.label("%d feat(s)" % state.size(), "BoldLabel")
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_row.add_child(count_label)
	var add_button := Ui.button("", false, false, true)
	add_button.name = "FeatInspectorAddNode"
	add_button.custom_minimum_size = Vector2(32, 30)
	Icons.apply_icon(add_button, "new", "Ajouter un feat (relié au nœud sélectionné)", 16)
	add_button.pressed.connect(func() -> void: feat_add_node())
	summary_row.add_child(add_button)
	var delete_button := Ui.button("", false, true)
	delete_button.name = "FeatInspectorDeleteNode"
	delete_button.custom_minimum_size = Vector2(32, 30)
	Icons.apply_icon(delete_button, "delete", "Supprimer le feat sélectionné", 16)
	delete_button.disabled = state.size() <= 1 or _feat_selected_node_id == ""
	delete_button.pressed.connect(func() -> void: feat_remove_node(_feat_selected_node_id))
	summary_row.add_child(delete_button)
	root.add_child(summary_row)
	if state.is_empty():
		root.add_child(Ui.wrapped_muted("Aucun nœud de Feat Board : créez le nœud racine (cercle 0) puis ajoutez des feats reliés."))
		return
	var selector_row := Ui.hbox(4)
	root.add_child(selector_row)
	selector_row.add_child(Ui.muted("Nœud sélectionné"))
	var selector := OptionButton.new()
	selector.name = "FeatNodeSelector"
	selector.focus_mode = Control.FOCUS_NONE
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for node_variant in state:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		var node_id := str(node.get("id", ""))
		var node_name := str(node.get("name", node_id))
		selector.add_item("%s (%s) · cercle %d" % [node_name if node_name != "" else "(sans nom)", node_id if node_id != "" else "?", int(node.get("circle", 0))])
		selector.set_item_metadata(selector.item_count - 1, node_id)
	VoxelCreatorUi.option_select(selector, _feat_selected_node_id)
	selector.item_selected.connect(func(_index: int) -> void:
		select_feat_node(VoxelCreatorUi.option_value(selector))
	)
	selector_row.add_child(selector)
	var selected_node := _feat_find_node(state, _feat_selected_node_id)
	if selected_node.is_empty():
		return
	var item_fields: Array = field.get("item_fields", [])
	for field_variant in item_fields:
		if not (field_variant is Dictionary):
			continue
		var item_field: Dictionary = field_variant
		var field_key := str(item_field.get("key", ""))
		if field_key == "requires":
			_build_feat_requires_editor(root, selected_node, state, entry)
		else:
			_build_record_fields(root, [item_field], selected_node, func() -> void: _commit_custom(entry))
	root.add_child(Ui.wrapped_muted("Graphe : clic = sélectionner · glisser = déplacer · Maj+clic sur un autre nœud = ajouter/retirer un prérequis (le nœud sélectionné exige le nœud cliqué). Les liens sont stockés dans l'espèce (feat_nodes / requires)."))


func _build_feat_requires_editor(parent: VBoxContainer, node: Dictionary, nodes: Array, entry: Dictionary) -> void:
	var node_id := str(node.get("id", ""))
	if not (node.get("requires", []) is Array):
		node["requires"] = []
	var requires: Array = node.get("requires", [])
	var wrapper := Ui.vbox(3)
	parent.add_child(wrapper)
	wrapper.add_child(Ui.muted("Prérequis (liens du graphe)"))
	var rows := Ui.vbox(4)
	wrapper.add_child(rows)
	for index in requires.size():
		var parent_id := str(requires[index])
		var row := Ui.hbox(4)
		rows.add_child(row)
		var option := OptionButton.new()
		option.focus_mode = Control.FOCUS_NONE
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.name = "FeatRequireOption_%d" % index
		var current_valid := false
		for candidate_variant in nodes:
			if not (candidate_variant is Dictionary):
				continue
			var candidate: Dictionary = candidate_variant
			var candidate_id := str(candidate.get("id", ""))
			if candidate_id == node_id:
				continue
			if _feat_would_create_cycle(nodes, node_id, candidate_id) and candidate_id != parent_id:
				continue
			option.add_item("%s (%s)" % [str(candidate.get("name", candidate_id)), candidate_id])
			option.set_item_metadata(option.item_count - 1, candidate_id)
			if candidate_id == parent_id:
				current_valid = true
		if parent_id != "" and not current_valid:
			option.add_item("%s (introuvable)" % parent_id)
			option.set_item_metadata(option.item_count - 1, parent_id)
		VoxelCreatorUi.option_select(option, parent_id)
		var row_index := index
		option.item_selected.connect(func(_choice: int) -> void:
			var current_requires: Array = node.get("requires", []) if node.get("requires", []) is Array else []
			if row_index < current_requires.size():
				current_requires[row_index] = VoxelCreatorUi.option_value(option)
				node["requires"] = current_requires
				_commit_custom(entry)
				_rebuild_custom(entry)
		)
		row.add_child(option)
		var remove_button := Ui.button("", false, true)
		remove_button.custom_minimum_size = Vector2(30, 28)
		remove_button.name = "FeatRemoveRequire_%d" % index
		Icons.apply_icon(remove_button, "delete", "Retirer ce prérequis", 15)
		remove_button.pressed.connect(func() -> void:
			var current_requires: Array = node.get("requires", []) if node.get("requires", []) is Array else []
			if row_index < current_requires.size():
				current_requires.remove_at(row_index)
				node["requires"] = current_requires
				_commit_custom(entry)
				_rebuild_custom(entry)
		)
		row.add_child(remove_button)
	var candidates: Array = []
	for candidate_variant in nodes:
		if not (candidate_variant is Dictionary):
			continue
		var candidate: Dictionary = candidate_variant
		var candidate_id := str(candidate.get("id", ""))
		if candidate_id == "" or candidate_id == node_id or requires.has(candidate_id):
			continue
		if _feat_would_create_cycle(nodes, node_id, candidate_id):
			continue
		candidates.append(candidate_id)
	var add_button := Ui.button("Ajouter un prérequis", false, false, true)
	add_button.name = "FeatAddRequire"
	add_button.disabled = candidates.is_empty()
	add_button.pressed.connect(func() -> void:
		var current_requires: Array = node.get("requires", []) if node.get("requires", []) is Array else []
		for candidate_variant in nodes:
			if not (candidate_variant is Dictionary):
				continue
			var candidate_id := str((candidate_variant as Dictionary).get("id", ""))
			if candidate_id == "" or candidate_id == node_id or current_requires.has(candidate_id):
				continue
			if _feat_would_create_cycle(nodes, node_id, candidate_id):
				continue
			current_requires.append(candidate_id)
			node["requires"] = current_requires
			_commit_custom(entry)
			_rebuild_custom(entry)
			return
	)
	wrapper.add_child(add_button)
	var children := _feat_node_children(nodes, node_id)
	if not children.is_empty():
		var names: Array = []
		for child_id in children:
			var child := _feat_find_node(nodes, str(child_id))
			names.append(str(child.get("name", child_id)))
		wrapper.add_child(Ui.wrapped_muted("Débloque : %s" % ", ".join(PackedStringArray(names))))


func register_feat_graph(graph) -> void:
	_active_feat_graph = graph
	if graph != null and is_instance_valid(graph) and graph.has_method("set_selected_node"):
		graph.set_selected_node(_feat_selected_node_id)


func get_selected_feat_node_id() -> String:
	return _feat_selected_node_id


func _feat_nodes_from_record() -> Array:
	var record := get_selected_data()
	if record.is_empty():
		return []
	var nodes = record.get("feat_nodes", [])
	return nodes if nodes is Array else []


func select_feat_node(node_id: String) -> bool:
	var nodes := _feat_nodes_from_record()
	var found := false
	for node_variant in nodes:
		if node_variant is Dictionary and str((node_variant as Dictionary).get("id", "")) == node_id:
			found = true
			break
	if not found:
		return false
	_feat_selected_node_id = node_id
	var entry: Dictionary = _field_nodes.get("feat_nodes", {})
	if not entry.is_empty() and entry.has("custom"):
		_rebuild_custom(entry)
		if _right_panel != null and _right_panel.get_child_count() > 0:
			var inspector_scroll = _right_panel.get_child(0)
			if inspector_scroll is ScrollContainer and entry.has("wrapper"):
				(inspector_scroll as ScrollContainer).scroll_vertical = maxi(0, int((entry["wrapper"] as Control).position.y) - 8)
	if _active_feat_graph != null and is_instance_valid(_active_feat_graph) and _active_feat_graph.has_method("set_selected_node"):
		_active_feat_graph.set_selected_node(node_id)
	return true


func feat_add_node(parent_id: String = "") -> String:
	if pack == null or _selected_id == "" or content_type != "species":
		return ""
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	var parent_node: Dictionary = {}
	if parent_id != "":
		parent_node = _feat_find_node(nodes, parent_id)
	if parent_node.is_empty() and _feat_selected_node_id != "":
		parent_node = _feat_find_node(nodes, _feat_selected_node_id)
	if parent_node.is_empty():
		for node_variant in nodes:
			if node_variant is Dictionary and int((node_variant as Dictionary).get("circle", 0)) == 0:
				parent_node = node_variant
				break
	if parent_node.is_empty() and not nodes.is_empty() and nodes[0] is Dictionary:
		parent_node = nodes[0]
	var new_node: Dictionary
	if nodes.is_empty():
		new_node = _default_feat_node("root", "Forme de base", 0, "ability", [], "Forme de base et attaque de base.")
	else:
		var used_ids: Dictionary = {}
		for node_variant in nodes:
			if node_variant is Dictionary:
				used_ids[str((node_variant as Dictionary).get("id", ""))] = true
		var suffix := 1
		while used_ids.has("feat_%d" % suffix):
			suffix += 1
		var new_id := "feat_%d" % suffix
		var parent_value := str(parent_node.get("id", ""))
		var parent_circle := int(parent_node.get("circle", 0))
		new_node = _default_feat_node(new_id, "Nouveau feat", clampi(parent_circle + 1, 1, 8), "stat", [parent_value] if parent_value != "" else [])
		new_node["stat"] = "hp"
		new_node["modifier"] = 5.0
		new_node["feat_conditions"] = [{"event": "damage_dealt", "count": 10, "scope": "cumulative", "target": "any", "optional": false}]
	nodes.append(new_node)
	var new_node_id := str(new_node.get("id", ""))
	_feat_selected_node_id = new_node_id
	set_field_value("feat_nodes", nodes)
	return new_node_id


func feat_remove_node(node_id: String) -> bool:
	if pack == null or _selected_id == "" or content_type != "species":
		return false
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	if nodes.size() <= 1:
		return false
	var removed_index := -1
	for index in nodes.size():
		if nodes[index] is Dictionary and str((nodes[index] as Dictionary).get("id", "")) == node_id:
			removed_index = index
			break
	if removed_index < 0:
		return false
	nodes.remove_at(removed_index)
	for node_variant in nodes:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		var reqs = node.get("requires", [])
		if reqs is Array and reqs.has(node_id):
			var filtered: Array = []
			for req in reqs:
				if str(req) != node_id:
					filtered.append(req)
			node["requires"] = filtered
	_feat_selected_node_id = ""
	for node_variant in nodes:
		if node_variant is Dictionary and int((node_variant as Dictionary).get("circle", 0)) == 0:
			_feat_selected_node_id = str((node_variant as Dictionary).get("id", ""))
			break
	if _feat_selected_node_id == "" and nodes[0] is Dictionary:
		_feat_selected_node_id = str((nodes[0] as Dictionary).get("id", ""))
	set_field_value("feat_nodes", nodes)
	return true


func feat_link_nodes(child_id: String, parent_id: String) -> bool:
	if pack == null or _selected_id == "" or content_type != "species":
		return false
	if child_id == "" or parent_id == "" or child_id == parent_id:
		return false
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	var child := _feat_find_node(nodes, child_id)
	if child.is_empty() or _feat_find_node(nodes, parent_id).is_empty():
		return false
	if not (child.get("requires", []) is Array):
		child["requires"] = []
	var requires: Array = child.get("requires", [])
	if requires.has(parent_id):
		return false
	if _feat_would_create_cycle(nodes, child_id, parent_id):
		notify_changed("Lien refusé : cycle dans le Feat Board.", false)
		return false
	requires.append(parent_id)
	child["requires"] = requires
	_feat_selected_node_id = child_id
	set_field_value("feat_nodes", nodes)
	return true


func feat_unlink_nodes(child_id: String, parent_id: String) -> bool:
	if pack == null or _selected_id == "" or content_type != "species":
		return false
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	var child := _feat_find_node(nodes, child_id)
	if child.is_empty() or not (child.get("requires", []) is Array):
		return false
	var requires: Array = child.get("requires", [])
	if not requires.has(parent_id):
		return false
	var filtered: Array = []
	for req in requires:
		if str(req) != parent_id:
			filtered.append(req)
	child["requires"] = filtered
	_feat_selected_node_id = child_id
	set_field_value("feat_nodes", nodes)
	return true


func feat_toggle_link(child_id: String, other_id: String) -> bool:
	var child := _feat_find_node(_feat_nodes_from_record(), child_id)
	if child.is_empty():
		return false
	var reqs = child.get("requires", [])
	if reqs is Array and reqs.has(other_id):
		return feat_unlink_nodes(child_id, other_id)
	return feat_link_nodes(child_id, other_id)


func feat_set_positions(positions: Dictionary) -> bool:
	if pack == null or _selected_id == "" or content_type != "species":
		return false
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	var changed := false
	for node_variant in nodes:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		var node_id := str(node.get("id", ""))
		if not positions.has(node_id):
			continue
		var point = positions[node_id]
		if point is Vector2:
			node["pos"] = [point.x, point.y]
			changed = true
		elif point is Array and (point as Array).size() >= 2 and (point[0] is int or point[0] is float) and (point[1] is int or point[1] is float):
			node["pos"] = [float(point[0]), float(point[1])]
			changed = true
	if not changed:
		return false
	set_field_value("feat_nodes", nodes)
	return true


func feat_auto_layout() -> bool:
	if pack == null or _selected_id == "" or content_type != "species":
		return false
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	for node_variant in nodes:
		if node_variant is Dictionary:
			(node_variant as Dictionary).erase("pos")
	set_field_value("feat_nodes", nodes)
	return true


# ---------------------------------------------------------------------------
# content_ref_list / string_list
# ---------------------------------------------------------------------------

func _populate_content_ref_list(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Array = entry["custom"]["state"]
	var target_type := str(field.get("content", "voxel"))
	var rebuild := func() -> void: _rebuild_custom(entry)
	if state.is_empty():
		root.add_child(Ui.wrapped_muted(str(field.get("empty_text", "Aucune référence."))))
	for index in state.size():
		var row := Ui.hbox(4)
		root.add_child(row)
		var option := _make_option_button(target_type, str(state[index]), field)
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.name = "RefRow_%s_%d" % [str(field.get("key", "")), index]
		var row_index := index
		option.item_selected.connect(func(_choice: int) -> void:
			var current: Array = entry["custom"]["state"]
			if row_index < current.size():
				current[row_index] = VoxelCreatorUi.option_value(option)
				_commit_custom(entry)
		)
		row.add_child(option)
		var remove_button := Ui.button("", false, true)
		remove_button.custom_minimum_size = Vector2(32, 30)
		remove_button.name = "RemoveRef_%s_%d" % [str(field.get("key", "")), index]
		Icons.apply_icon(remove_button, "delete", "Retirer", 16)
		remove_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if row_index < current.size():
				current.remove_at(row_index)
				_commit_custom(entry)
				rebuild.call()
		)
		row.add_child(remove_button)
	var available: Array = _available_ref_ids(target_type, state)
	var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
	add_button.name = "AddRef_%s" % str(field.get("key", ""))
	add_button.disabled = available.is_empty() or (field.has("max_items") and state.size() >= int(field["max_items"]))
	add_button.pressed.connect(func() -> void:
		var current: Array = entry["custom"]["state"]
		var candidates := _available_ref_ids(target_type, current)
		if candidates.is_empty():
			return
		current.append(candidates[0])
		_commit_custom(entry)
		rebuild.call()
	)
	root.add_child(add_button)


func _available_ref_ids(target_type: String, current: Array) -> Array:
	var result: Array = []
	if pack == null:
		return result
	var defs := pack.get_content_defs(target_type)
	var ids: Array = defs.keys()
	ids.sort()
	for id_variant in ids:
		var id := str(id_variant)
		if not current.has(id):
			result.append(id)
	return result


func _populate_string_list(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Array = entry["custom"]["state"]
	var rebuild := func() -> void: _rebuild_custom(entry)
	if state.is_empty():
		root.add_child(Ui.wrapped_muted(str(field.get("empty_text", "Aucune entrée."))))
	for index in state.size():
		var row := Ui.hbox(4)
		root.add_child(row)
		var line := Ui.line_edit(str(state[index]), str(field.get("item_placeholder", "")))
		line.name = "StringItem_%s_%d" % [str(field.get("key", "")), index]
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row_index := index
		line.text_changed.connect(func(text: String) -> void:
			var current: Array = entry["custom"]["state"]
			if row_index < current.size():
				current[row_index] = text.strip_edges()
				_commit_custom(entry)
		)
		row.add_child(line)
		var remove_button := Ui.button("", false, true)
		remove_button.custom_minimum_size = Vector2(32, 30)
		remove_button.name = "RemoveString_%s_%d" % [str(field.get("key", "")), index]
		Icons.apply_icon(remove_button, "delete", "Retirer", 16)
		remove_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if row_index < current.size():
				current.remove_at(row_index)
				_commit_custom(entry)
				rebuild.call()
		)
		row.add_child(remove_button)
	var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
	add_button.name = "AddString_%s" % str(field.get("key", ""))
	add_button.disabled = field.has("max_items") and state.size() >= int(field["max_items"])
	add_button.pressed.connect(func() -> void:
		var current: Array = entry["custom"]["state"]
		if field.has("max_items") and current.size() >= int(field["max_items"]):
			return
		current.append("")
		_commit_custom(entry)
		rebuild.call()
	)
	root.add_child(add_button)


## Builds an OptionButton listing a content type, keeping stale ids visible.
func _make_option_button(target_type: String, current_value: String, field: Dictionary = {}) -> OptionButton:
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.add_item(str(field.get("empty_label", "(aucune)")))
	option.set_item_metadata(0, "")
	if pack != null:
		var defs := pack.get_content_defs(target_type)
		var ids: Array = defs.keys()
		ids.sort()
		for id_variant in ids:
			var id := str(id_variant)
			var def: Dictionary = defs[id] if defs[id] is Dictionary else {}
			var label := str(def.get("name", id))
			option.add_item("%s (%s)" % [label, id] if label != id else id)
			option.set_item_metadata(option.item_count - 1, id)
	var wanted := current_value.strip_edges()
	VoxelCreatorUi.option_select(option, wanted)
	if wanted != "" and VoxelCreatorUi.option_value(option) != wanted:
		option.add_item("%s (introuvable)" % wanted)
		option.set_item_metadata(option.item_count - 1, wanted)
		VoxelCreatorUi.option_select(option, wanted)
	return option


# ---------------------------------------------------------------------------
# Generic list editor (array of records, recursive)
# ---------------------------------------------------------------------------

func _populate_list_editor(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Array = entry["custom"]["state"]
	var rebuild := func() -> void: _rebuild_custom(entry)
	if state.is_empty():
		root.add_child(Ui.wrapped_muted(str(field.get("empty_text", "Aucun élément."))))
	for index in state.size():
		if not (state[index] is Dictionary):
			state[index] = {}
		var item: Dictionary = state[index]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_box := Ui.vbox(6)
		card.add_child(card_box)
		root.add_child(card)
		var header := Ui.hbox(4)
		var item_title := str(field.get("item_title", "Élément"))
		var title_text := "%s %d" % [item_title, index + 1]
		var title_field := str(field.get("item_title_field", ""))
		if title_field != "":
			var suffix := str(item.get(title_field, "")).strip_edges()
			if suffix != "":
				title_text += " — " + suffix
		var title_label := Ui.label(title_text, "BoldLabel")
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_label.clip_text = true
		title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		header.add_child(title_label)
		var item_index := index
		var up_button := Ui.button("", false, false, true)
		up_button.custom_minimum_size = Vector2(28, 28)
		up_button.name = "MoveUpList_%s_%d" % [str(field.get("key", "")), index]
		up_button.text = "↑"
		up_button.tooltip_text = "Monter"
		up_button.disabled = index == 0
		up_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if item_index > 0 and item_index < current.size():
				var moved = current[item_index]
				current.remove_at(item_index)
				current.insert(item_index - 1, moved)
				_commit_custom(entry)
				rebuild.call()
		)
		header.add_child(up_button)
		var down_button := Ui.button("", false, false, true)
		down_button.custom_minimum_size = Vector2(28, 28)
		down_button.name = "MoveDownList_%s_%d" % [str(field.get("key", "")), index]
		down_button.text = "↓"
		down_button.tooltip_text = "Descendre"
		down_button.disabled = index >= state.size() - 1
		down_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if item_index < current.size() - 1:
				var moved = current[item_index]
				current.remove_at(item_index)
				current.insert(item_index + 1, moved)
				_commit_custom(entry)
				rebuild.call()
		)
		header.add_child(down_button)
		var remove_button := Ui.button("", false, true)
		remove_button.custom_minimum_size = Vector2(28, 28)
		remove_button.name = "RemoveList_%s_%d" % [str(field.get("key", "")), index]
		Icons.apply_icon(remove_button, "delete", "Retirer", 16)
		remove_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if item_index < current.size():
				current.remove_at(item_index)
				_commit_custom(entry)
				rebuild.call()
		)
		header.add_child(remove_button)
		card_box.add_child(header)
		_build_record_fields(card_box, field.get("item_fields", []), item, func() -> void: _commit_custom(entry))
	var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
	add_button.name = "AddList_%s" % str(field.get("key", ""))
	add_button.disabled = field.has("max_items") and state.size() >= int(field["max_items"])
	add_button.pressed.connect(func() -> void:
		var current: Array = entry["custom"]["state"]
		if field.has("max_items") and current.size() >= int(field["max_items"]):
			return
		current.append(_default_item(field.get("item_fields", [])))
		_commit_custom(entry)
		rebuild.call()
	)
	root.add_child(add_button)


func _default_item(item_fields: Array) -> Dictionary:
	var item: Dictionary = {}
	for field_variant in item_fields:
		if not (field_variant is Dictionary):
			continue
		var field: Dictionary = field_variant
		var key := str(field.get("key", "")).strip_edges()
		if key == "":
			continue
		var field_type := str(field.get("type", "string"))
		match field_type:
			"int":
				item[key] = int(field.get("default", 0)) if field.has("default") else 0
			"float":
				item[key] = float(field.get("default", 0.0)) if field.has("default") else 0.0
			"bool":
				item[key] = bool(field.get("default", false)) if field.has("default") else false
			"color":
				item[key] = VoxelContentPack.acolor(VoxelContentPack.color_of(field.get("default", [0.65, 0.72, 0.82, 1.0])))
			"vec3":
				item[key] = VoxelContentPack.a3(field.get("default", [0, 0, 0]))
			"option":
				if field.has("default"):
					item[key] = str(field["default"])
				else:
					var choices: Array = field.get("choices", [])
					if choices.is_empty():
						item[key] = ""
					else:
						var first = choices[0]
						item[key] = str(first.get("id", "")) if first is Dictionary else str(first)
			"content_ref":
				item[key] = str(field.get("default", "")) if field.has("default") else ""
			"list":
				var raw_list = field.get("default", [])
				item[key] = (raw_list as Array).duplicate(true) if raw_list is Array else []
			"content_ref_list", "string_list":
				var raw_refs = field.get("default", [])
				item[key] = (raw_refs as Array).duplicate(true) if raw_refs is Array else []
			_:
				item[key] = str(field.get("default", "")) if field.has("default") else ""
	return item


## Builds a record's fields into `parent`, binding getters/setters directly to `item`.
func _build_record_fields(parent: VBoxContainer, item_fields: Array, item: Dictionary, forced_on_change: Callable = Callable()) -> void:
	for field_variant in item_fields:
		if not (field_variant is Dictionary):
			continue
		var field: Dictionary = field_variant
		var key := str(field.get("key", "")).strip_edges()
		if key == "":
			continue
		var field_type := str(field.get("type", "string"))
		var section := str(field.get("section", ""))
		if section != "":
			parent.add_child(Ui.section(section.to_upper()))
		var wrapper := Ui.vbox(3)
		wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parent.add_child(wrapper)
		if field_type != "bool":
			wrapper.add_child(Ui.muted(str(field.get("label", key))))
		var on_change := func() -> void:
			if forced_on_change.is_valid():
				forced_on_change.call()
		var getter := func() -> Variant:
			if field.has("default") and not item.has(key):
				return field["default"]
			return item.get(key)
		var setter := func(new_value: Variant) -> void:
			item[key] = new_value
			on_change.call()
		var control := _build_bound_control(field, getter, setter, on_change)
		wrapper.add_child(control)
		if field.has("hint"):
			wrapper.add_child(Ui.wrapped_muted(str(field["hint"])))


## Builds a control bound to getter/setter used inside nested list items.
func _build_bound_control(field: Dictionary, get_value: Callable, set_value: Callable, on_change: Callable) -> Control:
	var field_type := str(field.get("type", "string"))
	match field_type:
		"text":
			var edit := TextEdit.new()
			edit.custom_minimum_size = Vector2(0, 68)
			edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			edit.text = str(get_value.call())
			edit.text_changed.connect(func() -> void:
				set_value.call(edit.text)
			)
			return edit
		"int":
			var spin := Ui.spin(
				float(field.get("min", -1000000.0)),
				float(field.get("max", 1000000.0)),
				float(field.get("step", 1.0)),
				float(get_value.call()) if (get_value.call() is int or get_value.call() is float) else float(field.get("default", 0)),
				0)
			spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spin.value_changed.connect(func(value: float) -> void:
				set_value.call(int(round(value)))
			)
			return spin
		"float":
			var step := float(field.get("step", 0.1))
			var spin := Ui.spin(
				float(field.get("min", -1000000.0)),
				float(field.get("max", 1000000.0)),
				step,
				float(get_value.call()) if (get_value.call() is int or get_value.call() is float) else float(field.get("default", 0)),
				int(field.get("decimals", 2 if step < 1.0 else 1)))
			spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if field.has("suffix"):
				spin.suffix = str(field["suffix"])
			spin.value_changed.connect(func(value: float) -> void:
				set_value.call(float(value))
			)
			return spin
		"bool":
			var check := CheckBox.new()
			check.text = str(field.get("label", str(field.get("key", ""))))
			check.focus_mode = Control.FOCUS_NONE
			check.button_pressed = bool(get_value.call()) if get_value.call() is bool else false
			check.toggled.connect(func(value: bool) -> void:
				set_value.call(value)
			)
			return check
		"color":
			var picker := ColorPickerButton.new()
			picker.edit_alpha = bool(field.get("alpha", true))
			picker.custom_minimum_size = Vector2(80, 30)
			picker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			picker.color = VoxelContentPack.color_of(get_value.call(), VoxelContentPack.color_of(field.get("default", [0.65, 0.72, 0.82, 1.0])))
			picker.color_changed.connect(func(value: Color) -> void:
				set_value.call(VoxelContentPack.acolor(value))
			)
			return picker
		"vec3":
			var row := Ui.hbox(4)
			var spins: Array = []
			var vec := VoxelContentPack.v3(get_value.call(), VoxelContentPack.v3(field.get("default", [0, 0, 0])))
			for axis in 3:
				var spin := Ui.spin(
					float(field.get("min", -100.0)),
					float(field.get("max", 100.0)),
					float(field.get("step", 0.1)),
					vec[axis],
					int(field.get("decimals", 2 if float(field.get("step", 0.1)) < 1.0 else 0)))
				spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				spin.prefix = ["X", "Y", "Z"][axis]
				row.add_child(spin)
				spins.append(spin)
			for spin in spins:
				(spin as SpinBox).value_changed.connect(func(_value: float) -> void:
					set_value.call([spins[0].value, spins[1].value, spins[2].value])
				)
			return row
		"option":
			var option := OptionButton.new()
			option.focus_mode = Control.FOCUS_NONE
			option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for choice_variant in field.get("choices", []):
				if choice_variant is Dictionary:
					option.add_item(str(choice_variant.get("label", choice_variant.get("id", ""))))
					option.set_item_metadata(option.item_count - 1, str(choice_variant.get("id", "")))
				else:
					option.add_item(str(choice_variant))
					option.set_item_metadata(option.item_count - 1, str(choice_variant))
			VoxelCreatorUi.option_select(option, str(get_value.call()))
			option.item_selected.connect(func(_int_index: int) -> void:
				set_value.call(VoxelCreatorUi.option_value(option))
			)
			return option
		"content_ref":
			var option := _make_option_button(str(field.get("content", "voxel")), str(get_value.call()), field)
			option.item_selected.connect(func(_int_index: int) -> void:
				set_value.call(VoxelCreatorUi.option_value(option))
			)
			return option
		"prefab_ref":
			var prefab_row := Ui.hbox(4)
			var prefab_option := OptionButton.new()
			prefab_option.focus_mode = Control.FOCUS_NONE
			prefab_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			prefab_row.add_child(prefab_option)
			_populate_prefab_choice_list(prefab_option, str(get_value.call()) if get_value.call() != null else "")
			prefab_option.item_selected.connect(func(_int_index: int) -> void:
				set_value.call(VoxelCreatorUi.option_value(prefab_option))
			)
			var prefab_refresh := Ui.button("", false, false, true)
			prefab_refresh.custom_minimum_size = Vector2(30, 28)
			Icons.apply_icon(prefab_refresh, "open", "Actualiser la liste des prefabs", 15)
			prefab_refresh.pressed.connect(func() -> void:
				_populate_prefab_choice_list(prefab_option, str(get_value.call()) if get_value.call() != null else "")
			)
			prefab_row.add_child(prefab_refresh)
			if bool(field.get("allow_create", false)):
				var prefab_create := Ui.button("", false, false, true)
				prefab_create.custom_minimum_size = Vector2(30, 28)
				Icons.apply_icon(prefab_create, "new", "Créer ce prefab dans le Studio", 15)
				prefab_create.pressed.connect(func() -> void:
					var prefix := str(field.get("new_prefab_prefix", "prefab_"))
					var suffix := _selected_id if _selected_id != "" else "nouveau"
					var suggested := VoxelContentPack.slug(prefix + suffix, "prefab")
					if VayloraCreator.request_new_prefab(suggested):
						notify_changed("Prefab « %s » créé — construisez-le puis enregistrez-le, revenez ici et actualisez la liste." % suggested, true)
				)
				prefab_row.add_child(prefab_create)
			return prefab_row
		"string_list":
			return _build_nested_string_list(field, get_value, set_value, on_change)
		"content_ref_list":
			return _build_nested_content_ref_list(field, get_value, set_value, on_change)
		"list":
			return _build_nested_list(field, get_value, set_value, on_change)
		_:
			var line := Ui.line_edit(str(get_value.call()) if get_value.call() != null else "", str(field.get("placeholder", "")))
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.text_changed.connect(func(text: String) -> void:
				set_value.call(text.strip_edges())
			)
			return line


func _build_nested_string_list(field: Dictionary, get_value: Callable, set_value: Callable, _on_change: Callable) -> Control:
	var root := Ui.vbox(4)
	var key := str(field.get("key", "list"))
	var rebuild_holder: Array = [Callable()]
	root.tree_exiting.connect(func() -> void: rebuild_holder[0] = Callable())
	rebuild_holder[0] = func() -> void:
		Ui.clear(root)
		var values: Array = get_value.call() if get_value.call() is Array else []
		for index in values.size():
			var row := Ui.hbox(4)
			root.add_child(row)
			var line := Ui.line_edit(str(values[index]), str(field.get("item_placeholder", "")))
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var row_index := index
			line.text_changed.connect(func(text: String) -> void:
				var current: Array = get_value.call() if get_value.call() is Array else []
				if row_index < current.size():
					current[row_index] = text.strip_edges()
					set_value.call(current)
			)
			row.add_child(line)
			var remove_button := Ui.button("", false, true)
			remove_button.custom_minimum_size = Vector2(30, 28)
			Icons.apply_icon(remove_button, "delete", "Retirer", 15)
			remove_button.pressed.connect(func() -> void:
				var current: Array = get_value.call() if get_value.call() is Array else []
				if row_index < current.size():
					current.remove_at(row_index)
					set_value.call(current)
					rebuild_holder[0].call()
			)
			row.add_child(remove_button)
		var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
		add_button.name = "NestedAddString_%s" % key
		add_button.pressed.connect(func() -> void:
			var current: Array = get_value.call() if get_value.call() is Array else []
			current.append("")
			set_value.call(current)
			rebuild_holder[0].call()
		)
		root.add_child(add_button)
	rebuild_holder[0].call()
	return root


func _build_nested_content_ref_list(field: Dictionary, get_value: Callable, set_value: Callable, _on_change: Callable) -> Control:
	var root := Ui.vbox(4)
	var key := str(field.get("key", "refs"))
	var target_type := str(field.get("content", "voxel"))
	var rebuild_holder: Array = [Callable()]
	root.tree_exiting.connect(func() -> void: rebuild_holder[0] = Callable())
	rebuild_holder[0] = func() -> void:
		Ui.clear(root)
		var values: Array = get_value.call() if get_value.call() is Array else []
		for index in values.size():
			var row := Ui.hbox(4)
			root.add_child(row)
			var option := _make_option_button(target_type, str(values[index]), field)
			option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			option.name = "NestedRef_%s_%d" % [key, index]
			var row_index := index
			option.item_selected.connect(func(_choice: int) -> void:
				var current: Array = get_value.call() if get_value.call() is Array else []
				if row_index < current.size():
					current[row_index] = VoxelCreatorUi.option_value(option)
					set_value.call(current)
			)
			row.add_child(option)
			var remove_button := Ui.button("", false, true)
			remove_button.custom_minimum_size = Vector2(30, 28)
			Icons.apply_icon(remove_button, "delete", "Retirer", 15)
			remove_button.pressed.connect(func() -> void:
				var current: Array = get_value.call() if get_value.call() is Array else []
				if row_index < current.size():
					current.remove_at(row_index)
					set_value.call(current)
					rebuild_holder[0].call()
			)
			row.add_child(remove_button)
		var current_now: Array = get_value.call() if get_value.call() is Array else []
		var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
		add_button.name = "NestedAddRef_%s" % key
		add_button.disabled = _available_ref_ids(target_type, current_now).is_empty()
		add_button.pressed.connect(func() -> void:
			var current: Array = get_value.call() if get_value.call() is Array else []
			var candidates := _available_ref_ids(target_type, current)
			if candidates.is_empty():
				return
			current.append(candidates[0])
			set_value.call(current)
			rebuild_holder[0].call()
		)
		root.add_child(add_button)
	rebuild_holder[0].call()
	return root


func _build_nested_list(field: Dictionary, get_value: Callable, set_value: Callable, on_change: Callable) -> Control:
	var root := Ui.vbox(6)
	var key := str(field.get("key", "list"))
	var item_fields: Array = field.get("item_fields", [])
	var rebuild_holder: Array = [Callable()]
	root.tree_exiting.connect(func() -> void: rebuild_holder[0] = Callable())
	rebuild_holder[0] = func() -> void:
		Ui.clear(root)
		var values: Array = get_value.call() if get_value.call() is Array else []
		if values.is_empty():
			root.add_child(Ui.wrapped_muted(str(field.get("empty_text", "Aucun élément."))))
		for index in values.size():
			if not (values[index] is Dictionary):
				values[index] = {}
			var item: Dictionary = values[index]
			var card := PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var card_box := Ui.vbox(5)
			card.add_child(card_box)
			root.add_child(card)
			var header := Ui.hbox(4)
			var item_title := str(field.get("item_title", "Élément"))
			var title_text := "%s %d" % [item_title, index + 1]
			var title_field := str(field.get("item_title_field", ""))
			if title_field != "" and str(item.get(title_field, "")).strip_edges() != "":
				title_text += " — " + str(item.get(title_field, "")).strip_edges()
			var title_label := Ui.label(title_text, "BoldLabel")
			title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title_label.clip_text = true
			header.add_child(title_label)
			var item_index := index
			var remove_button := Ui.button("", false, true)
			remove_button.custom_minimum_size = Vector2(28, 28)
			remove_button.name = "NestedRemoveList_%s_%d" % [key, item_index]
			Icons.apply_icon(remove_button, "delete", "Retirer", 15)
			remove_button.pressed.connect(func() -> void:
				var current: Array = get_value.call() if get_value.call() is Array else []
				if item_index < current.size():
					current.remove_at(item_index)
					set_value.call(current)
					rebuild_holder[0].call()
			)
			header.add_child(remove_button)
			card_box.add_child(header)
			_build_record_fields(card_box, item_fields, item, on_change)
		var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
		add_button.name = "NestedAddList_%s" % key
		add_button.pressed.connect(func() -> void:
			var current: Array = get_value.call() if get_value.call() is Array else []
			current.append(_default_item(item_fields))
			set_value.call(current)
			rebuild_holder[0].call()
		)
		root.add_child(add_button)
	rebuild_holder[0].call()
	return root


# ---------------------------------------------------------------------------
# 9-team encounter composer
# ---------------------------------------------------------------------------

func _populate_team_picker(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Array = entry["custom"]["state"]
	var content_type := str(field.get("content", D.TYPE_CREATURE))
	var max_members := int(field.get("max_members", D.MAX_TEAM_MEMBERS))
	var rebuild := func() -> void: _rebuild_custom(entry)
	root.add_child(Ui.wrapped_muted("Équipe 1 = 0 badge · … · Équipe 8 = 7 badges · Équipe 9 = 8 badges et plus."))
	var top_row := Ui.hbox(6)
	var fill_button := Ui.button("Copier l'équipe 1 dans les 9", false, false, true)
	fill_button.name = "TeamsCopyFirstAll"
	fill_button.pressed.connect(func() -> void:
		var current: Array = entry["custom"]["state"]
		if current.is_empty():
			return
		var source: Array = (current[0].get("creatures", []) as Array).duplicate()
		for team in current:
			(team as Dictionary)["creatures"] = source.duplicate()
		_commit_custom(entry)
		rebuild.call()
	)
	top_row.add_child(fill_button)
	var clear_all_button := Ui.button("Vider toutes les équipes", false, true)
	clear_all_button.name = "TeamsClearAll"
	clear_all_button.pressed.connect(func() -> void:
		var current: Array = entry["custom"]["state"]
		for team in current:
			(team as Dictionary)["creatures"] = []
		_commit_custom(entry)
		rebuild.call()
	)
	top_row.add_child(clear_all_button)
	root.add_child(top_row)
	for team_index in state.size():
		if not (state[team_index] is Dictionary):
			state[team_index] = {"creatures": []}
		var team: Dictionary = state[team_index]
		var members: Array = team.get("creatures", [])
		if not (members is Array):
			members = []
			team["creatures"] = members
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_box := Ui.vbox(5)
		card.add_child(card_box)
		root.add_child(card)
		var header := Ui.hbox(6)
		var title_label := Ui.label("Équipe %d" % (team_index + 1), "BoldLabel")
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(title_label)
		header.add_child(Ui.muted(D.team_tier_label(team_index)))
		header.add_child(Ui.badge("%d/%d" % [members.size(), max_members], Color("#34D399") if not members.is_empty() else Color("#64748B")))
		card_box.add_child(header)
		var t_index := team_index
		var members_box := Ui.vbox(4)
		card_box.add_child(members_box)
		if members.is_empty():
			members_box.add_child(Ui.wrapped_muted("— équipe vide —"))
		for member_index in members.size():
			var row := Ui.hbox(4)
			members_box.add_child(row)
			var option := _make_option_button(content_type, str(members[member_index]), {"empty_label": "(choisir une créature)"})
			option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			option.name = "TeamMember_%d_%d" % [team_index, member_index]
			var m_index := member_index
			option.item_selected.connect(func(_choice: int) -> void:
				var current: Array = entry["custom"]["state"]
				if t_index < current.size():
					var current_members: Array = (current[t_index] as Dictionary).get("creatures", [])
					if m_index < current_members.size():
						current_members[m_index] = VoxelCreatorUi.option_value(option)
						_commit_custom(entry)
			)
			row.add_child(option)
			var remove_button := Ui.button("", false, true)
			remove_button.custom_minimum_size = Vector2(30, 28)
			remove_button.name = "TeamRemove_%d_%d" % [team_index, member_index]
			Icons.apply_icon(remove_button, "delete", "Retirer", 15)
			remove_button.pressed.connect(func() -> void:
				var current: Array = entry["custom"]["state"]
				if t_index < current.size():
					var current_members: Array = (current[t_index] as Dictionary).get("creatures", [])
					if m_index < current_members.size():
						current_members.remove_at(m_index)
						_commit_custom(entry)
						rebuild.call()
			)
			row.add_child(remove_button)
		var actions_row := Ui.hbox(6)
		var add_member := Ui.button("+ Ajouter une créature", false, false, true)
		add_member.name = "TeamAdd_%d" % team_index
		add_member.disabled = members.size() >= max_members
		add_member.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if t_index < current.size():
				var current_members: Array = (current[t_index] as Dictionary).get("creatures", [])
				if current_members.size() < max_members:
					current_members.append("")
					_commit_custom(entry)
					rebuild.call()
		)
		actions_row.add_child(add_member)
		if team_index > 0:
			var copy_button := Ui.button("Copier équipe 1", false, false, true)
			copy_button.name = "TeamCopyFirst_%d" % team_index
			copy_button.pressed.connect(func() -> void:
				var current: Array = entry["custom"]["state"]
				if t_index < current.size() and not current.is_empty():
					var source: Array = ((current[0] as Dictionary).get("creatures", []) as Array).duplicate()
					(current[t_index] as Dictionary)["creatures"] = source
					_commit_custom(entry)
					rebuild.call()
			)
			actions_row.add_child(copy_button)
		var clear_button := Ui.button("Vider", false, true)
		clear_button.name = "TeamClear_%d" % team_index
		clear_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if t_index < current.size():
				(current[t_index] as Dictionary)["creatures"] = []
				_commit_custom(entry)
				rebuild.call()
		)
		actions_row.add_child(clear_button)
		card_box.add_child(actions_row)


# ---------------------------------------------------------------------------
# Programmatic helpers (tests / scripts)
# ---------------------------------------------------------------------------

func get_selected_data() -> Dictionary:
	if pack == null or _selected_id == "":
		return {}
	return pack.get_content_def(content_type, _selected_id)


func team_add_member(team_index: int, creature_id: String = "", field_key: String = "teams") -> bool:
	var data := get_selected_data()
	if data.is_empty():
		return false
	var field := _find_field(field_key)
	var teams := _normalize_team_state(data.get(field_key, []), field)
	if team_index < 0 or team_index >= teams.size():
		return false
	var members: Array = teams[team_index]["creatures"]
	var max_members := int(field.get("max_members", D.MAX_TEAM_MEMBERS))
	if members.size() >= max_members:
		return false
	members.append(creature_id)
	return set_field_value(field_key, teams)


func team_remove_member(team_index: int, member_index: int, field_key: String = "teams") -> bool:
	var data := get_selected_data()
	if data.is_empty():
		return false
	var field := _find_field(field_key)
	var teams := _normalize_team_state(data.get(field_key, []), field)
	if team_index < 0 or team_index >= teams.size():
		return false
	var members: Array = teams[team_index]["creatures"]
	if member_index < 0 or member_index >= members.size():
		return false
	members.remove_at(member_index)
	return set_field_value(field_key, teams)


func team_clear(team_index: int, field_key: String = "teams") -> bool:
	var data := get_selected_data()
	if data.is_empty():
		return false
	var field := _find_field(field_key)
	var teams := _normalize_team_state(data.get(field_key, []), field)
	if team_index < 0 or team_index >= teams.size():
		return false
	teams[team_index]["creatures"] = []
	return set_field_value(field_key, teams)


func team_copy(from_index: int, to_index: int, field_key: String = "teams") -> bool:
	var data := get_selected_data()
	if data.is_empty():
		return false
	var field := _find_field(field_key)
	var teams := _normalize_team_state(data.get(field_key, []), field)
	if from_index < 0 or from_index >= teams.size() or to_index < 0 or to_index >= teams.size():
		return false
	teams[to_index]["creatures"] = (teams[from_index]["creatures"] as Array).duplicate()
	return set_field_value(field_key, teams)


func team_fill_empty_from_first(field_key: String = "teams") -> bool:
	var data := get_selected_data()
	if data.is_empty():
		return false
	var field := _find_field(field_key)
	var teams := _normalize_team_state(data.get(field_key, []), field)
	if teams.is_empty():
		return false
	var source: Array = (teams[0]["creatures"] as Array).duplicate()
	for index in range(1, teams.size()):
		if (teams[index]["creatures"] as Array).is_empty():
			teams[index]["creatures"] = source.duplicate()
	return set_field_value(field_key, teams)


func _find_field(key: String) -> Dictionary:
	for field_variant in _fields:
		if field_variant is Dictionary and str((field_variant as Dictionary).get("key", "")) == key:
			return field_variant
	return {}


func _set_enabled_recursive(node: Node, enabled: bool) -> void:
	for child in node.get_children():
		if child is OptionButton:
			(child as OptionButton).disabled = not enabled
		elif child is BaseButton:
			(child as BaseButton).disabled = not enabled
		elif child is LineEdit:
			(child as LineEdit).editable = enabled
		elif child is TextEdit:
			(child as TextEdit).editable = enabled
		elif child is SpinBox:
			(child as SpinBox).editable = enabled
		_set_enabled_recursive(child, enabled)
