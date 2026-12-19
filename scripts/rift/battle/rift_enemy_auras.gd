## 敌方光环统一在单场低频扫描中合成，不为每个敌人开物理处理。
extends RefCounted
class_name RiftEnemyAuras

## 共享战场；仅记录实际受益者，离开范围时清理来源。
var _game: MainGameManager
var _commanded: Dictionary[int,WeakRef]={}
var _suppressed: Dictionary[int,WeakRef]={}
var _legion: Dictionary[int,WeakRef]={}

## [param game] 真实宿主。
func _init(game: MainGameManager) -> void:
	_game=game

## [param actors] 当前活跃词条实例；所有普通敌人仍使用原生攻击行索引。
func refresh(actors: Array,program: RiftAffixProgram) -> void:
	var commands: Dictionary={} # id -> {target,rate}，同类光环取最强。
	var suppressions: Dictionary={}
	var legions: Dictionary={}
	for actor: RiftEnemyAffixActor in actors:
		var zombie: Zombie000Base=actor.living() # 单场实际敌方持有者。
		if zombie==null:
			continue
		var rules: Dictionary=actor.rules # 只扫描真实有相关词条的个体。
		if rules.has("legion_reduction") or rules.has("command_rate"):
			var allies: Array[Zombie000Base]=RiftEnemyArea.allies(_game,zombie.global_position,zombie.lane,2,zombie.get_instance_id())
			if rules.has("legion_reduction"):
				legions[zombie.get_instance_id()]={"target":zombie.hp_component,"rate":minf(minf(0.6,6.0*float(rules.legion_reduction)),allies.size()*float(rules.legion_reduction))}
			if rules.has("command_rate"):
				for ally: Zombie000Base in allies:
					_select(commands,ally,float(rules.command_rate),true)
		if rules.has("suppress_rate"):
			var width: float = RiftEnemyArea.pitch(_game,zombie.global_position,zombie.lane) # 本次同步扫描只查一次来源所在格距。
			if width <= 0.0:
				continue
			for uid: String in program.plants:
				var plant: Plant000Base=program.living(uid) # 真实已部署植株。
				if plant==null or not RiftEnemyArea.plant_in_range(plant,zombie,1,width):
					continue
				for path: String in ["AttackComponent","MagnetComponent"]: # 复用攻击专属来源协议。
					var component: Node=plant.get_node_or_null(path)
					if component is AttackComponentBulletBase or component is MagnetComponent:
						_select(suppressions,component,float(rules.suppress_rate),false)
	_commanded=_apply(commands,_commanded,"command",1.0)
	_suppressed=_apply(suppressions,_suppressed,"suppress",1.0)
	_legion=_apply(legions,_legion,"legion",0.0)

## [param desired] 当前合成表；[param target] 真实受益组件；[param rate] 倍率；[param largest] 同类取最大或最小。
func _select(desired: Dictionary,target: Object,rate: float,largest: bool) -> void:
	var id: int=target.get_instance_id() # 不以位置作为身份。
	if not desired.has(id) or (rate>float(desired[id].rate) if largest else rate<float(desired[id].rate)):
		desired[id]={"target":target,"rate":rate}

## [param desired] 本次光环结果；[param previous] 上次实际来源；[param kind] 机制；[param neutral] 撤销值。
func _apply(desired: Dictionary,previous: Dictionary[int,WeakRef],kind: String,neutral: float) -> Dictionary[int,WeakRef]:
	var next: Dictionary[int,WeakRef]={} # 不持有额外活体。
	for id: int in previous:
		if desired.has(id):
			continue
		var target: Object=previous[id].get_ref() # 离开范围的旧目标。
		if is_instance_valid(target):
			_write(target,kind,neutral)
	for id: int in desired:
		var target: Object=desired[id].target # 当前真实组件。
		if is_instance_valid(target):
			_write(target,kind,float(desired[id].rate))
			next[id]=weakref(target)
	return next

## [param target] 真实目标；[param kind] 机制；[param rate] 合成倍率。
func _write(target: Object,kind: String,rate: float) -> void:
	var id: int=get_instance_id() # 各原生来源通道相互独立。
	match kind:
		"command": target.set_action_speedup(id,rate)
		"suppress": target.set_attack_slowdown_source(id,rate)
		"legion": target.damage_reduction.set_source(id,rate)

## 离场撤销本场光环，不重置其他来源。
func clear() -> void:
	_commanded=_apply({},_commanded,"command",1.0)
	_suppressed=_apply({},_suppressed,"suppress",1.0)
	_legion=_apply({},_legion,"legion",0.0)
