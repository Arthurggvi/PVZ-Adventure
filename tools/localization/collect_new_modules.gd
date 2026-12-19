## 离线采集新增模块的真实显示投影；不装载家园场景、启动战斗或修改档案。
extends RefCounted

const HomeRoot = preload("res://scripts/home/home_root.gd")
const DecorEditor = preload("res://scripts/home/editing/home_decor_editor.gd")
const PlantingPanel = preload("res://scripts/home/ui/home_planting_panel.gd")
const Poster = preload("res://scripts/daily_trial/ui/daily_trial_poster.gd")
const Tactics = preload("res://scripts/daily_trial/ui/daily_trial_tactics.gd")
const LadderGuide = preload("res://scripts/ladder/ui/ladder_intro_guide.gd")
const LadderResult = preload("res://scripts/ladder/ui/ladder_result_dialog.gd")
const EnemyPreview = preload("res://scripts/ladder/ui/ladder_enemy_preview.gd")
const Guide = preload("res://scripts/adventure/tutorial/journey_guide_catalog.gd")

static func collect() -> bool:
	_home()
	_ladder()
	_guide()
	return _daily_trial() and _dialogues()

static func _home() -> void:
	for id: StringName in HomeStarterLayout.ROOM_NAMES:
		HomeDisplayText.room_name(id)
	HomeDisplayText.room_name(&"")
	HomeDisplayText.room_name(&"", "总览")
	for id: StringName in HomeDecorCatalog.CATEGORIES:
		HomeDisplayText.category_name(id)
	for id: StringName in HomeDecorCatalog.ASSETS:
		HomeDisplayText.asset_name(id)
		HomeDisplayText.group_name(str(HomeDecorCatalog.ASSETS[id].get("group", "基础家具")))
	for category: String in HomeDecorCatalog.FINISHES:
		for id: String in HomeDecorCatalog.FINISHES[category]:
			HomeDisplayText.finish_name(category, id)
	for quality: int in range(1, HomePlantingRules.QUALITY_NAMES.size() + 1):
		HomeDisplayText.quality_name(quality)
	for index: int in PlantingPanel.STAGE_NAMES.size():
		HomeDisplayText.caption("crop.stage.%d" % index, PlantingPanel.STAGE_NAMES[index])
	for kind: StringName in HomeRoot.ACTION_LABELS:
		HomeDisplayText.caption("action.%s.start" % kind, HomeRoot.ACTION_LABELS[kind][0])
		HomeDisplayText.caption("action.%s.stop" % kind, HomeRoot.ACTION_LABELS[kind][1])
	for issue: StringName in DecorEditor.REASONS:
		HomeDisplayText.caption("placement.%s" % issue, DecorEditor.REASONS[issue])
	HomeDisplayText.caption("placement.", "请选择有效落点")
	HomeDisplayText.caption("placement.", "可放置")

static func _ladder() -> void:
	for section: int in [LadderShopCatalog.Section.CRYSTALS, LadderShopCatalog.Section.SUPPLIES]:
		for offer: Dictionary in LadderShopCatalog.products(section):
			LadderDisplayText.product_title(offer)
			LadderDisplayText.product_title(offer, true)
	for index: int in LadderGuide.TEXTS.size():
		LadderGuide.step_caption(index)
	for outcome: String in LadderResult.HEADINGS:
		LadderDisplayText.caption("result." + outcome, LadderResult.HEADINGS[outcome])
	for species: int in EnemyPreview.BOSS_NAMES:
		LadderDisplayText.boss_name(species, EnemyPreview.BOSS_NAMES[species])

static func _guide() -> void:
	for id: String in Guide.PAGES:
		Guide.title(id)
		Guide.text(id)
	for stage: String in Guide.STAGE_PAGES:
		Guide.stage_hint(stage, true)

static func _daily_trial() -> bool:
	var entries: Dictionary = DailyTrialCatalog.entries()
	if entries.is_empty():
		push_error("No daily trial entries available for localization")
		return false
	for id: String in entries:
		var spec: DailyTrialBossDefinition = entries[id]
		DailyTrialDisplayText.field(id, "title", spec.title)
		DailyTrialDisplayText.field(id, "description", spec.description)
		Poster.profile_for(id)
		Tactics.for_trial(id, spec.description)
	return true

static func _dialogues() -> bool:
	var paths: Array[String] = [
		"res://resources/adventure/dave_intro.tres",
		"res://resources/adventure/dave_research_intro.tres",
		"res://resources/adventure/dave_shop_unlock.tres",
	]
	for file: String in DirAccess.get_files_at("res://resources/adventure/story"):
		if file.ends_with(".tres"):
			paths.append("res://resources/adventure/story/" + file)
	for path: String in paths:
		var dialogue := load(path) as CrazyDaveDialogResource
		if dialogue == null:
			push_error("Unable to collect dialogue: " + path)
			return false
		for detail: CrazyDaveDialogDetailResource in dialogue.dialog_detail_list:
			DialogueDisplayText.line(dialogue, detail)
		for detail: CrazyDaveDialogDetailResource in dialogue.dialog_detail_long_time_idle_list:
			DialogueDisplayText.line(dialogue, detail)
	return true
