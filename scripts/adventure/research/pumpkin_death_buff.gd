extends Node
## A host-owned timed buff survives the dying shell and releases only its own sources.
var _host: Plant000Base
var _duration: float
var _rate: float

static func grant(host: Plant000Base, seconds: float, rate: float) -> void:
	if not is_instance_valid(host) or host.is_death:
		return
	var existing: Node=host.get_node_or_null(^"PumpkinDeathBuff")
	if is_instance_valid(existing) and not existing.is_queued_for_deletion():
		existing._duration=maxf(existing._duration,seconds)
		return # Repeated shells refresh the same 200% buff; no exponential stack.
	var buff = new()
	buff.name=&"PumpkinDeathBuff"
	buff._host = host
	buff._duration = seconds
	buff._rate = rate
	host.add_child(buff)

func _ready() -> void:
	_host.hp_component.set_immunity_source(get_instance_id(), true)
	_host.update_speed_factor(_rate,Character000Base.E_Influence_Speed_Factor.PumpkinDeathAttackRate)
	_host.signal_character_death.connect(queue_free, CONNECT_ONE_SHOT)

func _physics_process(delta: float) -> void:
	_duration -= delta
	if _duration <= 0.000001:
		queue_free()

func _exit_tree() -> void:
	if is_instance_valid(_host) and is_instance_valid(_host.hp_component):
		_host.hp_component.set_immunity_source(get_instance_id(), false)
		_host.update_speed_factor(1.0,Character000Base.E_Influence_Speed_Factor.PumpkinDeathAttackRate)
