## 家园编辑抽屉与选中物件操作栏。场景编辑器负责所有实际变更。
extends Control
class_name HomeEditorDrawer

## 关闭编辑界面的请求。
signal closed
## 聚焦视区应为抽屉保留的宽度。
signal inset_changed(width: float)
## 请求从目录取出物件或应用饰面。
signal item_chosen(asset: StringName)
signal finish_chosen(category: String, style: String)
## 世界操作栏动作。
signal action_chosen(action: StringName)

## 与家园按钮共用暖米文字和深海色背景。
const INK := Color("#f1e7d0")
const MUTED := Color("#adc0b6")
const GOLD := Color("#efd09c")
const SOFT_LINE := Color("#38504d")
const MINT := Color("#a9dac3")
const CORAL := Color("#f4af95")
## 房屋目录的列宽随窗口变化，用逻辑像素。
const MARGIN := 16.0
const TOP := 75.0

## 抽屉自身、滚动目录和房间标志。
var _dock: PanelContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _room: Label
var _hint: Label
## 底部操作栏与其当前物件及可放置信息。
var _actions: PanelContainer
var _action_title: Label
var _action_state: Label
var _action_buttons: Dictionary[StringName, Button] = {}
## 快捷按钮与目录当前分类。
var _tabs: Dictionary[StringName, Button] = {}
var _undo: Button
var _category: StringName = &"furniture"
## 大目录按手头已有的家具分类浏览，单一分类时收起筛选。
var _group_filter: OptionButton
var _group := ""
## 当前房间自定义饰面和选中条目。
var _finishes: Dictionary = {}
var _active_asset: StringName
## 本档已持有的总份数与其中已摆的份数，仅用于显示。
var _owned: Dictionary = {}
var _used: Dictionary = {}
## 按墙纸、地板记录的永久购买权，原有款由目录自动提供。
var _finish_owned: Dictionary = {}
## 实际缩略图在首次构建对应家具卡时载入，按图集路径保留。
var _art: Dictionary[String, Texture2D] = {}
## 分类里的可选卡片。只是同步高亮时不重新分配控件。
var _cards: Dictionary[StringName, Button] = {}
## 按当前分类卡片索引的数量标签，用于原位刷新。
var _stock_labels: Dictionary[StringName, Label] = {}
## 抽屉显示进度与当前目标。
var _open := false
var _reveal := 0.0
var _slide: Tween
var _cards_tween: Tween

## 初始化控件结构，仅在当前家园场景中存在。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_dock()
	_build_actions()
	resized.connect(_resized)
	set_open(false, true)
	_rebuild_cards()

## [param opened] 为目标显示状态。[param immediate] 用于首屏。
func set_open(opened: bool, immediate := false) -> void:
	if _open == opened and not immediate:
		return
	_open = opened
	if is_instance_valid(_slide):
		_slide.kill()
	if opened:
		_dock.show()
	else:
		_actions.hide()
	if immediate:
		_apply_reveal(1.0 if opened else 0.0)
		_dock.visible = opened
	else:
		var endpoint := 1.0 if opened else 0.0 # 换向时沿用正在渲染的位置。
		_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_slide.tween_method(_apply_reveal, _reveal, endpoint, .24 * maxf(.48, absf(endpoint - _reveal)))
		if not opened:
			_slide.tween_callback(_dock.hide)
	inset_changed.emit(preferred_width() + MARGIN * 2.0 if _open else 0.0)

## 左侧抽屉在当前视口预留的逻辑宽度。
func preferred_width() -> float:
	if Global.mobile.enabled:
		return clampf(size.x * 0.32 * Global.mobile.ui_scale, 340.0, 424.0)
	return clampf(size.x * .28, 226.0, 324.0)

## 查询 [param point] 是否位于抽屉或物件操作区域。
func covers(point: Vector2) -> bool:
	return (_dock.visible and _dock.get_global_rect().has_point(point)) or (_actions.visible and _actions.get_global_rect().has_point(point))

## 返回 [param asset] 对应的真实家具卡。切到其他分类时先指向家具分类按钮。
func guide_furniture_card(asset: StringName) -> Control:
	if _category == &"furniture" and not _cards.has(asset) and _group_filter.visible:
		return _group_filter
	return _cards.get(asset, _tabs[&"furniture"])

## [param title] 为当前编辑房间。[param finishes] 同步其中已应用的两类饰面。
func set_room(title: String, finishes: Dictionary) -> void:
	_room.text = title
	_finishes = finishes
	_highlight_cards()

## 用 [param owned]、[param records] 同步家具余量，用 [param finish_owned] 同步永久可用的饰面。
func set_inventory(owned: Dictionary, records: Array, finish_owned: Dictionary) -> void:
	_owned = owned
	_used = HomeDecorCatalog.placed_counts(records)
	var kind := String(_category) # 饰面分类键与家园存档一致。
	var styles_changed: bool = _finish_owned.get(kind, []) != finish_owned.get(kind, []) # 其他分类的购买不打断当前阅读。
	_finish_owned = finish_owned
	if HomeDecorCatalog.FINISHES.has(kind):
		if styles_changed:
			_rebuild_cards()
		return
	var prior_group := _group # 已购的新分类加入筛选，当前有效选择继续使用。
	_sync_groups()
	if prior_group != _group:
		_rebuild_cards()
		return
	for asset: StringName in HomeDecorCatalog.ASSETS: # 只有新解锁的当前类别会改变卡片结构。
		if _in_filter(HomeDecorCatalog.ASSETS[asset]) and _owned.has(String(asset)) != _cards.has(asset):
			var offset := _scroll.scroll_vertical # 领取新家具时保留阅读进度。
			_rebuild_cards()
			_scroll.set_deferred("scroll_vertical", offset)
			return
	for asset: StringName in _stock_labels: # 数量变化不打断焦点或滚动。
		_refresh_stock(asset)

## [param asset] 是预览中的目录物品。为空时清除目录的临时高亮。
func set_active_asset(asset: StringName) -> void:
	_active_asset = asset
	_highlight_cards()

## [param text] 是当前输入或保存提示，[param error] 表示放置被拒绝。
func feedback(text: String, error := false) -> void:
	_hint.text = text
	_hint.add_theme_color_override("font_color", CORAL if error else MUTED)

## [param available] 表示有已提交的一步可撤销。
func allow_undo(available: bool) -> void:
	_undo.disabled = not available

## [param label]、[param state] 描述物件及当前落点。[param carrying] 表示正在搬动。
## [param can_place]、[param can_store] 和 [param can_move] 控制可用操作，空名称隐藏操作栏。
func show_actions(label: String, state: String, carrying: bool, can_place: bool, can_store: bool, can_move := true) -> void:
	_actions.visible = _open and not label.is_empty()
	if not _actions.visible:
		return
	_action_title.text = label
	_action_state.text = state
	_action_state.add_theme_color_override("font_color", MINT if can_place else (CORAL if carrying else MUTED))
	_action_buttons[&"move"].visible = not carrying and can_move
	_action_buttons[&"store"].visible = not carrying and can_store
	_action_buttons[&"place"].visible = carrying
	_action_buttons[&"place"].disabled = not can_place

## [param progress] 为当前可见行程。
func _apply_reveal(progress: float) -> void:
	_reveal = progress
	_layout()

## 分开管理抽屉尺寸和行程，窗口变更无需重开界面。
func _layout() -> void:
	var width := preferred_width() # 以逻辑像素保持各点击目标可见。
	_dock.position = Vector2(lerpf(-width-12.0, MARGIN, _reveal), TOP)
	_dock.size = Vector2(width, maxf(255.0, size.y - TOP - MARGIN))
	_dock.modulate.a = lerpf(.65, 1.0, _reveal)

## 视口大小改变时同步镜头的可用区域。
func _resized() -> void:
	_layout()
	if _open:
		inset_changed.emit(preferred_width() + MARGIN * 2.0)

## 左侧抽屉固定题头和状态栏，紧凑窗口只滚动目录。
func _build_dock() -> void:
	_dock = PanelContainer.new()
	_dock.name = &"Drawer"
	var shell := _surface(Color("#172d2e"), SOFT_LINE, 14, 14.0) # 暖米色边缘适配现有家园按钮。
	shell.shadow_color = Color(0.02, 0.06, 0.07, .5)
	shell.shadow_size = 8
	shell.shadow_offset = Vector2(2, 6)
	_dock.add_theme_stylebox_override("panel", shell)
	add_child(_dock)
	var column := VBoxContainer.new() # 抽屉中的标题、类目、可滚动卡片和状态。
	column.add_theme_constant_override("separation", 11)
	_dock.add_child(column)
	var header := HBoxContainer.new() # 题头与关闭按钮。
	column.add_child(header)
	var titles := VBoxContainer.new() # 当前房间随房间快捷入口变更。
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 1)
	header.add_child(titles)
	titles.add_child(_label(Global.localization.revision_text("ui.home.home_editor_drawer._build_dock", "家具编辑"), 25, INK))
	_room = _label(Global.localization.revision_text("ui.home.home_editor_drawer._build_dock", "客厅"), 15, MINT)
	titles.add_child(_room)
	var dismiss := _button("", &"Close", HomeCloseButton.EDGE, true) # 标准方形触控区独立于标题高度。
	dismiss.tooltip_text = Global.localization.revision_text("ui.home.home_editor_drawer._build_dock", "结束编辑")
	dismiss.pressed.connect(func(): closed.emit())
	header.add_child(dismiss)
	var tabs := HBoxContainer.new() # 各分类始终可见。
	tabs.add_theme_constant_override("separation", 4)
	column.add_child(tabs)
	for id: StringName in HomeDecorCatalog.CATEGORIES:
		var tab := _button(HomeDisplayText.category_name(id), id, 41.0) # 标签与内容一起切换。
		tab.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 19, 22))
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_switch.bind(id))
		tabs.add_child(tab)
		_tabs[id] = tab
	_group_filter = OptionButton.new()
	_group_filter.name = &"FurnitureGroup"
	_group_filter.custom_minimum_size.y = 48 if Global.mobile.enabled else 36
	_group_filter.add_theme_font_size_override("font_size", Global.mobile.font_size(15, 18, 20))
	if Global.mobile.enabled:
		_group_filter.get_popup().add_theme_font_size_override("font_size", 22)
		_group_filter.get_popup().add_theme_constant_override("v_separation", 24)
	_group_filter.add_theme_stylebox_override("normal", _surface(Color("#213b3a"), SOFT_LINE, 8, 7.0))
	_group_filter.add_theme_stylebox_override("hover", _surface(Color("#355350"), MINT, 8, 7.0))
	_group_filter.item_selected.connect(_choose_group)
	column.add_child(_group_filter)
	_scroll = ScrollContainer.new()
	_scroll.name = &"Catalog"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = 54.0
	column.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 7)
	_scroll.add_child(_list)
	column.add_child(HSeparator.new())
	_hint = _label(Global.localization.revision_text("ui.home.home_editor_drawer._build_dock", "点选放置 · 拖动换位"), 17, MUTED)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.y = 36.0
	column.add_child(_hint)
	_undo = _button(Global.localization.revision_text("ui.home.home_editor_drawer._build_dock", "撤销"), &"Undo", 38.0)
	_undo.disabled = true
	_undo.pressed.connect(func(): action_chosen.emit(&"undo"))
	column.add_child(_undo)

## 物件操作放在场景右下方，与左侧目录错开。
func _build_actions() -> void:
	_actions = PanelContainer.new()
	_actions.name = &"PlacementActions"
	add_child(_actions)
	_actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_actions.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_actions.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_actions.offset_left = -384.0 if Global.mobile.enabled else -271.0
	_actions.offset_right = -MARGIN
	_actions.offset_top = -106.0
	_actions.offset_bottom = -MARGIN
	_actions.add_theme_stylebox_override("panel", _surface(Color("#172d2eee"), SOFT_LINE, 12, 9.0))
	var body := VBoxContainer.new() # 放置反馈不会盖在光标或家具上。
	body.add_theme_constant_override("separation", 7)
	_actions.add_child(body)
	var heading := HBoxContainer.new() # 当前物件与有效性同时可读。
	heading.add_theme_constant_override("separation", 10)
	body.add_child(heading)
	_action_title = _label("", 18, INK)
	heading.add_child(_action_title)
	_action_state = _label("", 17, MUTED)
	heading.add_child(_action_state)
	var buttons := HBoxContainer.new() # 同一行只显示当前手势可用的动作。
	buttons.add_theme_constant_override("separation", 5)
	body.add_child(buttons)
	var labels := {&"move": Global.localization.revision_text("ui.home.home_editor_drawer._build_actions", "移动"), &"rotate": Global.localization.revision_text("ui.home.home_editor_drawer._build_actions", "旋转"), &"store": Global.localization.revision_text("ui.home.home_editor_drawer._build_actions", "收起"), &"cancel": Global.localization.revision_text("ui.home.home_editor_drawer._build_actions", "取消"), &"place": Global.localization.revision_text("ui.home.home_editor_drawer._build_actions", "放置")} # 行为文案。
	for id: StringName in labels:
		var button := _button(labels[id], id, 40.0) # 保留键盘焦点与直接触摸。
		button.custom_minimum_size.x = 76.0 if Global.mobile.enabled else 56.0
		if id == &"place":
			button.add_theme_stylebox_override("normal", _surface(Color("#416e5b"), Color("#76a38c"), 7, 6.0))
		button.pressed.connect(_choose_action.bind(id))
		buttons.add_child(button)
		_action_buttons[id] = button
	_actions.hide()

## [param action] 由当前物件操作栏发出。
func _choose_action(action: StringName) -> void:
	action_chosen.emit(action)

## [param category] 为被点击的分类；到新分类时只更换卡片区。
func _switch(category: StringName) -> void:
	if _category == category:
		_tabs[category].set_pressed_no_signal(true)
		return
	_category = category
	_group = ""
	_rebuild_cards()
	_scroll.scroll_vertical = 0
	if is_instance_valid(_cards_tween):
		_cards_tween.kill()
	_list.modulate.a = .62
	_cards_tween = create_tween()
	_cards_tween.tween_property(_list, "modulate:a", 1.0, .14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## 重建当前分类的可选条目。
func _rebuild_cards() -> void:
	_sync_groups()
	for id: StringName in _tabs:
		_tabs[id].set_pressed_no_signal(id == _category)
	for card: Node in _list.get_children():
		_list.remove_child(card)
		card.queue_free()
	_cards.clear()
	_stock_labels.clear()
	if HomeDecorCatalog.FINISHES.has(String(_category)):
		var kind := String(_category) # 房间使用的饰面分类。
		var styles: Dictionary = HomeDecorCatalog.FINISHES[kind] # 目录决定原有和已购选项的陈列顺序。
		for id: String in styles: # 只为玩家可应用的样式提供卡片。
			if not HomeDecorCatalog.owns_finish(_finish_owned, kind, id):
				continue
			var entry: Dictionary = styles[id] # 独立样式色与显示名。
			var card := _catalog_card(StringName(id), HomeDisplayText.finish_name(kind, id), entry.swatch, null, false) # 色块单独展示。
			card.pressed.connect(_choose_finish.bind(kind, id))
		if _cards.size() < styles.size():
			var source := _label(Global.localization.revision_text("ui.home.home_editor_drawer._rebuild_cards", "更多%s在家居百货") % HomeDisplayText.category_name(_category), 16, MUTED) # 未购样式的获取入口提示。
			source.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			source.custom_minimum_size.y = 29.0
			_list.add_child(source)
	else:
		var index := 0 # 透明图集中按目录顺序排布。
		for id: StringName in HomeDecorCatalog.ASSETS: # 分类只列出本档已领取过的种类。
			var asset: Dictionary = HomeDecorCatalog.ASSETS[id] # 名称、类别与缩略图身份。
			if _in_filter(asset) and _owned.has(String(id)):
				var card := _catalog_card(id, HomeDisplayText.asset_name(id), Color("#243f3a"), _thumbnail(index), true) # 复用实际模型的缩略图。
				card.pressed.connect(_choose_item.bind(id))
				_refresh_stock(id)
			index += 1
		if _cards.is_empty():
			var empty := _label(Global.localization.revision_text("ui.home.home_editor_drawer._rebuild_cards", "暂无灯具") if _category == &"light" else Global.localization.revision_text("ui.home.home_editor_drawer._rebuild_cards", "暂无家具"), 17, MUTED) # 空库存的类别状态。
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty.custom_minimum_size.y = 54.0
			_list.add_child(empty)
	_highlight_cards()

## 更新手头商品实际可浏览的分类，避免初始库存显示空筛选。
func _sync_groups() -> void:
	if _category != &"furniture":
		_group_filter.hide()
		return
	var groups := PackedStringArray() # 依目录顺序，且只展示本档持有的分类。
	for id: StringName in HomeDecorCatalog.ASSETS:
		var data: Dictionary = HomeDecorCatalog.ASSETS[id] # 已摆件仍属于玩家持有。
		var label: String = data.get("group", "基础家具") # 老目录无需补写分类。
		if data.category == _category and _owned.has(String(id)) and not groups.has(label):
			groups.append(label)
	if not groups.has(_group):
		_group = ""
	_group_filter.clear()
	_group_filter.add_item(Global.localization.revision_text("ui.home.home_editor_drawer._sync_groups", "全部家具"))
	for label: String in groups: # 第一个选项保留完整家具目录。
		_group_filter.add_item(HomeDisplayText.group_name(label))
		_group_filter.set_item_metadata(_group_filter.item_count - 1, label)
	_group_filter.select(groups.find(_group) + 1)
	_group_filter.visible = groups.size() > 1

## [param index] 为当前家具分类选项。
func _choose_group(index: int) -> void:
	_group = str(_group_filter.get_item_metadata(index)) if index > 0 else ""
	_rebuild_cards()
	_scroll.scroll_vertical = 0

## [param data] 是否属于当前类目与家具筛选。
func _in_filter(data: Dictionary) -> bool:
	return data.category == _category and (_group.is_empty() or _group == data.get("group", "基础家具"))

## [param asset] 的卡片实时显示可摆放数量，耗尽时仍保留模型及标题。
func _refresh_stock(asset: StringName) -> void:
	var id := String(asset) # 库存与已摆记录都使用稳定字符串键。
	var owned := int(_owned[id]) # 包含目前已摆出的总份数。
	var available := owned - int(_used.get(id, 0)) # 选中从库存中待摆的份数。
	var button := _cards[asset] # 模型仍可见，已全部摆放时禁用点击。
	var displayed := str(available) if available <= 99999 else "99999+" # 极大数量用悬停展示精确值。
	var stock := _stock_labels[asset] # 只改变文字与视觉状态。
	stock.text = Global.localization.revision_text("ui.home.home_editor_drawer._refresh_stock", "可用 ") + displayed if available > 0 else Global.localization.revision_text("ui.home.home_editor_drawer._refresh_stock", "已放完")
	stock.add_theme_color_override("font_color", MINT if available > 0 else MUTED)
	button.disabled = available <= 0
	button.tooltip_text = Global.localization.revision_text("ui.home.home_editor_drawer._refresh_stock", "%s\n可摆放 %d · 共 %d 件") % [HomeDisplayText.asset_name(asset), available, owned]

## 返回 [param index] 的正式模型预览。图集只在家园编辑器内持有。
func _thumbnail(index: int) -> Texture2D:
	var path := HomeDecorCatalog.art_path(index) # 初始纸箱不会触发收藏图集载入。
	if not _art.has(path) and ResourceLoader.exists(path):
		_art[path] = load(path) as Texture2D
	return HomeDecorCatalog.thumbnail(_art.get(path), index)

## [param category]、[param id] 对应点击时的饰面。
func _choose_finish(category: String, id: String) -> void:
	finish_chosen.emit(category, id)
	_highlight_cards()

## [param id] 对应目录中的资产。
func _choose_item(id: StringName) -> void:
	item_chosen.emit(id)
	_highlight_cards()

## [param id]、[param title] 标识条目，[param chip] 和 [param image] 提供预览。[param stock] 控制是否显示数量。
func _catalog_card(id: StringName, title: String, chip: Color, image: Texture2D, stock: bool) -> Button:
	var card := _button("", id, 86.0 if stock else 68.0) # 保持整张卡片可点。
	card.toggle_mode = true
	card.tooltip_text = title
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(card)
	_cards[id] = card
	var content := HBoxContainer.new() # 预览、名称与可摆数量。
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 9.0
	content.offset_right = -8.0
	content.offset_top = 7.0
	content.offset_bottom = -7.0
	content.add_theme_constant_override("separation", 10)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(content)
	var sample := PanelContainer.new() # 目录图与颜色色块共用足够大的预览面板。
	sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sample.custom_minimum_size.x = 70.0 if stock else 57.0
	sample.add_theme_stylebox_override("panel", _surface(chip, Color("#71918c80"), 6, 3.0))
	content.add_child(sample)
	if image != null:
		var preview := TextureRect.new() # 从正式模型制作的透明图标。
		preview.texture = image
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sample.add_child(preview)
	var words := VBoxContainer.new() # 目录标题和数量状态。
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 3)
	content.add_child(words)
	var name_label := _label(title, 18, INK) # 紧凑窗口也允许长名称折行。
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(name_label)
	if stock:
		var label := _label("", 16, MINT) # 同一个标签实时更新可摆放件数。
		words.add_child(label)
		_stock_labels[id] = label
	return card

## 同步目前使用的饰面或手上物件高亮。
func _highlight_cards() -> void:
	if _cards.is_empty():
		return
	var current := StringName(_finishes.get(String(_category), "original")) if HomeDecorCatalog.FINISHES.has(String(_category)) else _active_asset
	for id: StringName in _cards:
		_cards[id].set_pressed_no_signal(id == current)

## [param text]、[param id] 和 [param height] 指定统一按钮样式，[param close_icon] 使用通用关闭图标。
func _button(text: String, id: StringName, height: float, close_icon := false) -> Button:
	var button: Button = HomeCloseButton.new() if close_icon else Button.new() # 沿用家园主题。
	button.name = id
	button.text = text
	button.custom_minimum_size.y = maxf(50.0, height) if Global.mobile.enabled else height
	button.add_theme_font_size_override("font_size", Global.mobile.font_size(17, 19, 22))
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", GOLD)
	button.add_theme_stylebox_override("normal", _surface(Color("#253b3b"), SOFT_LINE, 7, 5.0))
	button.add_theme_stylebox_override("hover", _surface(Color("#2e4a46"), Color("#6c9585"), 7, 5.0))
	button.add_theme_stylebox_override("pressed", _surface(Color("#39594f"), GOLD, 7, 5.0))
	button.add_theme_stylebox_override("hover_pressed", _surface(Color("#3c5f54"), GOLD, 7, 5.0))
	button.add_theme_stylebox_override("disabled", _surface(Color("#203436"), SOFT_LINE, 7, 5.0))
	button.add_theme_color_override("font_disabled_color", Color("#6f8782"))
	return button

## [param text]、[param font_size] 和 [param ink] 控制抽屉内的层级与状态色。
func _label(text: String, font_size: int, ink: Color) -> Label:
	var label := Label.new() # 文本不会拦截卡片的触摸。
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", Global.mobile.font_size(font_size, maxi(18, font_size), maxi(22, font_size)))
	label.add_theme_color_override("font_color", ink)
	return label

## [param base]、[param edge]、[param corners] 和 [param inset] 用于同一套抽屉表面样式。
func _surface(base: Color, edge: Color, corners: int, inset: float) -> StyleBoxFlat:
	var surface := StyleBoxFlat.new() # 边缘在深色场景背景仍清晰可见。
	surface.bg_color = base
	surface.border_color = edge
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(corners)
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		surface.set_content_margin(side, inset)
	return surface
