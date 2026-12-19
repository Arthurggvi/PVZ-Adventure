## High-frequency real-window interaction with synthetic inventory/commit callback.
extends Node

const Host = preload("res://tests/adventure/research_audit_window_host.gd")
const Service = preload("res://scripts/adventure/research/research_service.gd")
const Picker = preload("res://scripts/adventure/ui/research_slot_picker.gd")
const Scheduler = preload("res://scripts/adventure/ui/research_visual_scheduler.gd")
const Rules = preload("res://scripts/adventure/research/research_enhancement_rules.gd")
var _context: Dictionary
var _writes := 0
var _fail_write := false
var _failures := 0
var _state: AdventureState
var _stock: AdventureInventoryService
var _wallet: GlobalGameState
var _service: AdventureResearchService

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("research-window-audit"))
	get_tree().create_timer(90.0).timeout.connect(func(): get_tree().quit(1))
	_state = AdventureState.new()
	_state.equipment.profile_uid = "1".repeat(64)
	AdventureQuestService.record_event(_state, "stage_cleared", "zombie_island.lawn/normal", "2026-11-07")
	_state.quests.records["first_expedition"].status = "claimed"
	_stock = AdventureInventoryService.new(_state)
	_wallet = Global.global_game_state
	_wallet.adventure_state = _state
	Global.adventure_inventory = _stock
	_wallet.coin_value = 1000000
	_context = {"profile_uid": _state.equipment.profile_uid, "session_epoch": 1, "commit_id": "2".repeat(64), "next_commit_id": "3".repeat(64)}
	_service = Service.new(_state, _stock, _wallet, _persist, func(): return _context.duplicate(), func(c): return c == _context)
	for i: int in 1000:
		_stock.add_card(1 + i % 55, i % 10)
	_stock.add_item("growth_agent_lv1", 200)
	_stock.add_item("seedling_pot", 500)
	var window: Host = _open()
	await _wait(window)
	var samples: Array[float] = []
	var render_counts: Array[int] = []
	for i: int in 12:
		var main: String = _stock.add_card(1, 0)
		var fodder: String = _stock.add_card(3, 0)
		assert(window.focus_target({"mode": "upgrade", "card_uid": main}))
		window.focus_slot(Picker.Slot.MATERIAL_CARD, 0)
		window.choose_entry_key(fodder, "upgrade", Picker.Slot.MATERIAL_CARD, 0)
		window.focus_slot(Picker.Slot.GROWTH_AGENT, 0)
		window.choose_entry_key("growth_agent_lv1", "upgrade", Picker.Slot.GROWTH_AGENT, 0)
		assert(window._preview.ready and window._preview.chance == 1.0)
		await _wait(window)
		var before_renders: int = window.render_calls
		var before_writes: int = _writes
		var coins: int = _wallet.coin_value
		if i == 0:
			_fail_write = true
			for j: int in 20:
				window.perform_action()
			assert(_failures == 1 and _writes == before_writes)
			assert(_wallet.coin_value == coins and _state.cards.has(fodder))
			_fail_write = false
			var retry_deadline: int = Time.get_ticks_msec() + 3000
			while window.ui.action.disabled and Time.get_ticks_msec() < retry_deadline:
				await get_tree().process_frame
			assert(not window.ui.action.disabled)
		var start: int = Time.get_ticks_usec()
		window.perform_action()
		samples.append((Time.get_ticks_usec() - start) / 1000.0)
		for j: int in 50:
			window.perform_action()
		assert(_writes == before_writes + 1 and _wallet.coin_value == coins - Rules.COST)
		assert(_state.cards[main].stars == 1 and not _state.cards.has(fodder))
		assert(_state.cards[main].enhance_attempt_seq == 1)
		await get_tree().create_timer(0.60, true, false, true).timeout
		if window.ui.action.disabled:
			print("RESEARCH_RELEASE_DIAG now=", Time.get_ticks_msec(), " deadline=", window._upgrade_ready_at, " mode=", window.mode, " busy=", window._busy, " context=", window._is_current_profile())
		var release_deadline: int = Time.get_ticks_msec() + 2000
		while window.ui.action.disabled and Time.get_ticks_msec() < release_deadline:
			await get_tree().process_frame
		assert(not window.ui.action.disabled, "button remains locked after wall-clock deadline")
		render_counts.append(window.render_calls - before_renders)
	print("RESEARCH_WINDOW_SPAM_PASS committed=", _writes, " duplicate_calls=600", " failed_calls=", _failures, " renders_per_round=", render_counts, " commit_ui_ms=", samples)
	# Same frame rapid tab/slot/scroll changes. Verify only final state's cells draw.
	var grid = window.ui.content.get_node("ResearchCandidateGrid")
	var peak_jobs := 0
	var peak_cells := 0
	var peak_nodes := 0
	for i: int in 60:
		for j: int in 8:
			window.choose_mode("promotion" if j % 2 == 0 else "upgrade")
			window.focus_slot(Picker.Slot.MAIN_CARD, 0)
			grid.scroll_vertical = int(grid.get_v_scroll_bar().max_value * (0.85 if j % 2 == 0 else 0.1))
		peak_jobs = maxi(peak_jobs, window.visual_queue._jobs.size())
		assert(window.visual_queue._jobs.size() <= 48, "stale visual tasks accumulated")
		peak_cells = maxi(peak_cells, grid.mounted_count())
		peak_nodes = maxi(peak_nodes, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		await get_tree().process_frame
	await _wait(window)
	assert(grid.mounted_count() <= 36)
	print("RESEARCH_UI_CHURN_PASS switches=480 peak_jobs=", peak_jobs, " peak_cells=", peak_cells, " peak_global_nodes=", peak_nodes, " final_jobs=", window.visual_queue._jobs.size())
	# Open/close windows during pending load/transition; no deferred task may outlive its host.
	window.request_close(false)
	await get_tree().create_timer(0.23).timeout
	assert(not is_instance_valid(window))
	var baseline: int = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for i: int in 20:
		var current: Host = _open()
		current.choose_mode("promotion")
		current.choose_mode("upgrade")
		current.request_close(false)
		await get_tree().create_timer(0.20).timeout
		assert(not is_instance_valid(current))
	await get_tree().process_frame
	print("RESEARCH_CLOSE_CHURN_PASS cycles=20 nodes_before=", baseline, " nodes_after=", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	await _failed_resource()
	get_tree().quit(0)

func _open() -> Host:
	var window := Host.new()
	window.fixture = _service
	window.test_state = _state
	window.mode = "upgrade"
	get_tree().root.add_child(window)
	return window

func _wait(window: Host) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var deadline: int = Time.get_ticks_msec() + 15000
	while not window.is_content_ready() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert(window.is_content_ready())

func _persist() -> bool:
	if _fail_write:
		_failures += 1
		return false
	_writes += 1
	_context.commit_id = _context.next_commit_id
	_context.next_commit_id = SaveProfileIdentity.create_uid()
	return true

func _failed_resource() -> void:
	var queue := Scheduler.new()
	add_child(queue)
	var target := Control.new()
	target.size = Vector2(60, 60)
	add_child(target)
	var other := Control.new()
	other.size = Vector2(60, 60)
	add_child(other)
	var statuses: Array[String] = []
	queue.enqueue(target, PackedStringArray(["res://not_a_real_research_resource.png"]), func(): statuses.append("bad_draw"), func(): statuses.append("failed"))
	queue.enqueue(other, PackedStringArray(["res://assets/adventure/ui/research_cards/rank_4.png"]), func(): statuses.append("good_draw"))
	var deadline := Time.get_ticks_msec() + 15000
	while not queue.is_content_ready() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert("failed" in statuses and "good_draw" in statuses and not "bad_draw" in statuses, str(statuses))
	print("RESEARCH_RESOURCE_FAILURE_PASS statuses=", statuses)
