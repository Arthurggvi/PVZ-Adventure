## 时空乱流大厅的原生图鉴页。当前页挂载卡片，解锁与数值只读。
extends Control

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")

## 关闭图鉴，交还大厅的原始书桌和信封。
signal dismissed

## 大厅与图鉴交叠时，只有完整呈现后的目录可以操作。
enum Presence { ENTERING, OPEN, LEAVING }

## 与大厅相同的横屏比例；坐标按等比安全区设计。
const DESIGN: Vector2 = Vector2(1440, 810)
## 每行展示的索引卡数量。
const COLUMNS: int = 7
## 每页保留三行，整页在同一横屏画幅内。
const ROWS: int = 3
## 静止页内最多挂载的卡面数量。
const PAGE_SIZE: int = COLUMNS * ROWS
## 网格在安全画幅中的静止坐标，单位为设计像素。
const GRID_AT: Vector2 = Vector2(118, 221)
## 卡与卡之间的间距，单位为设计像素。
const GRID_GAP: int = 16
## 允许短移位及焦点边线的裁切余量，单位为设计像素。
const GRID_PADDING: Vector2 = Vector2(28, 18)
## 当前内容只从正式规则和档案读出。
const Catalog = preload("res://scripts/rift/ui/production/almanac/rift_almanac_catalog.gd")
## 纸上效果使用起手及装配页同一套图示。
const Readout = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout.gd")
## 网格卡只负责表现与点击。
const Tile = preload("res://scripts/rift/ui/production/almanac/rift_almanac_tile.gd")
## 时间轴只改显示状态，取消及交接由本页管理。
const Motion = preload("res://scripts/rift/ui/production/almanac/rift_almanac_motion.gd")

## 等比画布及图鉴主体；详情出现时暂时锁定主体输入。
var _design: Control
var _surface: Control
## 由仓库提供的只读规则和永久发现映射。
var _snapshot: Dictionary
## 分类与图鉴目录的当前视图。
var _kind: String = ""
var _entries: Array[Dictionary] = []
var _tabs: Dictionary[String, Button] = {}
## 在分类之间移动的同一块高亮。
var _tab_marker: Panel
## 分类高亮可随新选择重新定向。
var _tab_motion: Tween
## 整页进出和可交互阶段。
var _presence: Presence = Presence.ENTERING
## 整页显隐时间轴，可在未入场完成时反向。
var _page_motion: Tween
## 裁切翻页移位的范围，页眉和页码不随它移动。
var _grid_frame: Control
## 当前页卡面，打开详情后仍保留。
var _grid: GridContainer
## 翻页过程最多保留一页离场卡面。
var _outgoing_grid: GridContainer
## 只在换页时持有这段交叠动效。
var _grid_motion: Tween
## 当前分类内零起始页号。
var _page: int = 0
var _previous: Button
var _next: Button
var _page_number: Label
## 详情层存在时只接受详情操作。
var _detail: Control
## 关闭纸页后回到打开它的卡片。
var _detail_source: Button
## 由原卡方向确定的纸页短位移，单位为设计像素。
var _detail_offset: Vector2
## 以安全画幅中心为轴的纸页层。
var _detail_paper: Control
## 为纸页内容让出阅读对比的独立遮罩。
var _detail_veil: ColorRect
## 纸页打开可被收起动作立即反向。
var _detail_motion: Tween
## 收起阶段忽略重复返回。
var _detail_closing: bool = false

## [param snapshot] 当前档案的已发现条目及权威玩法定义。
func setup(snapshot: Dictionary) -> void:
	_snapshot = snapshot
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = RiftAssemblyTheme.create()
	var surround := ColorRect.new() # 安全画幅外延续书桌的暗部。
	surround.color = Color("181c14")
	surround.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(surround)
	surround.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_design = Control.new()
	_design.size = DESIGN
	_design.clip_contents = not Global.mobile.enabled
	add_child(_design)
	var base: Control = surround if Global.mobile.enabled else _design # 图鉴保留大厅桌面，两侧也一起变暗。
	var desk: TextureRect = RiftUiArt.picture(base, "", DESIGN) # 复用大厅木桌，保持页面归属感。
	desk.texture = RiftLaunchConfig.texture("background")
	desk.stretch_mode = TextureRect.STRETCH_SCALE
	desk.size = DESIGN
	if Global.mobile.enabled:
		desk.custom_minimum_size = Vector2.ZERO
		desk.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		desk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		Global.mobile.layout_changed.connect(_fit)
	_shade(base, Color("#121710b9"))
	_surface = Control.new()
	_surface.size = DESIGN
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_design.add_child(_surface)
	_button(_surface, Global.localization.revision_text("ui.rift.ui.production.almanac.rift_almanac_page.setup", "←  大厅"), Rect2(1120, 40, 196, 72) if Global.mobile.enabled else Rect2(111, 32, 118, 44), Global.mobile.font_size(21, 26, 32)).pressed.connect(dismissed.emit)
	var heading: Label = RiftAssemblyTheme.heading(_surface, "图鉴", 53, Color("ede1c1")) # 页面唯一主标题。
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.position = Vector2(115, 41 if Global.mobile.enabled else 77)
	var divider := ColorRect.new() # 分类和网格间的细线。
	divider.position = Vector2(118, 197)
	divider.size = Vector2(1202, 1.2)
	divider.color = Color("#d8c28c64")
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.add_child(divider)
	_tab_marker = Panel.new()
	_tab_marker.position = Vector2(118, 124 if Global.mobile.enabled else 148)
	_tab_marker.size = Vector2(174, 66) if Global.mobile.enabled else Vector2(130, 44)
	_tab_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab_marker.add_theme_stylebox_override("panel", RiftAssemblyTheme.flat(Color("#a1966041"), Color("#dfc59d6b"), 5))
	_surface.add_child(_tab_marker)
	var tab_x: float = 118 # 当前分类按钮起点，设计坐标。
	for kind: String in Catalog.GROUPS:
		var caption: String = str(Catalog.GROUPS[kind]) # 游戏内已有称呼。
		var tab: Button = _button(_surface, caption, Rect2(Vector2(tab_x, _tab_marker.position.y), _tab_marker.size), Global.mobile.font_size(23, 26, 34)) # 不随网格分页销毁。
		tab.pressed.connect(_switch.bind(kind))
		_tabs[kind] = tab
		tab_x += _tab_marker.size.x + 12
	_grid_frame = Control.new()
	_grid_frame.position = GRID_AT - GRID_PADDING
	_grid_frame.size = Tile.EXTENT * Vector2(COLUMNS, ROWS) + Vector2(COLUMNS - 1, ROWS - 1) * GRID_GAP + GRID_PADDING * 2
	_grid_frame.clip_contents = true
	_grid_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.add_child(_grid_frame)
	_previous = _button(_surface, "‹", Rect2(548, 700, 94, 78) if Global.mobile.enabled else Rect2(606, 714, 56, 46), Global.mobile.font_size(32, 43, 52))
	_previous.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.almanac.rift_almanac_page.setup", "上一页")
	_previous.pressed.connect(_turn.bind(-1))
	_next = _button(_surface, "›", Rect2(798, 700, 94, 78) if Global.mobile.enabled else Rect2(778, 714, 56, 46), Global.mobile.font_size(32, 43, 52))
	_next.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.almanac.rift_almanac_page.setup", "下一页")
	_next.pressed.connect(_turn.bind(1))
	_page_number = RiftUiStyle.label(_surface, "", 20, Color("d9cdac"))
	_page_number.position = Vector2(668, 718)
	_page_number.size = Vector2(104, 38)
	_page_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_page_number.autowrap_mode = TextServer.AUTOWRAP_OFF
	if Global.mobile.enabled:
		_page_number.add_theme_font_size_override("font_size",Global.mobile.font_size(20,26,32))
		_page_number.position = Vector2(645, 707)
		_page_number.size = Vector2(150, 64)
	resized.connect(_fit)
	_fit()
	_switch("base")

## [param on_entered] 入场完成后交给宿主，允许它停止绘制旧桌面。
func enter(on_entered: Callable) -> void:
	_set_input(_surface, false)
	_page_motion = Motion.page(self, _surface, _grid, true)
	_page_motion.chain().tween_callback(_entry_ready.bind(on_entered))

## [param on_entered] 入场完成回调。图鉴坐稳后才接受点击。
func _entry_ready(on_entered: Callable) -> void:
	_presence = Presence.OPEN
	_set_input(_surface, true)
	on_entered.call()

## [param finished] 画面淡出后由宿主释放图鉴。入场尚未结束时从当前姿势转向。
func leave(finished: Callable) -> void:
	if _presence == Presence.LEAVING:
		return
	_presence = Presence.LEAVING
	_set_input(_surface, false)
	if is_instance_valid(_detail):
		_set_input(_detail, false)
	if _page_motion != null and _page_motion.is_valid():
		_page_motion.kill()
	_page_motion = Motion.page(self, _surface, _grid, false)
	_page_motion.chain().tween_callback(finished)

## 页面与大厅共用等比安全区，窄窗只改变缩放和留边。
func _fit() -> void:
	if Global.mobile.enabled:
		Global.mobile.fit(_design, DESIGN, 0)
		_fit_veil()
		return
	var fit: float = minf(size.x / DESIGN.x, size.y / DESIGN.y) # 设计像素到实际画幅的比例。
	_design.scale = Vector2.ONE * fit
	_design.position = (size - DESIGN * fit) * .5

## [param kind] 目标分类。按正式目录顺序加载第一页。
func _switch(kind: String) -> void:
	if kind == _kind:
		return
	var first: bool = _kind.is_empty() # 首屏直接准备网格，交给整页入场。
	if not first and not _can_browse():
		return
	_kind = kind
	_page = 0
	_entries = Catalog.entries(_snapshot, kind)
	var target_x: float = _tabs[kind].position.x # 高亮沿一条水平轨道移动。
	if first:
		_tab_marker.position.x = target_x
	else:
		if _tab_motion != null and _tab_motion.is_valid():
			_tab_motion.kill()
		_tab_motion = Motion.tab(self, _tab_marker, target_x)
	_fill(Vector2(0, 12))

## [param by] 相邻页方向，-1 是上一页，1 是下一页。
func _turn(by: int) -> void:
	if not _can_browse():
		return
	var target: int = clampi(_page + by, 0, _page_count() - 1) # 首尾页不重复触发时间轴。
	if target == _page:
		return
	_page = target
	_fill(Vector2(42 * by, 0))

## 分类和翻页可以改变进行中的目标；打开详情和离场期间不接收目录操作。
func _can_browse() -> bool:
	return _presence == Presence.OPEN and not is_instance_valid(_detail)

## 至少一页，空目录可以直接返回大厅。
func _page_count() -> int:
	return maxi(1, ceili(float(_entries.size()) / PAGE_SIZE))

## [param travel] 相邻页短移位。连按时保留较清楚的旧网格作为离场画面。
func _fill(travel: Vector2) -> void:
	if _grid_motion != null and _grid_motion.is_valid():
		_grid_motion.kill()
	var departing: GridContainer = _grid # 复用在屏画面，避免为旧页重新装载纹理。
	if is_instance_valid(_outgoing_grid):
		if _outgoing_grid.modulate.a > _grid.modulate.a:
			departing = _outgoing_grid
			_remove_grid(_grid)
		else:
			_remove_grid(_outgoing_grid)
	_outgoing_grid = departing
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.position = GRID_PADDING
	_grid.add_theme_constant_override("h_separation", GRID_GAP)
	_grid.add_theme_constant_override("v_separation", GRID_GAP)
	_grid_frame.add_child(_grid)
	var first: int = _page * PAGE_SIZE # 当前页第一条的索引。
	var end: int = mini(first + PAGE_SIZE, _entries.size()) # 最后一页允许缺格。
	for index: int in range(first, end):
		var entry: Dictionary = _entries[index] # 当前格子的只读预览。
		var tile: Button = Tile.new() # 只在当前页创建输入控件。
		_grid.add_child(tile)
		tile.setup(entry)
		if bool(entry.unlocked):
			tile.pressed.connect(_open_detail.bind(entry, tile))
	var pages: int = _page_count() # 只有确实可翻页时显示导航。
	_previous.visible = pages > 1
	_next.visible = pages > 1
	_page_number.visible = pages > 1
	_previous.disabled = _page == 0
	_next.disabled = _page == pages - 1
	_page_number.text = "%d / %d" % [_page + 1, pages]
	if is_instance_valid(_outgoing_grid):
		_set_input(_outgoing_grid, false)
		_set_input(_grid, false)
		_grid_motion = Motion.grid(self, _grid, _outgoing_grid, GRID_PADDING, travel)
		_grid_motion.chain().tween_callback(_finish_grid)

## 离场结束即释放上一页，并在落稳的位置启用新格子。
func _finish_grid() -> void:
	_remove_grid(_outgoing_grid)
	_outgoing_grid = null
	_grid_motion = null
	_set_input(_grid, true)

## [param grid] 已被替换的可见网格。立即脱树，帧末释放其纹理引用。
func _remove_grid(grid: GridContainer) -> void:
	_grid_frame.remove_child(grid)
	grid.queue_free()

## [param entry] 已解锁的卡片，[param source] 关闭详情时恢复的焦点。
func _open_detail(entry: Dictionary, source: Button) -> void:
	if not bool(entry.unlocked) or not _can_browse() or source.get_parent() != _grid or is_instance_valid(_outgoing_grid):
		return
	_detail_source = source
	_set_input(_surface, false)
	_detail = Control.new()
	_detail.size = DESIGN
	_detail.mouse_filter = Control.MOUSE_FILTER_STOP
	_design.add_child(_detail)
	_detail_veil = _shade(_detail, Color("#10140dd0"))
	_fit_veil()
	_detail_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	_detail_veil.gui_input.connect(_dismiss_on_backdrop)
	_detail_paper = Control.new()
	_detail_paper.size = DESIGN
	_detail_paper.pivot_offset = DESIGN * .5
	_detail_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.add_child(_detail_paper)
	var card_center: Vector2 = _design.get_global_transform_with_canvas().affine_inverse() * (source.get_global_transform_with_canvas() * (source.size * .5)) # 取实际所选卡的设计坐标。
	_detail_offset = (card_center - DESIGN * .5).limit_length(310.0) * .12
	var sheet := PanelContainer.new() # 暖纸详情，随文字实际行数长高。
	var stock := RiftAssemblyTheme.flat(Color("e8ddc5"), Color("bba47f"), 7) # 纸边与阴影。
	stock.set_content_margin_all(30)
	stock.shadow_color = Color("#0d100db0")
	stock.shadow_offset = Vector2(0, 13)
	stock.shadow_size = 24
	sheet.add_theme_stylebox_override("panel", stock)
	sheet.custom_minimum_size = Vector2(744, 230)
	_detail_paper.add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	sheet.grow_horizontal = Control.GROW_DIRECTION_BOTH
	sheet.grow_vertical = Control.GROW_DIRECTION_BOTH
	var content := HBoxContainer.new() # 左侧图像与右侧效果用同一水平基线。
	content.add_theme_constant_override("separation", 26)
	sheet.add_child(content)
	var portrait: TextureRect = RiftUiArt.picture(content, str(entry.art), Vector2(146, 146)) # 复用网格图像。
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var notes := VBoxContainer.new() # 名称和效果以实测高度排版。
	notes.custom_minimum_size.x = 738 if Global.mobile.enabled else 510
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	notes.add_theme_constant_override("separation", 14)
	content.add_child(notes)
	var bookhead := HBoxContainer.new() # 关闭按钮独立于正文。
	notes.add_child(bookhead)
	var title_label: Label = RiftAssemblyTheme.heading(bookhead, str(entry.name), 37, Color("342b21")) # 当前条目名称。
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close: Button = _button(bookhead, "×", Rect2(0, 0, 72, 72) if Global.mobile.enabled else Rect2(0, 0, 42, 42), Global.mobile.font_size(30, 36, 42), Color("564632")) # 单击即可返回目录。
	close.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.almanac.rift_almanac_page._open_detail", "关闭")
	close.pressed.connect(_close_detail)
	close.grab_focus()
	var body: VBoxContainer = notes # 只让词条滚动，关闭按钮及卡名始终保持在原位。
	var scroll: ScrollContainer # 有附魔、弹槽和发射路径时可能超出单页。
	if Global.mobile.enabled:
		scroll = ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.scroll_deadzone = 8
		notes.add_child(scroll)
		body = VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_constant_override("separation",12)
		scroll.add_child(body)
	if _kind in ["base","projectile"]:
		var readout: Dictionary = Catalog.card_readout(_snapshot.rules, _kind, str(entry.id)) # 本次详情专用的展示数据。
		readout["show_tooltips"] = false
		Readout.fill(body, readout, true)
	else:
		var description: Dictionary = Catalog.effect(_snapshot.rules,_kind,str(entry.id)) # 词条与试炼也使用正式语义图标。
		Readout.effect_line(body,str(description.key),str(description.text),true)
	if Global.mobile.enabled:
		Phone.readout(body, 26, 34)
		var fit_body := func() -> void: # 小段说明收紧纸张，超出上限可上下翻阅。
			scroll.custom_minimum_size.y = clampf(body.get_combined_minimum_size().y, 116, 478)
		body.minimum_size_changed.connect(fit_body)
		fit_body.call()
	_detail_motion = Motion.detail(self, _detail_veil, _detail_paper, _detail_offset, true)

## [param event] 详情外的点击只关闭纸页。
func _dismiss_on_backdrop(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_detail()

## 从当前姿势收起纸页，收起前保持网格锁住。
func _close_detail() -> void:
	if _detail_closing or _presence == Presence.LEAVING:
		return
	_detail_closing = true
	_set_input(_detail, false)
	if _detail_motion != null and _detail_motion.is_valid():
		_detail_motion.kill()
	_detail_motion = Motion.detail(self, _detail_veil, _detail_paper, _detail_offset, false)
	_detail_motion.chain().tween_callback(_finish_detail)

## 收起结束后释放纸页及遮罩，恢复所选卡的焦点。
func _finish_detail() -> void:
	_design.remove_child(_detail)
	_detail.queue_free()
	_detail = null
	_detail_paper = null
	_detail_veil = null
	_detail_closing = false
	if _presence != Presence.OPEN:
		_detail_source = null
		return
	_set_input(_surface, true)
	if is_instance_valid(_detail_source):
		_detail_source.grab_focus()
	_detail_source = null

## [param event] Escape 或手柄返回先关闭详情，再退出图鉴。
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _presence == Presence.LEAVING:
		return
	if is_instance_valid(_detail):
		_close_detail()
	else:
		dismissed.emit()

## [param parent] 覆盖宿主，[param color] 背景遮罩色。
func _shade(parent: Control, color: Color) -> ColorRect:
	var veil := ColorRect.new() # 只绘制一次全幅遮罩，不读取屏幕。
	veil.color = color
	veil.size = DESIGN
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(veil)
	return veil

## [param parent] 当前布局容器，[param caption] 可见行动，[param rect] 位置及点击尺寸。
## [param px] 设计字号，[param ink] 适配深色书桌或浅色纸张。
func _button(parent: Control, caption: String, rect: Rect2, px: int, ink: Color = Color("e4d7b8")) -> Button:
	var button := Button.new() # 保留 Godot 原生方向键、焦点和触屏行为。
	button.text = caption
	button.position = rect.position
	button.size = rect.size
	button.custom_minimum_size = rect.size
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", px)
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: # 各态保持纸和木面的对比。
		button.add_theme_color_override(key, ink)
	button.add_theme_color_override("font_disabled_color", Color("797661"))
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", RiftAssemblyTheme.flat(Color("#9f8c5334"), Color("#b5a37960"), 5))
	button.add_theme_stylebox_override("pressed", RiftAssemblyTheme.flat(Color("#9f8c5350"), Color("#b5a37983"), 5))
	var focus := RiftAssemblyTheme.flat(Color.TRANSPARENT, Color("bd9e61"), 5) # 轻描一圈即可见焦点。
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)
	parent.add_child(button)
	return button

## [param layer] 只改变本层交互，[param enabled] 开放鼠键及手柄焦点，动画继续运行。
func _set_input(layer: Control, enabled: bool) -> void:
	layer.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if enabled else Control.MOUSE_BEHAVIOR_DISABLED
	layer.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if enabled else Control.FOCUS_BEHAVIOR_DISABLED

## 详情遮光和点击关闭范围随桌面铺开，纸页仍围绕原稿中心进出。
func _fit_veil() -> void:
	if not Global.mobile.enabled or not is_instance_valid(_detail_veil) or not _detail_veil.is_inside_tree():
		return
	var bounds := _design.get_global_transform_with_canvas().affine_inverse() * get_viewport_rect() # 整块屏幕在图鉴纸页中的边界。
	_detail_veil.set_anchors_preset(PRESET_TOP_LEFT)
	_detail_veil.position = bounds.position
	_detail_veil.size = bounds.size
