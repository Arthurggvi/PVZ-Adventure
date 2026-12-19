## 真实天梯仓库、真实时钟服务与存档事务的集成验收。
## 仅在隔离 user:// 运行；不进入战斗、不修改系统时钟。
extends Node

## 新版候选文件独有，沿用真实文件故障覆盖同一回滚边界。
const DiskFault = preload("res://tests/support/save_disk_fault.gd")

## 真实采样器类型，用确定性样本代替硬件调用。
const Source = preload("res://scripts/time/game_time_source.gd")
const Settlement = preload("res://scripts/ladder/battle/ladder_battle_settlement.gd")
## UTC+8 午夜前十秒。
const START: int = 1796140790000
const DAY: int = 86400000
## 断言统计和模拟玩家主档保存次数。
var _passed: int = 0
var _failed: int = 0
var _writes: int = 0
var _fail_save: bool = false
## 模拟结算首次观测时临时不可用，恢复后才能冻结时间。
var _read_fault: bool = false
## 模拟采样器与实际仓库。
var _source: FakeSource
var _wallet: GlobalGameState
var _repo: LadderRepository


class FakeSource extends Source:
	## 模拟 Android 正常的同一次开机时间域。
	var value: Dictionary = {}
	func sample() -> Dictionary:
		return value.duplicate(true)


func _ready() -> void:
	call_deferred("_run")


## 记录测试结果；任何失败都不会被退出码隐藏。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print("LADDER PASS ", label)
	else:
		_failed += 1
		printerr("LADDER FAIL ", label)


## 仅控制玩家主档的同步提交结果；时钟锚使用真实 SaveFileStore。
func _persist() -> bool:
	_writes += 1
	return not _fail_save


## 同一开机时间域推进模拟真实毫秒和独立墙钟。
func _advance(elapsed_ms: int, wall_delta: int) -> void:
	_source.value.device_ms += elapsed_ms
	_source.value.session_ms += elapsed_ms
	_source.value.wall_ms += wall_delta


## 确认同日次数、午夜、拒绝错误时间及保存回滚。
func _run() -> void:
	if not OS.get_user_data_dir().contains("pvz-clock-test"):
		printerr("Ladder clock test refuses production user://")
		get_tree().quit(2)
		return
	if FileAccess.file_exists(GameTimeService.ANCHOR_PATH):
		printerr("Ladder clock test requires fresh isolated clock")
		get_tree().quit(2)
		return
	# 确认本轮全部正式调用链在真实工程中能够加载，不只验证仓库。
	for path: String in ["res://scripts/ladder/ladder_entry.gd",
			"res://scripts/ladder/ui/ladder_page.gd",
			"res://scripts/ladder/battle/ladder_battle_policy.gd"]:
		var script: Script = load(path)
		_check(script != null and script.can_instantiate(), "runtime script " + path.get_file())
	_source = FakeSource.new()
	_source.value = {"wall_ms": START, "device_ms": 3600000,
		"boot_count": 7, "session_ms": 0, "desktop_compat": false}
	# 直接测试正式单例默认注入路径，而不是替换仓库的时钟 API。
	GameTimeService._source = _source
	_wallet = GlobalGameState.new()
	var inventory := AdventureInventoryService.new(_wallet.adventure_state)
	_repo = LadderRepository.new(_wallet, inventory, func(): return true, _persist)
	var original: Dictionary = _repo.view()
	_check(not original.is_empty() and int(original.get("used", -1)) == 0 and _writes == 0,
		"read-only ladder page does not save profile")
	if original.is_empty():
		_finish()
		return
	# 三次真实挑战的扣次、结算和重试均经过同一仓库。
	for i: int in range(3):
		var attempt: Dictionary = _repo.begin(1)
		_check(not attempt.is_empty(), "begin attempt " + str(i + 1))
		if attempt.is_empty():
			_finish()
			return
		var receipt: Dictionary = _repo.settle(str(attempt.id), "abandoned", 0, 0, _repo.observe_time())
		_check(not receipt.is_empty() and int(_repo.view().used) == i + 1, "settle once " + str(i + 1))
		_check(_repo.settle(str(attempt.id), "abandoned", 0, 0, _repo.observe_time()).is_empty(), "duplicate settlement rejected")
	_check(_repo.begin(1).is_empty(), "fourth attempt blocked")
	_advance(1000, 365 * DAY)
	_check(_repo.begin(1).is_empty() and int(_repo.view().day) == int(original.day), "wall forward does not reset")
	_advance(1000, -730 * DAY)
	_check(_repo.begin(1).is_empty(), "wall rollback does not reset")
	# 真实经过十秒跨越午夜；墙钟仍停留在被篡改的日期。
	_advance(9000, 0)
	_check(int(_repo.view().day) == int(original.day) + 1 and int(_repo.view().used) == 0, "logical midnight resets view")
	var before: Dictionary = _wallet.ladder_checkpoint.duplicate(true)
	var writes_before: int = _writes
	# 真实锚点写入失败：禁止扣次和保存玩家主档。
	var blocked_backup: String = GameTimeService.ANCHOR_PATH + SaveFileStore.BACKUP_SUFFIX
	_check(DiskFault.install(blocked_backup), "inject anchor IO failure")
	_check(_repo.begin(1).is_empty() and _wallet.ladder_checkpoint == before and _writes == writes_before,
		"anchor failure prevents debit")
	_check(DiskFault.remove(blocked_backup), "restore anchor path")
	_fail_save = true
	_check(_repo.begin(1).is_empty() and _wallet.ladder_checkpoint == before, "profile save failure rolls debit back")
	_fail_save = false
	var active: Dictionary = _repo.begin(1)
	_check(not active.is_empty() and int(_repo.view().used) == 1, "retry debit exactly once")
	if active.is_empty():
		_finish()
		return
	# 真实结算适配器冻结终局时间；保存失败后跨日重试仍保留原收据。
	var settlement := Settlement.new(null, _repo)
	_fail_save = true
	var ended_at: int = _repo.observe_time()
	_check(settlement.commit(active, "abandoned", 0, 0).is_empty() and not _repo.view().active.is_empty(), "failed battle settlement retains attempt")
	_advance(DAY + 1000, 0)
	_fail_save = false
	var receipt: Dictionary = settlement.retry()
	_check(not receipt.is_empty() and int(receipt.get("ended_at", -1)) == ended_at, "retry preserves frozen terminal timestamp")
	_check(settlement.retry() == receipt, "repeated retry returns same receipt")
	_check(int(_repo.view().used) == 0, "new day not charged by previous battle")
	var next: Dictionary = _repo.begin(1)
	_check(not next.is_empty() and _repo.recover_interrupted() and int(_repo.view().used) == 1,
		"interrupted recovery does not refund challenge")
	# 正式结算锁定瞬间不可读取时间：保留原战果并允许时钟恢复后提交。
	var another: Dictionary = _repo.begin(1)
	_check(not another.is_empty(), "prepare another challenge")
	var recovering := LadderRepository.new(_wallet, inventory, func(): return true, _persist,
		func(): return -1 if _read_fault else GameTimeService.now_unix_seconds(),
		GameTimeService.checkpoint_unix_seconds)
	var retry_late := Settlement.new(null, recovering)
	_read_fault = true
	before = _wallet.ladder_checkpoint.duplicate(true)
	_check(retry_late.commit(another, "abandoned", 0, 0).is_empty()
		and _wallet.ladder_checkpoint == before, "failed clock observation preserves battle")
	_advance(1000, 0)
	_read_fault = false
	var recovered_stamp: int = _repo.observe_time()
	var recovered: Dictionary = retry_late.retry()
	_check(not recovered.is_empty() and int(recovered.get("ended_at", -1)) == recovered_stamp,
		"first valid observation completes pending battle")
	# 失效读时钟或提交时钟不允许使用系统日历作为后备。
	var unavailable := LadderRepository.new(_wallet, inventory, func(): return true, _persist,
		func(): return -1, func(): return -1)
	before = _wallet.ladder_checkpoint.duplicate(true)
	writes_before = _writes
	_check(unavailable.view().is_empty() and unavailable.begin(1).is_empty()
		and not unavailable.recover_interrupted() and not unavailable.exchange(&"deepseek_whale", 1)
		and _wallet.ladder_checkpoint == before and _writes == writes_before, "unavailable clock fails closed")
	_finish()


func _finish() -> void:
	_repo = null
	_wallet.free()
	print("LADDER_CLOCK_RESULT passed=", _passed, " failed=", _failed)
	get_tree().quit(0 if _failed == 0 else 1)
