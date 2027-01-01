class_name VayloraCreator
extends RefCounted
## Registers all Vaylora creator pages on a VoxelStudio (the home hub first, plus the
## framework visual entity catalogue page used by species visual references). Safe to call
## repeatedly.

const HubPage = preload("res://game/creator/vaylora_hub_page.gd")

const HOME_PAGE_ID := "home"

static var _studio_ref: WeakRef = null


## Home hub page spec: first page and first navigation group (Accueil).
static func home_page_spec() -> Dictionary:
	return {
		"id": HOME_PAGE_ID,
		"title": "Accueil",
		"tooltip": "Accueil : catégories de contenu, accès rapide et validation du pack",
		"script": HubPage,
		"order": -10,
		"group": "home",
		"group_title": "Accueil",
		"group_order": 0,
	}


static func install(studio: VoxelStudio, pack: VoxelContentPack = null) -> bool:
	if studio == null:
		return false
	_studio_ref = weakref(studio)
	var target_pack := pack
	if target_pack == null:
		target_pack = studio.pack
	if target_pack != null:
		VayloraContent.ensure_types(target_pack)
	var existing: Array = studio.get_custom_content_page_ids()
	if not existing.has(HOME_PAGE_ID):
		studio.register_content_page(home_page_spec())
		existing.append(HOME_PAGE_ID)
	VoxelVisualKit.install(target_pack, studio)
	existing = studio.get_custom_content_page_ids()
	for spec_variant in VayloraPages.all_page_specs():
		var spec: Dictionary = spec_variant
		if existing.has(str(spec.get("id", ""))):
			continue
		studio.register_content_page(spec)
		existing.append(str(spec.get("id", "")))
	return true


## Opens the Studio on the Vaylora home hub (content document, even if a prefab tab was active).
static func open_home(studio: VoxelStudio) -> bool:
	if studio == null:
		return false
	var editor = studio.open_content_document()
	if editor == null or editor.get_page(HOME_PAGE_ID) == null:
		return false
	editor.open_page(HOME_PAGE_ID)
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
