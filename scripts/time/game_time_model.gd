## 离线时钟的纯状态转换；无场景、文件、平台或玩家档案依赖。
extends RefCounted

## 锚点协议版本；未知版本拒绝重置，交由未来显式迁移。
const VERSION: int = 1
## 不可证实的离线经过时间额度：最多 24 小时，可用可信经过时间补充。
const MAX_CREDIT_MS: int = 86400000
## 系统日历与可信经过时间的异常判定容差，仅供诊断。
const WALL_TOLERANCE_MS: int = 300000
## Unix 毫秒上界，避免不合法日期及 JSON 数字精度问题。
const MAX_TIME_MS: int = 253402300799999


## [param sample] 为第一次设备采样。初始绝对日期无法离线验证。
## 返回空字典表示日历无效，不创建伪造时间锚。
static func create(sample: Dictionary) -> Dictionary:
	# 首次绝对日期只来自本机 Unix 时间。
	var wall: int = _wall(sample)
	if wall < 0:
		return {}
	return {"version": VERSION, "logical_ms": wall, "wall_ms": wall,
		"device_ms": sample.device_ms, "boot_count": sample.boot_count,
		"session_ms": sample.session_ms, "credit_ms": MAX_CREDIT_MS,
		"continuity": "initial", "verified_ms": 0, "unverified_ms": 0,
		"wall_anomaly": false}


## [param stored] 为 JSON 读取结果；严格检查版本、整数、范围。
## 不允许损坏锚点悄悄变成新安装。
static func decode(stored: Dictionary) -> Dictionary:
	# JSON 可能把整数解析成浮点数，统一转换前先校验。
	var ranges: Dictionary = {"version": [VERSION, VERSION],
		"logical_ms": [0, MAX_TIME_MS], "wall_ms": [-1, MAX_TIME_MS],
		"device_ms": [-1, MAX_TIME_MS], "boot_count": [-1, 2147483647],
		"session_ms": [0, MAX_TIME_MS], "credit_ms": [0, MAX_CREDIT_MS]}
	# 逐项验证协议字段，不接受隐式字符串转数字或缺失字段。
	for key: String in ranges:
		# 当前字段未经类型转换的原始值。
		var value: Variant = stored.get(key)
		if not (value is int or value is float):
			return {}
		if not is_finite(float(value)) or value < ranges[key][0] or value > ranges[key][1] or value != floor(value):
			return {}
	# 重新组装，拒绝将任意额外字段注入运行状态。
	var result: Dictionary = {}
	# 所有权威字段恢复为整数。
	for key: String in ranges:
		result[key] = int(stored[key])
	if result.device_ms < 0 and result.boot_count >= 0:
		return {}
	return result


## [param previous] 为前次有效锚，[param sample] 为当前采样。
## [param same_session] 只能由服务在内存中确认，禁止由存档推断。
## 同一开机周期完全忽略日历增量；不连续时仅补有限的未证实时间。
static func advance(previous: Dictionary, sample: Dictionary, same_session: bool) -> Dictionary:
	# 原生时钟连续性，以及保守可证明的经过时间。
	var timing: Dictionary = _elapsed(previous, sample, same_session)
	# 当前日历观测可能无效，仍可依赖单调时钟。
	var wall: int = _wall(sample)
	# 日历增量：仅在两次观测均有效时计算。
	var wall_delta: int = wall - int(previous.wall_ms) if wall >= 0 and previous.wall_ms >= 0 else -1
	# 已证实的时间才可补充额度；重复重启本身不能生成额度。
	var credit: int = mini(MAX_CREDIT_MS, int(previous.credit_ms) + int(timing.verified))
	# 未证实时间不能取代或重复计算已证实的部分。
	var extra: int = 0
	if not timing.continuous and sample.get("desktop_compat", false) and wall >= 0:
		# 桌面缺乏设备级时钟；按历史逻辑高水位补齐离线自然日，避免正常玩家长期锁日。
		# 仅桌面允许这一低可信策略，不能将其误认为 Android 的反篡改能力。
		extra = maxi(0, wall - int(previous.logical_ms) - int(timing.verified))
		timing.kind = "desktop_wall"
	elif not timing.continuous and wall_delta >= 0:
		extra = mini(credit, maxi(0, wall_delta - int(timing.verified)))
	# 逻辑时间永不倒退；累计毫秒而不是逐次截断为秒。
	var logical: int = mini(MAX_TIME_MS, int(previous.logical_ms) + int(timing.verified) + extra)
	# 异常标记只用于诊断，不封禁、不删除玩家资源。
	var anomaly: bool = wall < 0 or wall_delta < 0
	if timing.continuous:
		anomaly = anomaly or absi(wall_delta - int(timing.verified)) > WALL_TOLERANCE_MS
	else:
		anomaly = anomaly or wall_delta > int(timing.verified) + extra + WALL_TOLERANCE_MS
	return {"version": VERSION, "logical_ms": logical, "wall_ms": wall,
		"device_ms": sample.device_ms, "boot_count": sample.boot_count,
		"session_ms": sample.session_ms, "credit_ms": credit if timing.kind == "desktop_wall" else credit - extra,
		"continuity": timing.kind, "verified_ms": timing.verified,
		"unverified_ms": extra, "wall_anomaly": anomaly}


## 计算可证明的经过时间；没有开机标识时只使用设备时长的保守下界。
static func _elapsed(previous: Dictionary, sample: Dictionary, same_session: bool) -> Dictionary:
	# 进程内单调时长只在同一进程内有效。
	var session_delta: int = maxi(0, int(sample.session_ms) - int(previous.session_ms)) if same_session else 0
	# 两次设备时钟都有效才可跨进程计算设备时长。
	var device_available: bool = previous.device_ms >= 0 and sample.device_ms >= 0
	# 两个开机计数均有效才可确认同一次开机。
	var boot_known: bool = previous.boot_count >= 0 and sample.boot_count >= 0
	if device_available:
		# 当前减去旧开机时长；负数表明时钟域不连续。
		var device_delta: int = int(sample.device_ms) - int(previous.device_ms)
		if device_delta >= 0 and (same_session or (boot_known and sample.boot_count == previous.boot_count)):
			return {"verified": device_delta, "continuous": true, "kind": "device"}
		if not same_session and boot_known and sample.boot_count > previous.boot_count:
			# 确认重启后，本次开机至今的时长是实际经过时间的下界。
			return {"verified": int(sample.device_ms), "continuous": false, "kind": "reboot"}
		if not same_session and not boot_known:
			# 不知道是否重启：差值非负时必为保守下界；回退则不计入。
			return {"verified": maxi(0, device_delta), "continuous": false, "kind": "unknown_boot"}
	if same_session:
		return {"verified": session_delta, "continuous": true, "kind": "session"}
	return {"verified": 0, "continuous": false, "kind": "unknown"}


## [param sample] 的系统日期；非法范围返回 -1。
static func _wall(sample: Dictionary) -> int:
	# 原始日历时间即使非法也不能污染逻辑时间。
	var value: int = int(sample.wall_ms)
	return value if value >= 0 and value <= MAX_TIME_MS else -1
