## 角色成长的纯数据目录。皮肤沿用归属角色的 ID，初始园丁使用固定 ID。
## 物品注册与存档校验可引用本脚本，进入研究所或战场前无需加载技能贴图和效果。
extends RefCounted
class_name CharacterSkillRoster

## 持续与周期被动随本场装配，其他被动在开战、主动提交或冷却计算时生效。
enum Trigger { ACTIVE, START, CAST, COOLDOWN, PERSISTENT, PERIODIC }
## 固定技能、晶石培养、胜场培养三种互斥策略。
enum Growth { CRYSTAL, FIXED, VICTORY }
## 新技能复用的战斗机制；ORIGINAL 由现有技能资源承载。
enum Effect {
	ORIGINAL, SUN, HEAL, CARD_REFRESH, FIELD_HIT, FRONT_HIT, SLOW, RECHARGE,
	TAIL_SWEEP, MAX_HEALTH_HEAL, COLD_VULNERABILITY, COLD_DURATION,
	SOLAR_BLAST, SOLAR_BEAM, SOLAR_PRODUCTION,
	REAPER_SLASH, REAPER_FERRY, VERTICAL_CLEAVE, ASH_DAMAGE,
	CATTAIL_FIRECRACKER, CATTAIL_SPARK_RAIN, COIN_DROP_BONUS, ARMOR_VULNERABILITY,
	POSTMAN_RAIN_DANCE, POSTMAN_LETTER, CARD_RECOVERY_SPEED, ITEM_DROP_CHANCE,
	DIVER_RODS, DIVER_ANCHOR, BOSS_VULNERABILITY, COLD_PROJECTILE_DAMAGE,
	CLOCKMAKER_REWIND, CLOCKMAKER_CONTRACT, PLANT_ATTACK_SPEED, PLANTING_SKILL_RECHARGE,
	TIRAMISU_PURIFY, TIRAMISU_LIFE_FLOOR, FRIENDLY_DAMAGE_REDUCTION, PLANT_REGENERATION,
	EVE_CROSS, EVE_SLICE, EVE_CHARM, EVE_TWIN_STAR,
	DON_JUSTICE, DON_BLOODLUST, DON_BLOODFEAST, DON_MANAGER,
}

## 未选择有效时装时使用的角色身份。
const DEFAULT_CHARACTER: StringName = &"default_farmer"
## 通用界面的最大主动槽数；实际数量由 active_count 决定。
const ACTIVE_COUNT: int = 3
## 通用界面的最大技能容量，固定角色可以更少。
const SKILL_COUNT: int = 5
## 技能 1 级视为已学会；此等级之上可以升级六次。
const MAX_RANK: int = 7
## 初学消耗的角色专属晶石数量。
const LEARN_COST: int = 2
## 晶石费用以当前等级计算：初学2枚，此后每一级严格翻倍。
static func crystal_cost(current_rank: int) -> int:
	if current_rank < 0 or current_rank >= MAX_RANK:
		return 0
	return LEARN_COST << current_rank

## 每次升级减少的基础冷却比例；1 级完整保留既有冷却。
const RANK_COOLDOWN_STEP: float = 0.04

## 唯一角色成长配置。base 是 1 级效果值，step 是每升一级的增量。
## cooldown 为通用主动的基础秒数；resource 标记拥有独立效果及演出的可学习主动。
const CHARACTERS: Dictionary = {
	&"lilizi": {"name": "狸狸子", "starter": &"lilizi_undefined", "growth": Growth.FIXED, "hidden": true, "tint": Color("91ddc9"), "skills": []},
	&"default_farmer": {"name": "初始园丁", "starter": &"default_farmer_refresh", "growth": Growth.FIXED, "tint": Color("9edc72"), "skills": []},
	&"deepseek_whale": {"name": "大肥鱼", "starter": &"deepseek_whale_freeze", "crystal": "大肥鱼晶石", "tint": Color("6595ef"), "skills": [
		# 已发放的槽位 ID 继续读取旧档中的学习等级。
		{"id": &"whale_echo_strike", "trigger": Trigger.ACTIVE, "effect": Effect.TAIL_SWEEP, "resource": true},
		{"id": &"whale_drift_current", "trigger": Trigger.ACTIVE, "effect": Effect.MAX_HEALTH_HEAL, "resource": true},
		{"id": &"whale_cold_adaptation", "name": "冻鱼干", "trigger": Trigger.PERSISTENT,
			"effect": Effect.COLD_VULNERABILITY, "base": 5.0, "step": 7.5, "preview": "dried_fish"},
		{"id": &"whale_ice_gift", "name": "智慧之鱼", "trigger": Trigger.PERSISTENT,
			"effect": Effect.COLD_DURATION, "base": 0.5, "step": 0.25, "preview": "wise_fish"},
	]},
	&"sunflower_girl": {"name": "向日葵娘", "starter": &"sunflower_girl_sun_rain", "crystal": "向日葵娘晶石", "tint": Color("ffd66e"), "skills": [
		# 继续沿用已有档案的学习槽位 ID。
		{"id": &"sunflower_morning_light", "trigger": Trigger.ACTIVE, "effect": Effect.SOLAR_BLAST, "resource": true},
		{"id": &"sunflower_warm_light", "trigger": Trigger.ACTIVE, "effect": Effect.SOLAR_BEAM, "resource": true},
		{"id": &"sunflower_light_reserve", "name": "光能亲和", "trigger": Trigger.PERSISTENT,
			"effect": Effect.SOLAR_PRODUCTION, "base": 10.0, "step": 40.0 / 6.0, "preview": "sunflower_affinity"},
		{"id": &"sunflower_afterglow", "name": "HEAT UP", "trigger": Trigger.PERIODIC,
			"effect": Effect.SUN, "base": 10.0, "step": 40.0 / 6.0, "interval": 3.0, "preview": "sunflower_heat_up"},
	]},
	&"spring_cattail": {"name": "新春小璐", "starter": &"spring_cattail_barrage", "crystal": "新春晶石", "tint": Color("ec776b"), "skills": [
		# 沿用已有槽位 ID，保留已学习和升级的存档。
		{"id": &"cattail_firecrackers", "trigger": Trigger.ACTIVE, "effect": Effect.CATTAIL_FIRECRACKER, "resource": true},
		{"id": &"cattail_sky_rocket", "trigger": Trigger.ACTIVE, "effect": Effect.CATTAIL_SPARK_RAIN, "resource": true},
		{"id": &"cattail_fuse", "name": "年年有余", "trigger": Trigger.PERSISTENT,
			"effect": Effect.COIN_DROP_BONUS, "base": 6.0, "step": 44.0 / 6.0, "preview": "cattail_prosperity_art"},
		{"id": &"cattail_red_packet", "name": "破甲", "trigger": Trigger.PERSISTENT,
			"effect": Effect.ARMOR_VULNERABILITY, "base": 6.0, "step": 44.0 / 6.0, "preview": "cattail_armor_break_art"},
	]},
	&"rainy_postman_miro": {"name": "米露", "starter": &"rainy_postman_airmail", "crystal": "邮差晶石", "tint": Color("cdb4ff"), "skills": [
		# 保留槽位 ID，旧档的等级自动延续。
		{"id": &"miro_express_sorting", "trigger": Trigger.ACTIVE, "effect": Effect.POSTMAN_RAIN_DANCE, "resource": true},
		{"id": &"miro_express_postage", "trigger": Trigger.ACTIVE, "effect": Effect.POSTMAN_LETTER, "resource": true},
		{"id": &"miro_spare_pouch", "name": "加速！", "trigger": Trigger.PERSISTENT,
			"effect": Effect.CARD_RECOVERY_SPEED, "base": 5.0, "step": 25.0 / 6.0, "preview": "miro_acceleration_art"},
		{"id": &"miro_care_parcel", "name": "本职工作", "trigger": Trigger.PERSISTENT,
			"effect": Effect.ITEM_DROP_CHANCE, "base": 5.0, "step": 25.0 / 6.0, "preview": "miro_profession_art"},
	]},
	&"glass_sea_diver_bubble": {"name": "泡泡", "starter": &"glass_sea_diver_tidal_shock", "crystal": "潜水员晶石", "tint": Color("69dacd"), "skills": [
		# 保留既有槽位 ID，继续使用旧档等级。
		{"id": &"bubble_pressure_pulse", "trigger": Trigger.ACTIVE, "effect": Effect.DIVER_RODS, "resource": true},
		{"id": &"bubble_dive_supplies", "trigger": Trigger.ACTIVE, "effect": Effect.DIVER_ANCHOR, "resource": true},
		{"id": &"bubble_reserve_tank", "name": "海灵", "trigger": Trigger.PERSISTENT,
			"effect": Effect.BOSS_VULNERABILITY, "base": 5.0, "step": 7.5, "preview": "bubble_reserve_tank_art"},
		{"id": &"bubble_tidal_echo", "name": "怒涛", "trigger": Trigger.PERSISTENT,
			"effect": Effect.COLD_PROJECTILE_DAMAGE, "base": 5.0, "step": 7.5, "preview": "bubble_tidal_echo_art"},
	]},
	&"midnight_clockmaker_koro": {"name": "柯洛", "starter": &"midnight_clockmaker_slow", "crystal": "钟表匠晶石", "tint": Color("b68b5d"), "skills": [
		# 继续使用旧档的稳定技能槽。
		{"id": &"koro_mainspring_rewind", "trigger": Trigger.ACTIVE, "effect": Effect.CLOCKMAKER_REWIND, "resource": true},
		{"id": &"koro_second_hand_strike", "trigger": Trigger.ACTIVE, "effect": Effect.CLOCKMAKER_CONTRACT, "resource": true},
		{"id": &"koro_escapement", "name": "TMC-200", "trigger": Trigger.PERSISTENT,
			"effect": Effect.PLANT_ATTACK_SPEED, "base": 5.0, "step": 7.5, "preview": "koro_escapement_art"},
		{"id": &"koro_spare_seconds", "name": "周而复始", "trigger": Trigger.PERSISTENT,
			"effect": Effect.PLANTING_SKILL_RECHARGE, "base": 0.5, "step": 0.25, "preview": "koro_spare_seconds_art"},
	]},
	&"unemployed_reaper_moi": {"name": "莫伊", "starter": &"unemployed_reaper_slash", "crystal": "死神晶石", "tint": Color("ac77ce"), "skills": [
		# 沿用已有槽位 ID，原记录的学习等级直接用于对应的实装技能。
		{"id": &"moi_shadow_harvest", "trigger": Trigger.ACTIVE, "effect": Effect.REAPER_SLASH, "resource": true},
		{"id": &"moi_stardust_embers", "trigger": Trigger.ACTIVE, "effect": Effect.REAPER_FERRY, "resource": true},
		{"id": &"moi_shift_clock", "name": "斩击", "trigger": Trigger.PERIODIC,
			"effect": Effect.VERTICAL_CLEAVE, "base": 400.0, "step": 200.0 / 6.0,
			"interval": 12.0, "max_rank_interval": 6.0, "preview": "reaper_cleave"},
		{"id": &"moi_stardust_mend", "name": "一念之间", "trigger": Trigger.PERSISTENT,
			"effect": Effect.ASH_DAMAGE, "base": 5.0, "step": 7.5, "preview": "reaper_ashes"},
	]},
	&"tiramisu_flower_crown": {"name": "提拉米苏", "starter": &"tiramisu_flower_guard", "crystal": "花冠晶石", "tint": Color("f7a8bd"), "skills": [
		# 保留既有槽位 ID，原存档的技能等级不丢失。
		{"id": &"tiramisu_nectar_mend", "trigger": Trigger.ACTIVE, "effect": Effect.TIRAMISU_PURIFY, "resource": true},
		{"id": &"tiramisu_petal_intercept", "trigger": Trigger.ACTIVE, "effect": Effect.TIRAMISU_LIFE_FLOOR, "resource": true},
		{"id": &"tiramisu_garden_reserve", "name": "余香", "trigger": Trigger.PERSISTENT,
			"effect": Effect.FRIENDLY_DAMAGE_REDUCTION, "base": 5.0, "step": 7.5, "preview": "tiramisu_garden_reserve_art"},
		{"id": &"tiramisu_falling_petals", "name": "绽放", "trigger": Trigger.PERIODIC,
			"effect": Effect.PLANT_REGENERATION, "base": 0.1, "step": 0.15, "interval": 1.0, "preview": "tiramisu_falling_petals_art"},
	]},
	&"snow_train_conductor_eve": {"name": "伊芙", "starter": &"eve_aurora_starfall", "crystal": "列车长晶石", "tint": Color("88e9ff"), "skills": [
		# 继续沿用旧档槽位 ID。
		{"id": &"eve_polar_night", "trigger": Trigger.ACTIVE, "effect": Effect.EVE_CROSS, "resource": true},
		{"id": &"eve_frost_rail_strike", "trigger": Trigger.ACTIVE, "effect": Effect.EVE_SLICE, "resource": true},
		{"id": &"eve_train_turnaround", "name": "启明星", "trigger": Trigger.PERSISTENT,
			"effect": Effect.EVE_CHARM, "base": 5.0, "step": 7.5, "preview": "eve_morning_star_icon"},
		{"id": &"eve_arrival_bell", "name": "双子星", "trigger": Trigger.PERIODIC,
			"effect": Effect.EVE_TWIN_STAR, "base": 200.0, "step": 200.0 / 6.0, "interval": 12.0, "max_rank_interval": 7.0, "preview": "eve_twin_stars_icon"},
	]},
	&"don_quixote_lancer": {"name": "堂吉诃德", "starter": &"don_quixote_charge", "growth": Growth.VICTORY, "tint": Color("ee9960"), "skills": [
		# 原技能槽ID保留，已学习等级继续有效。
		{"id": &"don_lance_vanguard", "trigger": Trigger.ACTIVE, "effect": Effect.DON_JUSTICE, "resource": true},
		{"id": &"don_battle_orders", "trigger": Trigger.ACTIVE, "effect": Effect.DON_BLOODLUST, "resource": true},
		{"id": &"don_march_supplies", "name": "血宴", "trigger": Trigger.PERSISTENT,
			"effect": Effect.DON_BLOODFEAST, "base": 1.0, "step": 1.5, "preview": "don_march_supplies_art"},
		{"id": &"don_lance_followup", "name": "管理员老爷！", "trigger": Trigger.PERSISTENT,
			"effect": Effect.DON_MANAGER, "base": 6.0, "step": 0.0, "preview": "don_lance_followup_art"},
	]},
}

## 读取角色或时装 [param character_id] 的有序技能条目，初始主动总是索引 0。
## 返回独立字典，界面和战斗均可读取。未登记角色返回空数组。
static func skills_for(character_id: StringName) -> Array[Dictionary]:
	var owner := EquipmentCatalog.role_for(character_id) # 皮肤只标注演出，所有机制与技能 ID 由本体提供。
	var character: Dictionary = CHARACTERS.get(owner, {}) # 不隐式用其他角色的配置补位。
	var skills: Array[Dictionary] = [] # 主动在前，被动在后；固定角色只登记实有技能。
	if not character.is_empty():
		var growth: Growth = character.get("growth", Growth.CRYSTAL) # 同一角色的所有时装共用成长方式。
		skills.append({"id": character.starter, "trigger": Trigger.ACTIVE, "effect": Effect.ORIGINAL, "growth": growth})
		for skill: Dictionary in character.skills: # 独立条目继承角色唯一成长策略。
			var spec: Dictionary = skill.duplicate() # 预览信息只写在本次读取的副本上。
			spec["growth"] = growth
			skills.append(spec)
		if owner != character_id:
			for entry: Dictionary in skills: # 不改共享目录，试穿也可预览这一套图标。
				entry["outfit"] = character_id
	return skills

## 计算 [param skill] 的 [param rank] 级效果值。数值单位由机制定义。
static func potency(skill: Dictionary, rank: int) -> float:
	return float(skill.get("base", 0.0)) + float(skill.get("step", 0.0)) * maxi(rank - 1, 0)

## 在 [param first] 和 [param last] 之间按 [param rank] 线性取值；未学预览按 1 级。
static func rank_value(first: float, last: float, rank: int) -> float:
	return lerpf(first, last, float(clampi(rank, 1, MAX_RANK) - 1) / float(MAX_RANK - 1))

## 返回 [param skill] 在 [param rank] 的周期秒数；无满级间隔的被动使用固定值。
static func periodic_interval(skill: Dictionary, rank: int) -> float:
	var first: float = float(skill.get("interval", 0.0)) # 基础值从周期配置读取，缺失视为未配置。
	return rank_value(first, float(skill.get("max_rank_interval", first)), rank)

## [param character_id] 的所有外观使用同一晶石；固定和胜场培养不注册物品。
static func crystal_id(character_id: StringName) -> String:
	var owner := EquipmentCatalog.role_for(character_id) # 皮肤没有独立的货币。
	var character: Dictionary = CHARACTERS.get(owner, {}) # 仅晶石培养的角色有此字段。
	return "character_crystal_" + String(owner) if character.has("crystal") else ""

## [param character_id] 的真实主动数量；兼容仅有一个技能的固定角色。
static func active_count(character_id: StringName) -> int:
	var count: int = 0
	for spec: Dictionary in skills_for(character_id):
		if spec.trigger == Trigger.ACTIVE:
			count += 1
	return count

## 固定技能在任何展示、装配或借用入口始终按一级处理。
static func effective_rank(skill: Dictionary, rank: int) -> int:
	return 1 if skill.get("growth", Growth.CRYSTAL) == Growth.FIXED else rank

## 将 [param base_seconds] 换算为 [param rank] 级冷却，研究报价和战斗运行时共用。
static func cooldown(base_seconds: float, rank: int) -> float:
	return base_seconds * (1.0 - RANK_COOLDOWN_STEP * maxi(rank - 1, 0))
