class_name VoxelVisualEntity
extends Node3D
## Generic visual entity built from a data-only `entity` definition
## (`snapshot["custom"]["entity"][id]`): shared model (`VoxelModelInstance`), scale and a
## free key -> animation dictionary (`animations`). It contains **no gameplay** (health,
## AI, loot, feat board, equipment) and no visual-effect logic: games drive animations
## from their own gameplay scripts via `play_animation(key)` and subclass it, overriding
## `_on_definition_applied` if useful. New enemy/ally visuals are therefore pure data
## (model + scale + key -> animation dictionary) and reusable across Erelia/Vaylora.

signal animation_changed(key: String, animation_id: String)
signal animation_finished(animation_id: String)

var entity_id: String = ""
var definition: Dictionary = {}
var snapshot: Dictionary = {}
var model_instance: VoxelModelInstance
var current_animation_key: String = ""
var mesh_cache: Dictionary = {}


func _ready() -> void:
	pass


## Looks up `entity_id` in `snapshot["custom"]["entity"]` and builds the visual entity.
func setup_from_snapshot(p_snapshot: Dictionary, p_entity_id: String, p_mesh_cache: Dictionary = {}) -> bool:
	var defs: Dictionary = p_snapshot.get("custom", {}).get("entity", {})
	if not defs.has(p_entity_id):
		clear()
		return false
	return setup_definition(defs[p_entity_id], p_snapshot, p_mesh_cache, p_entity_id)


func setup_definition(p_definition: Dictionary, p_snapshot: Dictionary, p_mesh_cache: Dictionary = {}, p_entity_id: String = "") -> bool:
	clear()
	definition = p_definition.duplicate(true)
	snapshot = p_snapshot if p_snapshot != null else {}
	mesh_cache = p_mesh_cache if p_mesh_cache != null else {}
	entity_id = p_entity_id if p_entity_id != "" else str(definition.get("id", ""))
	# Normalize the free key -> animation dictionary (keys and ids trimmed, empty keys dropped).
	var animations: Dictionary = {}
	var raw_animations = definition.get("animations", {})
	if raw_animations is Dictionary:
		for key_variant in (raw_animations as Dictionary):
			var key := str(key_variant).strip_edges()
			if key != "":
				animations[key] = str((raw_animations as Dictionary)[key_variant]).strip_edges()
	definition["animations"] = animations
	var model_id := str(definition.get("model", ""))
	if model_id == "":
		return false
	model_instance = VoxelModelInstance.new()
	model_instance.name = "Model"
	add_child(model_instance)
	if not model_instance.setup_from_snapshot(snapshot, model_id, mesh_cache):
		clear()
		return false
	var scale_value = definition.get("scale", 1.0)
	var scale_factor := maxf(0.001, float(scale_value) if (scale_value is float or scale_value is int) else 1.0)
	model_instance.scale = Vector3.ONE * scale_factor
	if not model_instance.animation_finished.is_connected(_on_model_animation_finished):
		model_instance.animation_finished.connect(_on_model_animation_finished)
	_on_definition_applied(definition, snapshot)
	if has_animation("idle"):
		play_animation("idle")
	return true


## Virtual hook for subclasses: attach gameplay components, markers, audio, etc.
func _on_definition_applied(_p_definition: Dictionary, _p_snapshot: Dictionary) -> void:
	pass


func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	model_instance = null
	current_animation_key = ""
	definition = {}
	snapshot = {}
	entity_id = ""


func get_animations() -> Dictionary:
	var raw = definition.get("animations", {})
	return raw if raw is Dictionary else {}


## Returns the animation id mapped to a free key, or "" when the key is absent/empty.
func get_animation_id(key: String) -> String:
	return str(get_animations().get(key, "")).strip_edges()


func has_animation(key: String) -> bool:
	return get_animation_id(key) != ""


func get_visual_scale() -> float:
	if model_instance == null:
		return 1.0
	return model_instance.scale.x


## Strictly plays the animation mapped to `key`. Missing/unknown keys log an engine error
## (GDScript has no catchable throw) and return false; use `has_animation(key)` to probe.
func play_animation(key: String, restart: bool = false) -> bool:
	if model_instance == null:
		push_error("VoxelVisualEntity '%s': impossible de jouer l'animation '%s' (modèle absent)." % [entity_id, key])
		return false
	var animation_id := get_animation_id(key)
	if animation_id == "":
		push_error("VoxelVisualEntity '%s': clé d'animation inconnue '%s'." % [entity_id, key])
		return false
	if current_animation_key == key and model_instance.current_animation_id == animation_id and model_instance.playing and not restart:
		return true
	if not model_instance.play(animation_id, true):
		push_error("VoxelVisualEntity '%s': animation '%s' (clé '%s') introuvable dans le modèle." % [entity_id, animation_id, key])
		return false
	current_animation_key = key
	animation_changed.emit(key, animation_id)
	return true


## Picks the conventional "idle" / "walk" / "run" keys from a velocity's horizontal speed
## using definition thresholds (`walk_threshold`, `run_threshold`) when those keys exist in
## the entity's animations dictionary. Safe to call every frame: the same key is not
## restarted, and missing keys are skipped without raising.
func set_move_velocity(velocity: Vector3, restart: bool = false) -> bool:
	var speed := Vector2(velocity.x, velocity.z).length()
	var walk_value = definition.get("walk_threshold", 0.15)
	var run_value = definition.get("run_threshold", 4.0)
	var walk_threshold := maxf(0.0, float(walk_value) if (walk_value is float or walk_value is int) else 0.15)
	var run_threshold := maxf(walk_threshold, float(run_value) if (run_value is float or run_value is int) else 4.0)
	if speed <= walk_threshold:
		return play_animation("idle", restart) if has_animation("idle") else false
	if speed >= run_threshold and has_animation("run"):
		return play_animation("run", restart)
	if has_animation("walk"):
		return play_animation("walk", restart)
	if has_animation("idle"):
		return play_animation("idle", restart)
	return false


func _on_model_animation_finished(animation_id: String) -> void:
	animation_finished.emit(animation_id)
