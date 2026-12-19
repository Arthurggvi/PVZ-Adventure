## 转职书的展示入口。目录与冻结技能效果始终使用原定义，不翻译 ID。
extends RefCounted

## [param id] 是书目身份；旧阳光菇别名仍使用现行权威书目的语言键。
static func title(id: String, source: String) -> String:
	return Global.localization.text("promotion.%s.title" % AdventurePromotionCatalog.canonical_book_id(id), source)

## [param source] 包含实际规则数值。数值调整后必须重新核对该条译文。
static func summary(id: String, source: String) -> String:
	return Global.localization.revision_text("promotion.%s.summary" % AdventurePromotionCatalog.canonical_book_id(id), source)

## [param id] 返回原有定义的独立展示副本，仅替换文本字段。
static func definition(id: String) -> Dictionary:
	var result: Dictionary = AdventurePromotionCatalog.definition(id)
	if not result.is_empty():
		result.title = title(id, str(result.get("title", "")))
		result.summary = summary(id, str(result.get("summary", "")))
	return result
