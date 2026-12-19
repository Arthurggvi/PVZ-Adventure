## 原生滚动区域只驻留视口内的候选格及前后各一行。排序、选卡和记录仍以稳定 UID/ID 为准。
extends "res://scripts/ui/content_scroll.gd"

const Slots = preload("res://scripts/adventure/ui/research_slot_view.gd")
const Layout = preload("res://scripts/adventure/ui/research_panel_skin.gd")
const Picker = preload("res://scripts/adventure/ui/research_slot_picker.gd")
const Paths = preload("res://scripts/adventure/ui/research_visual_paths.gd")
const Tile = preload("res://scripts/adventure/ui/inventory_tile.gd")
const Data = preload("res://scripts/adventure/ui/inventory_data.gd")
## 同一实例的排版、滚动位置和回收范围共用列数。
var _columns := 4
## 移动端每屏减少格数，让实际卡片宽度和可点击范围一起增大。
var _visible_rows := 6
const GAP := 8

var _host: Control
var _surface: Control
var _rows: Array[Dictionary] = []
var _cells: Dictionary[String, Control] = {}
var _cell_size: Vector2
var _mode := ""
var _slot: Picker.Slot
var _slot_index := 0
var _plants := false
var _selected := ""
var _scroll_key := ""
var _positions: Dictionary[String, int] = {}
var _sync_queued := false
## 每次候选上下文发布都推进版本；离开场景的延迟点击不能回流。
var _generation := 0

func _ready() -> void:
	name = "ResearchCandidateGrid"
	if Global.mobile.enabled:
		_columns = 3
		_visible_rows = 4
	var bounds: Rect2 = Layout.SELECTION_REGION.grow(-18.0)
	position = bounds.position
	size = bounds.size
	scroll_deadzone = 12
	var gutter: float = get_v_scroll_bar().get_combined_minimum_size().x
	_cell_size = Vector2(floorf((bounds.size.x - gutter - (_columns - 1) * GAP) / _columns),
		floorf((bounds.size.y - (_visible_rows - 1) * GAP) / _visible_rows))
	_surface = Control.new()
	_surface.name = "VirtualSurface"
	_surface.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_surface)
	get_v_scroll_bar().value_changed.connect(_on_scroll)
	sort_children.connect(_queue_sync)

## 原有可见 UID 尽量保留节点；只有真正换数据的格子才重新装配。
func configure(host: Control, mode: String, records: Array[Dictionary], picker: Picker) -> void:
	_generation += 1
	_host = host
	_mode = mode
	_slot = picker.active_slot
	_slot_index = picker.active_index
	_plants = Picker.is_plant_slot(_slot)
	_selected = picker.key_for(_slot, _slot_index)
	_rows = records
	var key: String = mode + (":plants" if _plants else ":%d" % _slot)
	var changed: bool = key != _scroll_key
	if changed and not _scroll_key.is_empty():
		_positions[_scroll_key] = scroll_vertical
	_scroll_key = key
	var count: int = maxi(_rows.size(), _columns * _visible_rows) # 库存不足一屏时也需补齐占位格。
	var rows: int = ceili(float(count) / _columns) # 最后一行不满时仍保留完整单元高度。
	_surface.custom_minimum_size = Vector2(_cell_size.x * _columns + (_columns - 1) * GAP,
		_cell_size.y * rows + (rows - 1) * GAP)
	if changed:
		set_deferred("scroll_vertical", _positions.get(key, 0))
	_sync_visible()

func _on_scroll(_value: float) -> void:
	_queue_sync()

func _queue_sync() -> void:
	if _sync_queued:
		return
	_sync_queued = true
	call_deferred("_sync_visible")

func _key(record: Dictionary, index: int) -> String:
	return "empty:%d" % index if record.is_empty() else "row:" + str(record.get("uid", record.get("id", "")))

## 仅枚举可见范围；库存 1000 张与库存 24 张的节点数量同阶。
func _sync_visible() -> void:
	_sync_queued = false
	if not is_instance_valid(_host) or not is_instance_valid(_surface):
		return
	var stride: float = _cell_size.y + GAP
	var count: int = maxi(_rows.size(), _columns * _visible_rows) # 与画布使用同一格数，末屏不越界。
	var first: int = maxi(0, floori(scroll_vertical / stride) - 1) * _columns # 顶部预留一行，防止滑动中出现空档。
	var last: int = mini(count, (ceili((scroll_vertical + size.y) / stride) + 1) * _columns) # 底端同样多留一行，索引右端不包含在内。
	var keep: Dictionary[String, bool] = {}
	for index: int in range(first, last):
		var record: Dictionary = _rows[index] if index < _rows.size() else {}
		var key: String = _key(record, index)
		keep[key] = true
		var cell: Control = _cells.get(key)
		if is_instance_valid(cell) and (cell.get_meta("record") != record or cell.get_meta("plants") != _plants):
			_drop(key)
			cell = null
		if cell == null:
			cell = _create_cell(record, key)
			_cells[key] = cell
		cell.position = Vector2(index % _columns * (_cell_size.x + GAP), floori(float(index) / _columns) * stride)
		var tile: Tile = cell.get_node_or_null("Tile") as Tile
		if tile != null:
			tile.set_active(not record.is_empty() and key == "row:" + _selected)
	for key: String in _cells.keys():
		if not keep.has(key):
			_drop(key)
	get_viewport().update_mouse_cursor_state()

func _create_cell(record: Dictionary, key: String) -> Control:
	var cell := Control.new()
	cell.size = _cell_size
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.set_meta("record", record)
	cell.set_meta("plants", _plants)
	_surface.add_child(cell)
	if record.is_empty():
		var tile: Tile = Slots.make_tile(cell, record, Rect2(Vector2.ZERO, _cell_size), _plants, false)
		tile.name = "Tile"
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		var paths := PackedStringArray()
		Paths.rows(paths, [record])
		_host.visual_queue.enqueue(cell, paths, _draw_cell.bind(cell, key, record), Callable(), true)
	return cell

func _draw_cell(cell: Control, key: String, record: Dictionary) -> void:
	if not is_instance_valid(cell) or _cells.get(key) != cell:
		return
	var display: Dictionary = Data.plant_row(record) if _plants else record
	var tile: Tile = Slots.make_tile(cell, display, Rect2(Vector2.ZERO, _cell_size), _plants, key == "row:" + _selected)
	tile.name = "Tile"
	if Global.mobile.enabled:
		Slots.watch_details(tile if not DisplayServer.is_touchscreen_available() else cell, display)
	elif _plants:
		Slots.register_hover(cell, display, self)
	else:
		tile.tooltip_text = str(display.get("title", ""))
	tile.enable_scrollable_selection(cell)
	tile.chosen.connect(_on_chosen.bind(cell, key))

## 触摸释放后立即冻结槽位上下文；延迟提交不能误选滚动或换页后的同一行。
func _on_chosen(_record: Dictionary, cell: Control, key: String) -> void:
	if _cells.get(key) == cell:
		_dispatch_choice.call_deferred(key, cell.get_instance_id(), _generation)

## 冻结的是候选世代与具体控件，而不是可被重新解释的槽位索引。
func _dispatch_choice(key: String, cell_id: int, generation: int) -> void:
	if generation != _generation or not is_inside_tree() or is_queued_for_deletion():
		return
	var cell: Control = _cells.get(key)
	if not is_instance_valid(cell) or cell.get_instance_id() != cell_id or not is_instance_valid(_host):
		return
	_host.choose_entry_key(key.substr(4), _mode, _slot, _slot_index)

func _drop(key: String) -> void:
	var cell: Control = _cells[key]
	_cells.erase(key)
	_host.visual_queue.cancel_target(cell)
	_surface.remove_child(cell)
	cell.queue_free()

func mounted_count() -> int:
	return _cells.size()
