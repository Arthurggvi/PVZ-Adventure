## 档案独占提交车道。宿主保证普通 writer 已收尾后才启动，线程不持有业务对象。
extends RefCounted

const Writer = preload("res://scripts/persistence/profile_writer.gd")
const Plan = preload("res://scripts/persistence/profile_exclusive_plan.gd")
var active := false
var session_epoch := -1
var path := ""
var plan: Plan
var completion: Callable
var ticket: Dictionary = {}
var result: Dictionary = {}
var thread := Thread.new()

## 请求先占有会话边界，下一帧再准备；普通写入尚在运行时不阻塞输入帧。
func reserve(epoch: int, target: String, candidate: Plan, callback: Callable) -> void:
	active = true
	session_epoch = epoch
	path = target
	plan = candidate
	completion = callback

## [param context] 与 [param job] 必须来自同一个主线程 writer。
## 返回空字典表示已开始真实后台持久化，其余结果不需要新写入。
func start(context: Dictionary, job: Dictionary) -> Dictionary:
	if context.is_empty() or job.is_empty():
		return {"ok": false, "message": "存档提交会话不可用。"}
	# 同一票据包含已确认父头的原字节摘要。旧写入已收回，仍由 Writer.persist 在实际提交时核对磁盘。
	plan.parent_digest = job.expected
	var prepared: Dictionary = plan.prepare(context)
	result = prepared.get("result", {"ok": false, "message": "存档候选无效。"})
	if not result.get("ok", false) or not prepared.has("data"):
		return result
	ticket = job
	# 不将 plan、场景、运行态卡片或 Callable 回调交给线程。
	if thread.start(Writer.persist.bind(ticket, prepared.data)) != OK:
		return failure("THREAD_START_FAILED")
	return {}

func failure(status: String) -> Dictionary:
	return {"ok": false, "retryable": status != "CONFLICT", "request": result.get("request", {}),
		"message": "存档提交未完成，资产未改变。", "status": status}

## 调用方只在已结束或显式退出收尾时调用。
func collect() -> Dictionary:
	return thread.wait_to_finish()

func reset() -> Callable:
	var callback: Callable = completion
	active = false
	session_epoch = -1
	path = ""
	plan = null
	completion = Callable()
	ticket = {}
	result = {}
	return callback
