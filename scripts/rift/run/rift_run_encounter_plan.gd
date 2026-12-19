## 从已提交房间确定唯一战斗方案；不读取玩家当前卡、战力或剩余容错。
extends RefCounted
class_name RiftRunEncounterPlan

## [param state] 当前Run进度与历史，[param room] 已选房间元数据，[param profile] 独立进度配置。
static func compile(state: RiftRunState,room: Dictionary,profile: RiftProgressionProfile) -> RiftEncounterDefinition:
	var rules: RiftRunRules=state.rules
	var floor_index: int=int(state.data.floor)
	var room_index: int=int(state.data.room)
	var kind: String=str(room.kind)
	var theme: String=str(state.data.get("theme",""))
	var seed_value: int=hash([int(state.data.seed),floor_index,room_index,theme,str(state.data.selected),"encounter"])
	var difficulty: RiftDifficultyProfile=profile.difficulty.duplicate(true) as RiftDifficultyProfile
	var scale: float=rules.encounter_curve.scale_for(floor_index) if rules.encounter_curve!=null else 1.0
	var theme_plan: Dictionary=RiftThemeHistory.current(state)
	var repeat_health: float=float(theme_plan.get("health_factor",1.0))
	difficulty.body_factor=minf(1000.0,difficulty.body_factor*scale*repeat_health)
	difficulty.armor_factor=minf(1000.0,difficulty.armor_factor*scale*repeat_health)
	var encounter: RiftEncounterDefinition
	if kind=="boss" and rules.boss_curve!=null:
		encounter=_boss(rules,room,floor_index,scale,theme)
	elif kind!="boss" and rules.encounter_curve!=null:
		var lanes: Array=rules.cycle.themes[theme].generation_lanes
		var nominal: RiftTrialProjection=RiftTrialProjection.compile(null,[],difficulty)
		encounter = RiftEncounterGenerator.generate(
			rules.encounter_curve, rules.build_catalog, seed_value, floor_index, room_index,
			str(room.pattern), lanes, kind == "elite", nominal, theme_plan, rules.lane_penalty_curve
		)
		if encounter!=null:
			var band: Dictionary = rules.encounter_curve.spec(floor_index, room_index, kind == "elite") # 未叠加主题的原阵容规格。
			var budget: float = float(band.budget) # 本房用于生成阵容的参考威胁分。
			var opening_budget: float = float(rules.encounter_curve.opening[room_index - 1].budget) # 首层同房的威胁基点。
			var added_threat: float = maxf(0.0, budget - opening_budget) * (rules.floor_growth_multiplier - 1.0) # 需要补入战斗的额外威胁分。
			# 既有阵容通过预算校验后，按威胁分的比率放大实际出生生命。
			var health_growth: float = (budget + added_threat) / budget # 同时作用于本体和防具。
			difficulty.body_factor = minf(1000.0, difficulty.body_factor * health_growth)
			difficulty.armor_factor = minf(1000.0, difficulty.armor_factor * health_growth)
			encounter.baseline_budget = int(RiftThemeRoster.adjust(band, theme_plan).budget)
	else:
		var source: RiftEncounterDefinition=load(room.encounter) as RiftEncounterDefinition
		if source!=null:
			encounter=source.duplicate(true) as RiftEncounterDefinition
	if encounter==null:
		return null
	encounter.difficulty=difficulty
	if not theme_plan.is_empty():
		encounter.environment_phase=StagePhaseDefinition.Kind.NIGHTMARE if str(theme_plan.boss_phase if kind=="boss" else theme_plan.phase)=="nightmare" else StagePhaseDefinition.Kind.NORMAL
		encounter.auto_lily=bool(theme_plan.get("water",false)) and encounter.environment_phase==StagePhaseDefinition.Kind.NORMAL
		encounter.graves=(1 if floor_index<7 else (2 if floor_index<10 else 3)) if bool(theme_plan.get("graves",false)) and kind!="boss" else 0
		encounter.sparse=bool(theme_plan.get("airship",false))
		if encounter.boss!=null:
			encounter.boss.max_health_multiplier*=float(theme_plan.boss_factor)
			encounter.boss_aid_reference=roundi(encounter.boss_aid_reference*float(theme_plan.budget_factor))
	encounter.trials=RiftTrialProjection.compile(rules.cycle,RiftEventRunPerks.trial_history(state,kind=="boss"),difficulty)
	if kind!="boss":
		difficulty.spawn_time_factor*=encounter.trials.theme_effects.factor("arrival_factor")
	difficulty.project_spawn_times(encounter.enemies)
	if kind=="boss":
		var boss: BossEncounterDefinition=encounter.boss if encounter.boss!=null else load(room.config) as BossEncounterDefinition
		encounter.boss=RiftTrialSpawnAdapter.boss_config(encounter.trials,boss)
		if encounter.boss==null:
			return null
	return encounter

## [param rules] 内容规则，[param room] 已选Boss房，[param floor_index] 层，[param scale] 延伸倍率，[param theme] 主题。
## Boss技能援军独立预估；白爵士保留一只前置普通敌人作为可复生对象，不再重复塞满普通房预算。
static func _boss(rules: RiftRunRules,room: Dictionary,floor_index: int,scale: float,theme: String) -> RiftEncounterDefinition:
	var source: BossEncounterDefinition=load(room.config) as BossEncounterDefinition
	var boss: BossEncounterDefinition = rules.boss_curve.configure(source, floor_index, scale, rules.floor_growth_multiplier) # 应用楼层生命曲线的本场副本。
	if boss==null:
		return null
	var encounter:=RiftEncounterDefinition.new()
	encounter.encounter_id=StringName("curve:boss:%d:%s"%[floor_index,theme])
	encounter.boss=boss
	encounter.boss_aid_reference=int(rules.boss_curve.values(floor_index,scale).aid)
	if boss.boss_type==CharacterRegistry.ZombieBossType.ZB003WhiteDuke:
		var lanes: Array=rules.cycle.themes[theme].generation_lanes
		encounter.enemies=[{"species":1,"tier":str(boss.skill_summon_tier),"lane":int(lanes[0]),"offset":1,"time":0.0,"affixes":[]}]
	return encounter
