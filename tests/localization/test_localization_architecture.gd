## 阶段一的隔离契约检查，不读写真玩家存档或修改任何显示资源。
extends Node

const LocalizationService = preload("res://scripts/localization/game_localization.gd")
const Catalog = preload("res://scripts/adventure/quests/quest_catalog.gd")
const Inventory = preload("res://scripts/adventure/ui/inventory_data.gd")
const Trial = preload("res://scripts/rift/ui/production/rift_trial_desk_model.gd")
const StagePreview = preload("res://scripts/adventure/ui/stage_preview_data.gd")
const Almanac = preload("res://scripts/adventure/ui/almanac_data.gd")
const TrialPages = preload("res://scripts/rift/ui/production/rift_trial_desk_pages.gd")
const Bootstrap = preload("res://scripts/ui/transitions/bootstrap.gd")
const Recipes = preload("res://scripts/adventure/research/research_recipe_catalog.gd")
const Enhancement = preload("res://scripts/adventure/research/research_enhancement_rules.gd")

func _ready() -> void:
	assert(OS.get_user_data_dir().contains("localization-phase1-test-user"), "必须隔离 user://")
	_check_source()
	if "--game-locale=en" in OS.get_cmdline_user_args():
		_check_english_projection()
		print("PASS: explicit English launch, localized projections and stable IDs")
	else:
		_check_projections()
		_check_native_translation()
		print("PASS: localization phase one; exact source, stable states, native translation and fallback")
	get_tree().quit()

## 中文即使运行于非中文引擎 locale 也返回原始文本；不重选字体环境。
func _check_source() -> void:
	var native_locale: String = TranslationServer.get_locale()
	var source = LocalizationService.new()
	source.initialize("zh_CN")
	assert(source.get_locale() == "zh_CN")
	assert(TranslationServer.get_locale() == native_locale)
	assert(source.text("test.missing", "原文。") == "原文。")
	assert(source.format_text("test.recipe", "所需材料：{materials}", {"materials": "甲、乙"}) == "所需材料：%s" % "甲、乙")
	var original: String = "强化时使用，本次成功率变为原来的 %.1f 倍，最高为 100%%。" % 1.5
	assert(source.format_text("test.fertilizer", "强化时使用，本次成功率变为原来的 {multiplier} 倍，最高为 100%。", {"multiplier": "%.1f" % 1.5}) == original)
	var unknown = LocalizationService.new()
	unknown.initialize("unsupported")
	assert(unknown.get_locale() == "zh_CN")
	assert(TranslationServer.get_locale() == native_locale)

## 真正的任务、背包、契约投影仍输出旧中文及旧的状态/数量语义。
func _check_projections() -> void:
	assert(Global.localization.get_locale() == "zh_CN")
	assert(Catalog.GROUP_IDS == ["main", "side", "daily", "event", "completed"])
	for index: int in Catalog.GROUP_IDS.size():
		assert(Catalog.source_group_caption(Catalog.GROUP_IDS[index]) == Catalog.GROUPS[index])
	assert(Catalog.definition("first_expedition").group == "main")
	var state := AdventureState.new()
	state.quests.records["first_expedition"] = {"status": "active", "period": "", "progress": 0}
	var rows: Array[Dictionary] = AdventureQuestService.rows(state)
	assert(rows.size() == 1 and rows[0].group == "主线任务")
	assert(rows[0].title == Catalog.definition("first_expedition").title)
	state.quests.records["first_expedition"].status = "claimed"
	rows = AdventureQuestService.rows(state)
	assert(rows.size() == 1 and rows[0].group == "已完成")
	var material: Dictionary = ItemRegistry.get_item_definition("unsaturated_fat")
	var item: Dictionary = Inventory.item_row("unsaturated_fat", 2)
	assert(item.id == "unsaturated_fat" and item.qty == 2)
	assert(item.title == material.name and item.description == material.description)
	var names := PackedStringArray()
	for material_id: String in Recipes.definition("recipe_wall_nut").materials:
		names.append(str(ItemRegistry.get_item_definition(material_id).get("name", material_id)))
	assert(Inventory.item_row("recipe_wall_nut", 1).description == "所需材料：%s" % "、".join(names))
	var multiplier: float = Enhancement.fertilizer_multiplier("fertilizer_lv2")
	assert(Inventory.item_row("fertilizer_lv2", 1).description == "强化时使用，本次成功率变为原来的 %.1f 倍，最高为 100%%。" % multiplier)
	assert(Inventory.plant_name(1) == "豌豆射手")
	assert(Almanac.character_name("plant", 1) == Inventory.plant_name(1))
	assert(StagePreview._zombie_name(-1) == "僵尸 #-1")
	var sealed: Dictionary = Trial._trial({"id": "test", "floor": 1}, {"label": "试炼", "body_factor": 1.5}, 2)
	var active: Dictionary = Trial._trial({"id": "test", "floor": 1}, {"label": "试炼", "body_factor": 1.5}, 0)
	assert(sealed.status == Trial.STATUS_SEALED and not sealed.related)
	assert(active.status == Trial.STATUS_ACTIVE and active.related)
	assert(Trial.status_caption(sealed.status) == "封存")
	assert(Trial.status_caption(active.status) == "生效")
	assert(Trial.status_caption(Trial.STATUS_PER_VICTORY) == "每次胜利")

## 只向测试进程临时注册真实 Godot 翻译资源；生产工程没有英语样例文本。
func _check_native_translation() -> void:
	var native_locale: String = TranslationServer.get_locale()
	var translation := Translation.new()
	translation.locale = "en"
	translation.add_message(&"test.localization.name", &"English")
	translation.add_message(&"test.localization.template", &"{second} / {first}")
	TranslationServer.add_translation(translation)
	var english = LocalizationService.new()
	english.initialize("en")
	assert(english.get_locale() == "en")
	assert(english.text("test.localization.name", "中文") == "English")
	assert(english.text("test.localization.missing", "中文回退") == "中文回退")
	assert(english.format_text("test.localization.template", "{first}、{second}", {"first": "A", "second": "B"}) == "B / A")
	assert(Global.localization.text("test.localization.name", "中文") == "中文")
	english.initialize("zh_CN")
	assert(english.get_locale() == "en")
	TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(native_locale)

## 真实项目的启动入口选择英文；测试词条不进入任何正式资源。
func _check_english_projection() -> void:
	assert(Global.localization.get_locale() == "en")
	var translation := Translation.new()
	translation.locale = "en"
	translation.add_message(&"quest.first_expedition.title", &"First Expedition")
	translation.add_message(&"item.unsaturated_fat.name", &"Unsaturated Fat")
	translation.add_message(&"rift.trial.status.sealed", &"Sealed")
	translation.add_message(&"character.plant.1.name", &"Peashooter")
	TranslationServer.add_translation(translation)
	var state := AdventureState.new()
	state.quests.records["first_expedition"] = {"status": "active", "period": "", "progress": 0}
	var rows: Array[Dictionary] = AdventureQuestService.rows(state)
	assert(rows[0].id == "first_expedition" and rows[0].title == "First Expedition")
	assert(Catalog.definition("first_expedition").title == "初出茅庐")
	assert(rows[0].description == Catalog.definition("first_expedition").description)
	assert(Inventory.item_row("unsaturated_fat", 1).title == "Unsaturated Fat")
	assert(ItemRegistry.get_item_definition("unsaturated_fat").name == "不饱和脂肪")
	assert(Trial.status_caption(Trial.STATUS_SEALED) == "Sealed")
	assert(Inventory.plant_name(1) == "Peashooter")
	assert(Almanac.character_name("plant", 1) == "Peashooter")
	TranslationServer.remove_translation(translation)
