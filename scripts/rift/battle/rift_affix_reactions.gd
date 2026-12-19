## 附魔一次性状态反应；复用弹药附着及原范围/电链结算。
extends RefCounted
class_name RiftAffixReactions

## 单场事件门面。
var _p: RiftAffixProgram
## 单场真实反应序号，随机状态选择不依赖跨重放变化的 ObjectID。
var _sequence: int=0

## [param program] 当前真实战场。
func _init(program: RiftAffixProgram) -> void:
	_p=program

## [param amount] 实伤，[param _cause] 原生死因，[param tags] 攻击标签，[param id] 目标身份。
func on_mark_damage(amount: int,_cause: CombatHitScope.DeathCause,tags: int,id: int) -> void:
	var record: Dictionary=_p.ammo.mark_record(id)
	if amount<=0 or record.is_empty():
		return
	var target: Variant=record.target.get_ref()
	if not is_instance_valid(target) or target.is_death:
		return
	for kind: String in ["conductor","fuse"]:
		var tag: int=CombatHitScope.HitTag.ELECTRIC if kind=="conductor" else CombatHitScope.HitTag.EXPLOSION
		if tags&tag:
			var mark: Dictionary=_p.ammo.take_mark(id,kind)
			if not mark.is_empty():
				_react(mark,kind,target.hurt_box_component.global_position,id)

## [param record] 实际死亡时已取走的附着，[param _cause] 死因，[param target] 原生死者。
func on_mark_death(record: Dictionary,_cause: CombatHitScope.DeathCause,target: Zombie000Base) -> void:
	if not target.hp_component.death_effects_allowed():
		return
	var id: int=target.get_instance_id()
	var point: Vector2=target.hurt_box_component.global_position
	var tags: int=target.hp_component.death_hit_tags
	for kind: String in ["conductor","fuse"]:
		var tag: int=CombatHitScope.HitTag.ELECTRIC if kind=="conductor" else CombatHitScope.HitTag.EXPLOSION
		if record.marks.has(kind) and tags&tag:
			_react(record.marks[kind],kind,point,id)
	if record.marks.has("infection"):
		var mark: Dictionary=record.marks.infection
		var states: Array[Dictionary]=RiftAffixStatus.capture(target,record.marks)
		if not states.is_empty():
			spread(mark.shot,point,id,int(mark.spec.count),choose(states,mark.shot,id))

## [param mark] 已消费标记，[param kind] 反应类型，[param point] 真受击点，[param id] 承伤者。
func _react(mark: Dictionary,kind: String,point: Vector2,id: int) -> void:
	if kind=="conductor":
		var excluded: Dictionary={}
		excluded[id]=true
		_p.submit({"ammo_event":"chain","point":point,"excluded":excluded,"spec":{"count":2,"radius":2.0,"decay":0.5},"shot":mark.shot})
	else:
		area(mark.shot,point,1.2,40,CombatHitScope.DeathCause.NORMAL)

## [param shot] 来源，[param point] 中心，[param cells] 半径格数，[param damage] 基础附伤，[param cause] 死因。
func area(shot: Dictionary,point: Vector2,cells: float,damage: int,cause: CombatHitScope.DeathCause) -> void:
	_p.submit({"affix_event":"area","shot":RiftAffixShot.clean(shot),"point":point,"radius":float(shot.pitch)*cells,"damage":maxi(1,roundi(damage*float(shot.regular_factor))),"cause":cause})

## [param shot] 来源，[param point] 死亡点，[param id] 死者，[param count] 传播数量，[param spec] 实际状态。
func spread(shot: Dictionary,point: Vector2,id: int,count: int,spec: Dictionary) -> void:
	var excluded: Dictionary={}
	excluded[id]=true
	_p.submit({"affix_event":"spread","shot":RiftAffixShot.clean(shot),"point":point,"radius":float(shot.pitch)*2.0,"count":count,"spec":spec,"excluded":excluded})

## [param states] 真正存在的状态，[param shot] 来源，[param id] 目标。稳定选择一个状态。
func choose(states: Array,shot: Dictionary,_id: int) -> Dictionary:
	var rng:=RandomNumberGenerator.new()
	_sequence+=1
	rng.seed=hash([_p.build.combat_seed,str(shot.get("ammo_uid","")),_sequence,"portable_status"])
	return states[rng.randi_range(0,states.size()-1)]
