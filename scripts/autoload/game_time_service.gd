## 全游戏共享的离线时间服务；不绑定任何玩家档案或玩法。
## 惰性初始化，不预加载游戏资源、不逐帧运行、不联网。
extends Node

## 独立于玩家存档的安装级锚点；切换角色/档案不得重置。
const ANCHOR_PATH: String = "user://game_time_anchor_v1.json"
## 复用现有可恢复 JSON 写入协议。
const Store = preload("res://scripts/autoload/global/save_file_store.gd")
## 写入安装锚必须拥有与玩家档案相同的资格。
const Gate = preload("res://scripts/persistence/local_writer_gate.gd")
## 纯时间状态机。
const Model = preload("res://scripts/time/game_time_model.gd")
## 平台适配层。
const Source = preload("res://scripts/time/game_time_source.gd")

## 全部经济自然日统一为固定 UTC+8，不读取设备时区。
const DAY_OFFSET_SECONDS: int = 28800
## 热路径读数在同一渲染帧复用；显式取样和提交仍实时读取。
var _hot_frame: int = -1
## 同帧缓存的逻辑 UTC 秒，-1 表示当前不可用。
var _hot_seconds: int = -1
## 热路径读时钟失败后，最多每秒一次自动重试。
var _read_retry_at: int = 0
## 日界和到期边界持久化失败后的下次自动重试（单调毫秒）。
var _boundary_retry_at: int = 0

## 当前进程的采样器；首次调用时才创建。
var _source: Source
## 已载入的时间状态；只允许本服务推进。
var _state: Dictionary = {}
## 上次成功写入的权威锚，供检测其他实例修改。
var _committed: Dictionary = {}
## 最近一次初始化或保存的错误原因，空字符串表示无错误。
var _error: String = ""
## 读取当前逻辑快照；失败返回空字典。此接口不保证新时间已落盘。
## 仅主线程调用；用于显示、预测和非奖励逻辑。
func snapshot() -> Dictionary:
	# 多写入者冲突时，不用可能落后的本地时间继续发放限时效果。
	if _error.begins_with("anchor_conflict"):
		return {}
	# 首次恢复已经采样并持久化，保留这一次的跨进程诊断。
	var started: bool = not _state.is_empty()
	if not _ensure_started():
		return {}
	if started:
		_advance()
	return _state.duplicate(true)
## 读取 UTC Unix 秒；-1 表示服务不可用，调用方不得退回系统日历。
## 奖励等经济事务应使用 [method checkpoint_snapshot]。
@warning_ignore("integer_division")
func now_unix_seconds() -> int:
	# 单次统一快照，避免跨边界时重复读取。
	var current: Dictionary = snapshot()
	_hot_seconds = int(current.logical_ms) / 1000 if not current.is_empty() else -1
	_hot_frame = Engine.get_process_frames()
	return _hot_seconds
## 同帧热点（拾取、击杀）复用读数，不重复 JNI 采样或字典分配。
func hot_unix_seconds() -> int:
	if _hot_frame == Engine.get_process_frames() or (_hot_seconds <= 0 and Time.get_ticks_msec() < _read_retry_at):
		return _hot_seconds
	# 热路径不可用时限频；显式事务不受自动重试限制。
	var now: int = now_unix_seconds()
	if now <= 0:
		_read_retry_at = Time.get_ticks_msec() + 1000
	return now
## 固定经济日对应的 UTC+8 日期；无效读数返回空串。
func date_at(seconds: int) -> String:
	return Time.get_date_string_from_unix_time(mini(seconds + DAY_OFFSET_SECONDS, 253402300799)) if seconds > 0 else ""
## 已有锚覆盖当天时只读；跨日先保存时间锚，失败不发布新日。
func period_day() -> String:
	var now: int = hot_unix_seconds() # 同帧热路径只读。
	var day: String = date_at(now)
	if day.is_empty() or _committed.is_empty():
		return ""
	@warning_ignore("integer_division")
	if day <= date_at(int(_committed.logical_ms) / 1000):
		return day
	return date_at(hot_unix_seconds()) if confirm_boundary(now) else ""
## 确认 [param seconds] 已被持久化时间锚覆盖；换日及到期只在首次越界写盘。
## 失败时最多每秒一次自动重试；显式交易可直接 checkpoint。
func confirm_boundary(seconds: int) -> bool:
	if seconds <= 0 or _committed.is_empty() or _error.begins_with("anchor_conflict"):
		return false
	if int(_committed.logical_ms) >= seconds * 1000:
		return true
	if Time.get_ticks_msec() < _boundary_retry_at:
		return false
	var committed: int = checkpoint_unix_seconds()
	if committed < seconds:
		_boundary_retry_at = Time.get_ticks_msec() + 1000
		return false
	return true
## 推进并提交同一次逻辑快照。
## 空字典表示失败，调用方不得继续刷新、发奖或扣除次数。
func checkpoint_snapshot() -> Dictionary:
	# 首次启动已有一次完整提交，无需重复写盘或覆盖启动诊断。
	var started: bool = not _state.is_empty()
	if not _ensure_started():
		return {}
	if not started:
		return _state.duplicate(true)
	_advance()
	return _state.duplicate(true) if _persist() else {}
## 将一次成功提交的时间快照转为 UTC Unix 秒；失败返回 -1。
## 经济事务需在修改玩家资产前取得成功的结果，不得读取系统时钟代替。
@warning_ignore("integer_division")
func checkpoint_unix_seconds() -> int:
	# 持久化后的同一逻辑时间，不再重新取样。
	var current: Dictionary = checkpoint_snapshot()
	# 写盘失败与读取失效区分：可读逻辑时钟仍用于已有期限，只禁止未提交的经济边界。
	_hot_seconds = int(_state.logical_ms) / 1000 if not _state.is_empty() and not _error.begins_with("anchor_conflict") else -1
	_hot_frame = Engine.get_process_frames()
	return _hot_seconds if not current.is_empty() else -1
## 最近错误；调用方可提供重试提示，但不得擅自删除时钟锚。
func last_error() -> String:
	return _error
## 安装级时间服务不读取玩家资源；第一次使用时建立或恢复锚。
func _ensure_started() -> bool:
	if not Gate.held():
		_error = "writer_unavailable"
		return false
	if not _state.is_empty():
		return true
	if _source == null:
		_source = Source.new()
	# 先恢复已登记的磁盘事务，失败保留现场及额度。
	if not _recover_swap():
		return false
	var record: Dictionary = Store.read(ANCHOR_PATH)
	if not record.ok:
		_error = "anchor_read_failed"
		return false
	# 已确认旧副本失去意图时不初始化或晋升历史 pending，保留现场与额度。
	if not record.exists and Store.Swap.has_orphaned_previous(ANCHOR_PATH):
		_error = "anchor_recovery_required"
		return false
	# 首次创建过程中被杀死，若完整 pending 存在则继续原锚，不能重领额度。
	if not record.exists and not Store.pending_paths(ANCHOR_PATH).is_empty():
		if not _recover_initial_pending():
			return false
		record = Store.read(ANCHOR_PATH)
		if not record.ok or not record.exists:
			_error = "anchor_read_failed"
			return false
	# 初始采样只用于首次创建或恢复时的推进。
	var sample: Dictionary = _source.sample()
	if record.exists:
		# JSON 解码后重建所有权威字段。
		var previous: Dictionary = Model.decode(record.data)
		if previous.is_empty():
			_error = "anchor_invalid"
			return false
		_committed = previous
		_state = Model.advance(previous, sample, false)
	else:
		# 有残留备份/未提交文件时不能把损坏安装当作新安装。
		if FileAccess.file_exists(ANCHOR_PATH + Store.BACKUP_SUFFIX) or FileAccess.file_exists(ANCHOR_PATH + Store.TEMP_SUFFIX):
			_error = "anchor_recovery_required"
			return false
		_committed.clear()
		_state = Model.create(sample)
		if _state.is_empty():
			_error = "initial_wall_invalid"
			return false
	if not _persist():
		_state.clear()
		return false
	return true
## 恢复首次建立锚时已完整写入的 pending。已有旧备份时不推断提交顺序。
func _recover_initial_pending() -> bool:
	if FileAccess.file_exists(ANCHOR_PATH + Store.BACKUP_SUFFIX):
		_error = "anchor_recovery_required"
		return false
	# 仅接受完整合法的待提交记录，不删除损坏文件。
	var candidates: PackedStringArray = Store.pending_paths(ANCHOR_PATH) # 多个残留无法判断先后，须人工恢复。
	if candidates.size() != 1 or candidates[0] != ANCHOR_PATH + Store.TEMP_SUFFIX:
		_error = "anchor_recovery_required"
		return false
	var pending: String = candidates[0] # 仅兼容旧版固定文件名，随机候选无明确意图时不晋升。
	# 读回并验证协议，不重建时间或额度。
	var record: Dictionary = Store.read(pending)
	if not record.ok or not record.exists or Model.decode(record.data).is_empty():
		_error = "anchor_recovery_required"
		return false
	if not Store.Swap.vacant(ANCHOR_PATH) or DirAccess.rename_absolute(pending, ANCHOR_PATH) != OK:
		_error = "anchor_recovery_failed"
		return false
	return true
## 进程内推进；仅此处使用 same_session=true。
func _advance() -> void:
	_hot_frame = -1
	_state = Model.advance(_state, _source.sample(), true)
## 恢复安装级锚点的已登记交换，对未知正式头维持既有冲突冻结语义。
func _recover_swap() -> bool:
	var status: String = Store.recover(ANCHOR_PATH) # 调用者已取得安装的现有共同门。
	if status != "OK":
		_error = "anchor_conflict_or_invalid" if status == "CONFLICT" else "anchor_recovery_failed"
	return status == "OK"
## 使用现有可恢复存档能力；读取前次内容可发现一般的多实例冲突。
## PC 客户端同时持有回环监听门；不更改 desktop_compat 的日期或额度算法。
func _persist() -> bool:
	if not Gate.held():
		_error = "writer_unavailable"
		return false
	# 写入前复核磁盘仍为本实例见过的状态；不覆盖别的写入者。
	if not _recover_swap():
		return false
	var record: Dictionary = Store.read(ANCHOR_PATH, true)
	if not record.ok or bool(record.exists) != (not _committed.is_empty()):
		_error = "anchor_conflict_or_read_failed"
		return false
	if record.exists and Model.decode(record.data) != _committed:
		_error = "anchor_conflict_or_invalid"
		return false
	var expected: String = Store.digest(record.source) if record.exists else "" # 后续候选只能替换刚比较过的锚。
	var result: Dictionary = Store.replace(ANCHOR_PATH, _state, expected) # 不在两次读之间重新接受另一来源。
	if result.status == "CONFLICT":
		_error = "anchor_conflict_or_invalid"
		return false
	if result.status != "OK":
		_error = "anchor_write_failed"
		return false
	_committed = Model.decode(_state)
	_error = ""
	_boundary_retry_at = 0 # 任意成功写盘解除旧故障的边界重试限频。
	_read_retry_at = 0
	return true
## 只在服务已使用后响应生命周期；从未使用时不产生任何存档 IO。
func _notification(what: int) -> void:
	if _state.is_empty():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		checkpoint_snapshot()
## 正常退出尽可能保存最近锚点；强制终止由下次启动恢复。
func _exit_tree() -> void:
	if not _state.is_empty():
		checkpoint_snapshot()
	if name == &"GameTimeService" and get_parent() == get_tree().root:
		Gate.release() # 仅正式 Autoload 负责释放；其它隔离服务对象不拥有门。
