## Materialize native boss encounters; the health and skill indices are frozen together.
extends RefCounted
class_name LadderBossProjection

const SKILLS := "res://resources/rift/development/boss_curve_themes_v1.tres"
const SAVIOR = preload("res://scripts/character/zombie_boss/savior/savior_encounter_rules.gd")

static func build(stage: StageDefinition, floor: LadderFloorDefinition, data: Dictionary) -> Array[BossEncounterDefinition]:
	var result: Array[BossEncounterDefinition] = []
	if stage == null or floor == null or not floor.is_boss() or data.hp.size() != floor.bosses.size():
		return result
	var templates: RiftBossCurve = load(SKILLS)
	if templates == null or not templates.is_valid():
		return result
	var periodic_index: int = 0
	for i: int in range(floor.bosses.size()):
		var kind: CharacterRegistry.ZombieBossType = floor.bosses[i]
		var source := _find(stage, kind)
		if source == null:
			return []
		var e: BossEncounterDefinition = source.duplicate(true)
		e.encounter_id = StringName("ladder.%d.boss.%d" % [floor.number, kind])
		e.timing = BossEncounterDefinition.Timing.EVENT_ONLY
		e.wave = 0
		e.parallel_group = StringName("ladder.%d.group" % floor.number) if floor.bosses.size() > 1 else &""
		e.require_defeat = true
		e.retreat_after_phase_two = false
		e.initial_health_ratio = 1.0
		e.natural_waves = BossEncounterDefinition.NaturalWaves.CONTINUE
		e.max_health_override = int(data.hp[i])
		e.max_health_multiplier = 1.0
		if source.mainline_skill_configuration != null:
			e.skill_configuration = source.mainline_skill_configuration.duplicate(true)
		for spec: Array in data.skill:
			if int(spec[0]) == int(kind):
				_apply_skills(e, templates, int(spec[1]), StringName(spec[2]), float(data.skill_rate))
				break
		if kind == CharacterRegistry.ZombieBossType.ZB005Savior:
			var rules = e.skill_configuration.duplicate(true) if e.skill_configuration is SAVIOR else SAVIOR.new()
			rules.split_member_hp = maxi(1, int(data.split))
			e.skill_configuration = rules
		if kind == CharacterRegistry.ZombieBossType.ZB009Joe:
			e.skill_summon_tier = StringName(data.get("giant_tier", "elite"))
		# Periodic aid is independently calibrated. No legacy default interval is retained.
		if not source.mainline_disable_periodic_summons and source.summon_rule == BossEncounterDefinition.SummonRule.PERIODIC and periodic_index < data.periodic.size():
			var p: Dictionary = data.periodic[periodic_index]
			periodic_index += 1
			e.summon_zombie_weights = source.resolve_periodic_summon_weights(true).duplicate()
			e.mainline_summon_zombie_weights.clear()
			e.summon_tier_weights = LadderTierPolicy.weights(floor)
			e.summon_count = int(p.count)
			e.phase_two_summon_count = int(p.phase2)
			e.summon_interval_seconds = float(p.interval)
			e.max_alive_periodic_summons = maxi(e.summon_count, e.phase_two_summon_count) * 3
		else:
			_clear_periodic(e)
		if not e.validate(0, AdventureZombieTierCatalog.tier_ids()).is_empty():
			return []
		result.append(e)
	return result

static func _apply_skills(e: BossEncounterDefinition, templates: RiftBossCurve, index: int, tier: StringName, rate: float) -> void:
	e.skill_summon_tier = tier
	if index < 0:
		return
	var choices: Array = templates.additional_skills.get(str(int(e.boss_type)), [])
	match e.boss_type:
		CharacterRegistry.ZombieBossType.ZB002BlackGeneral:
			choices = templates.black_skills
		CharacterRegistry.ZombieBossType.ZB003WhiteDuke:
			choices = templates.white_skills
	if index >= choices.size():
		return
	e.skill_configuration = choices[index].duplicate(true)
	if e.boss_type == CharacterRegistry.ZombieBossType.ZB007SkyDuke and e.skill_configuration is BossSkillTuning:
		for key in ["interval", "phase_two_interval"]:
			var params: Dictionary = e.skill_configuration.parameters
			params[key] = minf(60.0, float(params[key]) / maxf(0.1, rate))

static func _clear_periodic(e: BossEncounterDefinition) -> void:
	e.summon_rule = BossEncounterDefinition.SummonRule.NONE
	e.summon_interval_seconds = -1.0
	e.summon_count = 0
	e.phase_two_summon_count = 0
	e.max_alive_periodic_summons = 0
	e.summon_zombie_weights.clear()
	e.summon_tier_weights.clear()
	e.mainline_summon_zombie_weights.clear()
	e.extra_summon_every = 0
	e.extra_summon_type = CharacterRegistry.ZombieType.Null
	e.summon_while_paused = BossEncounterDefinition.SummonWhilePaused.UNSET
	e.summon_end = BossEncounterDefinition.SummonEnd.UNSET

## [param stage] 的原生阶段中查找 [param kind]；撤退演出不能被当作最终击败模板。
static func _find(stage: StageDefinition, kind: CharacterRegistry.ZombieBossType) -> BossEncounterDefinition:
	var fallback: BossEncounterDefinition # 旧没落营地等遭遇允许撤退但仍有正式原生技能。
	for phase: StagePhaseDefinition in stage.phases:
		if phase == null:
			continue
		for encounter: BossEncounterDefinition in phase.boss_encounters:
			if encounter == null or encounter.boss_type != kind or encounter.retreat_after_phase_two:
				continue
			if encounter.require_defeat:
				return encounter
			fallback = encounter
	return fallback
