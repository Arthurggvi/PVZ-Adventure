## 场内试种卡组编辑器。槽位、图鉴、转职并排显示，按下开练才替换出战卡。
extends Panel

## 要求宿主用当前草稿更新原生出战栏。
signal apply_requested
## 放弃本次修改，场上卡片与冷却不变。
signal canceled

## 共享家园面板工具。
const UI = preload("res://scripts/home/range/range_ui.gd")
## 仅渲染本页静态缩略图，形态与图鉴一致。
const Art = preload("res://scripts/adventure/ui/character_static_preview.gd")
## 临时配方目录和草稿。
const Cards = preload("res://scripts/home/range/range_cards.gd")
## 每页四列三行，以大幅植物头像作为主选择区。
const PAGE := 12
## 正在编辑的本场卡栏。
var _model: Cards
## 搜索输入和当前页。
var _search: LineEdit
## 从零开始的植物页码。
var _page := 0
## 当前页显示的植物按钮，按物种索引。
var _tiles: Dictionary = {}
## 只替换变动的分区，翻页不会打断输入法。
var _grid: Control
## 替换后的卡组预览。
var _slots: Control
## 当前物种的星级、阶级与分支。
var _details: Control
## 无有效配方时不可进场。
var _play: Button
## 当前槽内有卡时允许取下。
var _remove: Button

## 一次装配固定布局；[param model] 的当前槽位在反复打开时保留。
func setup(model: Cards) -> void:
	_model = model
	size = Vector2(962, 546)
	UI.center(self)
	add_theme_stylebox_override("panel", UI.PanelTheme.surface(UI.PINE, UI.LINE, 18))
	UI.Mark.place(self, Vector2(43, 44), 22)
	UI.caption(self, Rect2(78, 20, 112, 43), "试种", 25)
	_slots = _section(Rect2(155, 11, 661, 72))
	_remove = UI.button(self, Rect2(825, 21, 112, 46), "移除", _erase, false, 18)
	_search = LineEdit.new()
	_search.placeholder_text = "搜植物"
	_search.clear_button_enabled = true
	_search.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 20, 23))
	_search.add_theme_color_override("font_color", UI.PanelTheme.INK)
	_search.add_theme_color_override("font_placeholder_color", UI.PanelTheme.MUTED)
	_search.add_theme_stylebox_override("normal", UI.PanelTheme.surface(Color("#203f37"), UI.LINE, 9, 9))
	UI.put(self, _search, Rect2(22, 92, 225, 43))
	_search.text_changed.connect(_search_changed)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit_phone)
		Global.mobile.watch_keyboard(_search, _fit_phone)
		_search.text_submitted.connect(func(_query: String) -> void: _search.release_focus())
		_fit_phone()
	_grid = _section(Rect2(22, 92, 423, 440))
	_details = _section(Rect2(466, 92, 474, 361))
	UI.button(self, Rect2(466, 471, 150, 53), "取消", canceled.emit, false, 19)
	_play = UI.button(self, Rect2(628, 471, 310, 53), "开练", apply_requested.emit, true, 21)
	refresh()

## 创建占用 [param rect] 的透传容器，便于局部更新。
func _section(rect: Rect2) -> Control:
	var section := Control.new() # 透明区域不能遮住搜索框。
	section.mouse_filter = MOUSE_FILTER_IGNORE
	UI.put(self, section, rect)
	return section

## 清理 [param section] 的旧选择视图，在本帧禁止旧按钮再次接收事件。
func _clear(section: Control) -> void:
	for child: Node in section.get_children(): # 删除在信号回调结束后执行。
		section.remove_child(child)
		child.queue_free()

## 从本场模型恢复卡槽、图鉴和转职。
func refresh() -> void:
	_listing()
	_editing()

## [param _text] 已由输入框保存。新搜索从第一页开始。
func _search_changed(_text: String) -> void:
	_page = 0
	_listing()

## [param delta] 是页码变化量，首尾按钮不可越界。
func _turn(delta: int) -> void:
	_page += delta
	_listing()

## 只生成当前页的图鉴缩略图。
func _listing() -> void:
	_clear(_grid)
	_tiles.clear()
	var rows := _model.rows(_search.text) # 已收录的可种植物。
	var total := maxi(1, ceili(float(rows.size()) / PAGE)) # 空页保留搜索入口。
	_page = clampi(_page, 0, total - 1)
	UI.button(_grid, Rect2(237, 0, 51, 43), "‹", _turn.bind(-1), false, 25).disabled = _page == 0
	UI.caption(_grid, Rect2(288, 0, 78, 43), "%d / %d" % [_page + 1, total], 17, UI.PanelTheme.INK, true)
	UI.button(_grid, Rect2(366, 0, 50, 43), "›", _turn.bind(1), false, 25).disabled = _page == total - 1
	if rows.is_empty():
		UI.caption(_grid, Rect2(0, 190, 414, 46), "暂无已收录植物" if _search.text.is_empty() else "没找到植物", 20, UI.PanelTheme.MUTED, true)
	for index: int in range(_page * PAGE, mini(rows.size(), (_page + 1) * PAGE)): # 每页最多十二张。
		var row: Dictionary = rows[index] # 图鉴标题与稳定物种身份。
		var local := index % PAGE # 页内位置。
		var rect := Rect2(106 * (local % 4), 55 + 129 * floori(local / 4.0), 98, 119) # 头像下方仅留一个名字。
		var tile := UI.button(_grid, rect, "", _pick.bind(row.type_id)) # 点击整块，不限于头像。
		Art.draw_thumbnail(tile, "plant", row.type_id, Rect2(11, 9, 76, 72))
		UI.caption(tile, Rect2(2, 84, 94, 29), row.title, 17, UI.PanelTheme.INK, true)
		tile.tooltip_text = row.title
		_tiles[row.type_id] = tile
	_highlight()

## 仅刷新图鉴选中描边，不重建角色。
func _highlight() -> void:
	for species: int in _tiles: # 同种的两个试种槽共享高亮。
		UI.select(_tiles[species], _model.current() != null and _model.current().plant_type == species)

## [param index] 是卡栏的目标位置，末尾加号只追加一个空位。
func _focus_slot(index: int) -> void:
	_model.slot = index
	_editing()

## 选择 [param species] 填入当前格，不更改其他槽的配方。
func _pick(species: int) -> void:
	_model.choose(species)
	_editing()

## 移除选中槽并保持已有位置连续。
func _erase() -> void:
	_model.erase()
	_editing()

## [param value] 为 0 至 10 的星级，试种不受背包星级或研究室消费限制。
func _stars(value: int) -> void:
	_model.current().stars = value
	_editing()

## [param rank] 为转数，[param id] 是本阶技能书，空值代表阶级快捷键。
func _promote(rank: int, id := "") -> void:
	_model.promote(rank, id)
	_editing()

## 只显示槽内形态和星级，当前槽展示完整可选转职。其余效果按需悬停查看。
func _editing() -> void:
	_clear(_slots)
	_clear(_details)
	_highlight()
	_play.text = "开练"
	_play.disabled = _model.draft.is_empty()
	var selected_badge: Label # 只更新选中卡的星数，滑动时避免重建滑杆丢失触摸焦点。
	var current := _model.current() # 空槽显示简短的单步提示。
	_remove.disabled = current == null
	for index: int in range(Cards.CAPACITY): # 加号位右侧的空槽都可直接点击追加。
		var empty := index >= _model.draft.size() # 只显示一个加号，避免重复提示。
		var key := UI.button(_slots, Rect2(82 * index, 0, 74, 68), "＋" if index == _model.draft.size() else "",
				_focus_slot.bind(mini(index, _model.draft.size())), false, 22) # 同种可重复加入。
		UI.select(key, index == _model.slot)
		if empty:
			continue
		var item := _model.draft[index] # 缩略图展示这张卡的独立转职外观。
		var tier := _tier(item) # 阶级从一阶起算。
		Art.draw_thumbnail(key, "plant", item.plant_type, Rect2(13, 3, 48, 41), tier)
		var badge := UI.caption(key, Rect2(0, 42, 74, 24), "%d★" % item.stars, 16, UI.PanelTheme.AMBER, true) # 卡槽的星级随选卡和滑动更新。
		if index == _model.slot:
			selected_badge = badge
		key.tooltip_text = "%s · %d 阶" % [Cards.Almanac.character_name("plant", item.plant_type), tier]
	if current == null:
		UI.Mark.place(_details, Vector2(236, 135), 39)
		UI.caption(_details, Rect2(0, 185, 470, 54), "选一株植物", 23, UI.PanelTheme.MINT, true)
		return
	var heading := "%s · %d 阶" % [Cards.Almanac.character_name("plant", current.plant_type), _tier(current)] # 当前转数对应的实际展示阶级。
	UI.caption(_details, Rect2(0, 0, 280, 45), heading, 22)
	UI.button(_details, Rect2(280, 0, 90, 43), "初阶", _promote.bind(0), false, 17)
	UI.button(_details, Rect2(380, 0, 92, 43), "满阶", _promote.bind(4), false, 17).disabled = _model.books(1).is_empty()
	if Global.mobile.enabled:
		_star_slider(current, selected_badge)
	else:
		UI.caption(_details, Rect2(0, 53, 36, 45), "★", 23, UI.PanelTheme.AMBER)
		for value: int in range(PlantCardInstance.MAX_STARS + 1): # 桌面端沿用逐星点选。
			var pick := UI.button(_details, Rect2(35 + 40 * value, 55, 37, 44), str(value), _stars.bind(value), false, 18) # 星级不改变转职。
			UI.select(pick, current.stars == value)
	for rank: int in range(1, 5): # 没有登记转职书的物种不显示空按钮。
		var ids := _model.books(rank) # 选中高阶分支时自动满足其前置。
		if ids.is_empty():
			if rank == 1:
				UI.caption(_details, Rect2(0, 181, 470, 56), "暂无转职", 20, UI.PanelTheme.MUTED, true)
			break
		var y := 115 + (rank - 1) * 62 # 每阶一行。
		UI.caption(_details, Rect2(0, y, 59, 53), "%d 转" % rank, 18, UI.PanelTheme.MINT)
		var width := 418.0 / ids.size() # 按实际可选数量均分。
		for i: int in range(ids.size()): # 只显示技能名，具体说明放入悬浮提示。
			var book := AdventurePromotionCatalog.definition(ids[i]) # 与本次试种统一的技能书。
			var choice := UI.button(_details, Rect2(61 + i * width, y, width - 7, 51), book.title, _promote.bind(rank, ids[i]), false, 18) # 按稳定 ID 选择。
			choice.tooltip_text = book.get("summary", "")
			UI.select(choice, current.get_promotion(rank) == ids[i])

## 用 [param card] 的连续转职链推导图鉴展示阶级。
func _tier(card: PlantCardInstance) -> int:
	var rank := AdventurePromotionCatalog.next_tier(card) # 四转之后没有下一本书。
	return rank if rank > 0 else 5

## 只有卡片已不可用或档案变化时显示短提示。
func unavailable() -> void:
	_play.text = "卡片不可用"

## 搜索框在第二排，键盘升起后仅向上平移，输入结束时复原。
func _fit_phone() -> void:
	if not is_inside_tree():
		return
	Global.mobile.fit(self, size, 10, maxf(1.0, Global.mobile.ui_scale))
	if _search.has_focus():
		position.y -= maxf(0.0, _search.get_global_rect().end.y + 12.0 - Global.mobile.keyboard_top())

## 通过原生整数滑杆调整 [param card]，同时更新 [param badge]；按键可精确加减一星。
func _star_slider(card: PlantCardInstance, badge: Label) -> void:
	var count := UI.caption(_details, Rect2(0, 52, 66, 52), "%d★" % card.stars, 24, UI.PanelTheme.AMBER, true) # 显示当前星级。
	var slider := HSlider.new() # 轻点刻度或拖动都使用 Range 的整数步长。
	slider.max_value = PlantCardInstance.MAX_STARS
	slider.step = 1
	slider.tick_count = PlantCardInstance.MAX_STARS + 1
	slider.value = card.stars
	slider.accessibility_name = "星级"
	slider.add_theme_stylebox_override("slider", UI.PanelTheme.surface(UI.PINE.darkened(.32), UI.LINE, 5, 5))
	slider.add_theme_stylebox_override("grabber_area", UI.PanelTheme.surface(UI.PanelTheme.AMBER, UI.PanelTheme.AMBER, 5, 5))
	slider.add_theme_stylebox_override("grabber_area_highlight", UI.PanelTheme.surface(UI.PanelTheme.INK, UI.PanelTheme.AMBER, 5, 5))
	UI.put(_details, slider, Rect2(139, 52, 260, 52))
	var lower := UI.button(_details, Rect2(70, 52, 56, 52), "−", func() -> void: slider.value -= 1, false, 25) # 精确降星。
	var raise := UI.button(_details, Rect2(414, 52, 56, 52), "+", func() -> void: slider.value += 1, false, 25) # 精确升星。
	var update := func(value: float) -> void: # 只改本次试种草稿，不更改正式背包。
		card.stars = int(value)
		count.text = "%d★" % card.stars
		badge.text = count.text
		lower.disabled = card.stars == 0
		raise.disabled = card.stars == PlantCardInstance.MAX_STARS
	slider.value_changed.connect(update)
	update.call(slider.value)
