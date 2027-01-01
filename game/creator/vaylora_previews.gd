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
# Ability
# ---------------------------------------------------------------------------

static func ability_preview(page, id: String, data: Dictionary) -> Control:
	var built := _root()
	var box: VBoxContainer = built["box"]
	var element := str(data.get("element", "neutral"))
	var kind := str(data.get("kind", "damage"))
	_title_row(box, str(data.get("name", id)), [
		[D.choice_label(D.ELEMENT_CHOICES, element), Color("#38BDF8")],
		[D.choice_label(D.ABILITY_KIND_CHOICES, kind), Color("#A78BFA")],
	])
	var stats := _card()
	box.add_child(stats["panel"])
	var stats_box: VBoxContainer = stats["box"]
	var range_min := int(data.get("range_min", 0))
	var range_max := int(data.get("range_max", 0))
	_kv(stats_box, "Coût", "%d AP" % int(data.get("ap_cost", 0)))
	_kv(stats_box, "Ciblage", "%s · portée %d–%d%s" % [
		D.choice_label(D.TARGET_TYPE_CHOICES, str(data.get("target_type", "enemy"))),
		range_min, range_max,
		" · ligne de vue" if bool(data.get("line_of_sight", false)) else "",
	])
	_kv(stats_box, "Puissance", "%d · %s" % [
		int(data.get("power", 0)),
		D.choice_label(D.SCALING_STAT_CHOICES, str(data.get("scaling_stat", "none"))),
	])
	_kv(stats_box, "Zone", "rayon %d" % int(data.get("area_radius", 0)))
	_kv(stats_box, "Jauge", "%+.2f s · %+.0f %%" % [float(data.get("gauge_seconds", 0.0)), float(data.get("gauge_percent", 0.0))])
	var status_id := str(data.get("status_id", ""))
	if status_id != "":
		_kv(stats_box, "Statut", "%s · %d tour(s)" % [status_id, int(data.get("status_duration", 1))])
	_kv(stats_box, "Cooldown / poussée", "%d tour(s) · %d tuile(s)" % [int(data.get("cooldown", 0)), int(data.get("push_distance", 0))])
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	_id_footer(box, "Capacité", id, page.pack)
	return built["root"]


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
	_kv(card_box, "Capacité de base", _ref_name(pack, D.TYPE_ABILITY, str(data.get("base_ability", ""))))
	var capture_count_text := "—"
	if data.get("capture_conditions", []) is Array:
		capture_count_text = "%d condition(s) requise(s) (ET)" % (data.get("capture_conditions", []) as Array).size()
	_kv(card_box, "Condition de capture", capture_count_text)
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))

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

	var board_card := _card()
	box.add_child(board_card["panel"])
	var board_box: VBoxContainer = board_card["box"]
	board_box.add_child(Ui.section("FEAT BOARD"))
	var raw_nodes = data.get("feat_nodes", [])
	var circles: Dictionary = {}
	if raw_nodes is Array:
		for node in raw_nodes:
			if node is Dictionary:
				var circle := int(node.get("circle", 0))
				if not circles.has(circle):
					circles[circle] = []
				circles[circle].append(node)
	var circle_keys: Array = circles.keys()
	circle_keys.sort()
	for circle in circle_keys:
		var circle_label := Ui.label("CERCLE %d" % int(circle), "CalloutLabel")
		board_box.add_child(circle_label)
		for node in circles[circle]:
			var node_panel := PanelContainer.new()
			var node_box := Ui.vbox(3)
			node_panel.add_child(node_box)
			var header := Ui.hbox(6)
			var node_name := Ui.label(str(node.get("name", node.get("id", "?"))), "BoldLabel")
			node_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			header.add_child(node_name)
			header.add_child(Ui.badge(D.choice_label(D.FEAT_KIND_CHOICES, str(node.get("kind", ""))), Color("#38BDF8")))
			node_box.add_child(header)
			var node_id := str(node.get("id", ""))
			var requires = node.get("requires", [])
			var requires_text := ", ".join(PackedStringArray(requires)) if requires is Array and not requires.is_empty() else "aucun"
			node_box.add_child(Ui.wrapped_muted("id : %s · requiert : %s" % [node_id, requires_text]))
			var detail_parts: Array = []
			var node_kind := str(node.get("kind", ""))
			if node_kind == "ability":
				var ability_id := str(node.get("ability", "")).strip_edges()
				if ability_id == "" and int(circle) == 0:
					ability_id = str(data.get("base_ability", ""))
				detail_parts.append("Capacité : %s" % _ref_name(pack, D.TYPE_ABILITY, ability_id))
			elif node_kind == "stat":
				detail_parts.append("%s %s" % [D.choice_label(D.FEAT_STAT_CHOICES, str(node.get("stat", ""))), _signed(float(node.get("modifier", 0.0)))])
			elif node_kind == "evolution":
				detail_parts.append("Évolution → %s" % _ref_name(pack, D.TYPE_SPECIES, str(node.get("evolution_species", ""))))
			var node_description := str(node.get("description", "")).strip_edges()
			if node_description != "":
				detail_parts.append(node_description)
			if not detail_parts.is_empty():
				var detail_label := Ui.label(" · ".join(PackedStringArray(detail_parts)), "BodyLabel")
				detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				node_box.add_child(detail_label)
			var conditions = node.get("feat_conditions", [])
			if conditions is Array and not conditions.is_empty():
				var condition_lines: Array = []
				for condition in conditions:
					if condition is Dictionary:
						condition_lines.append(_feat_condition_text(condition, pack))
				_bullets(node_box, condition_lines)
			board_box.add_child(node_panel)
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
	rules_box.add_child(Ui.section("RÈGLES DE CAPACITÉ"))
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
			var line := "%s (cercle %d · %s)" % [
				str(entry.get("name", entry.get("id", ""))),
				int(entry.get("circle", 0)),
				D.choice_label(D.FEAT_KIND_CHOICES, str(entry.get("kind", ""))),
			]
			if str(entry.get("kind", "")) == "stat":
				line += " — %s %s" % [D.choice_label(D.FEAT_STAT_CHOICES, str(entry.get("stat", ""))), _signed(float(entry.get("modifier", 0.0)))]
			elif str(entry.get("kind", "")) == "ability":
				line += " — %s" % _ref_name(pack, D.TYPE_ABILITY, str(entry.get("ability", "")))
			feat_lines.append(line)
	_bullets(feats_box, feat_lines, "Aucun nœud supplémentaire débloqué.")
	var abilities: Array = compiled.get("abilities", []) if compiled.get("abilities", []) is Array else []
	var ability_names: Array = []
	for ability_id in abilities:
		ability_names.append(_ref_name(pack, D.TYPE_ABILITY, str(ability_id)))
	feats_box.add_child(Ui.divider())
	_kv(feats_box, "Capacités", ", ".join(PackedStringArray(ability_names)) if not ability_names.is_empty() else "—")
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
	box.add_child(title_row)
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
	var description := str(data.get("description", "")).strip_edges()
	if description != "":
		box.add_child(Ui.wrapped_muted(description))
	var sub_biomes = data.get("sub_biomes", [])
	var sub_list: Array = sub_biomes if sub_biomes is Array else []
	var total_sub_weight := 0.0
	for sub in sub_list:
		if sub is Dictionary:
			var weight = sub.get("weight", 1.0)
			if weight is int or weight is float:
				total_sub_weight += float(weight)
	box.add_child(Ui.section("SOUS-BIOMES ET COMBATS SAUVAGES (%d)" % sub_list.size()))
	if sub_list.is_empty():
		box.add_child(Ui.wrapped_muted("Aucun sous-biome défini."))
	for sub_index in sub_list.size():
		var sub = sub_list[sub_index]
		if not (sub is Dictionary):
			continue
		var card := _card()
		box.add_child(card["panel"])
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
	_id_footer(box, "Biome", id, pack)
	return built["root"]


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
