## 单个已提交基座的经典构筑状态；数值与事件由原生命/攻击组件结算。
extends RefCounted
class_name RiftClassicActor

## 本场独立基座身份、实际实体弱引用与词条投影。
var uid: String
var plant_ref: WeakRef
var rules: Dictionary
## 累计成长、动态阵容及实际损失。
var growth: float = 0.0
var summon_growth: float = 0.0
var formation_damage: float = 0.0
var lost_body: int = 0
var paid_growth: float = 0.0
var attack_growth: float = 0.0
var adaptation: float = 0.0
var adrenaline_until: float = 0.0
var last_shot: float = 0.0
var charge: float = 0.0
var granted_groups: int = 0
var flag_groups: int = 0
## 相邻火力支援对实际投手的贯穿授权。
var formation_pierce: bool = false
var shield_used: bool = false
var armor_used: bool = false
var doom_used: bool = false
var doomed: bool = false
var next_regen: float = 1.0
## 星级与生成比例后的原生生命基值，坚韧及遗志由统一投影处理。
var nominal_health: int = 1
## 真实原生攻击对应的独立取弹器，无弹槽时为空。
var selector: RiftAmmoSelector
## 当前实体的真实装配权威；装备变化才重算增压。
var loadouts: RiftBattleLoadouts
## 本场已继承的生命上限点数。
var legacy_health: int = 0
## 一次性援护已使用，复生不清零。
var rescue_used: bool = false
## 物种固有反伤基值，不由后续附魔降低。
var native_reflect: float=0.0

## [param identity] 卡牌身份，[param plant] 实际实体，[param effects] 当前合法机制。
func _init(identity: String, plant: Plant000Base, effects: Dictionary) -> void:
	uid = identity
	plant_ref = weakref(plant)
	rules = effects

## 仅返回尚在真实战场存活的植物。
func living() -> Plant000Base:
	var plant: Plant000Base = plant_ref.get_ref() as Plant000Base
	return plant if is_instance_valid(plant) and plant.is_inside_tree() and not plant.is_death and not plant.hp_component.is_death and not plant.is_queued_for_deletion() else null

## 真实攻击组件，可为空（肉盾/功能植物）。
func attack() -> AttackComponentBulletBase:
	var plant: Plant000Base = living()
	return plant.get_node_or_null("AttackComponent") as AttackComponentBulletBase if plant != null else null

## 当前额外发射组数；冻结资格在实际原生攻击轮开始时读取。
func groups() -> int:
	var plant: Plant000Base = living()
	if plant == null:
		return 0
	return int(rules.get("multi_fire",0)) + granted_groups + flag_groups + (1 if rules.has("low_groups") and plant.hp_component.living_health_fraction() < float(rules.low_groups) else 0)

## [param now] 战斗秒；复用原生独立光环及攻击速度来源。
func refresh(now: float) -> void:
	var plant: Plant000Base = living()
	if plant == null:
		return
	var hp: HpComponent = plant.hp_component
	plant.set_battle_aura_damage_source(&"rift_classic", damage_bonus())
	var weapon: AttackComponentBulletBase = attack()
	if weapon != null:
		var extra_slots: int=RiftAffixCatalog.Magazine.extra(loadouts.sockets(uid)) if loadouts!=null else 0
		if weapon.cadence is RiftFireScheduler and (weapon.cadence as RiftFireScheduler).set_fixed_period(weapon.bullet_attack_cd_timer,RiftAffixCatalog.Magazine.fixed_interval(rules)):
			weapon._refresh_attack_rate()
		weapon.set_attack_rate_source(get_instance_id(), float(rules.get("haste",0.0)) + attack_growth + (float(rules.get("adrenaline",0.0)) if now < adrenaline_until else 0.0) + extra_slots*float(rules.get("mag_speed",0.0)))
	hp.damage_reduction.set_source(get_instance_id(), adaptation)

## [param seconds] 真实基础冷却缩短，不直接递归发射。
func shorten(seconds: float) -> void:
	var weapon: AttackComponentBulletBase = attack()
	if weapon != null and weapon.cadence is RiftFireScheduler:
		(weapon.cadence as RiftFireScheduler).shorten(weapon.bullet_attack_cd_timer, seconds)

## 当前实际伤害光环总量，供发射前纯计算与生效来源共享。
func damage_bonus() -> float:
	var plant: Plant000Base=living()
	if plant==null:
		return 0.0
	var hp: HpComponent=plant.hp_component
	var missing: float=floorf(hp.missing_health_percent()/5.0)*float(rules.get("berserker",0.0))
	var bath: float=floorf(float(lost_body)/maxf(1.0,hp.max_hp*0.1))*float(rules.get("bath",0.0))
	return growth+formation_damage+paid_growth+missing+bath+charge+float(rules.get("summon_floor",0.0))+summon_growth

## [param count] 真实事件赠予的攻击机会；不重置常规冷却。
func grant_attacks(count: int) -> void:
	var weapon: AttackComponentBulletBase=attack()
	if weapon!=null and weapon.cadence is RiftFireScheduler:
		(weapon.cadence as RiftFireScheduler).grant_attacks(weapon.bullet_attack_cd_timer,count)
