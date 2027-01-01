class_name VayloraPreviews
extends RefCounted
## Center preview panels for every Vaylora creator page. Each preview is rebuilt by the
## schema page on selection/field edits and reads the live pack/data.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const D = preload("res://game/content/vaylora_defs.gd")

const KIND_COLORS := {
	"wild": Color("#34D399"),
	"trainer": Color("#38BDF8"),
	"champion": Color("#F59E0B"),
	"league_elite": Color("#A78BFA"),
	"league_champion": Color("#F472B6"),
}


static func _root() -> Dictionary:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 22)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	var box := Ui.vbox(10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(box)
	return {"root": scroll, "box": box}


static func _card() -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := Ui.vbox(7)
	panel.add_child(box)
	return {"panel": panel, "box": box}


static func _title_row(box: VBoxContainer, title_text: String, badges: Array = []) -> void:
	var row := Ui.hbox(8)
	var title := Ui.title(title_text)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	for badge_variant in badges:
		var badge: Array = badge_variant
		row.add_child(Ui.badge(str(badge[0]), badge[1] if badge.size() > 1 else Color("#38BDF8")))
	box.add_child(row)


static func _kv(box: VBoxContainer, label_text: String, value_text: String, value_color: Color = Color("#E2E8F0")) -> void:
	var row := Ui.hbox(8)
	var key_label := Ui.muted(label_text)
	key_label.custom_minimum_size.x = 150
	row.add_child(key_label)
	var value_label := Ui.label(value_text, "BodyLabel")
	value_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.add_theme_color_override("font_color", value_color)
	row.add_child(value_label)
	box.add_child(row)


static func _stat_tiles(stats: Array) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for entry_variant in stats:
		var entry: Array = entry_variant
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var inner := Ui.vbox(1)
		panel.add_child(inner)
		var caption := Ui.muted(str(entry[0]))
		caption.add_theme_font_size_override("font_size", 10)
		inner.add_child(caption)
		var value_label := Ui.label(str(entry[1]), "BoldLabel")
		value_label.add_theme_font_size_override("font_size", 16)
		inner.add_child(value_label)
		grid.add_child(panel)
	return grid


static func _bullets(box: VBoxContainer, lines: Array, empty_text: String = "Aucun élément.") -> void:
	if lines.is_empty():
		box.add_child(Ui.wrapped_muted(empty_text))
		return
	for line in lines:
		var row := Ui.hbox(6)
		var dot := Ui.muted("•")
		dot.custom_minimum_size.x = 10
		row.add_child(dot)
		var text_label := Ui.label(str(line), "BodyLabel")
		text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text_label)
		box.add_child(row)


static func _signed(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return "%+d" % int(round(value))
	return "%+.2f" % value


static func _swatch(color_value, size: Vector2 = Vector2(18, 18)) -> ColorRect:
	var swatch := ColorRect.new()
	swatch.color = VoxelContentPack.color_of(color_value)
	swatch.custom_minimum_size = size
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return swatch


static func _id_footer(box: VBoxContainer, type_label: String, id: String, pack: VoxelContentPack) -> void:
	box.add_child(Ui.divider())
	box.add_child(Ui.wrapped_muted("%s · id : %s · pack : %s" % [type_label, id, str(pack.pack_dir) if pack != null else "—"]))


static func _ref_name(pack: VoxelContentPack, type_id: String, id: String) -> String:
	if id == "":
		return "—"
	if pack == null:
		return id
	var name := VayloraContent.def_name(pack, type_id, id)
	return name if name == id else "%s (%s)" % [name, id]


static func _condition_text(condition: Dictionary) -> String:
	var type_id := str(condition.get("type", ""))
	var label := D.choice_label(D.CAPTURE_TYPE_CHOICES, type_id)
	var value := str(condition.get("value", "")).strip_edges()
	var detail := ""
	match type_id:
		"hp_below", "hp_above":
			detail = "%s %%" % value
		"has_status":
			detail = "statut %s" % value
		"survived_turns":
			detail = "%s tour(s)" % value
		"adjacent_enemies_max", "adjacent_allies_min":
			detail = "N = %s" % value
		"damaged_by_element":
			detail = D.choice_label(D.ELEMENT_CHOICES, value)
		"used_ability":
			detail = value
	var description := str(condition.get("description", "")).strip_edges()
	var text := "%s%s" % [label, (" : " + detail) if detail != "" else ""]
	if description != "":
		text += " — " + description
	return text


static func _feat_condition_text(condition: Dictionary, pack: VoxelContentPack) -> String:
	var event_label := D.choice_label(D.FEAT_EVENT_CHOICES, str(condition.get("event", "")))
	var scope_label := D.choice_label(D.FEAT_SCOPE_CHOICES, str(condition.get("scope", "")))
	var target_label := D.choice_label(D.FEAT_TARGET_CHOICES, str(condition.get("target", "")))
	var optional := " (optionnel)" if bool(condition.get("optional", false)) else ""
	return "%s ≥ %d · %s · %s%s" % [event_label, int(condition.get("count", 1)), scope_label, target_label, optional]


# ---------------------------------------------------------------------------
# Attacks / passives (effects list + targeting diagram)
# ---------------------------------------------------------------------------

static func _effect_summary_line(effect: Dictionary, pack: VoxelContentPack) -> String:
	var effect_type := str(effect.get("type", ""))
	var label := D.choice_label(D.EFFECT_TYPE_CHOICES, effect_type)
	match effect_type:
		"damage":
			return "%s — %d dégâts %s · %s · précision %d %% · %d coup(s) · %s" % [
				label,
				int(effect.get("power", 0)),
				D.choice_label(D.DAMAGE_TYPE_CHOICES, str(effect.get("damage_type", "elemental"))).to_lower(),
				D.choice_label(D.SCALING_STAT_CHOICES, str(effect.get("scaling_stat", "none"))),
				int(effect.get("accuracy", 100)),
				int(effect.get("hits", 1)),
				"critiques autorisés" if bool(effect.get("crit_allowed", true)) else "sans critique",
			]
		"heal":
			return "%s — rend %d PV · %s" % [
				label,
				int(effect.get("power", 0)),
				D.choice_label(D.SCALING_STAT_CHOICES, str(effect.get("scaling_stat", "none"))),
			]
		"status":
			return "%s — applique « %s » pendant %d tour(s) · %d %% de chance" % [
				label,
				str(effect.get("status_id", "")),
				int(effect.get("duration", 1)),
				int(effect.get("chance", 100)),
			]
		"gauge":
			return "%s — %+.2f s · %+.0f %%" % [label, float(effect.get("seconds", 0.0)), float(effect.get("percent", 0.0))]
		"shield":
			return "%s — %d points · %s · %d tour(s)" % [
				label,
				int(effect.get("power", 0)),
				D.choice_label(D.SCALING_STAT_CHOICES, str(effect.get("scaling_stat", "defense"))),
				int(effect.get("duration", 2)),
			]
		"buff", "debuff":
			return "%s — %s %s pendant %d tour(s) · %d %% de chance" % [
				label,
				D.choice_label(D.FEAT_STAT_CHOICES, str(effect.get("stat", ""))),
				_signed(float(effect.get("modifier", 0.0))),
				int(effect.get("duration", 2)),
				int(effect.get("chance", 100)),
			]
		"push":
			return "%s — repousse de %d tuile(s)" % [label, int(effect.get("distance", 1))]
		"pull":
			return "%s — attire de %d tuile(s)" % [label, int(effect.get("distance", 1))]
		"swap":
			return "%s — échange la position de la cible avec le lanceur" % label
		"cleanse":
			return "%s — dissipe %d statut(s)" % [label, int(effect.get("count", 1))]
	return label


static func _effects_card(box: VBoxContainer, effects: Array, pack: VoxelContentPack) -> void:
	var card := _card()
	box.add_child(card["panel"])
	var card_box: VBoxContainer = card["box"]
	card_box.add_child(Ui.section("EFFETS (%d)" % effects.size()))
	var lines: Array = []
	for effect_variant in effects:
		if effect_variant is Dictionary:
			lines.append("%s → %s" % [
				D.choice_label(D.EFFECT_TIMING_CHOICES, str((effect_variant as Dictionary).get("timing", ""))),
				_effect_summary_line(effect_variant, pack),
			])
	_bullets(card_box, lines, "Aucun effet (au moins un requis).")


static func ability_preview(page, id: String, data: Dictionary) -> Control:
	var built_view := _root()
	var box: VBoxContainer = built_view["box"]
	var pack: VoxelContentPack = page.pack
	var compiled: Dictionary = data
	if pack != null:
		var built_value = pack.build_content(D.TYPE_ABILITY, id)
		if built_value is Dictionary:
			compiled = built_value
	var element := str(compiled.get("element", "neutral"))
	var range_shape := str(compiled.get("range_shape", compiled.get("pattern", "single")))
	var area_shape := str(compiled.get("area_shape", "none"))
	_title_row(box, str(compiled.get("name", id)), [
		[D.choice_label(D.ELEMENT_CHOICES, element), Color("#38BDF8")],
		[D.choice_label(D.TARGET_TYPE_CHOICES, str(compiled.get("target_type", "enemy"))), Color("#34D399")],
		[D.choice_label(D.RANGE_SHAPE_CHOICES, range_shape), Color("#A78BFA")],
	])
	var stats := _card()
	box.add_child(stats["panel"])
	var stats_box: VBoxContainer = stats["box"]
	_kv(stats_box, "Coût / cooldown", "%d AP · %d tour(s)" % [int(compiled.get("ap_cost", 0)), int(compiled.get("cooldown", 0))])
	_kv(stats_box, "Portée", "%s %d–%d · %s" % [
		D.choice_label(D.RANGE_SHAPE_CHOICES, range_shape),
		int(compiled.get("range_min", 0)),
		int(compiled.get("range_max", 0)),
		"LoS requise" if bool(compiled.get("line_of_sight", false)) else "sans LoS",
	])
	_kv(stats_box, "Zone d'effet", "%s · rayon/taille %d" % [
		D.choice_label(D.AREA_SHAPE_CHOICES, area_shape),
		int(compiled.get("area_radius", 0)),
	])
	var targeting := VayloraTargetingPreview.new()
	targeting.name = "AttackTargetingPreview"
	targeting.setup(compiled, pack)
	box.add_child(targeting)
	var effects: Array = compiled.get("effects", []) if compiled.get("effects", []) is Array else []
	_effects_card(box, effects, pack)
	var description := str(compiled.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	_id_footer(box, "Attaque", id, pack)
	return built_view["root"]


static func passive_preview(page, id: String, data: Dictionary) -> Control:
	var built_view := _root()
	var box: VBoxContainer = built_view["box"]
	var pack: VoxelContentPack = page.pack
	var compiled: Dictionary = data
	if pack != null:
		var built_value = pack.build_content(D.TYPE_PASSIVE, id)
		if built_value is Dictionary:
			compiled = built_value
	var effects: Array = compiled.get("effects", []) if compiled.get("effects", []) is Array else []
	_title_row(box, str(compiled.get("name", id)), [
		["Passif", Color("#A78BFA")],
		["%d couple(s) timing + effet" % effects.size(), Color("#38BDF8")],
	])
	var stats := _card()
	box.add_child(stats["panel"])
	var stats_box: VBoxContainer = stats["box"]
	_kv(stats_box, "Cooldown", "%d tour(s)" % int(compiled.get("cooldown", 0)))
	_kv(stats_box, "Effets", "%d effet(s) avec moment d'application" % effects.size())
	var description := str(compiled.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	_effects_card(box, effects, pack)
	_id_footer(box, "Passif", id, pack)
	return built_view["root"]


# ---------------------------------------------------------------------------
# Species
# ---------------------------------------------------------------------------

static func species_preview(page, id: String, data: Dictionary) -> Control:
	var built := _root()
	var box: VBoxContainer = built["box"]
	var pack: VoxelContentPack = page.pack
	var element := str(data.get("element", "neutral"))
	var role := str(data.get("role", "striker"))
	var title_row := Ui.hbox(8)
	title_row.add_child(_swatch(data.get("tint", [1, 1, 1, 1]), Vector2(22, 22)))
	var title := Ui.title(str(data.get("name", id)))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	title_row.add_child(Ui.badge(D.choice_label(D.ELEMENT_CHOICES, element), Color("#38BDF8")))
	title_row.add_child(Ui.badge(D.choice_label(D.ROLE_CHOICES, role), Color("#A78BFA")))
	title_row.add_child(Ui.badge("Rareté %d" % int(data.get("rarity", 1)), Color("#F59E0B")))
	box.add_child(title_row)
	box.add_child(Ui.wrapped_muted("Forme de base : %s · Visuel : %s" % [
		str(data.get("base_form", "—")),
		_ref_name(pack, "entity", str(data.get("visual_entity", ""))),
	]))
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))

	# ---- Feat Board graph editor (embedded in the species definition) ----------
	var raw_nodes = data.get("feat_nodes", [])
	var feat_nodes: Array = raw_nodes if raw_nodes is Array else []
	var board_card := _card()
	box.add_child(board_card["panel"])
	var board_box: VBoxContainer = board_card["box"]
	var board_header := Ui.hbox(6)
	var board_title := Ui.section("FEAT BOARD — ARBRE DE DÉBLOCAGE")
	board_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_header.add_child(board_title)
	board_header.add_child(Ui.badge("%d feat(s)" % feat_nodes.size(), Color("#38BDF8")))
	board_box.add_child(board_header)
	var toolbar := Ui.hbox(6)
	var add_feat_button := Ui.button("+ Nouveau nœud", false, false, true)
	add_feat_button.name = "FeatAddNode"
	add_feat_button.tooltip_text = "Ajouter un feat relié au nœud sélectionné"
	add_feat_button.pressed.connect(func() -> void:
		if page != null and page.has_method("feat_add_node"):
			page.feat_add_node()
	)
	toolbar.add_child(add_feat_button)
	var delete_feat_button := Ui.button("Supprimer", false, true)
	delete_feat_button.name = "FeatDeleteNode"
	delete_feat_button.disabled = feat_nodes.size() <= 1
	delete_feat_button.pressed.connect(func() -> void:
		if page != null and page.has_method("feat_remove_node"):
			page.feat_remove_node(page.get_selected_feat_node_id())
	)
	toolbar.add_child(delete_feat_button)
	var auto_layout_button := Ui.button("Disposition auto", false, false, true)
	auto_layout_button.name = "FeatAutoLayout"
	auto_layout_button.tooltip_text = "Effacer les positions manuelles et recalculer l'arbre radial"
	auto_layout_button.pressed.connect(func() -> void:
		if page != null and page.has_method("feat_auto_layout"):
			page.feat_auto_layout()
	)
	toolbar.add_child(auto_layout_button)
	board_box.add_child(toolbar)
	board_box.add_child(Ui.wrapped_muted("Clic : ouvrir le nœud dans l'inspecteur (nom, type, conditions de déblocage, récompenses) · Glisser : déplacer · Maj+clic sur un autre nœud : ajouter/retirer un prérequis (le nœud sélectionné exige le nœud cliqué). Feat Board stocké dans l'espèce (feat_nodes / requires / rewards)."))
	var graph := VayloraFeatBoardGraph.new()
	graph.name = "FeatBoardGraph"
	graph.setup(page, id, feat_nodes)
	board_box.add_child(graph)

	# ---- Base stats / capture --------------------------------------------------
	var card := _card()
	box.add_child(card["panel"])
	var card_box: VBoxContainer = card["box"]
	card_box.add_child(Ui.section("STATISTIQUES DE BASE"))
	card_box.add_child(_stat_tiles([
		["PV", int(data.get("hp", 0))],
		["AP", int(data.get("ap", 0))],
		["MP", int(data.get("mp", 0))],
		["Readiness", "%.1f s" % float(data.get("readiness_seconds", 0.0))],
		["Attaque", int(data.get("attack", 0))],
		["Défense", int(data.get("defense", 0))],
		["Critique", "%d %%" % int(round(float(data.get("crit_chance", 0.0)) * 100.0))],
	]))
	card_box.add_child(Ui.divider())
	_kv(card_box, "Attaque de base", _ref_name(pack, D.TYPE_ABILITY, str(data.get("base_ability", ""))))
	var capture_count_text := "—"
	if data.get("capture_conditions", []) is Array:
		capture_count_text = "%d condition(s) requise(s) (ET)" % (data.get("capture_conditions", []) as Array).size()
	_kv(card_box, "Condition de capture", capture_count_text)

	var capture_card := _card()
	box.add_child(capture_card["panel"])
	var capture_box: VBoxContainer = capture_card["box"]
	capture_box.add_child(Ui.section("CONDITIONS DE CAPTURE"))
	var capture_lines: Array = []
	if data.get("capture_conditions", []) is Array:
		for condition in data.get("capture_conditions", []):
			if condition is Dictionary:
				capture_lines.append(_condition_text(condition))
	_bullets(capture_box, capture_lines, "Aucune condition de capture.")
	_id_footer(box, "Espèce", id, pack)
	return built["root"]


# ---------------------------------------------------------------------------
# AI profile
# ---------------------------------------------------------------------------

static func ai_preview(page, id: String, data: Dictionary) -> Control:
	var built := _root()
	var box: VBoxContainer = built["box"]
	var pack: VoxelContentPack = page.pack
	_title_row(box, str(data.get("name", id)), [
		[D.choice_label(D.AI_ARCHETYPE_CHOICES, str(data.get("archetype", ""))), Color("#A78BFA")],
		["IA tactique", Color("#38BDF8")],
	])
	var card := _card()
	box.add_child(card["panel"])
	var card_box: VBoxContainer = card["box"]
	card_box.add_child(Ui.section("COMPORTEMENT"))
	_kv(card_box, "Ciblage", D.choice_label(D.AI_TARGET_CHOICES, str(data.get("target_policy", ""))))
	_kv(card_box, "Déplacement", "%s · portée préférée %d–%d" % [
		D.choice_label(D.AI_MOVEMENT_CHOICES, str(data.get("movement_policy", ""))),
		int(data.get("preferred_range_min", 0)),
		int(data.get("preferred_range_max", 0)),
	])
	_kv(card_box, "Réserves", "%d AP · %d MP" % [int(data.get("ap_reserve", 0)), int(data.get("mp_reserve", 0))])
	_kv(card_box, "Agressivité / prudence", "%d %% / %d %%" % [int(round(float(data.get("aggression", 0.0)) * 100.0)), int(round(float(data.get("caution", 0.0)) * 100.0))])
	_kv(card_box, "Focus fire", "oui" if bool(data.get("focus_fire", false)) else "non")
	_kv(card_box, "Terrain / fin de tour", "utilise le terrain" if bool(data.get("use_terrain", true)) else "ignore le terrain")
	_kv(card_box, "Readiness", D.choice_label(D.AI_READINESS_CHOICES, str(data.get("readiness_behavior", ""))))
	_kv(card_box, "Capture", D.choice_label(D.AI_CAPTURE_CHOICES, str(data.get("capture_behavior", ""))))
	_kv(card_box, "Fuite", "sous %d %% PV" % int(data.get("flee_hp_percent", 0)))
	_kv(card_box, "Repli", D.choice_label(D.AI_FALLBACK_CHOICES, str(data.get("fallback_action", ""))))
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	var rules_card := _card()
	box.add_child(rules_card["panel"])
	var rules_box: VBoxContainer = rules_card["box"]
	rules_box.add_child(Ui.section("RÈGLES D'ATTAQUE"))
	var raw_rules = data.get("ability_rules", [])
	var rules: Array = []
	if raw_rules is Array:
		for rule in raw_rules:
			if rule is Dictionary:
				rules.append(rule)
	rules.sort_custom(func(a, b): return int(a.get("priority", 0)) > int(b.get("priority", 0)))
	if rules.is_empty():
		rules_box.add_child(Ui.wrapped_muted("Aucune règle : le repli est utilisé."))
	else:
		for rule in rules:
			var row := Ui.hbox(8)
			row.add_child(Ui.badge("P%d" % int(rule.get("priority", 0)), Color("#F59E0B")))
			var ability_label := Ui.label(_ref_name(pack, D.TYPE_ABILITY, str(rule.get("ability", ""))), "BoldLabel")
			ability_label.custom_minimum_size.x = 240
			ability_label.clip_text = true
			ability_label.tooltip_text = ability_label.text
			row.add_child(ability_label)
			var condition_label := Ui.label("%s (seuil %d)" % [
				D.choice_label(D.AI_RULE_CONDITION_CHOICES, str(rule.get("condition", ""))),
				int(rule.get("threshold", 0)),
			], "BodyLabel")
			condition_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			condition_label.clip_text = true
			row.add_child(condition_label)
			rules_box.add_child(row)
	_id_footer(box, "IA de créature", id, pack)
	return built["root"]


# ---------------------------------------------------------------------------
# Unique creature
# ---------------------------------------------------------------------------

static func creature_preview(page, id: String, data: Dictionary) -> Control:
	var built := _root()
	var box: VBoxContainer = built["box"]
	var pack: VoxelContentPack = page.pack
	var compiled: Dictionary = data
	if pack != null:
		var built_value = pack.build_content(D.TYPE_CREATURE, id)
		if built_value is Dictionary:
			compiled = built_value
	var species_id := str(data.get("species", ""))
	var species := pack.get_content_def(D.TYPE_SPECIES, species_id) if pack != null else {}
	var title_row := Ui.hbox(8)
	title_row.add_child(_swatch(data.get("tint", species.get("tint", [1, 1, 1, 1])), Vector2(22, 22)))
	var title := Ui.title(str(data.get("name", id)))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	title_row.add_child(Ui.badge(D.choice_label(D.CREATURE_ROLE_CHOICES, str(data.get("role", "wild"))), Color("#F59E0B")))
	if not species.is_empty():
		title_row.add_child(Ui.badge(D.choice_label(D.ELEMENT_CHOICES, str(species.get("element", "neutral"))), Color("#38BDF8")))
	box.add_child(title_row)
	box.add_child(Ui.wrapped_muted("Espèce : %s · IA : %s · Échelle ×%.2f" % [
		_ref_name(pack, D.TYPE_SPECIES, species_id),
		_ref_name(pack, D.TYPE_AI, str(data.get("ai_profile", ""))),
		float(data.get("scale", 1.0)),
	]))
	var stats_card := _card()
	box.add_child(stats_card["panel"])
	var stats_box: VBoxContainer = stats_card["box"]
	stats_box.add_child(Ui.section("STATISTIQUES EFFECTIVES"))
	var effective: Dictionary = compiled.get("effective_stats", {}) if compiled.get("effective_stats", {}) is Dictionary else {}
	if effective.is_empty():
		stats_box.add_child(Ui.wrapped_muted("Espèce introuvable : impossible de calculer les statistiques."))
	else:
		stats_box.add_child(_stat_tiles([
			["PV", "%d" % int(effective.get("hp", 0))],
			["AP", "%d" % int(effective.get("ap", 0))],
			["MP", "%d" % int(effective.get("mp", 0))],
			["Readiness", "%.2f s" % float(effective.get("readiness_seconds", 0.0))],
			["Attaque", "%d" % int(effective.get("attack", 0))],
			["Défense", "%d" % int(effective.get("defense", 0))],
			["Critique", "%d %%" % int(round(float(effective.get("crit_chance", 0.0)) * 100.0))],
		]))
	var mods_row := Ui.hbox(6)
	mods_row.add_child(Ui.muted("Modificateurs :"))
	var mod_parts: Array = []
	if int(data.get("mod_hp", 0)) != 0:
		mod_parts.append("PV %+d" % int(data.get("mod_hp", 0)))
	if int(data.get("mod_attack", 0)) != 0:
		mod_parts.append("ATQ %+d" % int(data.get("mod_attack", 0)))
	if int(data.get("mod_defense", 0)) != 0:
		mod_parts.append("DEF %+d" % int(data.get("mod_defense", 0)))
	if int(data.get("mod_ap", 0)) != 0:
		mod_parts.append("AP %+d" % int(data.get("mod_ap", 0)))
	if int(data.get("mod_mp", 0)) != 0:
		mod_parts.append("MP %+d" % int(data.get("mod_mp", 0)))
	if not is_zero_approx(float(data.get("mod_readiness_seconds", 0.0))):
		mod_parts.append("Readiness %+.2f s" % float(data.get("mod_readiness_seconds", 0.0)))
	mods_row.add_child(Ui.label(", ".join(PackedStringArray(mod_parts)) if not mod_parts.is_empty() else "aucun", "BodyLabel"))
	stats_box.add_child(mods_row)
	var feats_card := _card()
	box.add_child(feats_card["panel"])
	var feats_box: VBoxContainer = feats_card["box"]
	feats_box.add_child(Ui.section("FEAT BOARD DÉBLOQUÉ"))
	var unlocked: Array = compiled.get("unlocked_feats", []) if compiled.get("unlocked_feats", []) is Array else []
	var feat_lines: Array = []
	for entry in unlocked:
		if entry is Dictionary:
			var kind_id := D.normalize_feat_kind(str(entry.get("kind", "")))
			var line := "%s (cercle %d · %s" % [
				str(entry.get("name", entry.get("id", ""))),
				int(entry.get("circle", 0)),
				D.choice_label(D.FEAT_KIND_CHOICES, kind_id),
			]
			if kind_id == "form":
				line += " · tier %d" % int(entry.get("tier", 1))
			line += ")"
			var reward_parts: Array = []
			for reward_variant in entry.get("rewards", []):
				if not (reward_variant is Dictionary):
					continue
				var reward: Dictionary = reward_variant
				match str(reward.get("type", "")):
					"stat":
						reward_parts.append("%s %s" % [D.choice_label(D.FEAT_STAT_CHOICES, str(reward.get("stat", ""))), _signed(float(reward.get("modifier", 0.0)))])
					"ability":
						reward_parts.append("Attaque : %s" % _ref_name(pack, D.TYPE_ABILITY, str(reward.get("ability", ""))))
					"passive":
						reward_parts.append("Passif : %s" % str(reward.get("passive", "")))
					"form":
						reward_parts.append("Forme : %s" % _ref_name(pack, D.TYPE_SPECIES, str(reward.get("species", ""))))
			if not reward_parts.is_empty():
				line += " — " + ", ".join(PackedStringArray(reward_parts))
			feat_lines.append(line)
	_bullets(feats_box, feat_lines, "Aucun nœud supplémentaire débloqué.")
	var abilities: Array = compiled.get("abilities", []) if compiled.get("abilities", []) is Array else []
	var ability_names: Array = []
	for ability_id in abilities:
		ability_names.append(_ref_name(pack, D.TYPE_ABILITY, str(ability_id)))
	feats_box.add_child(Ui.divider())
	_kv(feats_box, "Attaques", ", ".join(PackedStringArray(ability_names)) if not ability_names.is_empty() else "—")
	var passive_names: Array = []
	if compiled.get("passives", []) is Array:
		for passive_id in compiled.get("passives", []):
			passive_names.append(str(passive_id))
	if not passive_names.is_empty():
		_kv(feats_box, "Passifs", ", ".join(PackedStringArray(passive_names)))
	var form_names: Array = []
	if compiled.get("forms", []) is Array:
		for form_species in compiled.get("forms", []):
			form_names.append(_ref_name(pack, D.TYPE_SPECIES, str(form_species)))
	if not form_names.is_empty():
		_kv(feats_box, "Formes", ", ".join(PackedStringArray(form_names)))
	if not species.is_empty() and species.get("capture_conditions", []) is Array:
		var capture_lines: Array = []
		for condition in species.get("capture_conditions", []):
			if condition is Dictionary:
				capture_lines.append(_condition_text(condition))
		feats_box.add_child(Ui.divider())
		feats_box.add_child(Ui.section("CAPTURE (ESPÈCE)"))
		_bullets(feats_box, capture_lines, "Aucune condition.")
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	_id_footer(box, "Créature unique", id, pack)
	return built["root"]


# ---------------------------------------------------------------------------
# Encounter (9 teams)
# ---------------------------------------------------------------------------

static func _creature_chip_text(pack: VoxelContentPack, creature_id: String) -> String:
	if pack == null:
		return creature_id
	var creature := pack.get_content_def(D.TYPE_CREATURE, creature_id)
	if creature.is_empty():
		return "%s (introuvable)" % creature_id
	var species_name := VayloraContent.def_name(pack, D.TYPE_SPECIES, str(creature.get("species", "")))
	return "%s · %s" % [str(creature.get("name", creature_id)), species_name]


static func encounter_preview(page, id: String, data: Dictionary) -> Control:
	var built := _root()
	var box: VBoxContainer = built["box"]
	var pack: VoxelContentPack = page.pack
	var kind := str(data.get("kind", "wild"))
	var kind_color: Color = KIND_COLORS.get(kind, Color("#38BDF8"))
	var title_row := Ui.hbox(8)
	var title := Ui.title(str(data.get("name", id)))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title_row.add_child(title)
	title_row.add_child(Ui.badge(D.choice_label(D.ENCOUNTER_KIND_CHOICES, kind), kind_color))
	title_row.add_child(Ui.badge("Fuite : oui" if bool(data.get("can_flee", true)) else "Fuite : non", Color("#34D399") if bool(data.get("can_flee", true)) else Color("#F87171")))
	box.add_child(title_row)
	var info_card := _card()
	box.add_child(info_card["panel"])
	var info_box: VBoxContainer = info_card["box"]
	var trainer_name := str(data.get("trainer_name", "")).strip_edges()
	var trainer_title := str(data.get("trainer_title", "")).strip_edges()
	if trainer_name != "" or trainer_title != "":
		var trainer_text := trainer_name
		if trainer_title != "":
			trainer_text = "%s — %s" % [trainer_name, trainer_title] if trainer_name != "" else trainer_title
		_kv(info_box, "Dresseur / champion", trainer_text)
	_kv(info_box, "Arène", _ref_name(pack, D.TYPE_ARENA, str(data.get("arena", ""))))
	_kv(info_box, "Ville", _ref_name(pack, D.TYPE_TOWN, str(data.get("town", ""))))
	if str(data.get("badge_id", "")) != "":
		_kv(info_box, "Badge", str(data.get("badge_id", "")))
	var intro := str(data.get("intro_text", "")).strip_edges()
	if intro != "":
		info_box.add_child(Ui.divider())
		info_box.add_child(Ui.wrapped_muted("« %s »" % intro))
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	box.add_child(Ui.section("LES 9 ÉQUIPES"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var raw_teams = data.get("teams", [])
	var teams: Array = raw_teams if raw_teams is Array else []
	var require_all := kind in ["champion", "league_elite", "league_champion"]
	for index in D.TEAM_COUNT:
		var card := _card()
		if index < teams.size() and teams[index] is Dictionary:
			var team: Dictionary = teams[index]
			var members = team.get("creatures", [])
			var member_list: Array = members if members is Array else []
			var count := member_list.size()
			var team_box: VBoxContainer = card["box"]
			var header := Ui.hbox(4)
			var team_title := Ui.label("Équipe %d" % (index + 1), "BoldLabel")
			team_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			header.add_child(team_title)
			var count_color := Color("#34D399") if count > 0 else (Color("#F87171") if (index == 0 or require_all) else Color("#64748B"))
			header.add_child(Ui.badge("%d/%d" % [count, D.MAX_TEAM_MEMBERS], count_color))
			team_box.add_child(header)
			team_box.add_child(Ui.muted(D.team_tier_label(index)))
			if member_list.is_empty():
				team_box.add_child(Ui.wrapped_muted("— vide —" if not (index == 0 or require_all) else "— obligatoire —"))
			else:
				for member in member_list:
					var member_label := Ui.label(_creature_chip_text(pack, str(member)), "BodyLabel")
					member_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					team_box.add_child(member_label)
		else:
			var missing_box: VBoxContainer = card["box"]
			missing_box.add_child(Ui.label("Équipe %d" % (index + 1), "BoldLabel"))
			missing_box.add_child(Ui.muted(D.team_tier_label(index)))
			missing_box.add_child(Ui.wrapped_muted("— absente —"))
		grid.add_child(card["panel"])
	box.add_child(grid)
	var helper_parts: Array = []
	helper_parts.append("Sélection par badges : équipe 1 = 0 badge … équipe 8 = 7 badges, équipe 9 = 8 badges et plus (repli vers le palier inférieur non vide).")
	if kind == "wild":
		helper_parts.append("Sauvage : l'équipe 1 suffit, les paliers suivants sont optionnels.")
	elif require_all:
		helper_parts.append("Toutes les 9 équipes sont obligatoires pour ce type de combat.")
	box.add_child(Ui.wrapped_muted(" ".join(PackedStringArray(helper_parts))))
	_id_footer(box, "Combat", id, pack)
	return built["root"]


# ---------------------------------------------------------------------------
# Arena + town
# ---------------------------------------------------------------------------

static func _prefab_section(box: VBoxContainer, pack: VoxelContentPack, prefab_id: String, marker: String, empty_text: String) -> void:
	if prefab_id.strip_edges() == "":
		box.add_child(Ui.wrapped_muted(empty_text))
		return
	var prefab_data := D.load_prefab(prefab_id)
	var status_text := "prefab introuvable dans %s" % D.prefab_dir
	if not prefab_data.is_empty():
		status_text = "%d blocs · %d marqueurs" % [
			(prefab_data.get("blocks", []) as Array).size() if prefab_data.get("blocks", []) is Array else 0,
			(prefab_data.get("markers", []) as Array).size() if prefab_data.get("markers", []) is Array else 0,
		]
	_kv(box, "Prefab", "%s — %s" % [prefab_id, status_text], Color("#E2E8F0") if not prefab_data.is_empty() else Color("#F87171"))
	var map := VayloraPrefabMap.new()
	map.custom_minimum_size = Vector2(0, 250)
	map.setup(prefab_data, pack, marker)
	box.add_child(map)
	if not prefab_data.is_empty():
		var markers = prefab_data.get("markers", [])
		if markers is Array and not markers.is_empty():
			var marker_lines: Array = []
			for marker_data in markers:
				if marker_data is Dictionary:
					var pos = marker_data.get("position", [0, 0, 0])
					marker_lines.append("%s — %s (%s)" % [
						str(marker_data.get("tag", "")),
						str(marker_data.get("text", "")),
						"%.0f, %.0f, %.0f" % [float(pos[0]), float(pos[1]), float(pos[2])] if pos is Array and pos.size() >= 3 else "?",
					])
			_bullets(box, marker_lines)


static func arena_preview(page, id: String, data: Dictionary) -> Control:
	var built := _root()
	var box: VBoxContainer = built["box"]
	var pack: VoxelContentPack = page.pack
	var title_row := Ui.hbox(8)
	title_row.add_child(_swatch(data.get("theme_color", [1, 1, 1, 1]), Vector2(22, 22)))
	var title := Ui.title(str(data.get("name", id)))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	title_row.add_child(Ui.badge(str(data.get("badge_name", "Badge")), Color("#F59E0B")))
	box.add_child(title_row)
	var info_card := _card()
	box.add_child(info_card["panel"])
	var info_box: VBoxContainer = info_card["box"]
	_kv(info_box, "Badge", str(data.get("badge_id", "—")))
	_kv(info_box, "Ville", _ref_name(pack, D.TYPE_TOWN, str(data.get("town", ""))))
	_kv(info_box, "Biome", _ref_name(pack, D.TYPE_BIOME, str(data.get("biome", ""))))
	_kv(info_box, "Champion", _ref_name(pack, D.TYPE_ENCOUNTER, str(data.get("champion", ""))))
	_kv(info_box, "Marqueur d'entrée", str(data.get("interior_marker", "entry")))
	_kv(info_box, "Musique / ordre", "%s · %d" % [str(data.get("music", "—")), int(data.get("order_index", 0))])
	if str(data.get("exterior_prefab", "")) != "":
		_kv(info_box, "Prefab extérieur", str(data.get("exterior_prefab", "")))
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	var prefab_card := _card()
	box.add_child(prefab_card["panel"])
	var prefab_box: VBoxContainer = prefab_card["box"]
	prefab_box.add_child(Ui.section("INTÉRIEUR DU BÂTIMENT (PREFAB)"))
	_prefab_section(prefab_box, pack, str(data.get("interior_prefab", "")), str(data.get("interior_marker", "")), "Aucun prefab intérieur sélectionné : choisissez un prefab créé dans le Studio.")
	_id_footer(box, "Arène", id, pack)
	return built["root"]


static func town_preview(page, id: String, data: Dictionary) -> Control:
	var built := _root()
	var box: VBoxContainer = built["box"]
	var pack: VoxelContentPack = page.pack
	var title_row := Ui.hbox(8)
	title_row.add_child(_swatch(data.get("theme_color", [1, 1, 1, 1]), Vector2(22, 22)))
	var title := Ui.title(str(data.get("name", id)))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	if bool(data.get("heal", true)):
		title_row.add_child(Ui.badge("Soin", Color("#34D399")))
	if bool(data.get("reserve", true)):
		title_row.add_child(Ui.badge("Réserve", Color("#38BDF8")))
	box.add_child(title_row)
	var info_card := _card()
	box.add_child(info_card["panel"])
	var info_box: VBoxContainer = info_card["box"]
	_kv(info_box, "Biome", _ref_name(pack, D.TYPE_BIOME, str(data.get("biome", ""))))
	_kv(info_box, "Arène", _ref_name(pack, D.TYPE_ARENA, str(data.get("arena", ""))))
	_kv(info_box, "Marqueur de spawn", str(data.get("spawn_marker", "spawn")))
	_kv(info_box, "Musique / ordre", "%s · %d" % [str(data.get("music", "—")), int(data.get("order_index", 0))])
	var connection_names: Array = []
	if data.get("connections", []) is Array:
		for connection in data.get("connections", []):
			connection_names.append(_ref_name(pack, D.TYPE_TOWN, str(connection)))
	_kv(info_box, "Connexions", ", ".join(PackedStringArray(connection_names)) if not connection_names.is_empty() else "—")
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	var prefab_card := _card()
	box.add_child(prefab_card["panel"])
	var prefab_box: VBoxContainer = prefab_card["box"]
	prefab_box.add_child(Ui.section("PREFAB DE VILLE"))
	_prefab_section(prefab_box, pack, str(data.get("prefab", "")), str(data.get("spawn_marker", "")), "Aucun prefab de ville sélectionné (optionnel).")
	_id_footer(box, "Ville", id, pack)
	return built["root"]


# ---------------------------------------------------------------------------
# Biome + sub-biomes
# ---------------------------------------------------------------------------

static func biome_preview(page, id: String, data: Dictionary) -> Control:
	var built := _root()
	var box: VBoxContainer = built["box"]
	var pack: VoxelContentPack = page.pack
	var title_row := Ui.hbox(8)
	title_row.add_child(_swatch(data.get("grass_tint", [0.42, 0.72, 0.35, 1.0]), Vector2(22, 22)))
	var title := Ui.title(str(data.get("name", id)))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	title_row.add_child(Ui.badge(D.choice_label(D.BIOME_WEATHER_CHOICES, str(data.get("weather", "clear"))), Color("#38BDF8")))
	title_row.add_child(Ui.badge("%d voxels / palier" % int(data.get("height_step", 5)), Color("#F59E0B")))
	box.add_child(title_row)
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	var climate_card := _card()
	box.add_child(climate_card["panel"])
	var climate_box: VBoxContainer = climate_card["box"]
	climate_box.add_child(Ui.section("CLIMAT"))
	climate_box.add_child(_stat_tiles([
		["Température", "%+.2f" % float(data.get("temperature", 0.0))],
		["Humidité", "%.2f" % float(data.get("humidity", 0.0))],
		["Arbres", int(data.get("tree_density", 0))],
		["Surface", _ref_name(pack, "voxel", str(data.get("surface_voxel", "")))],
	]))

	# ---- Relief: Perlin layers, 5-voxel plateaus, stairs/slopes ---------------
	var height_card := _card()
	box.add_child(height_card["panel"])
	var height_box: VBoxContainer = height_card["box"]
	height_box.add_child(Ui.section("RELIEF — PERLIN, PALIERS DE %d VOXELS, ESCALIERS ET PENTES" % int(data.get("height_step", 5))))
	var heights := VayloraContent.biome_level_heights(data)
	var heights_text := " / ".join(PackedStringArray(_int_array_to_strings(heights)))
	height_box.add_child(_stat_tiles([
		["Hauteur de base", str(int(data.get("base_height", 8)))],
		["Paliers", str(int(data.get("height_levels", 4)))],
		["Hauteurs (y)", heights_text],
		["Largeur route", "%d tuiles" % int(data.get("road_width", 3))],
	]))
	var height_map := VayloraBiomeHeightMap.new()
	height_map.name = "BiomeHeightMap"
	height_map.setup(data, pack, 1337)
	height_box.add_child(height_map)
	var perlin_lines: Array = []
	if data.get("perlin_layers", []) is Array:
		for layer_variant in data.get("perlin_layers", []):
			if not (layer_variant is Dictionary):
				continue
			var layer: Dictionary = layer_variant
			perlin_lines.append("graine %+d · fréquence %.4f · %d octave(s) · persistance %.2f · lacunarité %.2f · poids %.2f · offset %.2f" % [
				int(layer.get("seed_offset", 0)),
				float(layer.get("frequency", 0.02)),
				int(layer.get("octaves", 2)),
				float(layer.get("persistence", 0.5)),
				float(layer.get("lacunarity", 2.0)),
				float(layer.get("weight", 1.0)),
				float(layer.get("offset", 0.0)),
			])
	height_box.add_child(Ui.section("COUCHES DE PERLIN (%d)" % perlin_lines.size()))
	_bullets(height_box, perlin_lines, "Aucune couche de Perlin.")
	var stairs_names: Array = []
	if data.get("stairs_voxels", []) is Array:
		for value in data.get("stairs_voxels", []):
			stairs_names.append(_ref_name(pack, "voxel", str(value)))
	var slope_names: Array = []
	if data.get("slope_voxels", []) is Array:
		for value in data.get("slope_voxels", []):
			slope_names.append(_ref_name(pack, "voxel", str(value)))
	_kv(height_box, "Escaliers", ", ".join(PackedStringArray(stairs_names)) if not stairs_names.is_empty() else "—")
	_kv(height_box, "Pentes", ", ".join(PackedStringArray(slope_names)) if not slope_names.is_empty() else "—")

	# ---- Geological strata + roads -------------------------------------------
	var geology_card := _card()
	box.add_child(geology_card["panel"])
	var geology_box: VBoxContainer = geology_card["box"]
	geology_box.add_child(Ui.section("STRATES GÉOLOGIQUES (HAUT → BAS)"))
	var strata_lines: Array = []
	if data.get("strata", []) is Array:
		for layer_variant in data.get("strata", []):
			if not (layer_variant is Dictionary):
				continue
			var layer: Dictionary = layer_variant
			var thickness := int(layer.get("thickness", 0))
			strata_lines.append("%s — %s × %s" % [
				str(layer.get("name", "Strate")),
				_ref_name(pack, "voxel", str(layer.get("voxel", ""))),
				"∞" if thickness == 0 else str(thickness),
			])
	_bullets(geology_box, strata_lines, "Aucune strate géologique.")
	geology_box.add_child(Ui.divider())
	geology_box.add_child(Ui.section("ROUTES — BLOCS PONDÉRÉS"))
	var road_lines: Array = []
	var road_total := 0.0
	if data.get("road_blocks", []) is Array:
		for road_variant in data.get("road_blocks", []):
			if road_variant is Dictionary and (road_variant.get("weight", 1.0) is int or road_variant.get("weight", 1.0) is float):
				road_total += float(road_variant.get("weight", 1.0))
	if data.get("road_blocks", []) is Array:
		for road_variant in data.get("road_blocks", []):
			if not (road_variant is Dictionary):
				continue
			var road: Dictionary = road_variant
			var weight := float(road.get("weight", 1.0)) if (road.get("weight", 1.0) is int or road.get("weight", 1.0) is float) else 1.0
			var chance := int(round(weight / road_total * 100.0)) if road_total > 0.0 else 0
			road_lines.append("%s — poids %.2f (%d %%)" % [_ref_name(pack, "voxel", str(road.get("voxel", ""))), weight, chance])
	_bullets(geology_box, road_lines, "Aucun bloc de route.")

	# ---- Sub-biomes: wild table + prefabs / wild bushes -----------------------
	var sub_biomes = data.get("sub_biomes", [])
	var sub_list: Array = sub_biomes if sub_biomes is Array else []
	var total_sub_weight := 0.0
	for sub in sub_list:
		if sub is Dictionary:
			var weight = sub.get("weight", 1.0)
			if weight is int or weight is float:
				total_sub_weight += float(weight)
	var sub_header := Ui.section("SOUS-BIOMES, COMBATS SAUVAGES ET PREFABS (%d)" % sub_list.size())
	sub_header.name = "BiomeSubBiomesHeader"
	box.add_child(sub_header)
	if sub_list.is_empty():
		box.add_child(Ui.wrapped_muted("Aucun sous-biome défini."))
	for sub_index in sub_list.size():
		var sub = sub_list[sub_index]
		if not (sub is Dictionary):
			continue
		var card := _card()
		var sub_card_panel: Control = card["panel"]
		sub_card_panel.name = "BiomeSubBiome_%d" % sub_index
		box.add_child(sub_card_panel)
		var card_box: VBoxContainer = card["box"]
		var header := Ui.hbox(6)
		var sub_name := Ui.label(str(sub.get("name", "Sous-biome %d" % (sub_index + 1))), "BoldLabel")
		sub_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(sub_name)
		var weight := float(sub.get("weight", 1.0)) if (sub.get("weight", 1.0) is int or sub.get("weight", 1.0) is float) else 1.0
		var share := (weight / total_sub_weight * 100.0) if total_sub_weight > 0.0 else 0.0
		header.add_child(Ui.badge("poids %.2f · %d %%" % [weight, int(round(share))], Color("#A78BFA")))
		header.add_child(Ui.badge("badges %d–%d" % [int(sub.get("min_badges", 0)), int(sub.get("max_badges", D.MAX_BADGES))], Color("#F59E0B")))
		card_box.add_child(header)
		var sub_id := str(sub.get("id", ""))
		var meta := "id : %s · taux de rencontre %.1f %% · surface %s" % [
			sub_id,
			float(sub.get("encounter_rate", 0.0)),
			_ref_name(pack, "voxel", str(sub.get("surface_voxel", ""))),
		]
		card_box.add_child(Ui.wrapped_muted(meta))
		var entries = sub.get("wild_encounters", [])
		var entry_list: Array = entries if entries is Array else []
		if entry_list.is_empty():
			card_box.add_child(Ui.wrapped_muted("Aucun combat sauvage dans ce sous-biome."))
		else:
			var total_wild_weight := 0.0
			for entry in entry_list:
				if entry is Dictionary and (entry.get("weight", 1.0) is int or entry.get("weight", 1.0) is float):
					total_wild_weight += float(entry.get("weight", 1.0))
			for entry in entry_list:
				if not (entry is Dictionary):
					continue
				var row := Ui.hbox(6)
				var entry_weight := float(entry.get("weight", 1.0)) if (entry.get("weight", 1.0) is int or entry.get("weight", 1.0) is float) else 1.0
				var chance := int(round(entry_weight / total_wild_weight * 100.0)) if total_wild_weight > 0.0 else 0
				row.add_child(Ui.badge("%d %%" % chance, Color("#34D399")))
				var encounter_label := Ui.label(_ref_name(pack, D.TYPE_ENCOUNTER, str(entry.get("encounter", ""))), "BodyLabel")
				encounter_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				encounter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				row.add_child(encounter_label)
				var filters := "badges %d–%d · %s · %s" % [
					int(entry.get("min_badges", 0)),
					int(entry.get("max_badges", D.MAX_BADGES)),
					D.choice_label(D.TIME_CHOICES, str(entry.get("time", "any"))),
					D.choice_label(D.ENCOUNTER_WEATHER_CHOICES, str(entry.get("weather", "any"))),
				]
				var filter_label := Ui.muted(filters)
				filter_label.custom_minimum_size.x = 190
				filter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				row.add_child(filter_label)
				card_box.add_child(row)
		# Sub-biome prefabs (only defined on sub-biomes) + wild bush encounters.
		var prefabs = sub.get("prefabs", [])
		var prefab_list: Array = prefabs if prefabs is Array else []
		card_box.add_child(Ui.divider())
		card_box.add_child(Ui.muted("Prefabs du sous-biome (%d)" % prefab_list.size()))
		if prefab_list.is_empty():
			card_box.add_child(Ui.wrapped_muted("Aucun prefab placé dans ce sous-biome."))
		for prefab_index in prefab_list.size():
			var prefab_entry = prefab_list[prefab_index]
			if not (prefab_entry is Dictionary):
				continue
			var prefab_id := str(prefab_entry.get("prefab", ""))
			var prefab_data := D.load_prefab(prefab_id)
			var prefab_name := str(prefab_data.get("name", prefab_id))
			var prefab_weight := float(prefab_entry.get("weight", 1.0)) if (prefab_entry.get("weight", 1.0) is int or prefab_entry.get("weight", 1.0) is float) else 1.0
			var prefab_row := Ui.hbox(6)
			prefab_row.add_child(Ui.badge("poids %.2f" % prefab_weight, Color("#38BDF8")))
			var prefab_label := Ui.label("%s (%s)" % [prefab_name, prefab_id], "BoldLabel")
			prefab_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			prefab_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			prefab_row.add_child(prefab_label)
			if bool(prefab_entry.get("has_wild_bushes", false)):
				prefab_row.add_child(Ui.badge("Buisson sauvage · %s" % str(prefab_entry.get("bush_marker", "bush")), Color("#F59E0B")))
			card_box.add_child(prefab_row)
			if bool(prefab_entry.get("has_wild_bushes", false)):
				var bush_entries = prefab_entry.get("bush_wild_encounters", [])
				var bush_list: Array = bush_entries if bush_entries is Array else []
				var bush_total := 0.0
				for bush in bush_list:
					if bush is Dictionary and (bush.get("weight", 1.0) is int or bush.get("weight", 1.0) is float):
						bush_total += float(bush.get("weight", 1.0))
				if bush_list.is_empty():
					card_box.add_child(Ui.wrapped_muted("Aucun combat de buisson défini."))
				for bush in bush_list:
					if not (bush is Dictionary):
						continue
					var bush_weight := float(bush.get("weight", 1.0)) if (bush.get("weight", 1.0) is int or bush.get("weight", 1.0) is float) else 1.0
					var bush_chance := int(round(bush_weight / bush_total * 100.0)) if bush_total > 0.0 else 0
					var bush_row := Ui.hbox(6)
					bush_row.add_child(Ui.badge("%d %%" % bush_chance, Color("#F59E0B")))
					var bush_label := Ui.label("Buisson → %s" % _ref_name(pack, D.TYPE_ENCOUNTER, str(bush.get("encounter", ""))), "BodyLabel")
					bush_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					bush_row.add_child(bush_label)
					var bush_filters := "poids %.2f · badges %d–%d" % [bush_weight, int(bush.get("min_badges", 0)), int(bush.get("max_badges", D.MAX_BADGES))]
					var bush_filter_label := Ui.muted(bush_filters)
					bush_filter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
					bush_row.add_child(bush_filter_label)
					card_box.add_child(bush_row)
	_id_footer(box, "Biome", id, pack)
	return built["root"]


static func _int_array_to_strings(values: Array) -> Array:
	var out: Array = []
	for value in values:
		out.append(str(value))
	return out


# ---------------------------------------------------------------------------
# Region
# ---------------------------------------------------------------------------

static func region_preview(page, id: String, data: Dictionary) -> Control:
	var built := _root()
	var box: VBoxContainer = built["box"]
	var pack: VoxelContentPack = page.pack
	_title_row(box, str(data.get("name", id)), [
		["Graine %d" % int(data.get("seed", 0)), Color("#38BDF8")],
		["Ordre %d" % int(data.get("order_index", 0)), Color("#A78BFA")],
	])
	var info_card := _card()
	box.add_child(info_card["panel"])
	var info_box: VBoxContainer = info_card["box"]
	_kv(info_box, "Ville de départ", _ref_name(pack, D.TYPE_TOWN, str(data.get("start_town", ""))))
	for entry in [
		["Villes", D.TYPE_TOWN, "towns"],
		["Biomes", D.TYPE_BIOME, "biomes"],
		["Arènes", D.TYPE_ARENA, "arenas"],
		["Régions voisines", D.TYPE_REGION, "neighbors"],
	]:
		var names: Array = []
		if data.get(entry[2], []) is Array:
			for ref in data.get(entry[2], []):
				names.append(_ref_name(pack, entry[1], str(ref)))
		_kv(info_box, str(entry[0]), ", ".join(PackedStringArray(names)) if not names.is_empty() else "—")
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	_id_footer(box, "Région", id, pack)
	return built["root"]
