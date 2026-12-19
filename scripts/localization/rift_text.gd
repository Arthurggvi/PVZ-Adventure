## 肉鸽文案的最终展示入口。调用者不应把结果存回实例、事件账本或战果收据。
extends RefCounted

static func card_name(kind: String, id: String, source: String) -> String:
	return Global.localization.text("rift.card.%s.%s.name" % [kind, id], source)

static func affix_name(id: String, source: String) -> String:
	return Global.localization.text("rift.affix.%s.name" % id, source)

## [param facts] 是实际品质的只读说明；原始触发、类别、目标等字段不参与翻译后的判断。
static func affix_field(facts: Dictionary, field: String) -> String:
	var source: String = str(facts.get(field, ""))
	var id: String = str(facts.get("id", ""))
	if id.is_empty() or source.is_empty():
		return source
	if field == "name":
		return affix_name(id, source)
	if field in ["category", "grade", "owner", "targets"]:
		return Global.localization.revision_text("rift.affix.caption.%s" % field, source)
	return Global.localization.revision_text("rift.affix.%s.%s" % [id, field], source)

static func catalog_description(id: String, source: String) -> String:
	return Global.localization.revision_text("rift.affix.%s.catalog_description" % id, source)

## 原始触发条件已用于规则分支后，再显示短句。
static func trigger(source: String) -> String:
	return Global.localization.revision_text("rift.affix.trigger", source)

static func trial_description(id: String, source: String) -> String:
	return Global.localization.revision_text("rift.trial.%s.catalog_description" % id, source)
