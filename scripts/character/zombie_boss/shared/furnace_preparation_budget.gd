## 双首领可等待的资源及表现装配接纳。只使用本局原有帧账本，不新增缓存或计时器。
extends RefCounted

## 与战场调度器完全相同的准备账本类型。
const FrameWork = preload("res://scripts/manager/zombie_manager/battle_frame_work_budget.gd")

## [param game] 为当前真实战斗；独立图鉴/美术预览没有账本，仍按既有分帧规则准备。
static func current(game: MainGameManager) -> FrameWork:
	if not is_instance_valid(game) or game != Global.main_game or not is_instance_valid(game.zombie_manager):
		return null
	var scheduler: ZombieUpdateScheduler = game.zombie_manager.periodic_updates # 本局唯一调度器。
	return scheduler.frame_work if is_instance_valid(scheduler) else null

## [param work] 为既有账本；[param channel] 为有限固定生产者；[param requested] 为期望微秒。
## 只允许可延后的准备步骤申请，不延后任何已进入演出时间轴的战斗事件。
static func allowance(work: FrameWork, channel: StringName, requested: int = FrameWork.PREPARE_USEC) -> int:
	return requested if work == null else work.preparation_allowance(channel, requested, Engine.get_process_frames())

## [param started] 为本次原子操作开始墙钟时间；读取及装配分别计费，不重复记录。
static func charge(work: FrameWork, started: int) -> void:
	if work != null:
		work.charge(Time.get_ticks_usec() - started, true, Engine.get_process_frames())
