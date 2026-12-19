## 正式研究事务与生产磁盘提交函数的连通性压力测试。
## 仅使用隔离的新文件，不绑定玩家会话，不改变正式桌面写入锁。
extends Node

const Service = preload("res://scripts/adventure/research/research_service.gd")
const Snapshot = preload("res://scripts/persistence/profile_snapshot.gd")
const Writer = preload("res://scripts/persistence/profile_writer.gd")
const Meta = preload("res://scripts/persistence/save_commit_meta.gd")
var state: AdventureState
var stock: AdventureInventoryService
var wallet: GlobalGameState
var _head: Dictionary = {"digest": "", "meta": {}}
var _next_id: String
var _path: String
var _backup_fault: String
var _fault := false
var _writes := 0
var _last_status := ""

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("research-disk-tx-audit"))
	get_tree().create_timer(60.0).timeout.connect(func(): get_tree().quit(1))
	state = AdventureState.new("9".repeat(64))
	state.equipment.profile_uid = "1".repeat(64)
	AdventureQuestService.record_event(state, "stage_cleared", "zombie_island.lawn/normal", "2026-11-07")
	state.quests.records["first_expedition"].status = "claimed"
	stock = AdventureInventoryService.new(state)
	wallet = GlobalGameState.new()
	wallet.adventure_state = state
	wallet.coin_value = 1000000
	for i: int in 1000:
		stock.add_card(1 + i % 55, i % 10)
	for i: int in 1000:
		state.record_enhancement(1, 4, 3, AdventureState.EnhancementOutcome.FAILURE)
	stock.add_item("growth_agent_lv1", 100)
	var folder: String = OS.get_user_data_dir().path_join("research_disk_tx_%d" % Time.get_ticks_usec())
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK)
	_path = folder.path_join("test_only.json")
	_backup_fault = folder.path_join("unwritable_backup")
	assert(DirAccess.make_dir_recursive_absolute(_backup_fault) == OK)
	_next_id = SaveProfileIdentity.create_uid()
	assert(_persist())
	var service := Service.new(state, stock, wallet, _persist, _prepare, func(c): return c == _prepare())
	var durations: Array[float] = []
	for i: int in 40:
		var main: String = stock.add_card(1, 0)
		var fodder: String = stock.add_card(3, 0)
		var choice := {"uid": main, "materials": [fodder], "growth_agent": "growth_agent_lv1"}
		var before_coins: int = wallet.coin_value
		if i == 10:
			var before: Dictionary = state.save_snapshot()
			var before_head: String = _head.digest
			var request: Dictionary = service.prepare_enhancement(choice).request
			_fault = true
			var failure: Dictionary = service.execute("upgrade", choice, request)
			assert(not failure.ok and failure.retryable and _last_status == "IO_ERROR", str(failure) + " status=" + _last_status)
			assert(state.save_snapshot() == before and wallet.coin_value == before_coins)
			assert(FileAccess.get_sha256(_path) == before_head and _head.digest == before_head)
			assert(service.prepare_enhancement(choice, request).request == request)
			_fault = false
			var t: int = Time.get_ticks_usec()
			assert(service.execute("upgrade", choice, request).ok)
			durations.append((Time.get_ticks_usec() - t) / 1000.0)
			assert(service.execute("upgrade", choice, request).ok)
			print("RESEARCH_REAL_DISK_ROLLBACK_PASS status=IO_ERROR retry=OK")
		else:
			var t: int = Time.get_ticks_usec()
			var prepared: Dictionary = service.prepare_enhancement(choice)
			assert(prepared.ok)
			var request: Dictionary = prepared.request
			assert(service.execute("upgrade", choice, request).ok)
			durations.append((Time.get_ticks_usec() - t) / 1000.0)
			var before_replay: String = _head.digest
			assert(service.execute("upgrade", choice, request).ok)
			assert(_head.digest == before_replay)
		assert(wallet.coin_value == before_coins - 500)
		assert(state.cards[main].stars == 1 and not state.cards.has(fodder))
		assert(state.cards[main].enhance_attempt_seq == 1)
		var readback: Dictionary = SaveFileStore.read(_path)
		assert(readback.ok and readback.data.commit_meta.commit_id == _head.meta.commit_id)
		assert(readback.data.adventure.cards[main].stars == 1 and not readback.data.adventure.cards.has(fodder))
		assert(readback.data.coin_value == wallet.coin_value)
		assert(readback.data.adventure.integrity.enhancement_receipts[-1].commit_id == _head.meta.commit_id)
		if i % 10 == 0:
			await get_tree().process_frame
	durations.sort()
	assert(_writes == 41)
	print("RESEARCH_REAL_DISK_TX_PASS commits=40 replays=40 failed_writes=1 history=", state.enhancement_history.size(), " cards=", state.cards.size(), " bytes=", FileAccess.get_file_as_bytes(_path).size(), " p50=", durations[20], " p95=", durations[38], " max=", durations[-1])
	wallet.free()
	get_tree().quit(0)

func _prepare() -> Dictionary:
	if SaveFileStore.recover(_path) != "OK" or SaveFileStore.check_head(_path, _head.digest) != "OK":
		return {}
	return {"profile_uid": state.equipment.profile_uid, "session_epoch": 1, "commit_id": _head.meta.commit_id, "next_commit_id": _next_id}

func _persist() -> bool:
	var data: Dictionary = Snapshot.capture(wallet)
	var meta: Dictionary = Meta.next(_head, _next_id, "new" if _head.meta.is_empty() else "normal")
	var job := {"uid": state.equipment.profile_uid, "absolute": _path, "expected": _head.digest, "backup": _backup_fault if _fault else "", "meta": meta}
	var result: Dictionary = Writer.persist(job, data)
	_last_status = result.status
	if _last_status != "OK":
		return false
	_head = {"digest": result.digest, "meta": meta}
	_next_id = SaveProfileIdentity.create_uid()
	_writes += 1
	return true
