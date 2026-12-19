## 单战场共享的可分帧工作账本。只记录实际主线程墙钟，不控制伤害、物理或时钟。
extends RefCounted

## 原子工作不可抢占；8.5ms 是本组目标而非整个游戏帧的硬上限。
const TOTAL_USEC: int = 8500
## 预热、图集等可等待的外观工作共用2ms，而不是每个生产者分别获得2ms。
const PREPARE_USEC: int = 2000
## 连续有工作但三帧未获额度，第4帧给予一个有限进展切片。
const MAX_WAIT_FRAMES: int = 3
const MIN_PROGRESS_USEC: int = 500

var _frame: int = -1
var _total: int = 0
var _preparation: int = 0
var _forced: int = 0
## 仅固定调用者通道，每次尝试保存最近一帧及连续未获额度次数。
var _channels: Dictionary[StringName, Vector2i] = {}

## [param frame] 为 Engine 自然处理帧，不是受暂停/倍速影响的战斗秒。
func _sync(frame: int) -> void:
	if frame == _frame:
		return
	_frame = frame
	_total = 0
	_preparation = 0
	_forced = 0

## 原子队列首项的进展由队列保证；返回0也不能跳过首个已承诺事务。
func atomic_allowance(requested: int, frame: int) -> int:
	_sync(frame)
	return mini(maxi(0, requested), maxi(0, TOTAL_USEC - _total))

## [param channel] 是固定任务种类，不能以每个单位ID生成通道。
## 同一通道每帧最多接纳一次；仅持续尝试时累计等待，避免恢复旧任务后误判饥饿。
func preparation_allowance(channel: StringName, requested: int, frame: int) -> int:
	_sync(frame)
	if requested <= 0:
		return 0
	var previous: Vector2i = _channels.get(channel, Vector2i(-2, 0))
	if previous.x == frame:
		return 0
	var waiting: int = previous.y if previous.x == frame - 1 else 0
	var available: int = mini(requested, mini(TOTAL_USEC - _total, PREPARE_USEC - _preparation))
	if available >= mini(requested, MIN_PROGRESS_USEC):
		_channels[channel] = Vector2i(frame, 0)
		return available
	if waiting >= MAX_WAIT_FRAMES:
		_channels[channel] = Vector2i(frame, 0)
		_forced += 1
		return mini(requested, MIN_PROGRESS_USEC)
	_channels[channel] = Vector2i(frame, waiting + 1)
	return 0

## [param elapsed_usec] 为同一个已接纳同步切片的实际耗时（含不可抢占单项超额）。
## 所有者在返回前记账，绝不以申请额度冒充测量值。
func charge(elapsed_usec: int, preparation: bool, frame: int) -> void:
	_sync(frame)
	var spent: int = maxi(0, elapsed_usec)
	_total += spent
	if preparation:
		_preparation += spent

## 只在验收主动读取；不保存历史帧或输出持续日志。
func report(frame: int) -> Dictionary:
	_sync(frame)
	return {"frame":_frame,"total_usec":_total,"preparation_usec":_preparation,
		"forced_slices":_forced,"target_usec":TOTAL_USEC,"prepare_target_usec":PREPARE_USEC}
