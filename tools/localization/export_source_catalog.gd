## 离线提取真正经过语言服务的源文案；仅在隔离无界面进程运行。
extends Node

const PromotionText = preload("res://scripts/localization/promotion_text.gd")
const SkillText = preload("res://scripts/localization/skill_text.gd")
const Inventory = preload("res://scripts/adventure/ui/inventory_data.gd")
const Almanac = preload("res://scripts/adventure/ui/almanac_data.gd")
const Preview = preload("res://scripts/adventure/ui/stage_preview_data.gd")
const Library = preload("res://scripts/adventure/ui/library_panel_view.gd")
const CardDetails = preload("res://scripts/ui/card/card_slot/card_slot_norm/card_promotion_details.gd")
const Trial = preload("res://scripts/rift/ui/production/rift_trial_desk_model.gd")
const Extended = preload("res://tools/localization/collect_extended.gd")
const NewModules = preload("res://tools/localization/collect_new_modules.gd")

## 只在提取进程替换同一服务；游戏正式运行没有文案收集、日志或额外加载。
class Recorder extends "res://scripts/localization/game_localization.gd":
	var messages: Dictionary = {}
	var conflicts: PackedStringArray = []

	func text(key: String, source: String) -> String:
		if key.is_empty() or source.is_empty():
			return source
		if messages.has(key) and messages[key] != source:
			conflicts.append(key)
		else:
			messages[key] = source
		return source

	func revision_text(key: String, source: String) -> String:
		return text(revision_key(key, source), source)

func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().contains("localization-catalog-test-user"):
		push_error("离线提取必须使用隔离 user:// 与 headless。")
		get_tree().quit(1)
		return
	var recorder := Recorder.new()
	var original = Global.localization
	Global.localization = recorder
	_collect_adventure()
	_collect_skills()
	_collect_rift()
	var extended_ok: bool = Extended.collect()
	var new_modules_ok: bool = NewModules.collect()
	Global.localization = original
	if not extended_ok or not new_modules_ok:
		get_tree().quit(1)
		return
	if not recorder.conflicts.is_empty():
		push_error("重复语言键对应不同原文：" + ", ".join(recorder.conflicts))
		get_tree().quit(1)
		return
	var file := FileAccess.open("user://localization_source.json", FileAccess.WRITE)
	if file == null:
		push_error("无法写入隔离提取目录。")
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify(recorder.messages, "\t", true))
	file.close()
	print("PASS: source catalog ", recorder.messages.size(), " unique keys; ", ProjectSettings.globalize_path("user://localization_source.json"))
	get_tree().quit()

## 直接调用正式只读投影；不执行任务领取、战斗、资源预热或真实档案操作。
func _collect_adventure() -> void:
	for id: String in AdventurePromotionCatalog.BOOKS:
		PromotionText.definition(id)
	for index: int in 4:
		Library.tier_name(index + 1)
		Global.localization.text("promotion.route_tier.%d" % (index + 1), CardDetails.TIER_NAMES[index])
	for id: String in ItemRegistry.ITEMS:
		Inventory.item_row(id, 1)
	var state := AdventureState.new()
	for task: Dictionary in AdventureQuestCatalog.TASKS:
		state.quests.records[task.id] = {"status": "active", "period": "", "progress": 0}
	AdventureQuestService.rows(state)
	Global.global_read_data.ensure_almanac_loaded()
	for id: int in CharacterRegistry.PlantInfo:
		if id <= 0:
			continue
		Inventory.plant_name(id)
		Inventory.plant_description(id)
		Almanac.detail("plant", id, 1)
	for id: int in CharacterRegistry.ZombieInfo:
		if id <= 0:
			continue
		Almanac.character_name("zombie", id)
		Almanac.detail("zombie", id, 1)
	for id: int in CharacterRegistry.ZombieBossInfo:
		if id > 0:
			Preview._boss_name(id)
	for index: int in AdventureStageRegistry.STAGES:
		AdventureStageRegistry.display_name(index)

## 遍历真实角色及所有合法预览等级，动态说明按原文哈希去重。
func _collect_skills() -> void:
	for id: StringName in CharacterSkillRoster.CHARACTERS:
		var source: CharacterSkillDefinition = CharacterSkillCatalog.original_for(id)
		for spec: Dictionary in CharacterSkillRoster.skills_for(id):
			for rank: int in range(1, CharacterSkillRoster.MAX_RANK + 1):
				var result: Dictionary = CharacterSkillCatalog.presentation(spec, rank, source)
				for label: String in result.get("metrics", {}):
					SkillText.metric_caption(label)
	SkillText.metric_caption("冷却")

## 正式试炼按取得层冻结的数值；遍历配置内所有周期档位，不猜测敌军或词条数据。
func _collect_rift() -> void:
	for index: int in RiftRarity.IDS.size():
		RiftAssemblyTheme.rarity(RiftRarity.MINIMUMS[index])
	var cycle := load("res://resources/rift/development/cycle_themes_v1.tres") as RiftCycleRules
	if cycle == null:
		push_error("无法读取正式试炼目录。")
		return
	for id: String in cycle.trials:
		var entry: Dictionary = cycle.trials[id]
		var variants: int = maxi(1, entry.get("death_damage_by_cycle", []).size())
		variants = maxi(variants, entry.get("grant", {}).get("by_cycle", []).size())
		for index: int in variants:
			var floor_index: int = 1 + index * RiftCycleRules.FLOORS_PER_CYCLE
			Trial._trial({"id": id, "floor": floor_index}, cycle.trial_definition(id, floor_index), 0)
			Trial._trial({"id": id, "floor": floor_index}, cycle.trial_definition(id, floor_index), 1)
