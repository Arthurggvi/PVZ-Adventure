## 奇境大陆普通解锁及跨关噩梦钥匙的唯一拓扑。无战场、资源加载和存档服务依赖。
extends RefCounted

## 稳定地区及道具身份，沿用旧档 ID。
const REGION := "wonderland"
const PREFIX := "wonderland."
const KEY_SUFFIX := ".nightmare_key"
## parents 为任一普通通关；normal_keys 与 nightmare_keys 为对应阶段胜利产出的目标钥匙。
const NODES := {
	"psychedelic_current": {"parents": [], "normal_keys": ["mushroom_forest", "resting_plain", "abandoned_school"], "nightmare_keys": []},
	"mushroom_forest": {"parents": ["psychedelic_current"], "normal_keys": [], "nightmare_keys": ["psychedelic_current"]},
	"resting_plain": {"parents": ["psychedelic_current"], "normal_keys": [], "nightmare_keys": ["garden_airship"]},
	"abandoned_school": {"parents": ["psychedelic_current"], "normal_keys": [], "nightmare_keys": ["zombie_church"]},
	"frozen_tundra": {"parents": ["mushroom_forest", "resting_plain"], "normal_keys": [], "nightmare_keys": ["snow_mountains"]},
	"badlands": {"parents": ["abandoned_school"], "normal_keys": [], "nightmare_keys": ["john_furnace"]},
	"snow_mountains": {"parents": ["mushroom_forest"], "normal_keys": ["frozen_tundra"], "nightmare_keys": []},
	"garden_airship": {"parents": ["resting_plain"], "normal_keys": ["resting_plain", "frozen_tundra"], "nightmare_keys": []},
	"zombie_church": {"parents": ["abandoned_school"], "normal_keys": ["abandoned_school", "badlands"], "nightmare_keys": []},
	"john_furnace": {"parents": ["badlands", "zombie_church"], "normal_keys": ["badlands"], "nightmare_keys": []},
}
## 旧线性顺序仅供迁移已经开放的节点，不参与新图解锁。
const LEGACY_ORDER := ["psychedelic_current", "zombie_church", "snow_mountains", "resting_plain",
	"garden_airship", "mushroom_forest", "abandoned_school", "frozen_tundra", "john_furnace", "badlands"]
## 迁移标记及保留旧开放资格的地区字段。
const VERSION_KEY := "node_progression_version"
const LEGACY_UNLOCKS := "legacy_unlocked_nodes"

## [param id] 是否为本版本正式节点；埃德加之山尚未开放。
static func has_node(id: String) -> bool:
	return id.begins_with(PREFIX) and NODES.has(id.trim_prefix(PREFIX))

## [param id] 的噩梦钥匙沿用旧 ID，未知节点返回空字符串。
static func key_id(id: String) -> String:
	return id + KEY_SUFFIX if has_node(id) else ""

## [param item_id] 是否为本版本十种消耗式噩梦钥匙之一。
static func is_key(item_id: String) -> bool:
	return item_id.ends_with(KEY_SUFFIX) and has_node(item_id.trim_suffix(KEY_SUFFIX))

## [param id] 的普通前置，任一达成即可；起点前置为空。
static func parents(id: String) -> PackedStringArray:
	return _links(id, "parents")

## [param id] 在 [param phase]（normal/nightmare）胜利时掉落的钥匙目标。
static func key_targets(id: String, phase: String) -> PackedStringArray:
	return _links(id, phase + "_keys") if phase in ["normal", "nightmare"] else PackedStringArray()

## 反查 [param id] 的钥匙产地与阶段；来源来自同一张拓扑表。
static func key_sources(id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 每个来源保留阶段，避免把噩梦误标成普通。
	for slug: String in NODES: # 按声明次序遍历正式节点。
		var source: String = PREFIX + slug # 完整关卡身份。
		for phase: String in ["normal", "nightmare"]: # 仅两种正式阶段。
			if id in key_targets(source, phase):
				result.append({"id": source, "phase": phase})
	return result

## [param phase] 的展示文字不参与领域身份。
static func phase_name(phase: String) -> String:
	return "噩梦" if phase == "nightmare" else "普通"

## [param field] 选择关系类型，返回独立完整身份列表。
static func _links(id: String, field: String) -> PackedStringArray:
	var result := PackedStringArray() # 不暴露原配置数组。
	if has_node(id):
		for slug: String in NODES[id.trim_prefix(PREFIX)].get(field, []): # 地区内稳定身份。
			result.append(PREFIX + slug)
	return result

## 从 [param regions] 一次性保留旧档已开放资格；不改钥匙数量、不伪造通关或补发奖励。
static func migrate(regions: Dictionary) -> void:
	var region: Dictionary = regions.get(REGION, {}).duplicate(true) # 保留其他地区数据。
	if int(region.get(VERSION_KEY, 0)) >= 1:
		return
	var cleared: Dictionary = region.get("cleared_phases", {}) # 原始通关记录。
	var unlocked: Array[String] = [] # 只恢复旧版本真正可进入的节点。
	for index: int in LEGACY_ORDER.size(): # 旧顺序仅用于本次迁移。
		var id: String = PREFIX + LEGACY_ORDER[index] # 旧关卡身份不重编号。
		var old_open: bool = index == 0 or cleared.get(PREFIX + LEGACY_ORDER[index - 1] + "/normal", false) == true
		if old_open or cleared.get(id + "/normal", false) == true:
			unlocked.append(id)
	region[LEGACY_UNLOCKS] = unlocked
	region[VERSION_KEY] = 1
	regions[REGION] = region
