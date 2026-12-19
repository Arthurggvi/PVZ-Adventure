## 阶段三：真实目录核对和翻译后的只读身份检查。
extends Node

const QuestText = preload("res://scripts/localization/quest_text.gd")
const BossText = preload("res://scripts/localization/boss_text.gd")
const BuffText = preload("res://scripts/localization/buff_text.gd")
const RiftText = preload("res://scripts/localization/rift_text.gd")
const EventText = preload("res://scripts/localization/rift_event_text.gd")
const BossData = preload("res://scripts/adventure/ui/boss_almanac_data.gd")
const BuffData = preload("res://scripts/adventure/ui/buff_almanac_data.gd")
const Readout = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")
const RiftAlmanac = preload("res://scripts/rift/ui/production/almanac/rift_almanac_catalog.gd")
const Discovery = preload("res://scripts/rift/run/rift_almanac_discovery.gd")
const Views := [
	"res://scripts/localization/quest_text.gd",
	"res://scripts/localization/boss_text.gd",
	"res://scripts/localization/buff_text.gd",
	"res://scripts/localization/rift_text.gd",
	"res://scripts/localization/rift_event_text.gd",
	"res://scripts/adventure/ui/quest_directory.gd",
	"res://scripts/adventure/ui/quest_window.gd",
	"res://scripts/adventure/ui/boss_almanac_data.gd",
	"res://scripts/adventure/ui/boss_almanac_detail.gd",
	"res://scripts/adventure/ui/almanac_layout.gd",
	"res://scripts/adventure/ui/stage_preview_data.gd",
	"res://scripts/adventure/ui/buff_almanac_data.gd",
	"res://scripts/adventure/ui/buff_almanac_detail.gd",
	"res://scripts/rift/ui/rift_event_panel.gd",
	"res://scripts/rift/ui/production/rift_event_room.gd",
	"res://scripts/rift/ui/production/event/rift_event_chapter.gd",
	"res://scripts/rift/ui/production/rift_card_text.gd",
	"res://scripts/rift/ui/production/rift_assembly_theme.gd",
	"res://scripts/rift/ui/rift_run_probe_view.gd",
	"res://scripts/rift/ui/commerce/rift_physical_descriptor.gd",
	"res://scripts/rift/ui/production/rift_assembly_collection.gd",
	"res://scripts/rift/ui/production/rift_assembly_model.gd",
	"res://scripts/rift/ui/production/rift_assembly_preview.gd",
	"res://scripts/rift/ui/production/rift_assembly_stage.gd",
	"res://scripts/rift/ui/production/rift_forge_materials.gd",
	"res://scripts/rift/ui/production/rift_forge_readout.gd",
	"res://scripts/rift/ui/production/rift_shop_order_shelf.gd",
	"res://scripts/rift/ui/production/rift_shop_trade.gd",
	"res://scripts/rift/ui/production/rift_shop_trade_facts.gd",
	"res://scripts/rift/ui/production/rift_target_choices.gd",
	"res://scripts/rift/ui/production/event/rift_event_tiles.gd",
	"res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd",
	"res://scripts/rift/ui/production/rift_assembly_terms.gd",
	"res://scripts/rift/ui/production/rift_assembly_row.gd",
	"res://scripts/rift/ui/production/rift_assembly_popover.gd",
	"res://scripts/rift/ui/production/card_readout/rift_card_readout.gd",
	"res://scripts/rift/ui/battle/rift_battle_plant_info.gd",
	"res://scripts/rift/ui/commerce/rift_physical_book_pages.gd",
	"res://scripts/rift/ui/production/almanac/rift_almanac_catalog.gd",
]

func _ready() -> void:
	assert(OS.get_user_data_dir().contains("localization-phase3-test-user"))
	for path: String in Views:
		var script := load(path) as GDScript
		assert(script != null and script.can_instantiate(), path)
	var rules := load("res://resources/rift/run_v1.tres") as RiftRunRules
	assert(rules != null and rules.build_catalog != null)
	if Global.localization.get_locale() == "en":
		_english(rules)
		print("PASS: phase3 English identity, source fallback and public view isolation")
	else:
		_chinese(rules)
		print("PASS: phase3 Chinese catalog and UI source parity")
	get_tree().quit()

## 当前目录的中文输出、可读详情和规则身份保持旧版。
func _chinese(rules: RiftRunRules) -> void:
	for i: int in AdventureQuestCatalog.GROUPS.size():
		var group: String = AdventureQuestCatalog.GROUPS[i]
		assert(QuestText.group_id(group) == AdventureQuestCatalog.GROUP_IDS[i])
		assert(QuestText.group_caption(group) == group and QuestText.group_detail(group) == group)
	var buffs: int = 0
	for row: Dictionary in BuffData.rows():
		var data: Dictionary = BuffData.profile(int(row.type_id))
		assert(row.title == data.title and row.category == data.category)
		assert(BuffText.field(data, "summary", str(data.summary)) == data.summary)
		buffs += 1
	var boss_skills: int = 0
	for row: Dictionary in BossData.rows():
		var id: int = int(row.type_id)
		assert(row.title == BossData.title_for(id))
		var data: Dictionary = BossData.profile(id)
		assert(BossData.has_battle_details(id, data), str(id))
		for phase: int in [1, 2]:
			for skill: Dictionary in BossData.skills(id, phase, data):
				assert(BossText.skill_field(id, phase, skill, "title") == skill.title)
				assert(BossText.skill_field(id, phase, skill, "description") == skill.description)
				boss_skills += 1
	var build := RiftBuildState.new(rules.build_catalog, false)
	var cards: int = 0
	for kind: String in ["base", "projectile"]:
		var definitions: Dictionary = build.catalog.bases if kind == "base" else build.catalog.projectiles
		for id: String in definitions:
			var record: Dictionary = {"kind": kind, "definition": id}
			assert(RiftCardText.display_name_for(build, record) == RiftCardText.name_for(build, record))
			cards += 1
	var grades: int = 0
	var catalog: RiftAffixCatalog = build.catalog.affix_catalog
	for id: String in catalog.definitions:
		if not ("base" in catalog.definitions[id].targets or "projectile" in catalog.definitions[id].targets):
			continue
		for quality: int in catalog.quality_count(id):
			var facts: Dictionary = RiftAssemblyAffix.describe(catalog, {"id": id, "quality": quality}, "book")
			for field: String in ["name", "plain", "summary", "category", "grade", "owner", "targets"]:
				assert(RiftText.affix_field(facts, field) == str(facts[field]))
			var old: String = str(facts.plain).trim_suffix("。").replace("；", "\n")
			var trigger: String = str(facts.trigger)
			if bool(facts.separate_trigger) and trigger not in ["常驻", "效果", ""]:
				old = str(Readout.SHORT_TRIGGERS.get(trigger, trigger)) + " · " + old
			assert(Readout.effect(facts) == old, id)
			assert(RiftCardText._book_identity(catalog, {"id": id, "quality": quality}) == RiftCardText._book_identity(catalog, {"id": id, "quality": quality}, true))
			grades += 1
	var view: Dictionary = {"name": "事件", "story": "故事", "stage": "choice", "choices": [{"id": "option", "label": "选择", "target": "base"}]}
	assert(EventText.project("test", view) == view)
	print("PARITY buffs=", buffs, " boss_skills=", boss_skills, " cards=", cards, " affix_quality_cases=", grades)

## 只在测试进程注入译文，实际资源与交易字段必须保持不变。
func _english(rules: RiftRunRules) -> void:
	var translation := Translation.new()
	translation.locale = "en"
	translation.add_message(&"quest.group.main", &"Main Quests")
	var build := RiftBuildState.new(rules.build_catalog, false)
	var id: String = str(build.catalog.bases.keys()[0])
	var raw_card: Dictionary = {"kind": "base", "definition": id}
	translation.add_message(StringName("rift.card.base.%s.name" % id), &"English Plant")
	var catalog: RiftAffixCatalog = build.catalog.affix_catalog
	var book_id: String = ""
	for candidate: String in catalog.definitions:
		if "base" in catalog.definitions[candidate].targets:
			book_id = candidate
			break
	assert(not book_id.is_empty())
	var facts: Dictionary = RiftAssemblyAffix.describe(catalog, {"id": book_id, "quality": 0}, "book")
	var raw: Dictionary = facts.duplicate(true)
	translation.add_message(StringName("rift.affix.%s.name" % book_id), &"English Affix")
	translation.add_message(StringName(Global.localization.revision_key("rift.affix.%s.plain" % book_id, str(facts.plain))), &"Current effect")
	translation.add_message(&"rift.rarity.common", &"Common")
	var boss_id: int = BossData.TYPES[0]
	var boss_skill: Dictionary = {"id": "test", "title": "重击", "description": "造成100伤害", "clips": [&"attack"]}
	translation.add_message(StringName(Global.localization.revision_key("boss.%d.phase.1.skill.test.description" % boss_id, boss_skill.description)), &"Deals 100 damage")
	var buff: Dictionary = BuffData.profile(1)
	translation.add_message(StringName(Global.localization.revision_key("buff.%s.title" % str(buff.buff_id), str(buff.title))), &"English Status")
	var event: Dictionary = {"name": "事件", "story": "故事", "stage": "choice", "choices": [{"id": "option", "label": "选择", "target": "base"}]}
	translation.add_message(StringName(Global.localization.revision_key("rift.event.test.choice.option.label", "选择")), &"Choose")
	TranslationServer.add_translation(translation)
	assert(QuestText.group_caption("主线任务") == "Main Quests" and QuestText.group_id("主线任务") == "main")
	assert(RiftCardText.display_name_for(build, raw_card) == "English Plant")
	assert(RiftCardText.name_for(build, raw_card) == str(build.catalog.bases[id].name))
	assert(RiftText.affix_field(facts, "name") == "English Affix")
	assert(RiftText.affix_field(facts, "plain") == "Current effect" and facts == raw)
	var changed: Dictionary = facts.duplicate(true)
	changed.plain = str(facts.plain) + "（已调整）"
	assert(RiftText.affix_field(changed, "plain") == changed.plain)
	assert(RiftAssemblyTheme.source_rarity(0) == "普通" and RiftAssemblyTheme.rarity(0) == "Common")
	assert(BossText.skill_field(boss_id, 1, boss_skill, "description") == "Deals 100 damage")
	assert(boss_skill.clips == [&"attack"] and boss_skill.description == "造成100伤害")
	assert(BuffData.rows()[0].title == "English Status" and BuffData.profile(1).title == buff.title)
	var projected: Dictionary = EventText.project("test", event)
	assert(projected.choices[0].label == "Choose" and projected.choices[0].id == "option" and projected.choices[0].target == "base")
	assert(event.choices[0].label == "选择" and projected.keys() == event.keys())
	assert(not projected.has("receipt") and not projected.has("effects"))
	var known: Dictionary = {Discovery.entry_key("base", id): true}
	var rows: Array[Dictionary] = RiftAlmanac.entries({"rules": rules, "known": known}, "base")
	assert(rows[0].id == id and rows[0].name == "English Plant")
	for row: Dictionary in rows:
		if row.id != id:
			assert(row.name.is_empty() and not row.unlocked)
	TranslationServer.remove_translation(translation)
