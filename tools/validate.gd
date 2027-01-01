extends SceneTree
## Validates a fresh Vaylora starter pack (seeded from res://starter_pack + Vaylora seeds)
## and prints a JSON summary. Temporary pack/prefab directories are cleaned up.

func _initialize() -> void:
	call_deferred("_run")


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file_name in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file_name))
	for sub in dir.get_directories():
		_remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


func _run() -> void:
	var pack_dir := "user://vaylora_validate_pack"
	var prefab_dir := "user://vaylora_validate_prefabs"
	VayloraDefs.prefab_dir = prefab_dir
	_remove_tree(pack_dir)
	_remove_tree(prefab_dir)
	var pack := VoxelContentPack.load_or_create(pack_dir, "res://starter_pack")
	VayloraContent.install(pack, true)
	var errors := pack.validate()
	var counts := {}
	for type_id in VayloraDefs.ALL_TYPES:
		counts[type_id] = pack.get_content_defs(type_id).size()
	var prefabs: Array = []
	for prefab in PrefabStore.list_prefabs(prefab_dir):
		prefabs.append(str(prefab.get("id", "")))
	var snapshot := pack.build_snapshot(true)
	var report := {
		"ok": errors.is_empty(),
		"errors": errors,
		"counts": counts,
		"entities": pack.get_content_defs("entity").size(),
		"prefabs": prefabs,
		"snapshot_custom_types": snapshot.get("custom", {}).keys(),
		"content_hash": pack.content_hash(),
	}
	_remove_tree(pack_dir)
	_remove_tree(prefab_dir)
	print(JSON.stringify(report, "  "))
	quit(0 if errors.is_empty() else 1)
