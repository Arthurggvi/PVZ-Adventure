## 国际化阶段二：逐条比对权威目录与展示值，另测显式英文与数值变动回退。
extends Node

const PromotionText = preload("res://scripts/localization/promotion_text.gd")
const SkillText = preload("res://scripts/localization/skill_text.gd")
const Inventory = preload("res://scripts/adventure/ui/inventory_data.gd")
const Almanac = preload("res://scripts/adventure/ui/almanac_data.gd")
const Preview = preload("res://scripts/adventure/ui/stage_preview_data.gd")
const Trial = preload("res://scripts/rift/ui/production/rift_trial_desk_model.gd")
## 编译所有本轮 UI 消费者，不能只有数据层通过。
const ViewPaths := [
	"res://scripts/adventure/ui/library_panel_view.gd",
	"res://scripts/adventure/ui/library_window.gd",
	"res://scripts/ui/card/card_slot/card_slot_norm/card_promotion_details.gd",
	"res://scripts/adventure/ui/inventory_window.gd",
	"res://scripts/adventure/ui/almanac_detail_panel.gd",
	"res://scripts/adventure/ui/research_mode_view.gd",
	"res://scripts/adventure/skills/character_skill_hover.gd",
	"res://scripts/adventure/ui/player_character_skills.gd",
	"res://scripts/adventure/ui/research_character_skill_page.gd",
	"res://scripts/adventure/ui/research_growth_readout.gd",
]

func _ready() -> void:
	assert(OS.get_user_data_dir().contains("localization-phase2-test-user"))
	for path: String in ViewPaths:
		var script := load(path) as GDScript
		assert(script != null and script.can_instantiate(), path)
	if Global.localization.get_locale() == "en":
		_check_english()
		print("PASS: phase2 English projections, collision isolation, stale value fallback")
	else:
		_check_source()
		print("PASS: phase2 Chinese source parity for all promotions, skills, stages and rarity")
	get_tree().quit()

## 真实目录的所有技能书、全部角色有效等级和所有关卡逐项核对。
func _check_source() -> void:
	var books: int = 0
	for id: String in AdventurePromotionCatalog.BOOKS:
		var raw: Dictionary = AdventurePromotionCatalog.definition(id)
		assert(PromotionText.definition(id) == raw, id)
		if ItemRegistry.has_item(id):
			var item: Dictionary = ItemRegistry.get_item_definition(id)
			var row: Dictionary = Inventory.item_row(id, 2)
			assert(row.title == item.name and row.description == item.description and row.qty == 2, id)
		books += 1
	assert(PromotionText.definition("promotion_sunshroom_buy_one") == AdventurePromotionCatalog.definition("promotion_sunshroom_buy_one"))
	var skills: int = 0
	var ranks: int = 0
	for id: StringName in CharacterSkillRoster.CHARACTERS:
		var source: CharacterSkillDefinition = CharacterSkillCatalog.original_for(id)
		for spec: Dictionary in CharacterSkillRoster.skills_for(id):
			var authored: CharacterSkillDefinition = CharacterSkillCatalog.authored_for(spec, source)
			for rank: int in range(1, CharacterSkillRoster.MAX_RANK + 1):
				var level: int = CharacterSkillRoster.effective_rank(spec, rank)
				var result: Dictionary = CharacterSkillCatalog.presentation(spec, rank, source)
				if authored != null:
					var detail: String = authored.effect.rank_description(level)
					assert(result.name == authored.display_name, str(spec.id))
					assert(result.description == (authored.description if detail.is_empty() else detail), str(spec.id))
					assert(result.cooldown == authored.cooldown_at_rank(level), str(spec.id))
					assert(result.metrics == authored.effect.rank_metrics(level), str(spec.id))
				elif not result.is_empty():
					assert(result.name == spec.name, str(spec.id))
					assert(result.description == CharacterSkillCatalog._effect_text(spec, level), str(spec.id))
					assert(result.metrics == CharacterSkillCatalog._effect_metrics(spec, level), str(spec.id))
				for caption: String in result.get("metrics", {}):
					assert(SkillText.metric_caption(caption) == caption)
				ranks += 1
			skills += 1
	for index: int in AdventureStageRegistry.STAGES:
		assert(AdventureStageRegistry.display_name(index) == AdventureStageRegistry.STAGES[index].name)
	for index: int in RiftRarity.IDS.size():
		assert(RiftAssemblyTheme.rarity(RiftRarity.MINIMUMS[index]) == RiftRarity.LABELS[index])
	var trial: Dictionary = Trial._trial({"id": "test", "floor": 1}, {"label": "试炼", "body_factor": 1.5}, 2)
	assert(trial.name == "试炼" and trial.metrics[0].label == "敌军生命" and trial.metrics[0].value == "+50%")
	assert(trial.note == "Boss 战仍生效" and trial.status == Trial.STATUS_SEALED)
	print("PARITY books=", books, " skills=", skills, " rank_cases=", ranks, " stages=", AdventureStageRegistry.STAGES.size())

## 仅测试进程注册英语；同名译文不能覆盖不同技能，旧数值描述不能误用于新数值。
func _check_english() -> void:
	var ids: Array[String] = []
	var first_by_group: Dictionary = {}
	for id: String in AdventurePromotionCatalog.BOOKS:
		var book: Dictionary = AdventurePromotionCatalog.BOOKS[id]
		var group: String = "%d:%d" % [book.plant_type, book.tier]
		if first_by_group.has(group):
			var previous: String = first_by_group[group]
			if AdventurePromotionCatalog.BOOKS[previous].title != book.title:
				ids = [previous, id]
				break
		else:
			first_by_group[group] = id
	assert(ids.size() == 2)
	var first: Dictionary = AdventurePromotionCatalog.definition(ids[0])
	var second: Dictionary = AdventurePromotionCatalog.definition(ids[1])
	var translation := Translation.new()
	translation.locale = "en"
	for id: String in ids:
		translation.add_message(StringName("promotion.%s.title" % id), &"Same Title")
	var key: String = "promotion.%s.summary" % ids[0]
	translation.add_message(StringName(Global.localization.revision_key(key, first.summary)), &"Translated current effect")
	translation.add_message(&"stage.zombie_island.lawn.name", &"Lawn")
	translation.add_message(&"rift.rarity.common", &"Common")
	translation.add_message(&"rift.trial.test.name", &"Trial")
	translation.add_message(&"rift.trial.metric.body_factor", &"Enemy HP")
	translation.add_message(StringName(Global.localization.revision_key("skill.test.description", "伤害100")), &"100 damage")
	TranslationServer.add_translation(translation)
	assert(PromotionText.definition(ids[0]).title == "Same Title")
	assert(PromotionText.definition(ids[0]).summary == "Translated current effect")
	assert(PromotionText.definition(ids[0]).effects == first.effects)
	assert(PromotionText.summary(ids[0], first.summary + "（数值已调整）") == first.summary + "（数值已调整）")
	assert(AdventurePromotionCatalog.definition(ids[0]) == first)
	assert(AdventurePromotionCatalog.definition(ids[1]) == second)
	var info: Dictionary = Almanac.detail("plant", first.plant_type, int(first.tier) + 1)
	assert(info.effects[0].options.has(first.title) and info.effects[0].options.has(second.title))
	assert(info.effects[0].option_titles[first.title] == "Same Title" and info.effects[0].option_titles[second.title] == "Same Title")
	assert(AdventureStageRegistry.display_name(1) == "Lawn" and AdventureStageRegistry.stage_id(1) == &"zombie_island.lawn")
	assert(RiftAssemblyTheme.rarity(0) == "Common")
	var trial: Dictionary = Trial._trial({"id": "test", "floor": 1}, {"label": "试炼", "body_factor": 1.5}, 2)
	assert(trial.name == "Trial" and trial.metrics[0].label == "Enemy HP" and trial.metrics[0].value == "+50%")
	assert(trial.status == Trial.STATUS_SEALED)
	assert(SkillText.description("test", "伤害100") == "100 damage")
	assert(SkillText.description("test", "伤害200") == "伤害200")
	TranslationServer.remove_translation(translation)
