## 经典生命与亡语联动，所有血池操作使用真实原生生命组件。
extends RefCounted
class_name RiftClassicLife

## 当前战场唯一附魔门面。
var _p: RiftAffixProgram

## [param program] 同场宿主。
func _init(program: RiftAffixProgram) -> void:
	_p=program

## [param actor] 当前基座状态，[param plant] 真实实体；仅安装实际拥有的原生扩展。
func bind_actor(actor: RiftClassicActor, plant: Plant000Base) -> void:
	var hp: HpComponentPlant=plant.hp_component as HpComponentPlant
	if hp==null:
		return
	# 只在实体实际提交时绑定一次事件；词条投影可重复刷新。
	project_defense(actor,plant)
	hp.combat_hp_damaged.connect(_body_loss.bind(actor))
	hp.combat_health_lost.connect(_damaged.bind(actor))
	hp.signal_hp_loss.connect(_health_changed.bind(actor))
	hp.before_death.connect(_died.bind(actor),CONNECT_ONE_SHOT)
	if _p.flags.has("ash_faith") and bool(_p.base_snapshot(actor.uid).get("ash",false)):
		var bomb: BombComponentBase=plant.get_node_or_null("BombComponent") as BombComponentBase
		if bomb!=null:
			bomb.signal_bomb_once.connect(_ash_detonated,CONNECT_ONE_SHOT)

## [param actor] 当前有效词条，[param plant] 已提交实体；继承只重新投影，不重复绑定事件。
func project_defense(actor: RiftClassicActor,plant: Plant000Base) -> void:
	var hp: HpComponentPlant=plant.hp_component as HpComponentPlant
	if hp==null:
		return
	var rules: Dictionary=actor.rules
	var source: int=_p.get_instance_id()
	if rules.has("block"):
		hp.damage_block.set_source(source,int(rules.block))
	if rules.has("thorns"):
		hp.reflects_damage=true
		hp.reflect_damage_fraction=maxf(actor.native_reflect,float(rules.thorns))
	if rules.has("shield"):
		hp.combat_damage_filter=_shield.bind(actor)
	hp.share_rear_fraction=float(rules.get("guard_share",0.0))
	if rules.has("doom") or _p.flags.has("rescue"):
		hp.combat_body_filter=_lethal.bind(actor)
	if rules.has("shield") or rules.has("doom") or _p.flags.has("rescue"):
		hp.combat_lethal_available=_may_intercept.bind(actor)
	if rules.has("bank"):
		hp.heal_overflow=_overflow.bind(actor)


## [param amount] 已原生减伤后的有效攻击，[param actor] 圣盾持有者。
func _shield(amount: int,actor: RiftClassicActor) -> int:
	if is_instance_valid(_p) and RiftShotEmitter.is_battle_active(_p.game) and amount>0 and not actor.shield_used:
		actor.shield_used=true
		return 0 # 抵消完整实际攻击，护甲和本体都不损失。
	return amount

## [param amount] 原生护甲吸收后的本体损失，[param scope] 原命中归因，[param receipt] 回执，[param actor] 真承伤者。
func _lethal(amount: int,scope: CombatHitScope,receipt: Variant,actor: RiftClassicActor) -> int:
	var plant: Plant000Base=actor.living()
	if not is_instance_valid(_p) or not RiftShotEmitter.is_battle_active(_p.game) or plant==null or not plant.hp_component.would_die_from_damage(amount):
		return amount
	if actor.rules.has("doom") and not actor.doom_used:
		actor.doom_used=true
		actor.doomed=true
		plant.hp_component.set_immunity_source(_p.get_instance_id(),true)
		_p.submit({"affix_event":"classic_doom","plant":weakref(plant),"uid":actor.uid},float(actor.rules.doom))
		return maxi(0,plant.hp_component.curr_hp-plant.hp_component.death_hp-1)
	return 0 if RiftClassicProtection.rescue(_p,actor,amount,scope,receipt) else amount

## [param scope] 当前真实必杀资格，[param actor] 防护持有者。只转换仍有未消费保护的必杀。
func _may_intercept(scope: CombatHitScope,actor: RiftClassicActor) -> bool:
	if not is_instance_valid(_p) or not RiftShotEmitter.is_battle_active(_p.game):
		return false
	return (actor.rules.has("shield") and not actor.shield_used) or (actor.rules.has("doom") and not actor.doom_used) or RiftClassicProtection.candidate(_p,actor,scope)!=null

## [param amount] 治疗溢出量，[param actor] 血库持有者。
func _overflow(amount: int,actor: RiftClassicActor) -> void:
	var plant: Plant000Base=actor.living()
	if is_instance_valid(_p) and RiftShotEmitter.is_battle_active(_p.game) and plant!=null and amount>0:
		(plant.hp_component as HpComponentPlant).grant_bonus_armor(amount)

## [param amount] 实际本体生命损失，[param actor] 受击者。
func _body_loss(amount: int,actor: RiftClassicActor) -> void:
	if is_instance_valid(_p) and RiftShotEmitter.is_battle_active(_p.game) and actor.rules.has("bath"):
		actor.lost_body+=amount

## [param amount] 实际损失（含护甲），[param actor] 受击者。
func _damaged(amount: int,actor: RiftClassicActor) -> void:
	if amount<=0 or not is_instance_valid(_p) or not RiftShotEmitter.is_battle_active(_p.game):
		return
	if actor.rules.has("adrenaline"):
		actor.adrenaline_until=_p.timeline.elapsed+3.0
	if actor.rules.has("adapt"):
		actor.adaptation=minf(0.75,actor.adaptation+float(actor.rules.adapt))
	actor.refresh(_p.timeline.elapsed)

## [param _health] 当前血量，[param _drop] 原表现参数，[param actor] 真实植物。
func _health_changed(_health: int,_drop: bool,actor: RiftClassicActor) -> void:
	var plant: Plant000Base=actor.living()
	if plant==null or not is_instance_valid(_p) or not RiftShotEmitter.is_battle_active(_p.game):
		return
	if actor.rules.has("unyielding") and not actor.armor_used and plant.hp_component.living_health_fraction()<0.5:
		actor.armor_used=true
		(plant.hp_component as HpComponentPlant).grant_bonus_armor(roundi(plant.hp_component.max_hp*float(actor.rules.unyielding)))
	actor.refresh(_p.timeline.elapsed)

## [param _cause] 原生死因，[param actor] 真实死亡者；不伪造额外死亡事件。
func _died(_cause: CombatHitScope.DeathCause,actor: RiftClassicActor) -> void:
	if not is_instance_valid(_p) or not RiftShotEmitter.is_battle_active(_p.game):
		return
	var dead: Variant=actor.plant_ref.get_ref()
	if not is_instance_valid(dead) or not dead.death_recording_enabled:
		return
	for other: RiftClassicActor in _p.classic.actors.values():
		if other==actor or other.living()==null or other.living().hp_component.is_death:
			continue
		other.growth+=float(other.rules.get("darkstar",0.0))
		# 灰烬的实际引爆事件需要原生事件，普通死亡不冒充引爆。
		other.refresh(_p.timeline.elapsed)
	_queue_inheritance(actor,dead)
	_p.classic.summons.request_reserve(actor,dead)
	_p.submit({"affix_event":"classic_roster"}) # 原生占格完成后重算动态光环。

## [param event] 已冻结时间线/死亡事件。
func resolve(event: Dictionary) -> void:
	match str(event.affix_event):
		"classic_roster":
			_p.classic.roster.refresh()
		"classic_transfer":
			var receiver: Plant000Base=event.target.get_ref() as Plant000Base
			if receiver!=null and _p.living(str(event.uid))==receiver:
				_p.classic.apply_inheritance(str(event.uid),event.records,int(event.health))
		"classic_doom":
			var plant: Plant000Base=event.plant.get_ref() as Plant000Base
			if is_instance_valid(plant) and not plant.is_death:
				plant.hp_component.set_immunity_source(_p.get_instance_id(),false)
				plant.hp_component.Hp_loss_death(false) # 到期强制死亡走同一原生死亡管线。

## 真实灰烬爆炸完成，区别于普通死亡或清场。
func _ash_detonated() -> void:
	if not is_instance_valid(_p) or not RiftShotEmitter.is_battle_active(_p.game):
		return
	for actor: RiftClassicActor in _p.classic.actors.values():
		if actor.living()!=null:
			actor.granted_groups+=int(actor.rules.get("ash_faith",0))

## 清理旧回调对本场门面的引用；场景退场后拒绝触发。
func clear() -> void:
	_p=null

## [param actor] 真正死亡的基座，[param plant] 原死者实体。冻结后方真实接收者及词条，不制造永久库存修改。
func _queue_inheritance(actor: RiftClassicActor,plant: Plant000Base) -> void:
	if not actor.rules.has("will_transfer") and not actor.rules.has("will_health"):
		return
	for uid: String in _p.neighbors(plant):
		var receiver: Plant000Base=_p.living(uid)
		if receiver!=null and _p.game.board.right_of(receiver.plant_cell)==plant.plant_cell:
			var records: Array=_p.records(actor.uid) if actor.rules.has("will_transfer") else []
			var health: int=roundi(plant.hp_component.max_hp*float(actor.rules.get("will_health",0.0)))
			_p.submit({"affix_event":"classic_transfer","target":weakref(receiver),"uid":uid,"records":records,"health":health})
			return
