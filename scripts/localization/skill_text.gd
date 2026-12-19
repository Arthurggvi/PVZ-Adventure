## 人物技能的只读展示入口，技能资源、等级、效果与演出均不在此处修改。
extends RefCounted

## [param id] 为稳定技能 ID；不同角色的同名技能也拥有独立语言键。
static func display_name(id: String, source: String) -> String:
	return Global.localization.text("skill.%s.name" % id, source)

## [param source] 必须先由现有技能等级计算生成；原文相同的等级共用译文。
static func description(id: String, source: String) -> String:
	return Global.localization.revision_text("skill.%s.description" % id, source)

## [param source] 为量化指标的既有名称，只翻译最终标签，不改当前/下一级比较键。
static func metric_caption(source: String) -> String:
	return Global.localization.revision_text("skill.metric", source)
