## Boss成长独立于普通遭遇预算与玩家库存；实际技能资源由原生工厂安装。
extends Resource
class_name RiftBossCurve

## 第1至4次Boss参考生命及援军预估；技能配置保持原生类型。
@export var milestones: Array[Dictionary]=[]
## 与参考每次试炼Boss增益的统计假设独立；实际历史依然逐项乘算。
@export var reference_trial_factor: float=1.03
## 单次原生灰烬对Boss本体的生命比例上限。
@export var ash_cap: float=0.1
## 两种Boss各自逐周期技能配置，不复用普通难度倍率。
@export var black_skills: Array[BlackGeneralConfig]=[]
@export var white_skills: Array[WhiteDukeConfig]=[]
## 扩展物种按注册Boss编号引用四个阶段原生技能资源。
@export var additional_skills: Dictionary={}

## 验证全部曲线节点。
func is_valid() -> bool:
	if milestones.size()!=4 or black_skills.size()!=4 or white_skills.size()!=4 or not is_finite(reference_trial_factor) or reference_trial_factor<1.0 or ash_cap<=0.0 or ash_cap>1.0:
		return false
	for index: int in milestones.size():
		var row: Dictionary=milestones[index]
		if not PlantCardInstance.is_positive_integer(row.get("health")) or not PlantCardInstance.is_nonnegative_integer(row.get("aid")) or not row.get("tier") in RiftEnemyThreatCatalog.TIERS or black_skills[index]==null or white_skills[index]==null:
			return false
	for key: String in additional_skills:
		if not key.is_valid_int() or not additional_skills[key] is Array or additional_skills[key].size()!=4:
			return false
		for tuning: Variant in additional_skills[key]:
			if not tuning is BossSkillTuning or not tuning.matches(str(CharacterRegistry.ZombieBossType.find_key(int(key)))):
				return false
	return true

## [param floor_index] Boss 所在层，[param tail_scale] 延伸段倍率，[param growth_multiplier] 相对首个节点的生命增量倍率。
## 返回归一化后的基础生命、技能节点及援军预估。
func values(floor_index: int, tail_scale: float, growth_multiplier: float = 1.0) -> Dictionary:
	var cycle: int=maxi(1,floor_index/3) # 第3/6/9/12层。
	var index: int=mini(cycle-1,milestones.size()-1)
	var row: Dictionary=milestones[index].duplicate()
	var trial_count: int=4*(cycle-1)+2 # Boss之前已选的实际试炼数量。
	# 12层之后以第四个节点的参考生命为基准继续放大，不把历史试炼统计再次乘入。
	var reference_count: int=4*index+2
	var opening_health: float = float(milestones[0].health) # 首个守关 Boss 的参考生命。
	var reference_health: float = lerpf(opening_health, float(row.health) * tail_scale, growth_multiplier) # 放大到当前守关层的生命增量。
	row["base_health"] = maxi(1, roundi(reference_health / pow(reference_trial_factor, reference_count)))
	row["aid"]=roundi(float(row.aid)*tail_scale)
	row["index"]=index
	row["trial_count"]=trial_count
	return row

## [param source] 原生 Boss 遭遇，[param floor_index] Boss 所在层，[param tail_scale] 延伸段倍率，
## [param growth_multiplier] 相对首个节点的生命增量倍率。
## 返回本场独立技能配置及绝对基础生命；实际试炼由已有适配器随后应用。
func configure(source: BossEncounterDefinition, floor_index: int, tail_scale: float, growth_multiplier: float = 1.0) -> BossEncounterDefinition:
	if source==null:
		return null
	var row: Dictionary = values(floor_index, tail_scale, growth_multiplier) # 归一化后的本场生命与技能节点。
	var result: BossEncounterDefinition=source.duplicate(true) as BossEncounterDefinition
	result.max_health_override=int(row.base_health)
	result.max_health_multiplier=1.0
	result.ash_damage_fraction_cap=ash_cap
	result.skill_summon_tier=StringName(row.tier)
	match result.boss_type:
		CharacterRegistry.ZombieBossType.ZB002BlackGeneral:
			result.skill_configuration=black_skills[int(row.index)].duplicate(true)
		CharacterRegistry.ZombieBossType.ZB003WhiteDuke:
			result.skill_configuration=white_skills[int(row.index)].duplicate(true)
		_:
			var choices: Array=additional_skills.get(str(int(result.boss_type)),[])
			if choices.size()!=4:
				return null # 无配置绝不沿用其他物种技能。
			result.skill_configuration=choices[int(row.index)].duplicate(true)
	return result
