## 经济时间全量迁移的真实工程入口；只在隔离 user:// 运行。
extends Node

## 新版候选文件独有，沿用真实文件故障覆盖同一回滚边界。
const DiskFault = preload("res://tests/support/save_disk_fault.gd")

## 可控 Android 时钟样本与分域测试。
const Source = preload("res://scripts/time/game_time_source.gd")
const Commerce = preload("res://tests/time/economy_clock_commerce_cases.gd")
const Equipment = preload("res://tests/time/economy_clock_equipment_cases.gd")
const Rift = preload("res://tests/time/economy_clock_rift_cases.gd")
## 北京时间午夜前十秒（与天梯矩阵一致）。
const START: int = 1796140790000
const DAY: int = 86400000
## 统计、注入失败标记以及唯一已加载档案。
var passed: int = 0
var failed: int = 0
var save_failure: bool = false
var save_calls: int = 0
var source: FakeSource
var wallet: GlobalGameState
var state: AdventureState
var inventory: AdventureInventoryService

## 只替代真实设备时钟输入，服务及存档都是生产实现。
class FakeSource extends Source:
	var value: Dictionary = {}
	func sample() -> Dictionary:
		return value.duplicate(true)

func _ready() -> void:
	call_deferred("_run")

## [param ok] 断言，[param label] 可复核的场景名。
func check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
		print("ECONOMY PASS ", label)
	else:
		failed += 1
		printerr("ECONOMY FAIL ", label)
	return ok

## 模拟主档故障时不写文件，其余走真实 SaveService。
func persist() -> bool:
	save_calls += 1
	return not save_failure and Global.save_service.save_now()

## 模拟真实经过时间与独立墙钟变化，强制一次新采样。
func advance(elapsed_ms: int, wall_delta: int) -> int:
	source.value.device_ms += elapsed_ms
	source.value.session_ms += elapsed_ms
	source.value.wall_ms += wall_delta
	return GameTimeService.now_unix_seconds()

## 将真实时钟备份目标变为目录，注入原子保存故障。
func fault(enable: bool) -> bool:
	var blocked_backup: String = GameTimeService.ANCHOR_PATH + SaveFileStore.BACKUP_SUFFIX
	return DiskFault.install(blocked_backup) if enable else DiskFault.remove(blocked_backup)

## 在独立数据目录创建真实玩家档案后运行所有领域。
func _run() -> void:
	if not OS.get_user_data_dir().contains("pvz-clock-test") or FileAccess.file_exists(GameTimeService.ANCHOR_PATH):
		printerr("ECONOMY refuses non-fresh isolated user directory")
		get_tree().quit(2)
		return
	source = FakeSource.new()
	source.value = {"wall_ms": START, "device_ms": 3600000, "boot_count": 7,
		"session_ms": 0, "desktop_compat": false}
	GameTimeService._source = source
	Global.save_service.stop_autosave()
	var user: String = "clock-economy-%d" % Time.get_ticks_usec()
	if not check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user)
			and Global.reload_session_for_current_user(), "real isolated profile"):
		_finish()
		return
	wallet = Global.global_game_state
	state = wallet.adventure_state
	inventory = Global.adventure_inventory
	state.facilities_unlocked_by_cheat = true
	wallet.coin_value = 1000000
	if not check(persist(), "seed profile"):
		_finish()
		return
	Commerce.run(self)
	Equipment.run(self)
	Rift.run(self)
	_finish()

## 保存测试结果供 runner 检查。
func _finish() -> void:
	print("ECONOMY_CLOCK_RESULT passed=", passed, " failed=", failed)
	get_tree().quit(0 if failed == 0 else 1)
