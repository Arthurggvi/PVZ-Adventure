## 经典词条门面；共享现有附魔时线、原生伤害和真实攻击，不拥有独立物理循环。
extends RefCounted
class_name RiftClassicRuntime

## 同场唯一附魔门面。
var _p: RiftAffixProgram
## 当前真实基座状态。
var actors: Dictionary[String,RiftClassicActor] = {}
## 共享阵容计划与生命事务。
var roster: RiftClassicRoster
var life: RiftClassicLife
var firing: RiftClassicFire
## 真实战斗结算事实，不直接修改持久化数据。
var rewards: RiftClassicRewardLedger
## 临时单位的真实生成与容量事务。
var summons: RiftCombatSummons

## [param program] 同场宿主。
func _init(program: RiftAffixProgram) -> void:
	_p = program
	roster = RiftClassicRoster.new(program)
	life = RiftClassicLife.new(program)
	firing = RiftClassicFire.new(program)
	rewards = RiftClassicRewardLedger.new(program)
	summons = RiftCombatSummons.new(program)

## [param plant] 实际已入树实体，[param uid] 卡身份。
func register(plant: Plant000Base,uid: String,nominal: int,selector: RiftAmmoSelector) -> void:
	var actor := RiftClassicActor.new(uid,plant,RiftAffixCatalog.effect_map(_p.records(uid)))
	actor.nominal_health=nominal
	actor.selector=selector
	actor.loadouts=_p.loadouts
	if plant.hp_component is HpComponentPlant:
		var hp: HpComponentPlant=plant.hp_component
		actor.native_reflect=hp.reflect_damage_fraction if hp.reflects_damage else 0.0
	var previous: RiftClassicActor = actors.get(uid) if RiftShotEmitter.is_battle_active(_p.game) else null # 仅真实复生保留次数；备战失败重提不继承旧实体。
	if previous != null:
		actor.growth=previous.growth
		actor.summon_growth=previous.summon_growth
		actor.paid_growth=previous.paid_growth
		actor.attack_growth=previous.attack_growth
		actor.lost_body=previous.lost_body
		actor.doom_used=previous.doom_used
		actor.shield_used=previous.shield_used
		actor.armor_used=previous.armor_used
		actor.granted_groups=previous.granted_groups
		actor.adaptation=previous.adaptation
		actor.legacy_health=previous.legacy_health
		actor.rescue_used=previous.rescue_used
	actors[uid]=actor
	life.bind_actor(actor,plant)
	actor.last_shot=_p.timeline.elapsed
	actor.next_regen=_p.timeline.elapsed+1.0
	actor.refresh(_p.timeline.elapsed)
	if RiftShotEmitter.is_battle_active(_p.game):
		for other: RiftClassicActor in actors.values(): # 真实再次入场（复生或战中灰烬）。
			if (previous!=null or _p.loadouts.is_temporary(uid)) and other.uid!=uid and other.living()!=null and other.rules.has("summon_master"):
				other.summon_growth=minf(0.6,other.summon_growth+float(other.rules.summon_master))
				other.refresh(_p.timeline.elapsed)
		roster.refresh()

## [param delta] 原时间线已推进的战斗时间；仅具备持续效果的存活基座处理。
func advance(_delta: float) -> void:
	var now: float = _p.timeline.elapsed
	firing.prune_focus(now)
	if not _p.flags.has("regen") and not _p.flags.has("adrenaline"):
		return # 无定时类词条时不逐帧扫描基座。
	for actor: RiftClassicActor in actors.values():
		var plant: Plant000Base = actor.living()
		if plant == null:
			continue
		if actor.rules.has("regen") and now >= actor.next_regen:
			actor.next_regen += 1.0
			plant.hp_component.heal(maxi(1,roundi(plant.hp_component.max_hp*float(actor.rules.regen))))
		if actor.adrenaline_until>0.0 and now>=actor.adrenaline_until:
			actor.adrenaline_until=0.0
			actor.refresh(now)

## [param receipt] 原生实伤回执，[param shot] 弹药来源；交给同一命中事件域。
func hit(receipt: Dictionary,shot: Dictionary) -> void:
	firing.hit(receipt,shot)

## [param event] 原生派生队列中的经典事务。
func resolve(event: Dictionary) -> void:
	if event.affix_event in ["classic_spawn","classic_reserve"]:
		summons.resolve(event)
	else:
		life.resolve(event)

## 释放本场临时数据；无永久状态写回。
func clear() -> void:
	summons.clear()
	summons=null
	actors.clear()
	roster.cancel()
	life.clear()
	life = null
	firing = null
	rewards = null
	_p = null

## [param uid] 存活接收者，[param inherited] 死亡时冻结的基座词条，[param health] 生命上限加值。
func apply_inheritance(uid: String,inherited: Array,health: int) -> void:
	var actor: RiftClassicActor=actors.get(uid)
	if actor==null or actor.living()==null:
		return
	_p.loadouts.inherit(uid,inherited)
	actor.legacy_health+=maxi(0,health)
	var data: Dictionary=_p.base_snapshot(uid)
	actor.rules=RiftAffixCatalog.effect_map(data.affixes)
	RiftPlantProjection.refresh(actor.living(),actor,data)
	life.project_defense(actor,actor.living())
	if actor.selector!=null:
		actor.selector.set_ping_pong(actor.rules.has("ping_pong"))
		var view: RiftLobPresentation=RiftLobPresentation.for_attack(actor.attack())
		if view!=null:
			view.refresh_selection()
	roster.refresh()
