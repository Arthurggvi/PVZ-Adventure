## 经典射击协议：冷却、血量成本、暴击、连射与真实命中收益，共用旧主弹计数。
extends RefCounted
class_name RiftClassicFire

## 同场附魔门面。
var _p: RiftAffixProgram
## 正在执行的正常轮次及其额外组；不把每个组算成一次冷却。
var _volleys: Dictionary = {}
## 已在当前轮次消费鲜血契约的基座。
## 最近实际受击者 -> 每个友军最后命中时间（集火）。
var _focus: Dictionary[int,Dictionary] = {}
## 集火历史只保留三秒内的命中，每半秒清理一次。
var _next_focus_cleanup: float = 0.0

## [param program] 同场事件门面。
func _init(program: RiftAffixProgram) -> void:
	_p=program

## [param uid] 卡，[param scheduler] 实际攻击时钟，[param attack] 原生组件。
func begin_group(uid: String,scheduler: RiftFireScheduler,attack: AttackComponentBulletBase) -> void:
	if scheduler.last_is_followup:
		return
	var actor: RiftClassicActor = _p.classic.actors.get(uid)
	if actor==null:
		return
	_volleys[uid]=[]
	actor.charge=floorf(maxf(0.0,_p.timeline.elapsed-actor.last_shot))*float(actor.rules.get("charge",0.0))
	actor.refresh(_p.timeline.elapsed)
	scheduler.set_followups(actor.groups()) # 此正常轮次冻结连续组数。

## [param shot] 即将真实生成的主弹，[param plant] 当前发射者。
func prepare_shot(shot: Dictionary,plant: Plant000Base) -> void:
	var actor: RiftClassicActor = _p.classic.actors.get(str(shot.base_uid))
	if actor==null:
		return
	var values: Dictionary=shot.program
	shot["classic_impact"]=RiftClassicAffixRules.impact(values)
	# 几何与槽序早已冻结；逐颗实际发射仍读取已经生效的生命/成长修正。
	var original: float=float(shot.parameters.get(Bullet000NormBase.E_InitParasAttr.DamageMultiplier,1.0))
	var ratio: float=plant.battle_damage_multiplier/maxf(0.00001,original)
	var cost: int=0 # 仅成功发布后实际支付。
	if actor.rules.has("blood_cost"):
		cost=mini(ceili(plant.hp_component.curr_hp*float(actor.rules.blood_cost)),maxi(0,plant.hp_component.curr_hp-plant.hp_component.death_hp-1))
		if cost>0:
			var bonus: float=float(actor.rules.blood_growth)
			ratio=plant.project_battle_aura_damage_source(&"rift_classic",actor.damage_bonus()+bonus)/maxf(0.00001,original) # 当前离手即享受成功支付所授成长。
	shot["health_cost"]=cost
	shot.regular_factor=float(shot.regular_factor)*ratio
	shot.factor=float(shot.factor)*ratio
	if actor.formation_pierce and bool(shot.lobbed):
		shot.pierce=true
	if values.has("blood_blade"):
		shot["classic_flat"]=roundi((plant.hp_component.max_hp-plant.hp_component.curr_hp)*float(values.blood_blade))
	if values.has("crit"):
		var rng:=RandomNumberGenerator.new() # 独立弹药主弹序号，空发与派生不消费。
		rng.seed=hash([_p.build.combat_seed,str(shot.ammo_uid),int(_p.fire.counts.get(str(shot.ammo_uid),0))+1,"classic_crit"])
		if rng.randf()<float(values.crit):
			shot.factor=float(shot.factor)*2.0

## [param shot] 已成功发布主弹，[param plant] 真正来源。
func committed(shot: Dictionary,plant: Plant000Base) -> void:
	var uid: String=shot.base_uid
	var actor: RiftClassicActor=_p.classic.actors.get(uid)
	if actor==null:
		return
	var paid: int=plant.hp_component.pay_health_cost(int(shot.get("health_cost",0)))
	if paid>0:
		actor.paid_growth+=float(actor.rules.get("blood_growth",0.0))
		if actor.rules.has("bath"):
			actor.lost_body+=paid
	if actor.rules.has("shot_armor"):
		(plant.hp_component as HpComponentPlant).grant_bonus_armor(maxi(1,roundi(plant.hp_component.max_hp*float(actor.rules.shot_armor))))
	actor.last_shot=_p.timeline.elapsed
	actor.refresh(_p.timeline.elapsed)
	if shot.program.has("twin"):
		_p.emit_shot(RiftAffixShot.replay(shot)) # 同弹种复制，绝不额外推进物理弹槽或主弹次数。
	if _p.flags.has("pea_signal") and int(_p.base_snapshot(uid).species) in RiftClassicFormation.PEAS:
		for other: String in _p.neighbors(plant):
			var ally: RiftClassicActor=_p.classic.actors.get(other)
			if ally!=null:
				ally.shorten(float(ally.rules.get("pea_signal",0.0)))

## [param uid] 基座，[param scheduler] 同一时钟，[param attack] 原生组件，[param volley] 当前组实际主弹，
## [param traversed] 本组是否实际跨过弹槽边界。返回整轮已完成弹组；null 表示还有真实追加组。
func finish_group(uid: String,scheduler: RiftFireScheduler,attack: AttackComponentBulletBase,volley: Array[Dictionary],traversed: bool) -> Variant:
	var actor: RiftClassicActor=_p.classic.actors.get(uid)
	var all: Array=_volleys.get(uid,[])
	for item: Dictionary in volley:
		all.append(RiftAffixShot.replay(item)) # 跨组只持有冻结几何，不持有旧目标。
	_volleys[uid]=all
	if actor!=null and traversed and actor.rules.has("reload_reset"):
		scheduler.shorten(attack.bullet_attack_cd_timer,INF)
	if scheduler.finish_release_group(attack.bullet_attack_cd_timer):
		return null
	_volleys.erase(uid)
	if actor!=null:
		actor.charge=0.0
		actor.attack_growth+=float(actor.rules.get("spinup",0.0))
		actor.refresh(_p.timeline.elapsed)
	var result: Array[Dictionary]=[]
	result.assign(all)
	return result

## [param receipt] 实际伤害回执，[param shot] 冻结真实来源。派生可治疗/冷却/击杀，但不增加主弹次数。
func hit(receipt: Dictionary,shot: Dictionary) -> void:
	var loss: int=int(receipt.get("actual_loss",0))
	var target: Character000Base=receipt.get("recipient") as Character000Base
	if loss<=0 or not is_instance_valid(target):
		return
	var actor: RiftClassicActor=_p.classic.actors.get(str(shot.get("base_uid","")))
	var source: WeakRef=shot.get("source_plant") as WeakRef
	var values: Dictionary=shot.get("classic_impact",{})
	_p.classic.rewards.hit(receipt,values) # 死后飞行弹仍有真实击杀归属。
	if values.has("erosion") and not target.is_death and target.can_receive_negative_effects():
		target.hp_component.damage_reduction.erode(float(values.erosion))
	if actor==null or actor.living()==null or source==null or source.get_ref()!=actor.living():
		return
	if actor.rules.has("front_heal"):
		var plant: Plant000Base=actor.living()
		var cell: PlantCell=_p.game.board.right_of(plant.plant_cell)
		for uid: String in _p.neighbors(plant):
			var ally: Plant000Base=_p.living(uid)
			if ally!=null and ally.plant_cell==cell:
				ally.hp_component.heal(roundi(loss*float(actor.rules.front_heal)))
				break
	if actor.rules.has("lifesteal"):
		actor.living().hp_component.heal(maxi(1,roundi(loss*float(actor.rules.lifesteal))))
	if values.has("hit_cooldown"):
		actor.shorten(float(values.hit_cooldown))
	if is_instance_valid(receipt.get("casualty")):
		if actor.rules.has("kill_reset"):
			actor.shorten(INF)
		_p.classic.summons.request_clone(actor)
	if _p.flags.has("focus"):
		var hits: Dictionary=_focus.get(target.get_instance_id(),{})
		hits[actor.uid]=_p.timeline.elapsed
		_focus[target.get_instance_id()]=hits

## [param uid] 当前攻击卡，[param target] 实际承伤者。只接受最近3秒内真实邻接友军的有效命中。
func focused(uid: String,target: Character000Base) -> bool:
	var actor: RiftClassicActor=_p.classic.actors.get(uid)
	if actor==null or actor.living()==null:
		return false
	var hits: Dictionary=_focus.get(target.get_instance_id(),{})
	for other: String in _p.neighbors(actor.living()):
		if hits.has(other) and _p.timeline.elapsed-float(hits[other])<=3.0:
			return true
	return false

## [param now] 战斗时间；仅清理集火窗口，不持有敌人节点。
func prune_focus(now: float) -> void:
	if _focus.is_empty() or now<_next_focus_cleanup:
		return
	_next_focus_cleanup=now+0.5
	for identity: int in _focus.keys():
		var hits: Dictionary=_focus[identity]
		for uid: String in hits.keys():
			if now-float(hits[uid])>3.0:
				hits.erase(uid)
		if hits.is_empty():
			_focus.erase(identity)
