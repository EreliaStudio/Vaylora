class_name VayloraCreator
extends RefCounted
## Registers all Vaylora creator pages on a VoxelStudio (plus the framework visual entity
## catalogue page used by species visual references). Safe to call repeatedly.

static var _studio_ref: WeakRef = null


static func install(studio: VoxelStudio, pack: VoxelContentPack = null) -> bool:
	if studio == null:
		return false
	_studio_ref = weakref(studio)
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


## Opens a new blank Studio Prefab document (used by the prefab picker "+" button).
## Returns true when the prefab document was created.
static func request_new_prefab(prefab_name: String) -> bool:
	if _studio_ref == null:
		return false
	var studio = _studio_ref.get_ref()
	if not (studio is VoxelStudio):
		return false
	var doc: Dictionary = (studio as VoxelStudio).new_prefab_document(prefab_name)
	return not doc.is_empty()
