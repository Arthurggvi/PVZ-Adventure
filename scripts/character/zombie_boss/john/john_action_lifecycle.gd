## 仅把原约翰资源读取和CPU解压移出动作开始帧；原动作、粒子、着色器和关键时刻不变。
extends RefCounted

## 使用现有Batch协议的单动作资源组。
const Preparation = preload("res://scripts/character/zombie_boss/john/john_action_preparation.gd")
## 复用战场既有准备预算，不额外缓存资源。
const PrepBudget = preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
## 返回站姿必需的固定待机组，随本体释放。
var idle: Preparation
## 当前唯一技能资源组，完整动作后立即释放。
var current: Preparation
## 待机资源已完成，不在动画运行中重新读取。
var idle_ready: bool = false
## 接纳的动作请求；就绪前不推进动作秒数。
var request: StringName = &"idle"
## 0资源、1原节点准备、2等待原扩展节点、3准备完成。
var _phase: int = 0
## 待机资源不可恢复的失败后拒绝继续接单，防止busy永久等待。
var _failed: bool = false
## 当前请求准备耗时供实机诊断读取。
var timings: Dictionary = {}

## 初次入树只发起现有异步批次，不同步解压或建立所有技能资源。
func initialize() -> void:
	idle = Preparation.new()
	if idle.begin(&"idle") != OK: push_error("约翰待机资源批次未接纳。")

## 接纳唯一[param action]；主线程只提交路径，原身体仍正常待机。
func begin(action: StringName) -> bool:
	if _failed or current != null or request != &"idle": return false
	current = Preparation.new(); request = action; _phase = 0
	if current.begin(action, idle) != OK:
		release_action(); return false
	return true

## [param owner]为原表现控制器；返回true表示本帧仍由准备阶段处理，不推进技能时钟。
func advance(owner: Node2D, delta: float) -> bool:
	if not idle_ready:
		var status: int = idle.poll(&"john_idle") # 原生后台读取和纯CPU解压的非阻塞状态。
		if status == ResourceLoader.THREAD_LOAD_FAILED:
			var pending: StringName = owner.action # 初帧接纳的动作也必须收到明确失败。
			release_action(); idle.stop(); _failed = true
			owner.action = &"idle"; owner.set_process(false)
			if pending != &"idle": owner.action_failed.emit(pending)
			push_error("约翰待机资源准备失败。"); return true
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			idle_ready = true
			var pending: StringName = owner.action # 初帧就请求技能也不丢失请求身份。
			owner._start_idle(); owner.action = pending
		return true
	if request == &"idle": return false
	owner._idle_update(delta)
	owner._furnace.advance(owner, owner._mesh, owner._transition, &"idle", 0.0, owner._fx)
	var work: PrepBudget.FrameWork = PrepBudget.current(Global.main_game) # 本局装配账本；资源阶段自行计费。
	if _phase != 0 and PrepBudget.allowance(work, &"john_action_assembly") <= 0: return true
	var started: int = Time.get_ticks_usec() # 每帧最多一个原生准备阶段，不虚构硬实时预算。
	var assembly: bool = _phase != 0 # 不把底层已计费的资源阶段重复计费。
	if _phase == 0:
		var status: int = current.poll() # 大CPU轨已由单个工作任务按原精度解压。
		if status == ResourceLoader.THREAD_LOAD_FAILED:
			var failed: StringName = owner.action # 清理后仍给调度器正确失败身份。
			owner.stop(); owner.action_failed.emit(failed); return true
		if status == ResourceLoader.THREAD_LOAD_LOADED: _phase = 1
	elif _phase == 1:
		owner._mesh.bank = current; owner._transition.bank = current
		owner._stellar_pose.reset()
		if request in [&"earthbreaker", &"barrage"]:
			owner._extended.prepare(owner, request, current); _phase = 2
		else:
			if request == &"stellar": owner._transition.prepare()
			_phase = 3
	elif _phase == 2:
		if owner._extended.prepare_next(): _phase = 3
	else:
		timings = current.timings.duplicate(true)
		request = &"idle"
		owner._begin_prepared_action()
		timings.activate_ms = float(Time.get_ticks_usec() - started) / 1000.0
		PrepBudget.charge(work, started)
		return true
	if assembly: PrepBudget.charge(work, started)
	if current != null:
		current.timings.max_main_slice_ms = maxf(float(current.timings.max_main_slice_ms), float(Time.get_ticks_usec() - started) / 1000.0)
	return true

## 正常完成先恢复已准备的待机，之后清除当前组；取消不会等待CPU任务。
func release_action() -> void:
	if current != null: current.stop()
	current = null; request = &"idle"; _phase = 0

## 退出时连固定待机组一并释放，不存在跨战斗缓存。
func stop() -> void:
	release_action()
	if idle != null: idle.stop()
	idle = null; idle_ready = false
