class_name VoxelGenerationColumn
extends RefCounted
## Cached world-column data shared by generation passes. A column is computed once for a
## given world seed (height, sampled fields, biome/rule/layer ids, pass decisions) and reused
## by every chunk and every pass that queries the same (x, z). The generator stores these in
## a bounded cache; evicted columns are recomputed deterministically if needed again.

var x: int = 0
var z: int = 0
var seed: int = 1337
## Highest solid cell Y when `has_height` is true (may be negative in negative-Y worlds).
var height: int = 0
var has_height: bool = false
## Numeric sampled fields (height, temperature, humidity, etc.) from column-providing passes.
var fields: Dictionary = {}
## Resolved column data (biome/rule id, surface/subsurface/fill voxel ids, ...).
var data: Dictionary = {}
## Per-pass memoization (anchor decisions, etc.) on this column.
var state: Dictionary = {}


func _init(p_x: int = 0, p_z: int = 0, p_seed: int = 1337) -> void:
	x = p_x
	z = p_z
	seed = p_seed


func get_field(field_name: String, fallback: float = 0.0) -> float:
	var value = fields.get(field_name, fallback)
	if value is int or value is float:
		return float(value)
	return fallback


func set_field(field_name: String, value) -> void:
	fields[field_name] = value


func get_data(key: String, fallback = null):
	if data.has(key):
		return data[key]
	return fallback


func set_data(key: String, value) -> void:
	data[key] = value


func biome_id() -> String:
	if data.has("biome_id"):
		return str(data["biome_id"])
	return str(fields.get("biome_id", ""))


func surface_id() -> int:
	return int(data.get("surface_id", -1))


func summary() -> Dictionary:
	return {
		"x": x,
		"z": z,
		"height": height,
		"has_height": has_height,
		"fields": fields.duplicate(true),
		"data": data.duplicate(true),
	}
