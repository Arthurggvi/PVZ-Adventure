## 重新设计的周期型主弹词条。每个计数仅由成功离手推进，不参与原生冷却。
extends RefCounted

const Slots = preload("res://scripts/rift/battle/rift_slot_program.gd")
var _p: RiftAffixProgram
var _gifts: Dictionary={}
var _capsules: Dictionary={}
var _supper: Dictionary={}
var _cycle_shots: Dictionary={}

func _init(program: RiftAffixProgram) -> void:
	_p=program

## 准备真实槽位增益及下一槽快照；虚拟弹不修改真实装备。
func prepare(shot: Dictionary,slot: int,projection: Dictionary) -> void:
	var slots: Array=projection.slots
	var values: Dictionary=shot.program
	var next: String=str(slots[slot+1]) if slot+1<slots.size() else ""
	shot["unmodified_regular"]=float(shot.regular_factor)
	shot["slot_rate"]=Slots.rate(values,slot,projection)
	shot["socket_index"]=slot
	if values.has("slot_trigger") and not next.is_empty():
		var ammo: Dictionary=_p.loadouts.projectile_at(str(shot.base_uid),slot+1,next)
		shot["trigger_ammo"]=ammo
		shot["trigger_rate"]=Slots.rate(RiftAffixCatalog.effect_map(ammo.affixes),slot+1,projection)

## 经典伤害投影完成后再冻结派生弹，避免重复乘算基座增益。
func project_shot(shot: Dictionary,base: Dictionary) -> void:
	shot["base_regular"]=float(shot.regular_factor)
	if shot.has("trigger_ammo"):
		var child: Dictionary=Slots.payload(shot,shot.trigger_ammo,base)
		Slots.scale(child,float(shot.program.slot_trigger)*float(shot.trigger_rate))
		shot["trigger_shot"]=child
		shot.erase("trigger_ammo")
		shot.erase("trigger_rate")
	Slots.scale(shot,float(shot.get("slot_rate",1.0)))

## [param shot] 成功离手的主弹；各周期彼此独立，派生弹不会进入这里。
func committed(shot: Dictionary) -> void:
	var uid: String=str(shot.base_uid)
	var values: Dictionary=shot.program
	if values.has("gift_replay"):
		var buffer: Array=_gifts.get(uid,[])
		if buffer.size()==4:
			for old: Dictionary in buffer:
				_replay(old,float(values.gift_replay))
			buffer.clear()
		else:
			buffer.append(RiftAffixShot.replay(shot))
		_gifts[uid]=buffer
	if values.has("capsule_replay"):
		if RiftAffixCatalog.sum_effect(_p.records(uid),"capsule_replay")>0.0:
			_capsule(uid,shot)
		var ammo: String=str(shot.ammo_uid)
		if RiftAffixCatalog.sum_effect(_p.records(ammo),"capsule_replay")>0.0:
			_capsule(ammo,shot)
		elif shot.has("socket_index") and RiftAffixCatalog.sum_effect(_p.loadouts.records_at(uid,int(shot.socket_index),ammo),"capsule_replay")>0.0:
			_capsule(uid+":slot:"+str(int(shot.socket_index)),shot)
	if values.has("supper_volley"):
		_supper_fire(uid,shot,float(values.supper_volley))
	if values.has("cycle_echo"):
		_cycle_shots[uid]=RiftAffixShot.replay(shot)

## 四颗实际主弹中选择最高主伤；按四颗实际均值封顶。
func _capsule(owner: String,shot: Dictionary) -> void:
	var buffer: Array=_capsules.get(owner,[])
	buffer.append(RiftAffixShot.replay(shot))
	if buffer.size()<4:
		_capsules[owner]=buffer
		return
	var best: Dictionary=buffer[0]
	var total: float=0.0
	for item: Dictionary in buffer:
		var damage: float=float(item.damage)*float(item.regular_factor)
		total+=damage
		if damage>float(best.damage)*float(best.regular_factor):
			best=item
	var highest: float=float(best.damage)*float(best.regular_factor)
	_replay(best,minf(1.0,total*0.5/maxf(0.00001,highest)))
	_capsules.erase(owner)

## 额外齐射使用真实装配，虚拟槽不增加亡语及齐射数量。
func _supper_fire(uid: String,shot: Dictionary,rate: float) -> void:
	var raw: Array[String]=_p.loadouts.sockets(uid)
	var filled: int=raw.size()-raw.count("")
	if filled<=0:
		return
	var count: int=int(_supper.get(uid,0))+1
	if count<filled:
		_supper[uid]=count
		return
	_supper[uid]=0
	var base: Dictionary=_p.base_snapshot(uid)
	var projection: Dictionary=Slots.project(_p.loadouts,uid)
	for index: int in raw.size():
		if raw[index].is_empty():
			continue
		var ammo: Dictionary=_p.loadouts.projectile_at(uid,index,raw[index])
		var child: Dictionary=Slots.payload(shot,ammo,base)
		Slots.scale(child,rate*Slots.rate(RiftAffixCatalog.effect_map(ammo.affixes),index,projection,index))
		_p.emit_shot(child)

## 真实完成的有序遍历才重放；空槽也推进游标。
func traversal(uid: String,completed: int) -> void:
	if completed<=0 or not _cycle_shots.has(uid):
		return
	var shot: Dictionary=_cycle_shots[uid]
	var projection: Dictionary=Slots.project(_p.loadouts,uid)
	var filled: int=projection.slots.size()-projection.slots.count("")
	if filled<=0:
		return
	var first: int=0
	while str(projection.slots[first]).is_empty():
		first+=1
	var ammo: Dictionary=_p.loadouts.projectile_at(uid,first,str(projection.slots[first]))
	var base: Dictionary=_p.base_snapshot(uid)
	var rate: float=RiftAffixCatalog.sum_effect(base.affixes,"cycle_echo")*filled
	if rate<=0.0:
		return
	rate*=Slots.rate(RiftAffixCatalog.effect_map(ammo.affixes),first,projection)
	for index: int in completed:
		var child: Dictionary=Slots.payload(shot,ammo,base)
		Slots.scale(child,rate)
		_p.emit_shot(child)

func _replay(shot: Dictionary,rate: float) -> void:
	var child: Dictionary=RiftAffixShot.replay(shot)
	Slots.scale(child,rate)
	_p.emit_shot(child)
