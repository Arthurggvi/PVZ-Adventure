## 仅供离线源文提取器调用；不加载 UI 场景、发放奖励或启动战斗。
extends RefCounted

const QuestText = preload("res://scripts/localization/quest_text.gd")
const BossText = preload("res://scripts/localization/boss_text.gd")
const BuffText = preload("res://scripts/localization/buff_text.gd")
const RiftText = preload("res://scripts/localization/rift_text.gd")
const EventText = preload("res://scripts/localization/rift_event_text.gd")
const EventFacts = preload("res://scripts/rift/ui/production/event/rift_event_visual_facts.gd")
const BossData = preload("res://scripts/adventure/ui/boss_almanac_data.gd")
const BuffData = preload("res://scripts/adventure/ui/buff_almanac_data.gd")
const RiftAlmanac = preload("res://scripts/rift/ui/production/almanac/rift_almanac_catalog.gd")
const Readout = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")

static func collect() -> bool:
	for group: String in AdventureQuestCatalog.GROUPS:
		QuestText.group_caption(group)
		QuestText.group_detail(group)
	BossData.rows()
	if not _bosses():
		return false
	_buffs()
	if not _rift():
		return false
	return _events()

## 复用正式 Boss 图鉴的只读属性查询，原生注册场景只离树读取后释放。
static func _bosses() -> bool:
	for type_id: int in BossData.TYPES:
		BossText.story(type_id, BossData.story_for(type_id))
		var profile: Dictionary = BossData.profile(type_id)
		if profile.is_empty() or not BossData.has_battle_details(type_id, profile):
			push_error("无法采集 Boss 图鉴：%d" % type_id)
			return false
		for phase: int in [1, 2]:
			var title_key: String = "title" if phase == 1 else "phase_two_title"
			BossText.phase_name(type_id, phase, str(profile[title_key]))
			BossText.passive(type_id, phase, BossData.passive(type_id, profile, phase))
			for skill: Dictionary in BossData.skills(type_id, phase, profile):
				BossText.skill_field(type_id, phase, skill, "title")
				BossText.skill_field(type_id, phase, skill, "description")
		var transition: String = str(profile.get("transition_text", "生命 %s %s%%" % ["≤" if profile.inclusive else "<", String.num(float(profile.threshold) * 100.0, 1).trim_suffix(".0")]))
		BossText.caption(type_id, "transition", transition)
	return true

## 目录 ID、演示参数、颜色和预览身份不进入语言资源。
static func _buffs() -> void:
	for row: Dictionary in BuffData.rows():
		var data: Dictionary = BuffData.profile(int(row.type_id))
		BuffText.field(data, "summary", str(data.summary))
		BuffText.field(data, "sources", str(data.sources).strip_edges())
		for key: String in data.get("stats", {}):
			BuffText.field(data, "stat.label", key)
			BuffText.field(data, "stat.value", str(data.stats[key]))
		for group: Dictionary in data.get("effects", []):
			BuffText.field(data, "group.title", str(group.get("title", "规则")))
			for heading: String in group.get("options", {}):
				BuffText.field(data, "rule.heading", heading)
				BuffText.field(data, "rule.body", str(group.options[heading]))

## 对实际目录逐项生成各品质说明，颜色及所有数值仍由现有代码计算。
static func _rift() -> bool:
	var rules := load("res://resources/rift/run_v1.tres") as RiftRunRules
	if rules == null or rules.build_catalog == null:
		push_error("无法采集肉鸽目录")
		return false
	var build: RiftBuildCatalog = rules.build_catalog
	for kind: String in ["base", "projectile"]:
		var definitions: Dictionary = build.bases if kind == "base" else build.projectiles
		for id: String in definitions:
			RiftText.card_name(kind, id, str(definitions[id].name))
	var catalog: RiftAffixCatalog = build.affix_catalog
	for id: String in catalog.definitions:
		var definition: Dictionary = catalog.definitions[id]
		if not ("base" in definition.targets or "projectile" in definition.targets):
			continue
		RiftText.affix_name(id, str(definition.name))
		RiftText.catalog_description(id, str(definition.description))
		for quality: int in catalog.quality_count(id):
			for owner: String in ["book", "base", "projectile"]:
				var facts: Dictionary = RiftAssemblyAffix.describe(catalog, {"id": id, "quality": quality}, owner)
				for field: String in ["name", "plain", "summary", "category", "grade", "targets", "owner"]:
					RiftText.affix_field(facts, field)
				RiftText.trigger(str(facts.trigger))
				Readout.effect(facts)
		RiftAlmanac.effect(rules, "affix", id)
	for id: String in rules.cycle.trials:
		RiftAlmanac.effect(rules, "trial", id)
		var entry: Dictionary = rules.cycle.trials[id]
		var variants: int = maxi(1, entry.get("death_damage_by_cycle", []).size())
		variants = maxi(variants, entry.get("grant", {}).get("by_cycle", []).size())
		for index: int in variants:
			var floor_index: int = 1 + index * RiftCycleRules.FLOORS_PER_CYCLE
			var label: String = str(rules.cycle.trial_definition(id, floor_index).label)
			EventText.trial_label(id, label)
			EventText.trial_label(id, label.get_slice(" · ", 0))
	return true

## 同时采集已存在的旧版和新版事件目录，不把旧文案套在新版事件上。
static func _events() -> bool:
	for path: String in ["res://resources/rift/development/event_catalog_v1.tres", "res://resources/rift/development/event_catalog_v2.tres"]:
		if not ResourceLoader.exists(path):
			continue
		var catalog := load(path) as RiftEventCatalog
		if catalog == null:
			push_error("无法采集事件目录：" + path)
			return false
		for id: String in catalog.events:
			var entry: Dictionary = catalog.events[id]
			EventText.field(id, "name", str(entry.name))
			EventText.field(id, "story", str(entry.story))
			for choice: Dictionary in entry.choices:
				EventText.field(id, "choice.%s.label" % str(choice.id), str(choice.label))
				for branch: Dictionary in choice.branches:
					EventText.receipt_story(id, str(branch.text))
	for id: String in EventFacts.HEADINGS:
		EventText.field(id, "fact.heading", str(EventFacts.HEADINGS[id]))
		EventText.field(id, "fact.note", str(EventFacts.NOTES[id]))
	for key: String in RiftEventSelection.TITLES:
		EventText.selection_title(key)
	for id: String in EventText.EFFECT_NAMES:
		EventText.effect_name(id)
	for id: String in RiftFireStrategy.IDS:
		EventText.strategy_name(id)
	for observation: String in ["秒针向前走动", "秒针向后走动", "秒针纹丝不动"]:
		EventText.clock_observation("A门：" + observation)
	for key: String in EventText.RESOURCE_NAMES:
		EventText.resource_name(key)
	for source: String in ["阳光", "容错", "永久容量"]:
		EventText.legacy_resource(source)
	return true
