## 保存最近一次可定位的加载断点；不依赖存档、窗口或场景生命周期。
## 阻塞调用之前同步写入，下一次正常启动可识别上次未完成的步骤。
extends RefCounted

## 正在进行的根请求快照文件，与玩家存档完全分离。
const Store = preload("res://scripts/ui/transitions/resource_load_checkpoint_store.gd")
## 旧版本活动快照仅用于迁移；不再写入。
const ACTIVE_FILE := Store.LEGACY_FILE
## 最近的异常或慢资源报告文件；玩家确认后保留复制能力。
const REPORT_FILE := Store.REPORT_FILE
## 单资源慢加载的最小耗时，单位真实毫秒。
const SLOW_MSEC := 3_000
## 路径长度上限，杜绝任意大内容被写入日志。
const MAX_PATH_LENGTH := 260
## 最多同时记录的根请求数量。
const MAX_ACTIVE := Store.MAX_ACTIVE

## 本进程是否已经完成上次加载断点的归档。
static var _initialized := false
## 当前进程所有尚未结束的断点。
static var _active: Dictionary = {}
## 只有确认撤销的固定槽才可重用，防止 IO 失败覆盖活动证据。
static var _free_slots: Array[int] = []
## 进程身份只用于区分恢复与已提交报告，不在玩家复制文本中显示。
static var _session: String = ""
static var _environment_data: Dictionary = {}
## 当前进程独立递增的请求身份。
static var _serial := 0
## 保留给玩家复制的最近一次有意义记录。
static var _report: Dictionary = {}

## 在 [param path] 对应的阻塞操作开始之前同步落盘；[param stage] 指明实际阶段。
## 返回本进程内唯一身份；业务在调用返回后应配对 [method finish]。
static func begin(path: String, stage: String) -> int:
	_initialize()
	if _free_slots.is_empty():
		return 0 # 不驱逐仍在工作的请求；诊断不可用不阻止正式加载。
	_serial += 1
	var slot: int = _free_slots.pop_back()
	var record: Dictionary = _environment()
	record["path"] = _safe_path(path)
	record["stage"] = stage.left(48)
	record["start_time"] = Time.get_datetime_string_from_system()
	record["start_msec"] = Time.get_ticks_msec()
	record["seq"] = _serial
	record["session"] = _session
	if not Store.begin(slot, record):
		if Store.finish(slot):
			_free_slots.append(slot)
		return 0
	_active[_serial] = {"slot":slot, "record":record}
	return _serial

## [param outcome] 支持 ok/failed/timeout/cancelled，只有异常和慢成功会保留报告。
static func finish(id: int, outcome: String = "ok") -> void:
	_initialize()
	if not _active.has(id):
		return
	var entry: Dictionary = _active[id]
	_active.erase(id)
	var record: Dictionary = entry.record
	var elapsed: int = maxi(0, Time.get_ticks_msec() - int(record.get("start_msec", 0)))
	if outcome in ["failed", "timeout"] or (outcome == "ok" and elapsed >= SLOW_MSEC):
		record.erase("start_msec")
		record["elapsed_msec"] = elapsed
		record["status"] = "slow" if outcome == "ok" else outcome
		# 异常先归档再撤销活动槽；若归档 IO 失败则保留可恢复证据。
		if not _store_report(record):
			return
	if Store.finish(int(entry.slot)):
		_free_slots.append(int(entry.slot))

## 无法获得单条断点时仍可报告整体资源批次失败。
static func note_failure(path: String, stage: String, outcome: String) -> void:
	_initialize()
	var record: Dictionary = _environment()
	record["path"] = _safe_path(path)
	record["stage"] = stage.left(48)
	record["start_time"] = Time.get_datetime_string_from_system()
	record["status"] = outcome
	_store_report(record)

## 只在上次真正存在未完成步骤、失败或超时且玩家尚未确认时提示。
static func has_interruption() -> bool:
	_initialize()
	return str(_report.get("status", "")) in ["interrupted", "failed", "timeout"] and not bool(_report.get("acknowledged", false))

## 设置页允许重复复制包括慢成功在内的历史记录。
static func has_report() -> bool:
	_initialize()
	return not _report.is_empty()

## 玩家已复制后的记录不再反复打扰主菜单，但设置仍可复制。
static func acknowledge() -> void:
	_initialize()
	if _report.is_empty() or bool(_report.get("acknowledged", false)):
		return
	_report["acknowledged"] = true
	Store.write_report(_report)

## 返回明确标注未完成不等于崩溃原因的纯文本诊断。
static func report_text() -> String:
	_initialize()
	if _report.is_empty():
		return "暂无加载诊断记录。"
	var status: String = str(_report.get("status", ""))
	var meaning: String = {"interrupted":"上次未记录完成（不等于已确认崩溃）",
		"failed":"资源准备失败", "timeout":"资源准备超时",
		"slow":"资源加载缓慢但已完成"}.get(status, status)
	var elapsed: String = "%d ms" % int(_report.get("elapsed_msec", 0)) if _report.has("elapsed_msec") else "未记录"
	return "PVZ-Adventure 加载诊断\n状态：%s\n版本：%s\n设备：%s / %s\n阶段：%s\n资源：%s\n开始：%s\n耗时：%s" % [
		meaning, _report.get("version", ""), _report.get("platform", ""), _report.get("model", ""),
		_report.get("stage", ""), _report.get("path", ""), _report.get("start_time", ""), elapsed]

## 本进程第一次使用时归档上次活跃资源，防止新会话覆盖旧证据。
static func _initialize() -> void:
	if _initialized:
		return
	_initialized = true
	_session = "%s:%d" % [str(Time.get_unix_time_from_system()), OS.get_process_id()]
	_environment_data = {"version":str(ProjectSettings.get_setting("application/config/version", "unknown")),
		"platform":OS.get_name(), "model":OS.get_model_name()}
	var previous_report: Dictionary = Store.read_json(REPORT_FILE)
	_report = _validated_record(previous_report.get("report", {}), false)
	var pending: Array[Dictionary] = []
	var legacy: Variant = Store.read_json(ACTIVE_FILE).get("active", {})
	if legacy is Dictionary:
		for value: Variant in legacy.values():
			var record: Dictionary = _validated_record(value, true)
			if not record.is_empty():
				pending.append(record)
	for slot: int in MAX_ACTIVE:
		var record: Dictionary = _validated_record(Store.read_json(Store.slot_path(slot)).get("record"), true)
		if not record.is_empty():
			pending.append(record)
	var latest: Dictionary = {}
	for item: Dictionary in pending:
		# 已持久化异常报告与其活动槽可能在进程终止前尚未来得及分离。
		if item.has("session") and item.get("session") == _report.get("session") and item.get("seq") == _report.get("seq"):
			continue
		if latest.is_empty() or _is_newer(item, latest):
			latest = item.duplicate(true)
	var archived := true
	if not latest.is_empty():
		latest.erase("start_msec")
		latest["status"] = "interrupted"
		archived = _store_report(latest)
	if archived and FileAccess.file_exists(ACTIVE_FILE):
		Store.remove_file(ACTIVE_FILE)
	for slot: int in range(MAX_ACTIVE - 1, -1, -1):
		if not FileAccess.file_exists(Store.slot_path(slot)) or (archived and Store.finish(slot)):
			_free_slots.append(slot)

## 路径只允许 res:// 游戏资源；意外的私人路径不会写入诊断文件。
static func _safe_path(path: String) -> String:
	return path.left(MAX_PATH_LENGTH) if path.begins_with("res://") else "（非项目资源路径，已省略）"

## 生成不包含任何玩家身份或 user:// 真实路径的环境信息。
static func _environment() -> Dictionary:
	return _environment_data.duplicate()

## 失败与中断优先于成功慢资源，保留最有价值的诊断信息。
static func _store_report(record: Dictionary) -> bool:
	if record.get("status") == "slow" and str(_report.get("status", "")) in ["interrupted", "failed", "timeout"]:
		return true
	record["acknowledged"] = false
	_report = record.duplicate(true)
	return Store.write_report(_report)

## 同一会话（含旧版单快照）以递增序号为准，不受系统时钟回拨影响。
static func _is_newer(item: Dictionary, previous: Dictionary) -> bool:
	if item.get("session", "") == previous.get("session", ""):
		return int(item.seq) >= int(previous.seq)
	return str(item.start_time) >= str(previous.start_time)

## 防止损坏或异常旧文件引入任意 Variant 转换错误；路径再次执行隐私约束。
static func _validated_record(value: Variant, active: bool) -> Dictionary:
	if not value is Dictionary or not value.get("path") is String or not value.get("start_time") is String:
		return {}
	if active and not _is_counter(value.get("seq")):
		return {}
	if not active and value.get("status") not in ["interrupted", "failed", "timeout", "slow"]:
		return {}
	var result: Dictionary = {"path":_safe_path(value.path), "start_time":value.start_time.left(40)}
	for key: String in ["version", "platform", "model", "stage", "session", "status"]:
		if value.get(key) is String:
			result[key] = value[key].left(128)
	for key: String in ["seq", "elapsed_msec"]:
		if _is_counter(value.get(key)):
			result[key] = int(value[key])
	result["acknowledged"] = value.get("acknowledged") == true
	return result

static func _is_counter(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 and value <= 9007199254740991 and value == floor(value)
