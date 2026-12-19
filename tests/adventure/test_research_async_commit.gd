## 正式窗口+正式 SaveService 独占车道端到端。只允许隔离工程及隔离 user://。
extends Node

const Lab = preload("res://scripts/adventure/ui/research_window.gd")
const Picker = preload("res://scripts/adventure/ui/research_slot_picker.gd")
var _state: AdventureState
var _inventory: AdventureInventoryService
var _save: SaveService
var _wallet: GlobalGameState
var _window: AdventureResearchWindow
var _coin_events := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("research-async-fixture"))
	get_tree().create_timer(120.0).timeout.connect(func(): get_tree().quit(1))
	_save = Global.save_service
	assert(Global.WriterGate.held())
	_save.stop_autosave()
	var user: String = "fixture_%d" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(user).is_empty())
	assert(Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user())
	assert(_save.is_current_profile_loaded())
	_wallet = Global.global_game_state
	_state = _wallet.adventure_state
	_inventory = Global.adventure_inventory
	_wallet.coin_value = 1000000
	AdventureQuestService.record_event(_state, "stage_cleared", "zombie_island.lawn/normal", "2026-11-07")
	_state.quests.records["first_expedition"].status = "claimed"
	for i: int in 1000:
		_inventory.add_card(1 + i % 55, i % 10)
	for i: int in 5000:
		_state.record_enhancement(1, 4, 3, AdventureState.EnhancementOutcome.FAILURE)
	_inventory.add_item("growth_agent_lv1", 100)
	assert(_save.save_now())
	_check_preference_batch()
	_wallet.coin_value_changed.connect(func(_value): _coin_events += 1)
	_window = Lab.new()
	_window.mode = "upgrade"
	get_tree().root.add_child(_window)
	await _wait_ui()
	var durations: Array[float] = []
	var dispatches: Array[float] = []
	var frame_peaks: Array[float] = []
	var path: String = ProjectSettings.globalize_path(_save._get_save_game_path())
	for i: int in 12:
		var main: String = _inventory.add_card(1, 0)
		var fodder: String = _inventory.add_card(3, 0)
		_select(main, fodder)
		await _wait_ui()
		var before: int = _wallet.coin_value
		var notifications: int = _coin_events
		var history: int = _state.enhancement_history.size()
		var head: String = _save.confirmed_digest()
		var fault_path: String = path + ".bak"
		var preserved: String = fault_path + ".audit-preserved"
		if i == 2:
			assert(FileAccess.file_exists(fault_path))
			assert(DirAccess.rename_absolute(fault_path, preserved) == OK)
			assert(DirAccess.make_dir_absolute(fault_path) == OK)
		var start: int = Time.get_ticks_usec()
		_window.perform_action()
		dispatches.append((Time.get_ticks_usec() - start) / 1000.0)
		assert(_save.exclusive_busy() and _window._busy)
		assert(not _save.is_current_profile_loaded() and not _save.save_now())
		assert(not Global.user_manager.set_current_user(user))
		assert(_wallet.coin_value == before and _state.cards.has(fodder) and _state.cards[main].stars == 0)
		for j: int in 50:
			_window.perform_action()
		var frames := 0
		var last: int = Time.get_ticks_usec()
		var frame_max := 0.0
		while _save.exclusive_busy():
			assert(_wallet.coin_value == before and _state.cards.has(fodder))
			await get_tree().process_frame
			var now: int = Time.get_ticks_usec()
			frame_max = maxf(frame_max, (now - last) / 1000.0)
			last = now
			frames += 1
		assert(frames >= 2 and not _window._busy)
		durations.append((Time.get_ticks_usec() - start) / 1000.0)
		frame_peaks.append(frame_max)
		if i == 2:
			assert(_wallet.coin_value == before and _state.cards.has(fodder) and _state.enhancement_history.size() == history)
			assert(_coin_events == notifications, "failed write published transient coins")
			assert(_save.confirmed_digest() == head and FileAccess.get_sha256(path) == head)
			var pending: Dictionary = _window._pending_enhancement.duplicate()
			assert(not pending.is_empty())
			assert(DirAccess.remove_absolute(fault_path) == OK)
			assert(DirAccess.rename_absolute(preserved, fault_path) == OK)
			await _wait_hold()
			_window.perform_action()
			while _save.exclusive_busy():
				await get_tree().process_frame
			assert(_state.integrity.enhancement_receipts[-1].operation_id == pending.operation_id)
			print("RESEARCH_ASYNC_REAL_IO_FAILURE_PASS")
		assert(_wallet.coin_value == before - 500 and not _state.cards.has(fodder))
		assert(_coin_events == notifications + 1, "successful commit must publish exactly one coin notification")
		assert(_state.cards[main].stars == 1 and _state.cards[main].enhance_attempt_seq == 1)
		assert(_state.enhancement_history.size() == history + 1)
		var saved: Dictionary = SaveFileStore.read(path)
		assert(saved.ok and saved.data.coin_value == _wallet.coin_value and saved.data.adventure.cards[main].stars == 1)
		assert(saved.data.adventure.integrity.enhancement_receipts[-1].commit_id == saved.data.commit_meta.commit_id)
		await _wait_hold()
	# 与已运行的普通后台写入串行：保留提交的普通变更和强化结果。
	var main: String = _inventory.add_card(1, 0)
	var fodder: String = _inventory.add_card(3, 0)
	_select(main, fodder)
	_save.mark_dirty()
	_save._save_after_ms = 0
	var normal_deadline: int = Time.get_ticks_msec() + 5000
	while not _save._save_thread.is_started() and Time.get_ticks_msec() < normal_deadline:
		await get_tree().process_frame
	assert(_save._save_thread.is_started(), "ordinary writer must actually be in flight")
	_window.perform_action()
	assert(_save.exclusive_busy())
	while _save.exclusive_busy():
		await get_tree().process_frame
	assert(_state.cards[main].stars == 1 and not _state.cards.has(fodder))
	print("RESEARCH_ASYNC_SERIAL_WRITER_PASS")
	await _wait_hold()
	# 强制销毁 UI 后，正式存档服务仍必须独立收尾。这里不依赖窗口回调发布资产。
	var last_main: String = _inventory.add_card(1, 0)
	var last_fodder: String = _inventory.add_card(3, 0)
	_select(last_main, last_fodder)
	_window.perform_action()
	assert(_save.exclusive_busy())
	await get_tree().process_frame
	_window.queue_free()
	while _save.exclusive_busy():
		await get_tree().process_frame
	assert(_state.cards[last_main].stars == 1 and not _state.cards.has(last_fodder))
	assert(not is_instance_valid(_window))
	print("RESEARCH_ASYNC_ORPHAN_UI_PASS")
	_check_profile_switch(user)
	print("RESEARCH_ASYNC_FULL_PASS committed=14 duplicate_calls=600 dispatch_ms=", dispatches, " end_to_end_ms=", durations, " frame_max_ms=", frame_peaks)
	get_tree().quit(0)

func _select(main: String, fodder: String) -> void:
	assert(_window.focus_target({"mode": "upgrade", "card_uid": main}))
	_window.focus_slot(Picker.Slot.MATERIAL_CARD, 0)
	_window.choose_entry_key(fodder, "upgrade", Picker.Slot.MATERIAL_CARD, 0)
	_window.focus_slot(Picker.Slot.GROWTH_AGENT, 0)
	_window.choose_entry_key("growth_agent_lv1", "upgrade", Picker.Slot.GROWTH_AGENT, 0)
	assert(_window._preview.ready and _window._preview.chance == 1.0)

func _wait_ui() -> void:
	await get_tree().process_frame
	var deadline: int = Time.get_ticks_msec() + 15000
	while not _window.is_content_ready() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert(_window.is_content_ready())

func _wait_hold() -> void:
	var deadline: int = Time.get_ticks_msec() + 3000
	while _window.ui.action.disabled and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert(not _window.ui.action.disabled)

## 非经济偏好合并写入；显式刷新仍保留原配置合同。
func _check_preference_batch() -> void:
	var config: ConfigService = Global.config_service
	assert(config.save_config() == OK)
	var path: String = config._get_config_path()
	var digest: String = FileAccess.get_sha256(path)
	for index: int in 20:
		config.remember_research_selection("upgrade", {"uid": "PC%06d" % (index + 1)})
	assert(FileAccess.get_sha256(path) == digest)
	config.flush_research_selection()
	var stored := ConfigFile.new()
	assert(stored.load(path) == OK)
	assert(stored.get_value("research", "selections").upgrade.uid == "PC000020")
	config.remember_research_selection("upgrade", {})
	config.flush_research_selection()
	print("RESEARCH_CONFIG_BATCH_PASS updates=20 disk_flush=1")

## 换档前刷新旧路径；旧偏好绝不进入新用户。
func _check_profile_switch(old_user: String) -> void:
	var config: ConfigService = Global.config_service
	var path: String = config._get_config_path()
	config.remember_research_selection("promotion", {"uid": "PC000001"})
	var next: String = old_user + "_next"
	assert(Global.user_manager.add_user(next).is_empty())
	assert(Global.user_manager.set_current_user(next) and Global.reload_session_for_current_user())
	assert(config.get_research_selection("promotion").is_empty())
	var stored := ConfigFile.new()
	assert(stored.load(path) == OK)
	assert(stored.get_value("research", "selections").promotion.uid == "PC000001")
	print("RESEARCH_CONFIG_PROFILE_ISOLATION_PASS")
