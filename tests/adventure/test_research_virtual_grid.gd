## Read-only presentation stress test, independent of the desktop writer gate.
extends Control

const View = preload("res://scripts/adventure/ui/research_panel_view.gd")
const Builder = preload("res://scripts/adventure/ui/research_panel_skin.gd")
const Picker = preload("res://scripts/adventure/ui/research_slot_picker.gd")
const Face = preload("res://scripts/adventure/ui/research_card_face.gd")
const Scheduler = preload("res://scripts/adventure/ui/research_visual_scheduler.gd")
const Service = preload("res://scripts/adventure/research/research_service.gd")

var visual_queue: Scheduler
var _service: AdventureResearchService
var _picker: Picker
var _mode := "upgrade"
var _panel: Control
var _wallet: GlobalGameState
var _picked: Array = []

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("research-grid-test"))
	get_tree().create_timer(60.0).timeout.connect(func(): get_tree().quit(1))
	var state := AdventureState.new()
	AdventureQuestService.record_event(state, "stage_cleared", "zombie_island.lawn/normal", "2026-11-07")
	state.quests.records["first_expedition"].status = "claimed"
	var inventory := AdventureInventoryService.new(state)
	_wallet = GlobalGameState.new()
	_wallet.adventure_state = state
	_wallet.coin_value = 30000
	_service = Service.new(state, inventory, _wallet, func(): return false)
	for index: int in 1000:
		assert(not inventory.add_card(1 + index % 55, 1 + index % 9).is_empty())
	var count: int = inventory.list_cards().size()
	visual_queue = Scheduler.new()
	add_child(visual_queue)
	var canvas := Control.new()
	canvas.size = Builder.DESIGN
	var factor: float = minf(get_viewport_rect().size.x / canvas.size.x, get_viewport_rect().size.y / canvas.size.y)
	canvas.scale = Vector2.ONE * factor
	add_child(canvas)
	_panel = canvas
	_picker = Picker.new(_mode, {})
	var start := Time.get_ticks_usec()
	_render()
	var query_ms := (Time.get_ticks_usec() - start) / 1000.0
	await _wait()
	var cold_ms := (Time.get_ticks_usec() - start) / 1000.0
	var grid = _panel.get_node("ResearchCandidateGrid")
	assert(grid._rows.size() == count)
	var visible := _check_cells(grid)
	assert(visible >= 20)
	var first_count: int = grid.mounted_count()
	var key: String = ""
	var original: Control
	for k: String in grid._cells.keys():
		if k.begins_with("row:") and grid._cells[k].has_node("Tile"):
			key = k
			original = grid._cells[k]
			break
	assert(not key.is_empty())
	start = Time.get_ticks_usec()
	_render()
	await _wait()
	assert(grid._cells.get(key) == original, "Unchanged candidate must retain its node")
	_mode = "promotion"
	_picker = Picker.new(_mode, {})
	_render()
	await _wait()
	_mode = "upgrade"
	_picker = Picker.new(_mode, {})
	_render()
	await _wait()
	var warm_ms := (Time.get_ticks_usec() - start) / 1000.0
	assert(_panel.get_node("ResearchCandidateGrid") == grid)
	var scrollbar: VScrollBar = grid.get_v_scroll_bar()
	assert(scrollbar.max_value > scrollbar.page * 10.0)
	start = Time.get_ticks_usec()
	grid.scroll_vertical = int(scrollbar.max_value - scrollbar.page)
	await _wait()
	var scroll_ms := (Time.get_ticks_usec() - start) / 1000.0
	assert(_check_cells(grid) >= 20)
	assert(grid.mounted_count() <= 36)
	assert(not grid._cells.has(key), "Offscreen cell must be released")
	var last: String = str(grid._rows[-1].uid)
	assert(grid._cells.has("row:" + last))
	var cell: Control = grid._cells["row:" + last]
	var tile = cell.get_node("Tile")
	tile.chosen.emit(cell.get_meta("record"))
	await get_tree().process_frame
	assert(_picked == [last, "upgrade", Picker.Slot.MAIN_CARD, 0])
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("D:/Dev/PvZ/_review/research_virtual_grid_preview.png")
	assert(_wallet.coin_value == 30000 and inventory.list_cards().size() == count)
	print("RESEARCH_GRID_PASS cards=", count, " first_mounted=", first_count, " end_mounted=", grid.mounted_count(), " visible=", visible, " query_ms=", query_ms, " cold_ms=", cold_ms, " warm_roundtrip_ms=", warm_ms, " scroll_ms=", scroll_ms)
	_wallet.free()
	get_tree().quit(0)

func _render() -> void:
	var primary: Array[Dictionary] = _service.options(_mode)
	_picker.refresh_selection(_mode, _service, primary)
	var preview: Dictionary = _service.quote(_mode, _picker.operation_choice(_mode))
	View.render(self, _panel, _mode, _picker.candidates(_service, primary, preview), preview, _picker, _service.inventory, _wallet.coin_value)

func _wait() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var deadline := Time.get_ticks_msec() + 15000
	while not visual_queue.is_content_ready() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert(visual_queue.is_content_ready(), "visible resources did not finish")

func _check_cells(grid: Control) -> int:
	var visible := 0
	for cell: Control in grid._cells.values():
		if not visual_queue._visible(cell):
			continue
		var record: Dictionary = cell.get_meta("record")
		if record.is_empty():
			continue
		var tile = cell.get_node_or_null("Tile")
		assert(tile != null, "visible tile missing")
		assert(tile.plant_card == null, "battle card instantiated in research grid")
		var found := false
		for child: Node in tile.find_children("*", "Control", true, false):
			if child.get_script() == Face:
				found = true
				assert(child.get_child(0) is TextureRect and child.get_child(0).texture != null)
		assert(found, "static card face missing")
		visible += 1
	return visible

func choose_entry_key(key: String, source_mode: String, source_slot: int, source_index: int) -> void:
	_picked = [key, source_mode, source_slot, source_index]

func focus_slot(_slot: Picker.Slot, _index: int) -> void:
	pass

func clear_slot(_slot: Picker.Slot, _index: int) -> void:
	pass
