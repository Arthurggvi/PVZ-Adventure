## Boss 目录、分阶段说明与演出选择使用相同的真实身份。这里只解析文字。
extends RefCounted

static func directory_name(type_id: int, source: String) -> String:
	return Global.localization.text("boss.%d.directory_name" % type_id, source)

static func phase_name(type_id: int, phase: int, source: String) -> String:
	return Global.localization.text("boss.%d.phase.%d.name" % [type_id, phase], source)

static func story(type_id: int, source: String) -> String:
	return Global.localization.revision_text("boss.%d.story" % type_id, source)

static func passive(type_id: int, phase: int, source: String) -> String:
	return Global.localization.revision_text("boss.%d.phase.%d.passive" % [type_id, phase], source)

## 同一技能的不同阶段允许不同说明；数字变化使旧译文失效。
static func skill_field(type_id: int, phase: int, skill: Dictionary, field: String) -> String:
	return Global.localization.revision_text("boss.%d.phase.%d.skill.%s.%s" % [type_id, phase, str(skill.id), field], str(skill.get(field, "")))

## 转阶段说明、身份副标题和机制栏等仍使用原有字形和布局。
static func caption(type_id: int, field: String, source: String) -> String:
	return Global.localization.revision_text("boss.%d.caption.%s" % [type_id, field], source)
