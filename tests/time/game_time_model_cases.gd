## 纯状态机的确定性矩阵和随机性质测试；不访问真实日期或存档。
extends RefCounted

## 被测状态机。
const Model = preload("res://scripts/time/game_time_model.gd")
## 固定起点：2026 年的 UTC 毫秒。
const BASE: int = 1796000000000
## 一天的毫秒数。
const DAY: int = 86400000


## 生成模拟采样，默认模拟 Android；[param desktop] 启用桌面降级。
static func sample(wall: int, device: int = -1, boot: int = -1, session: int = 0, desktop: bool = false) -> Dictionary:
	return {"wall_ms": wall, "device_ms": device, "boot_count": boot,
		"session_ms": session, "desktop_compat": desktop}


## 在独立断言器 [param suite] 上运行矩阵。
static func run(suite: Object) -> void:
	# 已开机一小时、刚启动应用时的锚点。
	var initial: Dictionary = Model.create(sample(BASE, 3600000, 7))
	suite.check(initial.logical_ms == BASE and initial.credit_ms == DAY, "initial anchor")
	suite.check(Model.create(sample(-1)).is_empty(), "invalid first wall")
	suite.check(Model.create(sample(Model.MAX_TIME_MS + 1)).is_empty(), "wall overflow")
	# 同一次开机的大幅前拨、回拨及跨进程恢复。
	var forward: Dictionary = Model.advance(initial, sample(BASE + 365 * DAY, 3601000, 7, 1000), true)
	suite.check(forward.logical_ms == BASE + 1000 and forward.wall_anomaly and forward.credit_ms == DAY, "forward within session")
	var backward: Dictionary = Model.advance(forward, sample(BASE - DAY, 3602000, 7, 2000), true)
	suite.check(backward.logical_ms == BASE + 2000 and backward.wall_anomaly, "wall rollback")
	var restart: Dictionary = Model.advance(initial, sample(BASE + 10 * DAY, 3605000, 7, 1), false)
	suite.check(restart.logical_ms == BASE + 5000 and restart.unverified_ms == 0, "same boot restart")
	var sleep: Dictionary = Model.advance(initial, sample(BASE + DAY, 3600000 + DAY, 7, 10), true)
	suite.check(sleep.logical_ms == BASE + DAY and sleep.verified_ms == DAY, "deep sleep device delta")
	# 确认重启后，真实开机时长之外的不可验证增量最多一天。
	var reboot: Dictionary = Model.advance(initial, sample(BASE + 20 * DAY, 1000, 8, 0), false)
	suite.check(reboot.verified_ms == 1000 and reboot.unverified_ms == DAY and reboot.credit_ms == 0, "reboot grace cap")
	var repeated: Dictionary = Model.advance(reboot, sample(BASE + 40 * DAY, 1000, 9, 0), false)
	suite.check(repeated.unverified_ms == 1000 and repeated.credit_ms == 0, "repeated reboot cannot refill full grace")
	var unknown: Dictionary = Model.advance(initial, sample(BASE + DAY, 3601000, -1, 0), false)
	suite.check(unknown.verified_ms == 1000 and unknown.continuity == "unknown_boot", "unknown boot conservative lower bound")
	var regression: Dictionary = Model.advance(initial, sample(BASE + 1000, 100, -1, 1), false)
	suite.check(regression.verified_ms == 0 and regression.unverified_ms == 1000, "unknown boot uptime regression")
	var failed: Dictionary = Model.advance(initial, sample(BASE + 999 * DAY, -1, -1, 1200), true)
	suite.check(failed.verified_ms == 1200 and failed.unverified_ms == 0, "JNI loss session fallback")
	var restored: Dictionary = Model.advance(failed, sample(BASE, 3602200, 7, 2200), true)
	suite.check(restored.verified_ms == 1000 and restored.logical_ms == BASE + 2200, "JNI recovery no double count")
	var invalid_wall: Dictionary = Model.advance(initial, sample(-1, 3602000, 7, 2000), true)
	suite.check(invalid_wall.logical_ms == BASE + 2000 and invalid_wall.wall_anomaly, "invalid wall still monotonic")
	# 桌面长期关闭的正常玩家不应被有限额度卡死。
	var desktop: Dictionary = Model.create(sample(BASE, -1, -1, 0, true))
	for day: int in range(1, 31):
		desktop = Model.advance(desktop, sample(BASE + day * DAY, -1, -1, 0, true), false)
		suite.check(desktop.logical_ms == BASE + day * DAY and desktop.credit_ms == DAY, "desktop daily " + str(day))
	var desk_rollback: Dictionary = Model.advance(desktop, sample(BASE, -1, -1, 0, true), false)
	var desk_restore: Dictionary = Model.advance(desk_rollback, sample(BASE + 30 * DAY, -1, -1, 0, true), false)
	suite.check(desk_restore.logical_ms == desktop.logical_ms, "desktop rollback restoration no double advance")
	# JSON 精确恢复、损坏字段、错误版本以及浮点异常。
	var decoded: Dictionary = Model.decode(JSON.parse_string(JSON.stringify(initial)))
	suite.check(decoded.logical_ms == BASE and decoded.credit_ms == DAY, "JSON round trip")
	for field: String in ["version", "logical_ms", "wall_ms", "device_ms", "boot_count", "session_ms", "credit_ms"]:
		var corrupt: Dictionary = initial.duplicate()
		corrupt.erase(field)
		suite.check(Model.decode(corrupt).is_empty(), "missing " + field)
	for invalid: Variant in ["0", -1, 0.5, NAN, INF, DAY + 1]:
		var corrupt: Dictionary = initial.duplicate()
		corrupt.credit_ms = invalid
		suite.check(Model.decode(corrupt).is_empty(), "invalid credit " + str(invalid))
	var maxed: Dictionary = Model.create(sample(Model.MAX_TIME_MS - 1, 0, 7, 0))
	maxed = Model.advance(maxed, sample(Model.MAX_TIME_MS, 100, 7, 100), true)
	suite.check(maxed.logical_ms == Model.MAX_TIME_MS and not Model.decode(maxed).is_empty(), "saturating time range")
	_fuzz(suite, initial)


## 固定随机种子，覆盖混合重启、设备时钟丢失、前拨与回拨；验证预算和单调性。
static func _fuzz(suite: Object, initial: Dictionary) -> void:
	# 随机序列跨次运行可重复。
	var rng := RandomNumberGenerator.new()
	rng.seed = 763019
	# 当前合成状态、单调设备值、开机标识和进程时钟。
	var state: Dictionary = initial.duplicate(true)
	var device: int = int(state.device_ms)
	var boot: int = int(state.boot_count)
	var session: int = 0
	var wall: int = BASE
	var verified_total: int = 0
	var unverified_total: int = 0
	# 模拟实际经过时间上界；设备时钟不能凭空制造可信时间。
	var elapsed_total: int = 0
	for i: int in 10000:
		# 随机推进 0-3 分钟，部分步骤模拟重启/重开进程/源失效。
		var dt: int = rng.randi_range(0, 180000)
		elapsed_total += dt
		var kind: int = rng.randi_range(0, 8)
		var same: bool = kind != 0 and kind != 1
		device += dt
		session += dt
		wall += dt
		if kind == 0:
			boot += 1
			device = dt
		if not same:
			session = 0
		if kind == 2:
			wall += 5 * DAY
		elif kind == 3:
			wall = maxi(0, wall - 5 * DAY)
		var next: Dictionary = Model.advance(state, sample(wall, -1 if kind == 4 else device,
			-1 if kind == 4 or kind == 5 else boot, session), same)
		verified_total += int(next.verified_ms)
		unverified_total += int(next.unverified_ms)
		if next.logical_ms < state.logical_ms or next.credit_ms < 0 or next.credit_ms > DAY \
				or verified_total > elapsed_total or unverified_total > DAY + verified_total \
				or next.logical_ms != BASE + verified_total + unverified_total \
				or Model.decode(next).is_empty() or (same and next.unverified_ms != 0):
			suite.check(false, "fuzz invariant at " + str(i))
			return
		state = next
	suite.check(true, "10000 deterministic mixed steps invariants")
