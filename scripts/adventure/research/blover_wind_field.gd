## 一张棋盘最多一份持续风场；同类再次吹风刷新时限，不叠加每帧推力。
extends Node
class_name AdventureBloverWindField

const NODE_NAME: StringName = &"AdventureBloverWindField"
## 普僵两种原生步行动画的根位移均为49.8px/3.833333s，原生播放倍率1.2。
const REFERENCE_SPEED: float = 49.8 / 3.833333 * 1.2
var _battle: RepeaterShotContext
var _delay: float = 0.0
var _remaining: float = 0.0

static func start(battle: RepeaterShotContext, seconds: float) -> void:
	if not battle.is_active() or seconds <= 0.0:
		return
	var field := battle.game.get_node_or_null(NodePath(NODE_NAME)) as AdventureBloverWindField
	if field == null:
		field = AdventureBloverWindField.new()
		field.name = NODE_NAME
		battle.game.add_child(field)
	field._renew(battle, seconds)

func _renew(battle: RepeaterShotContext, seconds: float) -> void:
	if _battle != null and _battle.is_same_battle() and _remaining > 0.0 and _delay <= 0.0:
		_remaining = maxf(_remaining, seconds + AdventureZombieWindGust.GUST_SECONDS)
	else:
		_delay = AdventureZombieWindGust.GUST_SECONDS
		_remaining = seconds
	_battle = battle
	set_physics_process(true)

func _ready() -> void:
	set_physics_process(false)
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _physics_process(delta: float) -> void:
	if not _battle.is_active():
		_remaining = 0.0
		set_physics_process(false)
		return
	if _delay > 0.0:
		var elapsed: float = minf(delta, _delay)
		_delay -= elapsed
		delta -= elapsed
	var step: float = minf(delta, _remaining)
	if step > 0.0:
		AdventureZombieWindGust.pressure_all(_battle.game.zombie_manager, REFERENCE_SPEED * step)
		_remaining -= step
	if _remaining <= 0.0:
		set_physics_process(false)
