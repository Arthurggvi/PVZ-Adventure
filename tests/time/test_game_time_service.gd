## 独立时钟验收入口；仅能在专用隔离 user:// 下运行，不接触正式玩家数据。
extends SceneTree

## 新版候选文件独有，沿用真实文件故障覆盖同一回滚边界。
const DiskFault = preload("res://tests/support/save_disk_fault.gd")

## 实际业务服务及存档协议，禁止用内存存档替代。
const Service = preload("res://scripts/autoload/game_time_service.gd")
const Model = preload("res://scripts/time/game_time_model.gd")
const Source = preload("res://scripts/time/game_time_source.gd")
const Store = preload("res://scripts/autoload/global/save_file_store.gd")
const Cases = preload("res://tests/time/game_time_model_cases.gd")
const PATH: String = Service.ANCHOR_PATH
const BASE: int = Cases.BASE
const DAY: int = Cases.DAY
## 测试统计；失败后仍继续其他独立案例。
var passed: int = 0
var failed: int = 0


## 可控时钟，绕过真实平台调用但不绕过持久化与状态转换。
class FakeSource extends Source:
	## 当前待返回的采样。
	var value: Dictionary
	func sample() -> Dictionary:
		return value.duplicate(true)


## 仅在独立测试工程、隔离数据目录运行。
func _initialize() -> void:
	if not ProjectSettings.get_setting("application/config/name") == "ClockTest" \
			or not OS.get_user_data_dir().replace("\\", "/").contains("pvz-clock-test"):
		printerr("ClockTest refuses non-isolated user://: ", OS.get_user_data_dir())
		quit(2)
		return
	if not Service.Gate.acquire():
		printerr("ClockTest cannot obtain the cooperative writer gate")
		quit(2)
		return
	Cases.run(self)
	_disk_cases()
	Service.Gate.release()
	print("CLOCK_RESULT passed=", passed, " failed=", failed)
	quit(0 if failed == 0 else 1)


## 记录单项结果；[param label] 为可复核的案例名。
func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		printerr("FAIL ", label)


## 仅清理隔离工程自己的锚点及备份。
func _clear() -> void:
	for path: String in [PATH, PATH + Store.TEMP_SUFFIX, PATH + Store.BACKUP_SUFFIX]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(path)


## 构造尚未入树的服务，并注入模拟采样。
func _service(value: Dictionary) -> Node:
	var source := FakeSource.new()
	source.value = value
	var service := Service.new()
	service._source = source
	return service


## 使用真实文件存档完成失败注入和恢复。
func _disk_cases() -> void:
	_clear()
	var unused := Service.new()
	check(not FileAccess.file_exists(PATH), "unused service no IO")
	unused.free()
	# 首次锚点和重复保存；确认读取的是同一个实际文件。
	var first := _service(Cases.sample(BASE, 10000, 1))
	var initial: Dictionary = first.checkpoint_snapshot()
	check(not initial.is_empty() and initial.logical_ms == BASE and FileAccess.file_exists(PATH), "initial checkpoint")
	first._source.value = Cases.sample(BASE + 500, 10500, 1, 500)
	var read_only: Dictionary = first.snapshot()
	check(read_only.get("logical_ms", -1) == BASE + 500 and int(Store.read(PATH).data.logical_ms) == BASE, "read does not rewrite")
	read_only.logical_ms = BASE + DAY
	check(first.checkpoint_unix_seconds() == BASE / 1000, "snapshot copy and seconds API")
	first._source.value = Cases.sample(BASE + 2500, 12500, 1, 2500)
	check(first.checkpoint_unix_seconds() == BASE / 1000 + 2, "second atomic replacement")
	check(FileAccess.file_exists(PATH + Store.BACKUP_SUFFIX), "previous anchor backup exists")
	first.free()
	# 重启应用并将日历推进一年，仍按设备单调时钟恢复。
	var restart := _service(Cases.sample(BASE + 365 * DAY, 13000, 1))
	var restored: Dictionary = restart.checkpoint_snapshot()
	check(restored.get("logical_ms", -1) == BASE + 3000 and restored.get("continuity") == "device", "cross-process restore")
	# 复用 Store 的真实写入失败：将备份目标替换为目录。
	var blocked_backup: String = PATH + Store.BACKUP_SUFFIX
	check(DiskFault.install(blocked_backup), "inject atomic write failure")
	restart._source.value = Cases.sample(BASE + 365 * DAY + 1000, 14000, 1, 1000)
	var previous: Dictionary = Store.read(PATH).data
	check(restart.checkpoint_unix_seconds() == -1 and restart.last_error() == "anchor_write_failed", "failed commit returns sentinel")
	check(Store.read(PATH).data == previous, "write failure preserves committed anchor")
	check(DiskFault.remove(blocked_backup), "remove injected failure")
	check(restart.checkpoint_unix_seconds() == BASE / 1000 + 4 and restart.last_error().is_empty(), "retry same elapsed no double count")
	# 第二个实例更新磁盘后，第一实例不得覆盖。
	var other := _service(Cases.sample(BASE, 15000, 1))
	check(other.checkpoint_unix_seconds() == BASE / 1000 + 5, "second writer advances")
	check(restart.checkpoint_unix_seconds() == -1 and restart.last_error() == "anchor_conflict_or_invalid", "stale writer conflict")
	check(int(Store.read(PATH).data.logical_ms) == BASE + 5000, "conflict preserves newer record")
	restart.free()
	other.free()
	# 初始 pending 中断恢复：真实重命名并校验额度。
	_clear()
	var seed: Dictionary = Model.create(Cases.sample(BASE, 10000, 1))
	seed.credit_ms = 1234
	check(Store.write(PATH + Store.TEMP_SUFFIX, seed), "prepare initial pending")
	var recovered := _service(Cases.sample(BASE + 1000, 11000, 1))
	var receipt: Dictionary = recovered.checkpoint_snapshot()
	check(receipt.get("logical_ms", -1) == BASE + 1000 and receipt.get("credit_ms", -1) == 2234, "initial pending recovery retains budget")
	recovered.free()
	# 主锚损坏不允许静默重置。
	_clear()
	check(Store.write(PATH, {"version": 999}), "prepare corrupt anchor")
	var broken := _service(Cases.sample(BASE, 100, 1))
	check(broken.checkpoint_snapshot().is_empty() and broken.last_error() == "anchor_invalid", "invalid schema rejected")
	check(int(Store.read(PATH).data.version) == 999, "invalid anchor retained")
	broken.free()
	# 只剩旧备份时不能当成新装。
	_clear()
	check(Store.write(PATH + Store.BACKUP_SUFFIX, seed), "prepare backup only")
	var backup := _service(Cases.sample(BASE, 100, 1))
	check(backup.checkpoint_snapshot().is_empty() and backup.last_error() == "anchor_recovery_required", "backup-only refuses reset")
	backup.free()
	_clear()
	# 真正桌面采样器应可直接运行，不访问 JNI。
	var actual := Service.new()
	check(actual.checkpoint_unix_seconds() > 0, "real desktop time source")
	check(actual.snapshot().get("device_ms") == -1, "desktop does not pretend native uptime")
	actual.free()
	_clear()
