## 命中与退场驱动的附魔弹道。回弹、追踪、折跃与借道均生成真实弹体；伤害由原生碰撞决定。
extends RefCounted
class_name RiftAffixFlight

## 当前战场及唯一后续事务执行器。
var _p: RiftAffixProgram
var trajectory: RiftAffixTrajectory

## [param program] 本场事件门面。
func _init(program: RiftAffixProgram) -> void:
	_p=program
	trajectory=RiftAffixTrajectory.new(program)

## [param receipt] 原生命中；[param point] 实际碰撞；[param contact] 接触者；[param shot] 发射快照。
func hit(receipt: Dictionary,point: Vector2,contact: int,shot: Dictionary) -> void:
	var target: Character000Base=receipt.get("recipient") as Character000Base
	if not is_instance_valid(target):
		return
	var values: Dictionary=shot.get("program",{})
	if int(shot.get("bounce_left", 0)) <= 0 and not values.has("swarm_count") and not values.has("blink") and not values.has("detour"):
		return # 普通弹命中不创建附魔飞行事件。
	var event: Dictionary = {"point":point,"shot":RiftShotEmitter.effect_snapshot(shot),"contact":contact,"recipient":target.get_instance_id(),"lane":target.lane,"target":weakref(target)}
	if int(shot.get("bounce_left",0))>0 and RiftAffixShot.once(shot,"bounce"):
		_p.submit(event.merged({"affix_event":"bounce"}))
	if values.has("swarm_count") and RiftAffixShot.once(shot,"swarm"):
		_p.submit(event.merged({"affix_event":"swarm","count":int(values.swarm_count)}))
	for key: String in ["blink","detour"]:
		if values.has(key) and RiftAffixShot.once(shot,key):
			_p.submit(event.merged({"affix_event":key}))
## [param cause] 原生正常退场原因，[param point] 实际世界终点，[param shot] 本发快照。
func exited(cause: Bullet000NormBase.ExitCause,point: Vector2,shot: Dictionary) -> void:
	if not RiftShotEmitter.is_battle_active(_p.game) or cause==Bullet000NormBase.ExitCause.IMPACT:
		return
	if shot.has("home_target") and int(shot.get("bounce_left",0))>0 and cause==Bullet000NormBase.ExitCause.RANGE:
		_p.submit({"affix_event":"bounce","shot":RiftShotEmitter.effect_snapshot(shot),"point":point,"contact":0,"recipient":0,"lane":int(shot.parameters[Bullet000NormBase.E_InitParasAttr.BulletLane]),"target":shot.home_target})
## [param shot] 来源，[param definition] 实际弹药定义，[param point] 世界中心，[param count] 派生发数，[param excluded] 母命中身份。
func radial_payload(shot: Dictionary,definition: Dictionary,point: Vector2,count: int,excluded: Array) -> void:
	if definition.is_empty():
		return
	var ammo: Dictionary=definition.duplicate(true)
	ammo["affixes"]=[] # 不重放其他卡的首发/主弹指令。
	for index: int in count:
		var params: Dictionary=shot.parameters.duplicate()
		var heading: Vector2=Vector2.RIGHT.rotated(TAU*float(index)/maxi(1,count))
		params[Bullet000NormBase.E_InitParasAttr.Position]=_p.game.bullets.to_local(point)
		params[Bullet000NormBase.E_InitParasAttr.Direction]=_p.game.bullets.global_transform.basis_xform_inv(heading)
		params[Bullet000NormBase.E_InitParasAttr.IsActivateLane]=false
		params[Bullet000NormBase.E_InitParasAttr.DamageMultiplier]=float(shot.regular_factor)
		params.erase(Bullet000NormBase.E_InitParasAttr.Enemy)
		params.erase(Bullet000NormBase.E_InitParasAttr.EnemyGloPos)
		var child: Dictionary=RiftShotEmitter.capture(params,ammo,float(shot.pitch),{},1.0,RiftShotEmitter.Source.AFFIX)
		child.excluded=excluded.duplicate()
		child.range_px=float(shot.pitch)*2.0
		child.scale=0.65
		_p.emit_shot(child)

## [param event] 原安全队列中的派生事务。
func resolve(event: Dictionary) -> void:
	match str(event.affix_event):
		"bounce","swarm","blink","detour": _aim_event(event)
		"area","spread": trajectory.area(event)
		"push": trajectory.displace(event)

## [param event] 一次真实命中后产生的后续飞行。
func _aim_event(event: Dictionary) -> void:
	var shot: Dictionary=event.shot
	var point: Vector2=event.point
	var excluded: Dictionary={}
	excluded[int(event.contact)]=true
	excluded[int(event.recipient)]=true
	var candidates: Array[Character000Base]=_p.targets.nearby(point,float(shot.pitch)*12.0,int(shot.statuses),excluded)
	var kind: String=event.affix_event
	if kind=="bounce":
		_bounce(event,candidates)
		return
	var count: int=int(event.get("count",1))
	if kind=="blink":
		candidates.sort_custom(func(a: Character000Base,b: Character000Base)->bool: return a.global_position.x>b.global_position.x)
	var emitted: int=0
	for target: Character000Base in candidates:
		if emitted>=count:
			break
		if kind=="detour" and target.lane==int(event.lane):
			continue
		if kind=="blink" and target.lane!=int(event.lane):
			continue
		var origin: Vector2=target.hurt_box_component.global_position+Vector2(float(shot.pitch)*0.4,0) if kind=="blink" else point
		var child: Dictionary=RiftAffixShot.derive(shot,_p.game,origin,Vector2.RIGHT,0.6 if kind=="swarm" else 1.0)
		child.excluded=[int(event.contact),int(event.recipient)]
		child.scale=0.65 if kind=="swarm" else 1.0
		RiftAffixShot.aim(child,_p.game,origin,target,false) # 原生追踪组件，真实接触才造成伤害。
		if kind=="blink":
			child.erase("track_target") # 折跃从后侧直射，不额外授予追踪。
		_p.emit_shot(child)
		emitted+=1

## [param event] 当前回弹事件，[param candidates] 排除刚命中者的真实近邻。
## 每次有效弹射消耗一段预算；单敌回家路只用于重新形成接触，不直接重复扣血。
func _bounce(event: Dictionary,candidates: Array[Character000Base]) -> void:
	var shot: Dictionary=event.shot
	var remaining: int=int(shot.get("bounce_left",0))
	if remaining<=0:
		return
	var point: Vector2=event.point
	var child: Dictionary=RiftAffixShot.derive(shot,_p.game,point,Vector2.RIGHT)
	child["root_world"]=shot.root_world
	child["bounce_left"]=remaining-1
	child["extra_split"]=int(shot.get("extra_split",0))
	child.pierce=false
	child.excluded=[int(event.contact),int(event.recipient)]
	var prior: Character000Base=event.target.get_ref() as Character000Base
	if int(event.contact)==0 and is_instance_valid(prior) and not prior.is_death and not prior.is_hypno:
		RiftAffixShot.aim(child,_p.game,point,prior,false)
	elif not candidates.is_empty():
		RiftAffixShot.aim(child,_p.game,point,candidates[0],false)
	elif is_instance_valid(prior) and not prior.is_death and point.distance_to(shot.root_world)>5.0:
		var direction: Vector2=(Vector2(shot.root_world)-point).normalized()
		child.parameters[Bullet000NormBase.E_InitParasAttr.Direction]=_p.game.bullets.global_transform.basis_xform_inv(direction)
		child.range_px=point.distance_to(shot.root_world)
		child["home_target"]=weakref(prior)
		child["bounce_left"]=remaining
	else:
		return
	# 只继承明确的命中反应，不重新赋予主弹次数、回程、追踪蜂群等生成权限。
	child["program"]= {}
	for key: String in ["conductor","fuse","infection_count","armor_shards","antiheal","memory"]:
		if shot.get("program",{}).has(key):
			child.program[key]=shot.program[key]
	_p.emit_shot(child)
