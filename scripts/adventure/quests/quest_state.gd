## 任务可序列化状态；日常仅保留最近周期，避免记录无限增长。
extends RefCounted
class_name AdventureQuestState

## 已见最大经济日；旧档高水位保留，回拨时钟不会恢复旧日常。
var day: String = ""
## 按任务 ID 保存周期、状态和计数；未出现的任务表示尚未生效。
var records: Dictionary = {}

## 已由真实操作或可靠存档证据确认的永久里程碑。
var facts: Dictionary = {}
## 当前追踪的稳定任务身份，空串表示没有目标。
var tracked_id: String = ""
## 玩家手动选定后，自动推荐不覆盖其选择。
var tracking_manual: bool = false
## 当前玩家是否收起地图和城镇的任务标签。
var tracking_collapsed: bool = false

## 返回独立 JSON 数据。
func to_dict() -> Dictionary:
	return {"day": day, "records": records.duplicate(true), "facts": facts.duplicate(),
		"tracked_id": tracked_id, "tracking_manual": tracking_manual, "tracking_collapsed": tracking_collapsed}

## 校验 [param data] 后恢复状态；缺字段及损坏数据返回 null。
static func validate_snapshot(data: Variant) -> bool:
	if not data is Dictionary or not data.has_all(["day", "records"]):
		return false
	if not _day(data.day) or not data.records is Dictionary:
		return false
	if not data.get("facts", {}) is Dictionary or not data.get("tracked_id", "") is String \
			or not data.get("tracking_manual", false) is bool or not data.get("tracking_collapsed", false) is bool:
		return false
	for key: Variant in data.get("facts", {}): # 事实键允许未来版本扩展，值只表示已经确认。
		if not key is String or key.is_empty() or not data.facts[key] is bool:
			return false
	for id: Variant in data.records: # 保留未来被移除任务的合法记录，避免重新发奖。
		if not id is String or id.is_empty() or not data.records[id] is Dictionary:
			return false
		var record: Dictionary = data.records[id] # 每个任务记录具有固定协议。
		if not record.has_all(["period", "status", "progress"]) or not _day(record.period) \
				or record.status not in ["active", "complete", "claimed"] or not _integer(record.progress, 0):
			return false
		if record.has("awarded_experience") and not _integer(record.awarded_experience, 0):
			return false
		# 双倍按入场扣次，不能用胜场进度推算。旧档缺少此项时从零开始。
		if record.has("double_battles_used") and not _integer(record.double_battles_used, 0):
			return false
		if record.has("additional_equipment_claimed") and typeof(record.additional_equipment_claimed) != TYPE_BOOL:
			return false
		if not record.get("reward_packs", {}) is Dictionary or not record.get("selected_rewards", {}) is Dictionary:
			return false
		for pack: Variant in record.get("reward_packs", {}): # 每个永久奖励包独立保留已领状态。
			if not pack is String or pack.is_empty() or not record.reward_packs[pack] is bool:
				return false
		for choice: Variant in record.get("selected_rewards", {}): # 保存实际领取的书目，避免目录变化后重发。
			if not choice is String or choice.is_empty() or not record.selected_rewards[choice] is String or record.selected_rewards[choice].is_empty():
				return false
		if record.has("collected_items"):
			if not record.collected_items is Array:
				return false
			for item_id: Variant in record.collected_items: # 保留合法历史 ID，内容目录调整后仍能读档。
				if not item_id is String or item_id.is_empty():
					return false
	return true

static func from_dict(data: Variant) -> AdventureQuestState:
	if not validate_snapshot(data):
		return null
	return _restore_validated(data)

## 内部恢复入口：仅由同一协议校验成功后调用，不重复扫描已核准的字段。
static func _restore_validated(data: Dictionary) -> AdventureQuestState:
	var result := AdventureQuestState.new() # 创建独立状态，避免共享输入容器。
	result.day = data.day
	result.records = data.records.duplicate(true)
	result.facts = data.get("facts", {}).duplicate()
	result.tracked_id = data.get("tracked_id", "")
	result.tracking_manual = data.get("tracking_manual", false)
	result.tracking_collapsed = data.get("tracking_collapsed", false)
	return result

## [param value] 必须是大于等于 [param minimum] 的 JSON 安全整数。
static func _integer(value: Variant, minimum: int) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(value) \
		and value >= minimum and value <= PlantCardInstance.MAX_JSON_INTEGER and value == floor(value)

## [param value] 为空或标准 ISO 日期，允许首次载入尚无日常周期。
static func _day(value: Variant) -> bool:
	return preload("res://scripts/time/calendar_date.gd").valid_day(value)
