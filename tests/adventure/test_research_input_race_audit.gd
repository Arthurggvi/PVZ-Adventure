## 对抗性验证延迟输入绑定、原生按钮双击拦截及档案失效，所有资产为独立内存样本。
extends Node

const Host = preload("res://tests/adventure/research_audit_window_host.gd")
const Service = preload("res://scripts/adventure/research/research_service.gd")
const Picker = preload("res://scripts/adventure/ui/research_slot_picker.gd")
var _context: Dictionary
var _writes := 0
var _state: AdventureState
var _stock: AdventureInventoryService
var _wallet: GlobalGameState

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("research-window-audit"))
	get_tree().create_timer(30.0).timeout.connect(func(): get_tree().quit(1))
	_state = AdventureState.new()
	_state.equipment.profile_uid = "1".repeat(64)
	AdventureQuestService.record_event(_state, "stage_cleared", "zombie_island.lawn/normal", "2026-11-07")
	_state.quests.records["first_expedition"].status = "claimed"
	_stock = AdventureInventoryService.new(_state)
	_wallet = Global.global_game_state
	_wallet.adventure_state = _state
	Global.adventure_inventory = _stock
	_wallet.coin_value = 100000
	_context = {"profile_uid": _state.equipment.profile_uid, "session_epoch": 1, "commit_id": "2".repeat(64), "next_commit_id": "3".repeat(64)}
	var service := Service.new(_state, _stock, _wallet, _persist, func(): return _context.duplicate(), func(c): return c == _context)
	for i: int in 40:
		_stock.add_card(1, 0)
	_stock.add_item("growth_agent_lv1", 10)
	var a: String = _stock.add_card(1, 0)
	var b: String = _stock.add_card(1, 0)
	var window := Host.new()
	window.fixture = service
	window.test_state = _state
	window.mode = "upgrade"
	get_tree().root.add_child(window)
	assert(window.focus_target({"mode": "upgrade", "card_uid": a}))
	window.focus_slot(Picker.Slot.MATERIAL_CARD, 0)
	await _wait(window)
	var grid = window.ui.content.get_node("ResearchCandidateGrid")
	var candidate: Control
	var uid: String
	for key: String in grid._cells:
		var cell: Control = grid._cells[key]
		if key.begins_with("row:") and cell.has_node("Tile") and window.visual_queue._visible(cell):
			candidate = cell
			uid = key.substr(4)
			break
	assert(candidate != null)
	# 真实候选的信号安排延迟提交，随后同一帧重新导航主卡但保留相同耗材槽身份。
	var tile = candidate.get_node("Tile")
	tile.chosen.emit(candidate.get_meta("record"))
	assert(window.focus_target({"mode": "upgrade", "card_uid": b}))
	window.focus_slot(Picker.Slot.MATERIAL_CARD, 0)
	await get_tree().process_frame
	var stale_applied: bool = window._picker.key_for(Picker.Slot.MATERIAL_CARD, 0) == uid
	print("RESEARCH_STALE_CHOICE_REPRO old_main=", a, " new_main=", b, " old_candidate=", uid, " applied_to_new_main=", stale_applied, " actual_slot=", window._picker.key_for(Picker.Slot.MATERIAL_CARD, 0))
	assert(not stale_applied, "old candidate intent reached a new main card")
	assert(window._picker.key_for(Picker.Slot.MAIN_CARD) == b and _writes == 0)
	# 相同上下文但档案已失效，应拒绝选卡和资产提交。
	window.context_valid = false
	window.choose_entry_key(uid, "upgrade", Picker.Slot.MATERIAL_CARD, 0)
	window.perform_action()
	assert(_writes == 0)
	window.context_valid = true
	# 准备有效报价，原生双击事件不能生成新事务。
	window.focus_slot(Picker.Slot.MATERIAL_CARD, 0)
	window.choose_entry_key(uid, "upgrade", Picker.Slot.MATERIAL_CARD, 0)
	window.focus_slot(Picker.Slot.GROWTH_AGENT, 0)
	window.choose_entry_key("growth_agent_lv1", "upgrade", Picker.Slot.GROWTH_AGENT, 0)
	assert(window._preview.ready and window._preview.chance == 1.0)
	await _wait(window)
	var center: Vector2 = window.ui.action.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = center
	move.global_position = center
	get_viewport().push_input(move, true)
	await get_tree().process_frame
	_click(center, true)
	await get_tree().process_frame
	assert(_writes == 0, "native double click created a transaction")
	_click(center, false)
	await get_tree().process_frame
	assert(_writes == 1 and _state.cards[b].stars == 1, "normal native click did not commit")
	print("RESEARCH_NATIVE_DOUBLE_CLICK_PASS writes=", _writes, " history=", _state.enhancement_history.size())
	window.request_close(false)
	await get_tree().create_timer(0.3).timeout
	get_tree().quit(0)

func _persist() -> bool:
	_writes += 1
	_context.commit_id = _context.next_commit_id
	_context.next_commit_id = SaveProfileIdentity.create_uid()
	return true

func _wait(window: Host) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var deadline: int = Time.get_ticks_msec() + 15000
	while not window.is_content_ready() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert(window.is_content_ready())

func _click(position: Vector2, double: bool) -> void:
	var press := InputEventMouseButton.new()
	press.position = position
	press.global_position = position
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.double_click = double
	get_viewport().push_input(press, true)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	release.double_click = false
	get_viewport().push_input(release, true)
