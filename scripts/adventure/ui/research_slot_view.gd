## 研究室选择网格与工作槽。统一复用背包格的美术、数量徽标和卡片展示。
extends RefCounted

## 背包格和已有边框素材。
const Tile = preload("res://scripts/adventure/ui/inventory_tile.gd")
## 已装配的植物卡可接入冒险选卡共用的悬停预览。
const PromotionDetails = preload("res://scripts/ui/card/card_slot/card_slot_norm/card_promotion_details.gd")
## 面板文字与高亮边框的共享绘制工具。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 候选网格与其他列表共用滚动区。
const Face = preload("res://scripts/adventure/ui/research_card_face.gd")
## 槽位类型和当前选取状态。
const Picker = preload("res://scripts/adventure/ui/research_slot_picker.gd")
## 生长剂的占位图按当前主卡星级选择对应档位。
const Enhancement = preload("res://scripts/adventure/research/research_enhancement_rules.gd")
## 道具目录中的图标路径，不依赖玩家是否持有该道具。
const ItemArt = preload("res://scripts/adventure/ui/inventory_item_art.gd")
## 复用现有灰显效果，只用于空槽图标。
const PLACEHOLDER_SHADER = preload("res://shaders/adventure/locked_stage.gdshader")
## 强化空道具槽显示的图标；占位图不代表已填入道具。
const EMPTY_ITEM_HINTS := {Picker.Slot.POT: "seedling_pot", Picker.Slot.FERTILIZER: "fertilizer_lv1"}
## 根据研究室面板边界铺设格子，避免预留已删除标题的高度。
const Layout = preload("res://scripts/adventure/ui/research_panel_skin.gd")
## 物品描述和技能顺序与背包的全文一致。
const Data = preload("res://scripts/adventure/ui/inventory_data.gd")
## 合成材料槽和强化工作槽使用同一等比缩放。
const COMPACT_SLOT_SCALE: float = 0.70
## 四列背包格，每列保留间距和滚动条空间。
const COLUMNS: int = 4
## 选择区首屏行数及格间距，更多条目可垂直滚动。
const VISIBLE_ROWS: int = 6
## 相邻背包格之间的设计像素间距。
const GRID_GAP: int = 8
## 展示行的美术依赖沿用窗口准备协议。
const Paths = preload("res://scripts/adventure/ui/research_visual_paths.gd")
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")

## 研究室所有植物预览使用轻量卡面，浮层只接受冻结记录。
static func register_hover(target: Control, record: Dictionary, side: Control = null) -> void:
	if Global.mobile.enabled:
		watch_details(target, record)
	else:
		PromotionDetails.set_hover_record(target, record, side)

## 让 [param target] 按住后可查阅 [param record] 的效果，拖动仍交给原滚动容器。
static func watch_details(target: Control, record: Dictionary) -> void:
	Global.mobile.reading.watch(target, func() -> void:
		Global.mobile.reading.show_text(target, str(record.get("title", "")), Data.long_description(record)))

## 在工作面板中按 [param columns] 列、[param rows] 行划分空间，返回 [param index] 的槽位区域。
## [param scale_factor] 按原格中心等比缩放槽位区域，1 表示原始大小。
static func work_cell(columns: int, rows: int, index: int, scale_factor: float = 1.0) -> Rect2:
	var area: Rect2 = Layout.WORK_REGION.grow(-24.0) # 留出羊皮纸面板边框。
	var gap: float = 18.0 # 槽位之间的设计间距。
	var cell := (area.size - Vector2(columns - 1, rows - 1) * gap) / Vector2(columns, rows) # 均分可用尺寸。
	var address := Vector2(index % columns, floori(float(index) / columns)) # 按行从左到右排列。
	var position: Vector2 = area.position + address * (cell + Vector2.ONE * gap) # 未缩放的槽位左上角。
	var dimensions: Vector2 = cell * scale_factor # 保持原格的宽高比。
	return Rect2(position + (cell - dimensions) * 0.5, dimensions)

## 在 [param bounds] 绘制 [param picker] 的 [param slot]、[param index]，从 [param inventory] 读取内容。
## [param mode] 决定可用性，点击和清空交给 [param owner]，控件挂到 [param parent]。
## [param required_quantity] 大于零时，工作槽数量代表本次所需数量。
static func work(owner: Control, parent: Control, mode: String, picker: Picker,
		inventory: AdventureInventoryService, slot: Picker.Slot, bounds: Rect2, index: int = 0,
		required_quantity: int = 0) -> void:
	var record: Dictionary = picker.slot_row(inventory, slot, index)
	if required_quantity > 0 and not record.is_empty():
		record["qty"] = required_quantity
	var disabled: bool = inventory == null or not picker.can_focus(mode, slot, index)
	var active: bool = picker.active_slot == slot and picker.active_index == index and not disabled
	var hint_uri: String = _hint_uri(inventory, picker, slot) if record.is_empty() else ""
	var key := "Slot_%d_%d" % [slot, index]
	var signature: Array = [mode, record, disabled, active, hint_uri, required_quantity, bounds]
	var previous: Node = parent.get_node_or_null(key)
	if previous != null:
		if previous.get_meta("signature") == signature:
			return
		owner.visual_queue.cancel_subtree(previous)
		parent.remove_child(previous)
		previous.queue_free()
	var button := TextureButton.new()
	button.name = key
	button.set_meta("signature", signature)
	button.ignore_texture_size = true
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = disabled
	button.mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
	parent.add_child(button)
	button.position = bounds.position
	button.size = bounds.size
	var plants: bool = Picker.is_plant_slot(slot)
	var paths := PackedStringArray()
	Paths.rows(paths, [record])
	ResourcePaths.append(paths, hint_uri)
	owner.visual_queue.enqueue(button, paths, _draw_work.bind(button, record, bounds.size, plants, active, hint_uri, required_quantity))

	button.pressed.connect(Callable(owner, "focus_slot").bind(slot, index))
	button.tooltip_text = Picker.slot_title(slot, index)
	if record.get("kind") == "plant":
		# 真实卡面就绪后由绘制回调绑定浮层，避免悬停触发同步冷加载。
		pass
	elif not record.is_empty():
		button.tooltip_text += "\n" + str(record.get("title", ""))
	if required_quantity > 0:
		button.tooltip_text += Global.localization.revision_text("ui.adventure.ui.research_slot_view.work", "\n本次需要 %d 个") % required_quantity
	if not button.disabled:
		button.tooltip_text += Global.localization.revision_text("ui.adventure.ui.research_slot_view.work", "\n点击选择") if record.is_empty() else Global.localization.revision_text("ui.adventure.ui.research_slot_view.work", "\n点击替换")
	if not button.disabled and not record.is_empty() and slot != Picker.Slot.MAIN_CARD:
		var clear: Callable = Callable(owner, "clear_slot").bind(slot, index) # 触摸与鼠标共用既有清空及保存流程。
		if Global.mobile.enabled:
			var clear_size := Vector2(72, 68) # 设计坐标中的触摸区域，靠右上避开数量角标。
			var clear_button: Button = Art.action_button(button, "×", "buttons/action_neutral",
				Vector2(bounds.size.x - clear_size.x, 0), clear_size, clear)
			clear_button.name = "ClearSlot"
			clear_button.z_index = 2
			clear_button.focus_mode = Control.FOCUS_NONE
			clear_button.add_theme_font_size_override("font_size", 38)
			clear_button.tooltip_text = Global.localization.revision_text("ui.adventure.ui.research_slot_view.work", "清空槽位")
		else:
			button.tooltip_text += Global.localization.revision_text("ui.adventure.ui.research_slot_view.work", "，右键清空")
		button.gui_input.connect(_clear_on_right_click.bind(button, clear))

## 占位资源依据实际星级，不参与资产选择或报价。
static func _hint_uri(inventory: AdventureInventoryService, picker: Picker, slot: Picker.Slot) -> String:
	var hint_item: String = EMPTY_ITEM_HINTS.get(slot, "")
	if slot == Picker.Slot.GROWTH_AGENT and inventory != null:
		var main_record: Dictionary = inventory.get_card(picker.key_for(Picker.Slot.MAIN_CARD))
		var star: int = int(main_record.get("stars", -1))
		if star >= 0 and star < Enhancement.GROWTH_AGENTS.size():
			hint_item = Enhancement.GROWTH_AGENTS[star]
	return ItemArt.promotion_tier_uri(1) if slot == Picker.Slot.PROMOTION_BOOK else ItemArt.icon_uri(hint_item)

## 只在该按钮的实际资源就绪时创建表现；旧按钮离树会取消任务。
static func _draw_work(button: Control, record: Dictionary, dimensions: Vector2, plants: bool,
		active: bool, hint_uri: String, required_quantity: int) -> void:
	var tile: Tile = make_tile(button, record, Rect2(Vector2.ZERO, dimensions), plants, active)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if record.get("kind") == "plant":
		register_hover(button, record)
	elif Global.mobile.enabled and not record.is_empty():
		watch_details(button, record)
	if not record.is_empty():
		return
	if not hint_uri.is_empty():
		var hint: TextureRect = Art.image(tile, hint_uri, Tile.ICON_POSITION, Tile.ICON_SIZE)
		var gray := ShaderMaterial.new()
		gray.shader = PLACEHOLDER_SHADER
		hint.material = gray
		hint.self_modulate.a = 0.56
	if active:
		Art.image(button, "slots/%s_slot_selected_frame.png" % ("plant" if plants else "item"), tile.position, tile.size * tile.scale)
	if required_quantity > 0:
		Art.count_badge(tile, "×%d" % required_quantity, tile.size - Vector2(4, 5))

## [param event] 为工作槽输入，右键按下时由 [param button] 消费并调用 [param clear]。
static func _clear_on_right_click(event: InputEvent, button: Control, clear: Callable) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		button.accept_event()
		clear.call()

## 在 [param parent] 中创建 [param record] 的背包格，等比适配 [param bounds]。
## [param plants] 决定空格样式，[param active] 决定选中边框。
static func make_tile(parent: Control, record: Dictionary, bounds: Rect2, plants: bool, active: bool) -> Tile:
	var tile: Tile = Tile.new() # 研究室选择格按固定顺序展示。
	parent.add_child(tile)
	tile.setup(record, -1, false, plants, active, Face.mount)
	var factor: float = minf(bounds.size.x / tile.size.x, bounds.size.y / tile.size.y) # 卡片、卷轴和道具统一等比缩放。
	tile.scale = Vector2.ONE * factor
	tile.position = bounds.position + (bounds.size - tile.size * factor) * 0.5
	return tile
