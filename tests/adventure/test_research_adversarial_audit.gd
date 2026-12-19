## 独立内存研究事务压力探针。不会绑定、读写正式玩家存档。
extends Node

const Service = preload("res://scripts/adventure/research/research_service.gd")
const Roll = preload("res://scripts/adventure/research/enhancement_protocol.gd")
const Snapshot = preload("res://scripts/persistence/profile_snapshot.gd")
const Writer = preload("res://scripts/persistence/profile_writer.gd")
const Meta = preload("res://scripts/persistence/save_commit_meta.gd")
const Rules = preload("res://scripts/adventure/research/research_enhancement_rules.gd")
var state: AdventureState
var stock: AdventureInventoryService
var wallet: GlobalGameState
var service: AdventureResearchService
var context: Dictionary
var fail_write := false
var writes := 0
var rejected := 0
var timings: Array[float] = []

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("research-adversarial-audit"))
	get_tree().create_timer(90.0).timeout.connect(func(): get_tree().quit(1))
	state = AdventureState.new("9".repeat(64))
	state.equipment.profile_uid = "1".repeat(64)
	AdventureQuestService.record_event(state, "stage_cleared", "zombie_island.lawn/normal", "2026-11-07")
	state.quests.records["first_expedition"].status = "claimed"
	stock = AdventureInventoryService.new(state)
	wallet = GlobalGameState.new()
	wallet.adventure_state = state
	wallet.coin_value = 10000000
	context = {"profile_uid": state.equipment.profile_uid, "session_epoch": 1, "commit_id": "2".repeat(64), "next_commit_id": "3".repeat(64)}
	service = Service.new(state, stock, wallet, _persist, func(): return context.duplicate(), func(c): return c == context)
	for i: int in 1000:
		stock.add_card(1 + i % 55, i % 10)
	stock.add_item("growth_agent_lv1", 1000)
	stock.add_item("seedling_pot", 100000)
	var oldest_choice: Dictionary
	var oldest_request: Dictionary
	var rollback_count := 0
	var successes := 0
	var protected_failures := 0
	var ordinary_failures := 0
	for i: int in 360:
		var rank: int = 0 if i % 3 == 0 else 9
		var main: String = stock.add_card(1, rank)
		var fodder: String = stock.add_card(3, maxi(0, rank - 2))
		var choice := {"uid": main, "materials": [fodder], "use_pot": i % 3 == 1, "growth_agent": "growth_agent_lv1" if rank == 0 else ""}
		assert(service.quote("upgrade", choice).ready)
		var request: Dictionary = service.prepare_enhancement(choice).request
		var chance: float = service.quote("upgrade", choice).chance
		var expected: bool = Roll.succeeds(state.integrity.rng_root, context.profile_uid, main, 0, chance)
		var protected: bool = choice.use_pot and not expected
		var before_coins: int = wallet.coin_value
		var before_history: int = state.enhancement_history.size()
		if i % 10 == 0:
			var before: Dictionary = state.save_snapshot()
			fail_write = true
			var failure: Dictionary = service.execute("upgrade", choice, request)
			assert(not failure.ok and failure.retryable)
			assert(state.save_snapshot() == before and wallet.coin_value == before_coins)
			assert(service.prepare_enhancement(choice, request).request == request)
			fail_write = false
			rollback_count += 1
		var start: int = Time.get_ticks_usec()
		var result: Dictionary = service.execute("upgrade", choice, request)
		timings.append((Time.get_ticks_usec() - start) / 1000.0)
		assert(result.ok and result.success == expected and result.protected_failure == protected)
		assert(state.cards[main].enhance_attempt_seq == 1 and state.cards[main].stars == Rules.result_star(rank, expected, choice.use_pot))
		assert(state.cards.has(fodder) == protected)
		assert(wallet.coin_value == before_coins - Rules.COST and state.enhancement_history.size() == before_history + 1)
		var receipt_count: int = mini(i + 1, 64)
		assert(state.integrity.enhancement_receipts.size() == receipt_count)
		var before_replay: int = writes
		var replay: Dictionary = service.execute("upgrade", choice, request)
		assert(replay.ok and replay.success == expected and replay.stars == result.stars)
		assert(writes == before_replay and wallet.coin_value == before_coins - Rules.COST)
		var wrong: Dictionary = request.duplicate()
		wrong.profile_uid = "f".repeat(64)
		assert(not service.execute("upgrade", choice, wrong).ok)
		var duplicate: Dictionary = choice.duplicate(true)
		duplicate.materials.append(fodder)
		assert(not service.execute("upgrade", duplicate, request).ok)
		if i == 0:
			oldest_choice = choice.duplicate(true)
			oldest_request = request.duplicate(true)
		if i >= 64:
			assert(not service.execute("upgrade", oldest_choice, oldest_request).ok)
		if expected:
			successes += 1
		elif protected:
			protected_failures += 1
		else:
			ordinary_failures += 1
		if i % 30 == 0:
			assert(AdventureState.validate_save_snapshot(state.save_snapshot()))
			await get_tree().process_frame
	assert(AdventureState.validate_save_snapshot(state.save_snapshot()))
	timings.sort()
	print("RESEARCH_TX_STRESS_PASS committed=", writes, " rollback=", rollback_count, " replays=360 successes=", successes, " protected=", protected_failures, " failed=", ordinary_failures, " history=", state.enhancement_history.size(), " receipts=", state.integrity.enhancement_receipts.size(), " ms_p50=", timings[timings.size()/2], " ms_p95=", timings[int(timings.size()*0.95)], " ms_max=", timings[-1])
	_disk_bench()
	wallet.free()
	get_tree().quit(0)

func _persist() -> bool:
	if fail_write:
		rejected += 1
		return false
	writes += 1
	context.commit_id = context.next_commit_id
	context.next_commit_id = SaveProfileIdentity.create_uid()
	return true

## 对自建测试文件调用生产快照/Writer.persist，不申请或绕过正式玩家写入会话。
func _disk_bench() -> void:
	var path: String = OS.get_user_data_dir().path_join("isolated_research_bench_%d.json" % Time.get_ticks_usec())
	var head: Dictionary = {"digest": "", "meta": {}}
	var initial: int = state.enhancement_history.size()
	for target: int in [initial, 1000, 5000, 20000]:
		while state.enhancement_history.size() < target:
			state.record_enhancement(1, 4, 3, AdventureState.EnhancementOutcome.FAILURE)
		var times: Array[float] = []
		var captures: Array[float] = []
		var checks: Array[float] = []
		var disk: Array[float] = []
		for i: int in 4:
			var t: int = Time.get_ticks_usec()
			if not head.digest.is_empty():
				assert(SaveFileStore.check_head(path, head.digest) == "OK")
				assert(SaveFileStore.check_head(path, head.digest) == "OK")
			checks.append((Time.get_ticks_usec() - t) / 1000.0)
			var begin: int = Time.get_ticks_usec()
			var data: Dictionary = Snapshot.capture(wallet)
			captures.append((Time.get_ticks_usec() - begin) / 1000.0)
			var meta: Dictionary = Meta.next(head, SaveProfileIdentity.create_uid(), "new" if head.meta.is_empty() else "normal")
			var job := {"uid": state.equipment.profile_uid, "absolute": path, "expected": head.digest, "backup": "", "meta": meta}
			begin = Time.get_ticks_usec()
			var result: Dictionary = Writer.persist(job, data)
			disk.append((Time.get_ticks_usec() - begin) / 1000.0)
			assert(result.status == "OK", str(result))
			head = {"digest": result.digest, "meta": meta}
			times.append((Time.get_ticks_usec() - t) / 1000.0)
		print("RESEARCH_DISK_BENCH history=", target, " cards=", state.cards.size(), " bytes=", FileAccess.get_file_as_bytes(path).size(), " total_ms=", times, " capture_ms=", captures, " head_checks_ms=", checks, " persist_ms=", disk)
	print("RESEARCH_DISK_PASS")
