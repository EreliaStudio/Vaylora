class_name VayloraCreator
extends RefCounted
## Registers all Vaylora creator pages on a VoxelStudio (plus the framework visual entity
## catalogue page used by species visual references). Safe to call repeatedly.

static func install(studio: VoxelStudio, pack: VoxelContentPack = null) -> bool:
	if studio == null:
		return false
	var target_pack := pack
	if target_pack == null:
		target_pack = studio.pack
	if target_pack != null:
		VayloraContent.ensure_types(target_pack)
	VoxelVisualKit.install(target_pack, studio)
	var existing: Array = studio.get_custom_content_page_ids()
	for spec_variant in VayloraPages.all_page_specs():
		var spec: Dictionary = spec_variant
		if existing.has(str(spec.get("id", ""))):
			continue
		studio.register_content_page(spec)
		existing.append(str(spec.get("id", "")))
	return true
