## 已承诺的接触脉冲；不持有真实目标，不把植物的主动索敌重新打开。
## 仍附着于实际占格的陷阱与离手弹药不同：源株消失或迁移后，物理接触资格随之撤销。
extends PhaseCombatTask
class_name PhaseContactPulse

var _sensor: WeakRef
var _cell: WeakRef
var _resolve: Callable

## [param resolve] 只在胶片内真实接触后消费一次；接收 source, targets。
func configure(sensor: DetectComponent, resolve: Callable) -> void:
	_sensor = weakref(sensor)
	_cell = weakref((sensor.owner as Plant000Base).plant_cell)
	_resolve = resolve

func execute() -> void:
	var detector := _sensor.get_ref() as DetectComponent if _sensor != null else null
	if not is_instance_valid(detector) or not detector.is_inside_tree() or not _resolve.is_valid():
		return
	var source := detector.owner as Plant000Base
	if not is_instance_valid(source) or source.is_death or source.is_queued_for_deletion() \
		or source.plant_cell != _cell.get_ref():
		return
	var targets: Array[Character000Base] = detector.phase_contact_targets()
	if not targets.is_empty():
		_resolve.call(source, targets)
