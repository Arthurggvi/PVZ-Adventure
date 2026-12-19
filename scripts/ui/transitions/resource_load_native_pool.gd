## 进程唯一原生加载请求表；只拥有尚未领取的引擎票据，不缓存已完成资源。
## 所有调用均由主线程执行；原生后台任务本身由 Godot 所有。
extends RefCounted

const Checkpoint = preload("res://scripts/ui/transitions/resource_load_checkpoint.gd")
const Request = preload("res://scripts/ui/transitions/resource_load_native_request.gd")
const Policy = preload("res://scripts/ui/transitions/resource_load_policy.gd")
## 进程级与单批额度分离。未结束的隔离票据仍计入进程额度。
const MAX_IN_FLIGHT := 4
const STALL_MSEC := 20_000
const REAP_SECONDS := 0.25
## 隔离票据只降低查询频率；引擎尚未结束时仍保留唯一领取责任。
const QUARANTINED_REAP_SECONDS := 1.0

## 仅记录尚未领取的原生请求；请求终态由 refresh 领取后移除。
static var _active: Dictionary[String, Request] = {}
## 全池至多一个低频回收计时器；无未领取票据时自动停止。
static var _reap_scheduled := false

## [param path] 当前真正的原生请求身份；不读取尚未交付的引擎缓存。
static func existing(path: String) -> Request:
	var request: Request = _active.get(path)
	if request != null:
		refresh(request)
	return request

## [param path] 申请或接纳一个请求。ERR_BUSY 表示未取得额度，下帧可继续申请。
static func acquire(path: String, owner: RefCounted) -> Dictionary:
	if not Policy.allows_native() or not Policy.is_native_asset(path):
		return {"error": ERR_UNAVAILABLE}
	var request: Request = existing(path)
	if request == null:
		var cached: Resource = ResourceLoader.get_cached_ref(path)
		if cached != null:
			return {"error": OK, "resource": cached}
		if _active.size() >= MAX_IN_FLIGHT:
			# 仅在额度竞争时巡视现有票据；每张票据每帧至多查询一次。
			for pending: Request in _active.values():
				refresh(pending)
			if _active.size() >= MAX_IN_FLIGHT:
				return {"error": ERR_BUSY}
		var token: int = Checkpoint.begin(path, "后台读取资源")
		var error: Error = ResourceLoader.load_threaded_request(path, "", false)
		if error != OK:
			Checkpoint.finish(token, "failed")
			return {"error": error}
		request = Request.new()
		request.path = path
		request.checkpoint_id = token
		_active[path] = request
	if request.resource != null:
		return {"error": OK, "resource": request.resource}
	if not observe(request, owner):
		return {"error": FAILED}
	return {"error": OK, "request": request}

## 分帧批次若等待正在执行的同一路径，必须加入真实观察者，不能让回收器误隔离。
static func observe(request: Request, owner: RefCounted) -> bool:
	if request.quarantined or request.status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	if request.checkpoint_id == 0:
		request.checkpoint_id = Checkpoint.begin(request.path, "后台读取资源")
	request.add_observer(owner)
	_schedule_reap()
	return true

## 起始队列判断只查票据身份；不领取结果或读取引擎半完成缓存。
static func has_pending(path: String) -> bool:
	return _active.has(path)

## 只有引擎进入终态才能领取票据；FAILED 也需领取，不能遗留引擎用户令牌。
static func refresh(request: Request) -> void:
	if request.status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	if request.observers == 0:
		_finish_checkpoint(request, "cancelled")
	var frame: int = Engine.get_process_frames()
	if request.polled_frame == frame:
		return
	request.polled_frame = frame
	var amount: Array = []
	request.status = ResourceLoader.load_threaded_get_status(request.path, amount)
	if request.status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if request.status in [ResourceLoader.THREAD_LOAD_LOADED, ResourceLoader.THREAD_LOAD_FAILED]:
			request.resource = ResourceLoader.load_threaded_get(request.path)
		# 无论其他观察者何时轮询，都只能由当前票据完成一次领取。
		if _active.get(request.path) == request:
			_active.erase(request.path)
		_finish_checkpoint(request, "ok" if request.resource != null else "failed")
		return
	var now: int = Time.get_ticks_msec()
	if not amount.is_empty() and float(amount[0]) > request.progress:
		request.progress = clampf(float(amount[0]), 0.0, 1.0)
		request.advanced_at_msec = now
	if now - request.advanced_at_msec >= STALL_MSEC and not request.quarantined:
		request.quarantined = true
		_finish_checkpoint(request, "timeout")
		push_warning("资源线程长时间无进展，隔离请求：" + request.path)

## 撤销一个业务观察者；不声称已停止底层线程。
static func release(request: Request, owner: RefCounted, reason: String = "cancelled") -> void:
	request.remove_observer(owner)
	if request.observers != 0 or request.status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_finish_checkpoint(request, reason)
	_schedule_reap()

static func _finish_checkpoint(request: Request, outcome: String) -> void:
	if request.checkpoint_id > 0:
		Checkpoint.finish(request.checkpoint_id, outcome)
		request.checkpoint_id = 0

## 只要引擎持有未领取票据，就由唯一池回收；取消不是原生线程终止。
## 不捕获窗口或批次对象，不为每张票据创建额外计时器。
static func _schedule_reap() -> void:
	if _reap_scheduled or _active.is_empty():
		return
	var delay: float = QUARANTINED_REAP_SECONDS # 全部隔离时降频，不永久遗留已完成的引擎票据。
	for request: Request in _active.values():
		if not request.quarantined:
			delay = REAP_SECONDS
			break
	var tree: SceneTree = Engine.get_main_loop() as SceneTree # SceneTree 负责定时器生命周期。
	if tree != null:
		_reap_scheduled = true
		tree.create_timer(delay, true, false, true).timeout.connect(_reap)

## 每次最多检查固定进程额度内的票据，实际终态由 refresh 统一领取。
static func _reap() -> void:
	_reap_scheduled = false
	for request: Request in _active.values():
		refresh(request)
	_schedule_reap()

## 显式诊断，不每帧写盘或累计历史；包含未结束的隔离票据。
static func in_flight() -> int:
	return _active.size()
