## 研究室的展示资源协议：植物卡图集与普通物品资源分离，沿用统一路径校验。
extends RefCounted

const Face = preload("res://scripts/adventure/ui/research_card_face.gd")
const Shared = preload("res://scripts/adventure/ui/ui_resource_paths.gd")

static func rows(target: PackedStringArray, records: Array[Dictionary]) -> void:
	for record: Dictionary in records:
		if record.is_empty():
			continue
		if str(record.get("id", "")).is_empty() and int(record.get("plant_type", 0)) > 0:
			for path: String in Face.paths(record):
				Shared.append(target, path)
		else:
			Shared.inventory_rows(target, [record])
