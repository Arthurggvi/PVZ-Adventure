## 只解析试炼公开文字，冻结悬赏、首领版本与奖励收据保持源数据。
extends RefCounted
class_name DailyTrialDisplayText

static func field(id: String, field_id: String, source: String) -> String:
	return Global.localization.revision_text("daily_trial.%s.%s" % [id, field_id], source)

## 使用已有物品语言键，试炼与背包保持同一术语。
static func item_name(id: String, source: String) -> String:
	return Global.localization.text("item.%s.name" % id, source)
