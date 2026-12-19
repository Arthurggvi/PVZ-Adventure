## 本场根实体击破观察。只连接预排敌人原生事件，不扫描全场、不统计召唤物。
extends RefCounted
class_name RiftBattleStatistics

## 已冻结整场账单与已真正解除威胁的根记录。
var _rows: Array=[]
var _credited: Dictionary={}
var _destroyed: int=0
var _total: int=0

## [param encounter] 实际冻结遭遇。
func _init(encounter: RiftEncounterDefinition) -> void:
	_rows=encounter.threat.get("rows",[])
	_total=int(encounter.threat.get("total",0))

## [param actor] 原生树外根实体，[param index] 唯一计划序号。
func observe(actor: Zombie000Base,index: int) -> void:
	if index<0 or index>=_rows.size():
		return
	var reference: WeakRef=weakref(actor) # 不持有尸体强引用。
	actor.signal_character_death.connect(_death.bind(reference,index))
	actor.signal_character_be_hypno.connect(_hypno.bind(reference,index))

## [param reference] 原生根，[param index] 计划身份；真正死亡才计分，转换/退场不计。
func _death(reference: WeakRef,index: int) -> void:
	var actor: Zombie000Base=reference.get_ref() as Zombie000Base
	if is_instance_valid(actor) and not actor.retiring_from_battle and not actor.is_hypno and actor.hp_component.is_death:
		_credit(index)

## [param reference] 原生根，[param index] 计划身份；魅惑已永久解除当前敌对威胁。
func _hypno(reference: WeakRef,index: int) -> void:
	var actor: Zombie000Base=reference.get_ref() as Zombie000Base
	if is_instance_valid(actor) and actor.is_hypno and not actor.retiring_from_battle:
		_credit(index)

## [param index] 同一根实体最多计一次本体分。
func _credit(index: int) -> void:
	if _credited.has(index):
		return
	_credited[index]=true
	_destroyed+=int(_rows[index].host)

## [param elapsed_ms] 已冻结本场前台耗时。只提交标量，无事件日志。
func facts(elapsed_ms: int) -> Dictionary:
	return {"elapsed_ms":elapsed_ms,"total":_total,"destroyed":_destroyed}
