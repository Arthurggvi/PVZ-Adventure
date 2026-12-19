## 只在编辑器导出时发放逐项许可；没有许可或来源变化的离线资源在运行时安全回退。
@tool
extends EditorExportPlugin

const Catalog = preload("res://scripts/adventure/zombie_baked_catalog.gd")
var _allowed: Dictionary = {}

func _get_name() -> String:
	return "ZombieAppearanceBakeGuard"

func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	_allowed.clear()
	var manifest: Dictionary = Catalog.read_manifest()
	var hashes: Dictionary = {}
	for identity: String in manifest.get("entries",{}):
		var row: Variant = manifest.entries[identity]
		if row is Dictionary and row.get("path") == Catalog.ROOT + identity + ".res" and Catalog.verify_sources(row,manifest.sources,hashes):
			_allowed[identity] = row.sha256
		else:
			push_warning("离线僵尸外观过期，导出将使用原生回退：" + identity)
	var stamp: Dictionary = {"schema":Catalog.SCHEMA,"engine":str(Engine.get_version_info().string),"entries":_allowed}
	add_file(Catalog.EXPORT_STAMP,JSON.stringify(stamp).to_utf8_buffer(),false)

func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if path.begins_with(Catalog.ROOT) and path.ends_with(".res") and not _allowed.has(path.get_file().get_basename()):
		skip()

func _export_end() -> void:
	_allowed.clear()
