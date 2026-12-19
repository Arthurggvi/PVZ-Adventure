## 任务簿的一阶书架。浏览技能只改变预览，确认后把书目交回任务簿。
extends Window

## [param book_id] 为本次确认的唯一书目。
signal book_selected(book_id: String)

## 复用任务簿和背包的木框、纸面、格框及按钮。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 使用背包和图书馆的一阶书皮与植物头像。
const BookArt = preload("res://scripts/adventure/ui/promotion_book_visual.gd")
## 解析没有指定植物时使用的一阶书皮。
const ItemArt = preload("res://scripts/adventure/ui/inventory_item_art.gd")
## 植物名称与背包一致。
const Names = preload("res://scripts/adventure/ui/inventory_data.gd")
## 用同一原生滚动区处理书架和较长的技能说明。
const ContentScroll = preload("res://scripts/ui/content_scroll.gd")
## 按可见范围准备书卡，避免打开时同时装配所有植物头像。
const VisualQueue = preload("res://scripts/adventure/ui/prepared_visual_queue.gd")
## 从物品和卡牌目录获取每本书的美术依赖。
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")

## 书架按该设计尺寸等比缩放，单位为设计像素。
const DESIGN := Vector2i(1000, 612)
## 四列书卡各自的尺寸，单位为设计像素。
const TILE_SIZE := Vector2(128, 142)
## 大封面在书架窗口内的位置和尺寸，单位为设计像素。
const PREVIEW_COVER := Rect2(719, 107, 174, 174)

## 本次窗口拥有的书卡装配队列，关闭时随窗口销毁。
var _visuals: VisualQueue
## 羊皮纸预览中的大封面，切换书目时换掉其装配任务。
var _cover: TextureRect
## 仅显示当前书名，尚未选择时是一行简短提示。
var _book_name: Label
## 当前书目的适用植物，未选书时留空。
var _plant_name: Label
## 当前书目的完整技能摘要，未选书时留空。
var _description: Label
## 技能摘要的滚动区，切换书目时从开头显示。
var _description_scroll: ContentScroll
## 有玩家主动选择或上次确认记录时才启用。
var _confirm_button: Button
## 当前选择对应的书卡，用来在书卡和确认按钮间切换键盘焦点。
var _selected_tile: Button
## 当前选择的书目 ID，空串表示尚未选择。
var _selected := ""

## 在 [param host] 上方显示 [param books]；仅在 [param book_id] 仍可选时恢复上次结果。
func present(host: Control, books: Array[Dictionary], book_id: String) -> void:
	hide()
	title = "一阶转职书"
	borderless = true
	transparent_bg = true
	unresizable = true
	transient = true
	exclusive = true
	host.add_child(self)
	close_requested.connect(_close)
	_visuals = VisualQueue.new()
	add_child(_visuals)

	var page := Control.new() # 使用统一设计坐标放置木框和两张纸页。
	page.size = Vector2(DESIGN)
	add_child(page)
	Art.panel(page, "panels/wood_ninepatch.png", Vector2.ZERO, page.size, 35)
	Art.panel(page, "panels/outer_frame_ninepatch.png", Vector2.ZERO, page.size, 42)
	Art.image(page, ItemArt.promotion_tier_uri(1), Vector2(36, 18), Vector2(62, 62))
	Art.label(page, title, Vector2(107, 21), Vector2(500, 55), 34, Color("ffe8b0"))
	var close: TextureButton = Art.button(page, "controls/close", Vector2(904, 22), Vector2(56, 56), _close) # 右上角关闭和 Esc 共用退出逻辑。
	close.focus_mode = Control.FOCUS_ALL
	close.texture_focused = close.texture_hover
	close.accessibility_name = Global.localization.revision_text("ui.adventure.ui.quest_choice_dialog.present", "关闭")

	var initial_focus: Control = close # 没有书时从关闭按钮开始，正常打开时由书架决定。
	if books.is_empty():
		Art.panel(page, "panels/parchment_ninepatch.png", Vector2(30, 87), Vector2(940, 493), 26)
		_make_cover(page, Rect2(407, 139, 186, 186))
		var empty: Label = Art.label(page, Global.localization.revision_text("ui.adventure.ui.quest_choice_dialog.present", "暂无可选书"), Vector2(160, 340), Vector2(680, 44), 29) # 当前候选为空，不消耗领奖资格。
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var hint := Art.label(page, Global.localization.revision_text("ui.adventure.ui.quest_choice_dialog.present", "获得拥有一阶转职路线的植物卡后，再来领取奖励。"), Vector2(110, 392), Vector2(780, 76), 24) # 给出恢复选择资格的实际条件。
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		Art.action_button(page, Global.localization.revision_text("ui.adventure.ui.quest_choice_dialog.present", "返回"), "buttons/action_neutral", Vector2(390, 490), Vector2(220, 56), _close)
	else:
		_build_preview(page)
		initial_focus = _build_shelf(page, books, book_id)

	size_changed.connect(_fit_page.bind(page))
	popup_centered(_window_size())
	_fit_page(page)
	host.get_viewport().size_changed.connect(_refit)
	initial_focus.grab_focus.call_deferred()

## 在 [param page] 右侧设置完整预览；确认按钮在选中之前保持禁用。
func _build_preview(page: Control) -> void:
	Art.panel(page, "panels/parchment_ninepatch.png", Vector2(642, 87), Vector2(328, 493), 26)
	_cover = _make_cover(page, PREVIEW_COVER)
	_book_name = Art.label(page, Global.localization.revision_text("ui.adventure.ui.quest_choice_dialog._build_preview", "选一本"), Vector2(660, 282), Vector2(292, 44), 29)
	_book_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_plant_name = Art.label(page, "", Vector2(660, 328), Vector2(292, 30), 22, Color("50623a"))
	_plant_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var rule := ColorRect.new() # 细线分开书名与技能正文。
	rule.color = Color("99764a80")
	rule.position = Vector2(673, 364)
	rule.size = Vector2(266, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(rule)

	_description_scroll = ContentScroll.new()
	_description_scroll.position = Vector2(673, 376)
	_description_scroll.size = Vector2(275, 113)
	page.add_child(_description_scroll)
	_description = Label.new()
	_description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.add_theme_font_size_override("font_size", 21)
	_description.add_theme_color_override("font_color", Color("50361f"))
	_description.add_theme_constant_override("line_spacing", 4)
	_description_scroll.add_child(_description)

	_confirm_button = Art.action_button(page, "确认", "buttons/action_confirm", Vector2(696, 506), Vector2(220, 54), _confirm)
	_confirm_button.disabled = true

## 在 [param page] 左侧列出 [param books]，返回 [param book_id] 对应的卡片或第一张卡片。
func _build_shelf(page: Control, books: Array[Dictionary], book_id: String) -> Button:
	Art.panel(page, "panels/parchment_ninepatch.png", Vector2(30, 87), Vector2(596, 493), 26)
	var scroll := ContentScroll.new() # 保留原目录的触摸惯性与滚轮，并跟随键盘焦点。
	scroll.position = Vector2(50, 109)
	scroll.size = Vector2(558, 450)
	scroll.follow_focus = true
	page.add_child(scroll)
	var grid := GridContainer.new() # 保留服务提供的排序。
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 11)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)

	var selected_style: StyleBoxTexture = Art.texture_style("slots/item_slot_selected.png", 18) # 点击后的金边和普通悬停区分。
	var styles: Dictionary[StringName, StyleBoxTexture] = { # 所有书卡共用同一组格框实例。
		&"normal": Art.texture_style("slots/item_slot_normal.png", 18),
		&"hover": Art.texture_style("slots/item_slot_hover.png", 18),
		&"pressed": selected_style,
		&"hover_pressed": selected_style,
		&"focus": Art.texture_style("slots/item_slot_hover_frame.png", 18),
	}
	var group := ButtonGroup.new() # 选择在书卡间互斥，再点同一本书时保持选中。
	var initial: Button # 有确认记录时把键盘和滚动位置一起恢复到该书。
	for book: Dictionary in books: # 每张卡只显示技能名，物种通过封面图案识别。
		var tile := Button.new() # 原生按钮负责轻触、键盘和互斥选中状态。
		tile.custom_minimum_size = TILE_SIZE
		tile.toggle_mode = true
		tile.button_group = group
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tile.mouse_filter = Control.MOUSE_FILTER_PASS
		tile.tooltip_text = "%s · %s" % [Names.plant_name(int(book.plant_type)), book.name]
		tile.accessibility_name = tile.tooltip_text
		for state: StringName in styles: # 样式按原生按钮状态映射。
			tile.add_theme_stylebox_override(state, styles[state])
		grid.add_child(tile)
		_make_cover(tile, Rect2(15, 7, 98, 98), str(book.id))
		var caption: Label = Art.label(tile, str(book.name), Vector2(7, 103), Vector2(114, 33), 21) # 文字覆盖槽位下方并让轻触交给卡片。
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tile.pressed.connect(_preview.bind(book, tile))
		if initial == null:
			initial = tile
		if book.id == book_id:
			tile.set_pressed_no_signal(true)
			_preview(book, tile)
			initial = tile
	return initial

## 在 [param parent] 的 [param bounds] 先放通用书皮，可见后再换成 [param book_id] 的实际书封。
func _make_cover(parent: Node, bounds: Rect2, book_id: String = "") -> TextureRect:
	var cover: TextureRect = Art.image(parent, ItemArt.promotion_tier_uri(1), bounds.position, bounds.size) # 资源等待期间也有书皮可见。
	if not book_id.is_empty():
		var paths := PackedStringArray() # 只准备对应书皮、底图和植物卡面。
		ResourcePaths.inventory_rows(paths, [{"id": book_id, "category": "promotion_book"}])
		_visuals.enqueue(cover, paths, _draw_cover.bind(cover, book_id), cover.show)
	return cover

## 将 [param cover] 中的通用书皮换成 [param book_id] 的实际封面，缺少素材时保留通用书皮。
func _draw_cover(cover: TextureRect, book_id: String) -> void:
	if BookArt.draw(cover, book_id, Rect2(Vector2.ZERO, cover.size)):
		cover.texture = null

## 更新 [param book] 的右侧预览，并让键盘从 [param tile] 直接跳到确认。
func _preview(book: Dictionary, tile: Button) -> void:
	if _selected == book.id:
		return
	if _selected_tile != null:
		_selected_tile.focus_next = NodePath()
	_selected_tile = tile
	_selected = str(book.id)
	_confirm_button.disabled = false
	tile.focus_next = tile.get_path_to(_confirm_button)
	_confirm_button.focus_previous = _confirm_button.get_path_to(tile)
	_cover.hide()
	_cover.queue_free()
	_cover = _make_cover(_book_name.get_parent(), PREVIEW_COVER, _selected)
	_book_name.text = str(book.name)
	_plant_name.text = Names.plant_name(int(book.plant_type))
	_description.text = str(book.description)
	_description_scroll.scroll_vertical = 0

## 根据宿主视口计算居中所需的窗口尺寸，长宽比与纸页一致。
func _window_size() -> Vector2i:
	var available: Vector2 = get_parent().get_viewport().get_visible_rect().size * 0.88 # 给后方任务簿留出窗口边缘。
	var factor: float = minf(available.x / DESIGN.x, available.y / DESIGN.y) # 窄屏按宽度缩放，宽屏按高度缩放。
	return Vector2i(Vector2(DESIGN) * factor).max(Vector2i.ONE)

## 按当前窗口尺寸缩放 [param page]，同时适配嵌入窗口和独立窗口。
func _fit_page(page: Control) -> void:
	var factor: float = minf(float(size.x) / DESIGN.x, float(size.y) / DESIGN.y) # 背景、书卡与点击区等比缩放。
	page.scale = Vector2.ONE * factor
	page.position = (Vector2(size) - Vector2(DESIGN) * factor) * 0.5

## 宿主窗口调整尺寸时让书架继续完整显示。
func _refit() -> void:
	if visible:
		size = _window_size()
		move_to_center()

## [param event] 为关闭操作时只收起书架，避免同时关闭任务簿。
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()

## 关闭窗口并派发书目，实际领取仍由任务簿的领取按钮提交。
func _confirm() -> void:
	if not _selected.is_empty():
		_close()
		book_selected.emit(_selected)

## 先释放独占输入，再在帧末销毁书架和它的资源请求。
func _close() -> void:
	hide()
	queue_free()
