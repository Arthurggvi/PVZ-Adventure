## TMC-507 的单批无敌来源；全场共用一个游戏时钟，结束时仅撤销自己的来源。
extends Node

## 原战局及受到回溯的植物实例 ID。
var _source: RepeaterShotContext
var _ids: PackedInt64Array = []
## 剩余游戏秒。
var _left: float

## [param source] 为真实战局，[param plants] 为本次回溯后的活体，[param seconds] 为无敌时长。
func _init(source: RepeaterShotContext, plants: Array[Plant000Base], seconds: float) -> void:
	_source = source
	_left = seconds
	for plant: Plant000Base in plants:
		_ids.append(plant.get_instance_id())
	process_mode = PROCESS_MODE_PAUSABLE

## 植物历史只接续当前保护的战斗秒数，复生后不复用旧实例 ID。
func rewind_immunity_seconds() -> float:
	return maxf(0.0, _left)

## 在同一提交帧注册原生无敌来源。
func _ready() -> void:
	for id: int in _ids:
		var plant: Plant000Base = instance_from_id(id) as Plant000Base
		if is_instance_valid(plant):
			plant.hp_component.set_immunity_source(get_instance_id(),true)

## [param delta] 为战斗秒；暂停冻结，阶段变化终止。
func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0 or not _source.is_active():
		queue_free()

## 已死亡或已删除的实例不持有任何引用。
func _exit_tree() -> void:
	for id: int in _ids:
		if not is_instance_id_valid(id):
			continue
		var plant: Plant000Base = instance_from_id(id) as Plant000Base
		if is_instance_valid(plant) and is_instance_valid(plant.hp_component):
			plant.hp_component.set_immunity_source(get_instance_id(),false)
