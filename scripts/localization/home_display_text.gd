## 家园显示投影：保留存档、物件 ID、原目录分组及空间数据。
extends RefCounted
class_name HomeDisplayText

## 已登记房间的名字；总览及未知房间保持调用者原有回退。
static func room_name(id: StringName, fallback: String = "房间") -> String:
	return Global.localization.revision_text("home.room.%s.name" % id, str(HomeStarterLayout.ROOM_NAMES.get(id, fallback)))

## 家具稳定资产 ID 与原文分离；已有原型可传入原名回退。
static func asset_name(id: StringName, fallback: String = "") -> String:
	return Global.localization.revision_text("home.asset.%s.name" % id, str(HomeDecorCatalog.ASSETS.get(id, {}).get("name", fallback)))

## 分类用于显示，实际分类 ID 仍用于筛选。
static func category_name(id: StringName) -> String:
	if id == &"special":
		return Global.localization.revision_text("home.category.special.name", "特殊家具")
	return Global.localization.revision_text("home.category.%s.name" % id, str(HomeDecorCatalog.CATEGORIES.get(id, "")))

## 饰面分类和款式共同决定稳定身份，不使用显示名购买。
static func finish_name(category: String, id: String) -> String:
	return Global.localization.revision_text("home.finish.%s.%s.name" % [category, id], str(HomeDecorCatalog.FINISHES.get(category, {}).get(id, {}).get("name", "")))

## 旧目录的中文分组仅作为内部筛选值；界面使用独立显示投影。
static func group_name(source: String) -> String:
	return Global.localization.revision_text("home.asset.group", source)

## 品质按正式规则的 1 至 5 级身份解析。
static func quality_name(quality: int) -> String:
	return Global.localization.revision_text("home.seed.quality.%d" % quality, HomePlantingRules.QUALITY_NAMES[quality - 1])

## 物件交互动作、阶段或错误均使用原身份，不改变操作判断。
static func caption(field: String, source: String) -> String:
	return Global.localization.revision_text("home.caption." + field, source)
