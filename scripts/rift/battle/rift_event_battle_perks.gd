## 战斗特权仅在有效战斗时间内推进；停战时完整释放本来源。
extends RefCounted

var _game: MainGameManager
var _duration: float
var _elapsed: float=0.0
var _remaining: float=0.0
## 同一时停窗口只请求一次，免控、缩时或被净化后均不在下一帧重新申请。
var _frozen: Dictionary[int,WeakRef]={}

func _init(game: MainGameManager,perks: Dictionary) -> void:
	_game=game
	_duration=float(perks.get("seconds",0.0))
	if _duration>0.0:
		game.zombie_manager.signal_zombie_created.connect(_sync_target)

func advance(delta: float) -> void:
	if _duration<=0.0:
		return
	_elapsed+=delta
	if _remaining>0.0:
		_remaining-=delta
		if _remaining<=0.0:
			clear()
	if _elapsed>=8.0:
		_elapsed-=8.0
		_remaining=_duration
	# 仅在时停窗口内补齐控制资格变化（例如出土或落地）。
	# 创建信号负责新生敌人；此处不重复提交已经生效的来源。
	if _remaining>0.0:
		for zombie: Zombie000Base in _game.zombie_manager.all_zombies_1d:
			_sync_target(zombie)

## 所有实际注册的敌人统一适用，包含召唤、分裂和自然刷新。
func _sync_target(zombie: Zombie000Base) -> void:
	if _remaining<=0.0 or not is_instance_valid(zombie):
		return
	var id: int=zombie.get_instance_id()
	if zombie.is_hypno or zombie.is_death or not zombie.can_receive_control_effects():
		if _frozen.erase(id):
			zombie.release_action_stop(get_instance_id())
		return
	if _frozen.has(id):
		return
	_frozen[id] = weakref(zombie)
	zombie.apply_action_stop(get_instance_id(), _remaining)

func clear() -> void:
	for reference: WeakRef in _frozen.values():
		var zombie: Zombie000Base=reference.get_ref() as Zombie000Base
		if is_instance_valid(zombie):
			zombie.release_action_stop(get_instance_id())
	_frozen.clear()

func close() -> void:
	clear()
	_remaining=0.0
	if is_instance_valid(_game) and is_instance_valid(_game.zombie_manager):
		var created: Signal=_game.zombie_manager.signal_zombie_created
		if created.is_connected(_sync_target):
			created.disconnect(_sync_target)
