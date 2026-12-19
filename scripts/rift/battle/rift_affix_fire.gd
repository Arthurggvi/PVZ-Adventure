## 单株独立攻击周期与离手事务。独立于弹槽选择及原生时钟，所有主弹统一在这里提交计数。
extends RefCounted
class_name RiftAffixFire

## 本场事件门面；Node 宿主拥有生命周期。
var _p: RiftAffixProgram
## 主弹及正常攻击轮计数；只在真实离手后推进主弹。
var _groups: Dictionary[String,RiftVolleySession]={} # 单株尚未完成的原生齐射。
var counts: Dictionary[String,int] = {}
var attack_cycles: Dictionary[String,int] = {}
## 首发消费、周期型附魔及各卡独立记忆。
var _first_used: Dictionary[String,bool] = {}
var reworked = null # 周期型附魔独立状态域。
var _mixed: Dictionary = {}
var previous: Dictionary = {}
var last_volley: Dictionary = {}

## [param program] 本场附魔门面。
func _init(program: RiftAffixProgram) -> void:
	_p=program
	reworked=preload("res://scripts/rift/battle/rift_reworked_fire.gd").new(program)

## [param attack] 原生离手；[param uid] 基座；[param scheduler] 独立时钟；[param selector] 取弹；[param receiver] 原生命中入口。
func release(attack: AttackComponentBulletBase,uid: String,scheduler: RiftFireScheduler,selector: RiftAmmoSelector,receiver: Callable) -> void:
	if not RiftShotEmitter.is_battle_active(_p.game) or not is_instance_valid(attack) or not attack.is_enabling or not attack.is_attack_res or attack.owner.is_death or attack.owner.is_cold_frozen() or not is_instance_valid(attack.bullets):
		_groups.erase(uid)
		scheduler.cancel_request()
		return
	var group: RiftVolleySession=_groups.get(uid) # 同次动作的多个真实离手共用一次取弹。
	if group==null or group.serial!=scheduler.request_serial:
		if not scheduler.take_release(attack.bullet_attack_cd_timer):
			return
		_p.classic.firing.begin_group(uid,scheduler,attack)
		group=RiftVolleySession.new(scheduler.request_serial,_p.base_snapshot(uid),selector,_p.loadouts)
		_groups[uid]=group
		if not scheduler.last_is_followup:
			attack_cycles[uid]=int(attack_cycles.get(uid,0))+1
	var batch: Array=group.take(attack.payload_release_channel)
	if batch.is_empty() and group.remaining>0:
		return
	var values: Dictionary=RiftAffixCatalog.effect_map(group.base.affixes)
	var lob: RiftLobPresentation=RiftLobPresentation.for_attack(attack)
	if lob!=null:
		lob.released()
	var before: int=group.volley.size() # 同一个离手刻点仍只发布一次原生射击信号与音效。
	for entry: Dictionary in RiftVolley.capture(attack,group.base,group.selected,batch,group.release_sites(attack)):
		group.publish(_p,attack,entry,receiver)
	if group.volley.size()>before:
		attack.signal_shoot_bullet.emit()
		attack.play_throw_sfx()
	if group.remaining==0:
		_groups.erase(uid)
		reworked.traversal(uid,group.completed_cycles)
		var complete: Variant=_p.classic.firing.finish_group(uid,scheduler,attack,group.volley,group.traversed)
		if complete!=null:
			_finish(uid,values,complete)

## [param shot] 待发布主弹，[param uid] 基座，[param definition] 弹药，[param base] 基座快照，[param cycle_index] 当前发射位实际遍历编号。
func prepare_root(shot: Dictionary,uid: String,definition: Dictionary,base: Dictionary,cycle_index: int) -> void:
	var ammo_uid: String=str(definition.uid) # 两种卡各自计数。
	var values: Dictionary=RiftAffixCatalog.effect_map(base.affixes+definition.affixes)
	shot["program"]=values
	shot["base_uid"]=uid
	shot["ammo_uid"]=ammo_uid
	shot["payload_id"]=definition.definition_id
	shot["root_world"]=_p.game.bullets.to_global(shot.parameters[Bullet000NormBase.E_InitParasAttr.Position])
	shot["aim_world"]=shot.parameters.get(Bullet000NormBase.E_InitParasAttr.EnemyGloPos,shot.root_world)
	var ordinal: int=int(counts.get(uid,0))+1
	var ammo_ordinal: int=int(counts.get(ammo_uid,0))+1
	if values.has("bounce_legs") and ordinal%3==0:
		shot["bounce_left"]=int(values.bounce_legs)
		shot.pierce=false # 第一次真实命中转入一条有界回弹链。
	if values.has("swarm_count") and ammo_ordinal%3!=0:
		values.erase("swarm_count")
	shot["extra_split"]=int(values.get("extra_split",0))
	if values.has("seam"):
		RiftAffixFireCopies.add_seam(_p.loadouts,shot,uid,ammo_uid)
	if values.has("mixed") and cycle_index>=0:
		var state: Dictionary=_mixed.get(uid,{})
		if state.get("cycle",-1)!=cycle_index:
			state={"cycle":cycle_index,"seen":{},"next":{}}
			_mixed[uid]=state
		RiftAffixShot.add_payload_effect(shot,state.next)

## [param shot] 已成功生成的主弹，[param plant] 实际来源。
func commit_root(shot: Dictionary,plant: Plant000Base) -> void:
	var uid: String=shot.base_uid
	var ammo_uid: String=shot.ammo_uid
	counts[uid]=int(counts.get(uid,0))+1
	counts[ammo_uid]=int(counts.get(ammo_uid,0))+1
	var values: Dictionary=shot.program
	var old: Dictionary=previous.get(uid,{})
	if values.has("repeat_payload") and not old.is_empty() and old.payload_id!=shot.payload_id:
		_p.emit_shot(RiftAffixFireCopies.at_release(old,shot))
	if values.has("fork_every") and int(counts[uid])%int(values.fork_every)==0:
		_p.submit({"affix_event":"fork","shot":RiftAffixShot.replay(shot),"lane":plant.lane})
	if _mixed.has(uid):
		var state: Dictionary=_mixed[uid]
		state.next={}
		if not state.seen.has(shot.payload_id):
			for earlier: Dictionary in state.seen.values(): # 首个实际可移植的已见弹种。
				if not earlier.is_empty():
					state.next = earlier
					break
			# 无可移植效果的弹种也参与遍历去重。
			state.seen[shot.payload_id] = RiftAffixShot.portable_effect(shot.effects)
	reworked.committed(shot)
	if values.has("repeat_payload"):
		previous[uid]=RiftAffixShot.replay(shot)

## [param uid] 基座，[param values] 轮次词条，[param volley] 真实主弹。
func _finish(uid: String,values: Dictionary,volley: Array[Dictionary]) -> void:
	if not volley.is_empty():
		var last: Dictionary=volley[-1]
		if values.has("echo_delay"):
			_p.emit_shot(RiftAffixShot.replay(last),float(values.echo_delay))
		if values.has("mirror") and int(attack_cycles[uid])%int(values.mirror)==0:
			RiftAffixFireCopies.mirror(_p,last_volley,uid,last)
	if not _p.flags.has("mirror"):
		return # 没有镜像时不复制全场每轮弹组。
	var copies: Array[Dictionary]=[]
	for shot: Dictionary in volley: # 仅保存不可变重放快照，不保留旧目标引用。
		copies.append(RiftAffixShot.replay(shot))
	last_volley[uid]=copies

## [param uid] 卡，[param records] 词条，[param claims] 本颗成功生成后消费的首发身份。
func first_factor(uid: String,records: Array,claims: Array[String]) -> float:
	var factor: float=1.0
	for record: Dictionary in records:
		if record.effects.has("first_damage"):
			var key: String=uid+":"+str(record.id)
			if not _first_used.has(key):
				factor*=float(record.effects.first_damage)
				claims.append(key)
	return factor

## [param claims] 仅成功发布后消费的真实首发身份。
func consume_first(claims: Array[String]) -> void:
	for key: String in claims:
		_first_used[key]=true

## [param uid] 新实体完成占格，丢弃上一实体未消费的发射组。
func forget_group(uid: String) -> void:
	_groups.erase(uid)
