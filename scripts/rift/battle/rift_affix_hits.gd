## 实际命中、真实伤害归因与状态反应。所有伤害/控制仍走原生入口，派生只提交已有物理队列。
extends RefCounted
class_name RiftAffixHits

## 单场事件门面。
var _p: RiftAffixProgram
## 命中计数及新词条的独立执行域。
var reworked = null # 真实主弹命中重做域。
## 仅启用记忆词条时保留目标上一弹种；弱引用清理真实离场。
var _history: Dictionary[int,Dictionary]={}
## 真实弱引用记忆只需低频清理；不在每颗弹体或每帧遍历所有敌人。
var _next_cleanup: float=0.0
## 原附着账本上的一次性反应。
var reactions: RiftAffixReactions

## [param program] 当前场。
func _init(program: RiftAffixProgram) -> void:
	_p=program
	reactions=RiftAffixReactions.new(program)
	reworked=preload("res://scripts/rift/battle/rift_reworked_hits.gd").new(program)

## [param target] 真正即将被击杀者，[param shot] 当前弹药。原生致死前回调只记录候选，实际击杀回执才消费。
func capture_kill_status(target: Zombie000Base,shot: Dictionary) -> void:
	var marks: Dictionary = _p.ammo.mark_snapshot(target.get_instance_id()) # 先于真正死亡清理。
	shot["kill_status"]={"id":target.get_instance_id(),"states":RiftAffixStatus.capture(target,marks),"had_infection":marks.has("infection")}

## [param receipt] 真实承伤回执，[param point] 世界位置，[param contact] 接触身份，[param shot] 弹体快照。
func before_payload(receipt: Dictionary,point: Vector2,contact: int,shot: Dictionary) -> void:
	if str(shot.get("impact_kind","direct"))!="direct":
		return
	var target: Character000Base=receipt.get("recipient") as Character000Base
	if not is_instance_valid(target):
		return
	if shot.has("program") or shot.has("bounce_left"):
		if not shot.has("spent"):
			shot["spent"]={}
		shot.spent["hit"]=true # 实际接触即取消未命中陷阱，格挡不算落空。
	if int(receipt.get("actual_loss",0))<=0:
		return
	var values: Dictionary=shot.get("program",{})
	var id: int=target.get_instance_id()
	if _p.flags.has("memory"):
		_memory(target,receipt,point,contact,shot,values)
	if values.has("armor_shards") and int(receipt.get("armor_broken",0))>0:
		_p.flight.radial_payload(shot,_p.build.catalog.projectiles.get("spike",{}),point,4*int(receipt.armor_broken),[contact,id])

## [param receipt] 实伤，[param point] 碰撞位置，[param contact] 接触者，[param shot] 本发来源。
func after_payload(receipt: Dictionary,point: Vector2,contact: int,shot: Dictionary) -> void:
	if str(shot.get("impact_kind","direct"))!="direct" or int(receipt.get("actual_loss",0))<=0:
		return
	var target: Character000Base=receipt.get("recipient") as Character000Base
	if not is_instance_valid(target):
		return
	var values: Dictionary=shot.get("program",{})
	var id: int=target.get_instance_id()
	var alive: bool=not target.is_death and not target.hp_component.is_death
	if alive:
		for kind: String in ["conductor","fuse"]:
			if values.has(kind):
				_p.ammo.mark(target,{"kind":kind,"seconds":0.0},shot)
		if values.has("infection_count"):
			_p.ammo.mark(target,{"kind":"infection","seconds":0.0,"count":int(values.infection_count)},shot)
		if values.has("antiheal"):
			_p.ammo.mark(target,{"kind":"antiheal","seconds":float(values.antiheal)},shot)
	reworked.hit(receipt,point,contact,shot)
	var captured: Dictionary=shot.get("kill_status",{})
	if is_instance_valid(receipt.get("casualty")) and captured.get("id",0)==id and not captured.states.is_empty():
		var spec: Dictionary=reactions.choose(captured.states,shot,id)
		if values.has("infection_count") and not bool(captured.get("had_infection",false)):
			reactions.spread(shot,point,id,int(values.infection_count),spec) # 既有感染标记已由真实死亡观察消费。
		shot.erase("kill_status")
	if not values.is_empty() or int(shot.get("bounce_left",0))>0:
		_p.flight.hit(receipt,point,contact,shot)

## [param target] 实际目标及其上一弹种记录。不同弹种才附加上一固有效果，记录永远来自当前原弹药。
func _memory(target: Character000Base,receipt: Dictionary,point: Vector2,contact: int,shot: Dictionary,values: Dictionary) -> void:
	var id: int=target.get_instance_id()
	var key: String=str(shot.get("payload_id",str(shot.bullet)+":"+str(shot.skin)))
	var previous: Dictionary=_history.get(id,{})
	if values.has("memory") and not previous.is_empty() and previous.payload!=key and not previous.spec.is_empty() and RiftAmmoRules.find(shot.effects,str(previous.spec.kind)).is_empty():
		var copy: Dictionary=shot.duplicate() # 仅本次回执附加，不污染贯穿母弹后续命中。
		copy.effects=[previous.spec]
		_p.ammo.on_hit(receipt,point,contact,copy)
	_history[id]={"target":weakref(target),"payload":key,"spec":RiftAffixShot.portable_effect(shot.effects)}

## [param spec] 实际状态，[param target] 新受击者，[param shot] 来源。
func apply_portable(target: Character000Base,spec: Dictionary,shot: Dictionary) -> bool:
	return RiftAffixStatus.apply(target,spec,shot,_p.ammo)

## [param event] 已消费反噬标记；使用真实啃咬的伤害，不触发第二次啃咬。
func resolve_bite(event: Dictionary) -> void:
	var target: Zombie000Base=event.target.get_ref() as Zombie000Base
	if is_instance_valid(target) and not target.is_hypno:
		RiftAmmoImpact.apply_reported(target,int(event.damage),BulletRegistry.AttackMode.Norm,CombatHitScope.new(),event.attribution,_p.receive_hit)

## 清理已经离场的命中记忆。
func advance() -> void:
	if _p.timeline.elapsed < _next_cleanup or _history.is_empty():
		return
	_next_cleanup = _p.timeline.elapsed + 0.5
	for id: int in _history.keys():
		var target: Variant=_history[id].target.get_ref()
		if not is_instance_valid(target) or target.is_death or target.is_hypno:
			_history.erase(id)

## 释放本场记忆。
func clear() -> void:
	_history.clear()
	reworked=null
	_p=null
