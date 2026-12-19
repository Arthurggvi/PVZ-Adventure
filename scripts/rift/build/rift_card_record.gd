## 唯一卡实例规范化。发放、培养及存档恢复共用；分数只由冻结的固有评分及实例属性验证。
extends RefCounted
class_name RiftCardRecord

## [param catalog] 权威目录，[param uid] 稳定身份，[param raw] 候选记录，[param replacing] 合法替换词条时清理进度。
## 返回规范持久记录及解析词条缓存；非法返回空字典。
static func resolve(catalog: RiftBuildCatalog, uid: String, raw: Dictionary,replacing: bool,revision: int=3) -> Dictionary:
	var kind: Variant = raw.get("kind") # 基座或弹药。
	if not kind in ["base", "projectile"]:
		return {}
	var prefix: String = "B" if kind == "base" else "P" # UID 类别不可交叉。
	var number: String = uid.substr(1) # 规范十进制正整数。
	if not uid.begins_with(prefix) or not number.is_valid_int() or int(number) <= 0 or uid != prefix + str(int(number)):
		return {}
	var table: Dictionary = catalog.bases if kind == "base" else catalog.projectiles # 对应定义集合。
	var id: Variant = raw.get("definition") # 稳定资源 ID。
	var stars: Variant = raw.get("stars") # 仅基座允许升星。
	var records: Variant = raw.get("affixes") # 词条仅保存 ID 和品质。
	if not id is String or not table.has(id) or not PlantCardInstance.is_nonnegative_integer(stars) or int(stars) > PlantCardInstance.MAX_STARS or (kind != "base" and int(stars) != 0) or not records is Array:
		return {}
	if not RiftRarity.valid_affix_limit(raw.get("affix_limit")) or records.size() > int(raw.affix_limit):
		return {}
	if kind == "base":
		if not RiftFireStrategy.is_valid(raw.get("fire_strategy")) or not RiftBaseTraits.valid_slots(table[id], raw.get("slot_count")):
			return {}
	elif raw.has("fire_strategy") or raw.has("slot_count"):
		return {}
	if not RiftRarity.valid_definition(table[id],kind == "base" and RiftBaseTraits.shoots(table[id])):
		return {}
	var value: int = RiftRarity.instance_score(table[id], int(raw.get("slot_count",0)), int(raw.affix_limit)) # 唯一评分协议。
	if value < 0 or not PlantCardInstance.is_nonnegative_integer(raw.get("score")) or int(raw.score) != value:
		return {} # 禁止旧版本猜测评分或读档重抽。
	var resolved: Variant = catalog.affix_catalog.resolve(records, kind, int(raw.get("slot_count", 0)), str(raw.get("fire_strategy", "")),revision) # 复用唯一品质校验。
	if resolved == null:
		return {}
	var clean: Array[Dictionary] = [] # 不把定义数值或任意外部字段写入存档。
	for record: Dictionary in resolved: # 仅保留经过校验的身份。
		clean.append({"id": record.id, "quality": record.quality})
	var progress: Variant = RiftClassicProgress.normalize(raw.get("progress",{}),resolved,replacing) # 只接受仍存在的永久词条进度。
	if progress == null:
		return {}
	var card: Dictionary = {"kind":kind, "definition":id, "stars":int(stars), "affix_limit":int(raw.affix_limit), "score":value, "affixes":clean, "progress":progress} # 冻结分数，不保存第二份品阶。
	if kind == "base":
		card["fire_strategy"] = str(raw.fire_strategy)
		card["slot_count"] = int(raw.slot_count)
	var mods: Variant=RiftEventCardMods.normalize(catalog,card,raw.get("event_mods",{}))
	if mods==null:
		return {}
	if not mods.is_empty():
		card["event_mods"]=mods
	return {"card":card, "resolved":resolved}
