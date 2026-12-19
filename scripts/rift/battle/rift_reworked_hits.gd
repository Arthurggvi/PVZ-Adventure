## 命中型重做词条。只处理真实主弹，派生事件复用原安全队列。
extends RefCounted

const Slots = preload("res://scripts/rift/battle/rift_slot_program.gd")
var _p: RiftAffixProgram
var _hits: Dictionary[String,int]={}
var _haunt: Dictionary[String,int]={}

func _init(program: RiftAffixProgram) -> void:
	_p=program

## 真实主伤路由中的同击加成；不额外扣血或绕过原生防御。
func bonus(primary: int,target: Character000Base,shot: Dictionary) -> int:
	if int(shot.source)!=RiftShotEmitter.Source.ROOT or str(shot.get("impact_kind","direct"))!="direct":
		return 0
	var values: Dictionary=shot.get("program",{})
	var next: int=int(_hits.get(str(shot.ammo_uid),0))+1
	var extra: float=0.0
	if values.has("follow_push") and next%3==0:
		extra+=primary*0.6
	if values.has("pull") and next%3==0:
		extra+=primary*0.6
	if values.has("shatter") and target.is_cold_frozen():
		extra+=primary*0.4
	if values.has("backlash"):
		var bite: AttackComponentZombieNorm=target.get_node_or_null("AttackComponent") as AttackComponentZombieNorm
		var base_bite: float=float(bite.init_attack_value_per_min)*8.0/Engine.physics_ticks_per_second if bite!=null else 0.0
		extra+=clampf(base_bite*0.5,primary*0.2,primary*0.6)
	return roundi(extra)

## 仅有效直击推进计数；首击型效果共享弹体的一次性门闩。
func hit(receipt: Dictionary,point: Vector2,contact: int,shot: Dictionary) -> void:
	if int(shot.source)!=RiftShotEmitter.Source.ROOT:
		return
	var values: Dictionary=shot.get("program",{})
	var target: Character000Base=receipt.get("recipient") as Character000Base
	var uid: String=str(shot.ammo_uid)
	var id: int=target.get_instance_id()
	var alive: bool=not target.is_death and not target.hp_component.is_death
	if values.has("follow_push") or values.has("pull"):
		_hits[uid]=int(_hits.get(uid,0))+1
		if _hits[uid]%3==0:
			if values.has("follow_push") and alive:
				var cells: float=0.7 if absf(float(receipt.get("forced_direction",0.0)))>0.0 else 0.35
				_p.submit({"affix_event":"push","target":weakref(target),"offset":float(shot.pitch)*cells})
			if values.has("pull"):
				_queue("pull",shot,point,target,contact)
	if values.has("haunt_hit") and not shot.get("spent",{}).has("haunt_proc"):
		var first: bool=RiftAffixShot.once(shot,"haunt_contact")
		if first:
			_haunt[uid]=int(_haunt.get(uid,0))+1
		if int(_haunt.get(uid,0))>=4 or is_instance_valid(receipt.get("casualty")):
			_haunt[uid]=0
			RiftAffixShot.once(shot,"haunt_proc")
			_queue("haunt",shot,point,target,contact)
	for kind: String in ["return_once","root_trap","slot_trigger"]:
		if values.has(kind) and RiftAffixShot.once(shot,"rework:"+kind):
			_queue(kind,shot,point,target,contact)

func _queue(kind: String,shot: Dictionary,point: Vector2,target: Character000Base,contact: int) -> void:
	var event: Dictionary={"affix_event":"reworked_hit","kind":kind,"shot":RiftShotEmitter.effect_snapshot(shot),"point":point,"target":weakref(target),"id":target.get_instance_id(),"contact":contact}
	_p.submit(event)

## 派生弹不携带任何生成型 program，因此所有链路只有一层。
func resolve(event: Dictionary) -> void:
	var shot: Dictionary=event.shot
	var point: Vector2=event.point
	var target: Character000Base=event.target.get_ref() as Character000Base
	match str(event.kind):
		"pull":
			_pull(event,target)
		"root_trap":
			var trap: Dictionary=RiftAffixShot.derive(shot,_p.game,point,Vector2.RIGHT,0.3)
			trap["stationary_seconds"]=3.0
			trap.pierce=false
			trap.excluded=[int(event.contact),int(event.id)]
			trap.parameters[Bullet000NormBase.E_InitParasAttr.IsActivateLane]=true
			_p.emit_shot(trap)
		"return_once":
			var home: Vector2=shot.root_world
			var heading: Vector2=(home-point).normalized()
			if heading==Vector2.ZERO:
				heading=Vector2.LEFT
			var start: Vector2=point-heading*float(shot.pitch)*0.4
			var child: Dictionary=RiftAffixShot.derive(shot,_p.game,start,heading,0.4)
			child.range_px=start.distance_to(home)
			child.pierce=true
			_p.emit_shot(child)
		"haunt","slot_trigger":
			var is_haunt: bool=event.kind=="haunt"
			if not is_haunt and not shot.has("trigger_shot"):
				return
			var origin: Vector2=shot.root_world if is_haunt else point
			if not is_instance_valid(target) or target.is_death or target.hp_component.is_death or target.is_hypno:
				var options: Array[Character000Base]=_p.targets.nearby(point,float(shot.pitch)*12.0,int(shot.statuses),{int(event.id):true})
				target=options[0] if not options.is_empty() else null
			if target==null:
				return
			if not is_haunt and origin.distance_to(target.hurt_box_component.global_position)<float(shot.pitch)*0.25:
				origin-=Vector2(float(shot.pitch)*0.35,0.0)
			var payload: Dictionary=shot if is_haunt else shot.trigger_shot
			var child: Dictionary=RiftAffixShot.derive(payload,_p.game,origin,Vector2.RIGHT)
			RiftAffixShot.aim(child,_p.game,origin,target,false)
			_p.emit_shot(child)

## 附伤至多两名额外敌人；聚拢方向只能远离植物。
func _pull(event: Dictionary,target: Character000Base) -> void:
	var shot: Dictionary=event.shot
	var point: Vector2=event.point
	var others: Array[Character000Base]=_p.targets.nearby(point,float(shot.pitch)*2.0,int(shot.statuses),{int(event.id):true,int(event.contact):true})
	var group: Array[Character000Base]=[]
	if is_instance_valid(target) and not target.is_death:
		group.append(target)
	var right: float=point.x
	var source: Dictionary=RiftAmmoImpact.secondary_source(shot)
	var scope:=CombatHitScope.new()
	scope.exclude_identity(int(event.id))
	scope.exclude_identity(int(event.contact))
	for index: int in mini(2,others.size()):
		var enemy: Character000Base=others[index]
		group.append(enemy)
		right=maxf(right,enemy.hurt_box_component.global_position.x)
		RiftAmmoImpact.apply_reported(enemy,roundi(float(shot.damage)*float(shot.factor)*0.6),int(shot.damage_mode) as BulletRegistry.AttackMode,scope,source,_p.receive_hit)
	for enemy: Character000Base in group:
		if is_instance_valid(enemy) and enemy is Zombie000Base and is_instance_valid(enemy.move_component) and not enemy.is_death:
			var shift: float=clampf(right-enemy.hurt_box_component.global_position.x,0.0,float(shot.pitch)*0.7)
			enemy.move_component.apply_forced_displacement(Vector2(shift,0.0),0.3)
