## 图鉴的固定阅读画布；左侧负责查找，右侧只展示当前条目。
extends Control

## 请求宿主关闭模态窗口。
signal close_requested
## 请求切换 [kind] 对应的目录。
signal kind_requested(kind: String)
## 请求用当前 [value] 过滤目录。
signal search_changed(value: String)
## 请求查看指定 [tier]。
signal tier_requested(tier: int)

## 共用的文字、纸面及焦点样式。
const Style = preload("res://scripts/adventure/ui/almanac_style.gd")
## 现有搜索图记用于标明输入框的作用。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 下方工具栏的安全区从权威布局读取。
const ToolbarLayout = preload("res://scripts/adventure/ui/toolbar_layout.gd")
## 目录拥有可见头像和滚动状态。
const Directory = preload("res://scripts/adventure/ui/almanac_directory.gd")
## 详情组件拥有正文和独立演示。
const DetailPanel = preload("res://scripts/adventure/ui/almanac_detail_panel.gd")
## 复用既有物品飞行、尾迹和抵达光效，不启动粒子或战斗场景。
const CoinFlight = preload("res://scripts/adventure/ui/research_growth_motion.gd")
## 等比缩放使用的设计尺寸。
const DESIGN := Vector2(1480, 822)
## 左侧目录的独立内宽，优先保留右侧行宽。
const INDEX_WIDTH := 293.0
## 目录与详情间预留足够过渡空间，不把页面挤成双白框。
const DETAIL_ORIGIN := Vector2(396, 49)

## 旧入口限定 Boss，宿主在入树前设置。
var boss_only := false
## 宿主重建及高亮的目录。
var directory: Directory
## 宿主在资源准备后装配的详情。
var details: DetailPanel
## 四个分类的原生可聚焦按钮。
var _tabs: Dictionary[String, Button] = {}
## 当前目录共享的搜索词。
var _search: LineEdit
## 与能力页签相邻的阶级入口，仅在植物和僵尸中显示。
var _tier_rail: Control
## 从一阶至五阶的按钮。
var _tier_buttons: Array[Button] = []
## 条目标题和页签共用一块分类底色，与正文留白分层。
var _masthead: Panel
## 避免同类别的搜索、条目或阶级切换重复创建页首样式。
var _painted_kind := ""
## 已准备的金币贴图，第一次播放时取得并复用到图鉴关闭。
var _coin_texture: Texture2D
## 第一次领取时创建，快速阅读时复用同一个飞行表现。
var _coin_flight: CoinFlight

## 书脊承载目录，正文使用同一哑光外壳；留白区没有多层箱框。
func _ready() -> void:
	name = "AlmanacCanvas"
	size = DESIGN
	theme = Style.make_theme()
	Style.panel(self, Rect2(Vector2.ZERO, DESIGN), Color("211d19"), Color("80694f"), 14)
	Style.panel(self, Rect2(12, 12, 332, 798), Style.INDEX, Color("48574e"), 8)
	Style.panel(self, Rect2(354, 12, 1114, 798), Style.PAPER, Color("4e4135"), 8)
	_masthead = Style.panel(self, Rect2(354, 12, 1114, 208), Style.PAPER, Style.LINE, 8)
	Style.label(self, Rect2(35, 29, INDEX_WIDTH, 50), Global.localization.revision_text("ui.adventure.ui.almanac_layout._ready", "Boss 图鉴") if boss_only else Global.localization.revision_text("ui.adventure.ui.almanac_layout._ready", "冒险图鉴"), 34, Style.TITLE_INK, true)
	_build_navigation()
	directory = Directory.new()
	directory.position = Vector2(34, 155 if boss_only else 205)
	if Global.mobile.enabled:
		directory.position.y = 155 if boss_only else 229
	add_child(directory)
	details = DetailPanel.new()
	details.position = DETAIL_ORIGIN
	details.size = Style.DETAIL_SIZE
	add_child(details)
	_build_tier_rail()
	var close: TextureButton = Art.button(self, "controls/close", Vector2(1403, 24), Vector2(52, 52), close_requested.emit) # 在最前层复用背包的 X 素材，避免被正文热区遮住。
	close.accessibility_name = Global.localization.text("almanac.close", "关闭")
	close.focus_mode = Control.FOCUS_ALL
	close.texture_focused = close.texture_hover
	if Global.mobile.enabled:
		close.position = Vector2(1379, 20)
		close.size = Vector2(76, 76)

## 从全局画布上的 [param origin] 飞向实际的工具栏 [param backpack] 槽位。
func show_read_reward(origin: Vector2, backpack: Control) -> void:
	if _coin_flight == null:
		_coin_texture = Art.texture(Style.COIN_ICON)
		_coin_flight = CoinFlight.new()
		_coin_flight.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_coin_flight.z_index = 2 # 尾迹和抵达光效须在目录标签与工具栏上方绘制。
		add_child(_coin_flight)
	var to_flight: Transform2D = _coin_flight.get_global_transform().affine_inverse() # 消去图鉴等比缩放，保持起点贴合原标记。
	_coin_flight.play_transfer(to_flight * origin, backpack, _coin_texture,
		Color.WHITE, Style.REWARD_EDGE, SoundManager.play_other_SFX.bind(&"coin"), true)

## 关闭图鉴时回收尚在播放的金币轨迹。
func clear_read_reward() -> void:
	if _coin_flight != null:
		_coin_flight.stop()

## 按 [param available] 等比居中于工具栏上方，尽量保留实机正文尺寸。
func fit_to(available: Vector2) -> void:
	if Global.mobile.enabled:
		Global.mobile.fit(self, DESIGN, 9)
		return
	var toolbar_scale: float = minf(available.x / ToolbarLayout.DESIGN_SIZE.x, available.y / ToolbarLayout.DESIGN_SIZE.y) # 与工具栏使用同一设计坐标。
	var usable_height: float = available.y - ToolbarLayout.BAR_SIZE.y * toolbar_scale - 10.0 # 底框和玩家热区之间保留间距。
	var factor: float = maxf(0.01, minf((available.x - 24.0) / DESIGN.x, (usable_height - 14.0) / DESIGN.y)) # 无横向挤压。
	scale = Vector2.ONE * factor
	position = Vector2((available.x - DESIGN.x * factor) * 0.5, maxf(0.0, (usable_height - DESIGN.y * factor) * 0.5))

## 立即同步 [param kind] 分类、[param type_id] 且高亮所选 [param tier]。
func set_selection(kind: String, type_id: int, tier: int) -> void:
	if kind != _painted_kind:
		_painted_kind = kind
		var accent: Color = Style.accent_for(kind) # 新章节的色系只影响页首、目录选择和局部文字。
		var tone: StyleBoxFlat = Style.surface(Style.tinted(accent, 0.13), Style.tinted(accent, 0.24), 8) # 页首比正文更有冷暖变化。
		tone.corner_radius_bottom_left = 0
		tone.corner_radius_bottom_right = 0
		_masthead.add_theme_stylebox_override(&"panel", tone)
	for tab_kind: String in _tabs: # 当前分类在键盘和鼠标下语义一致。
		_tabs[tab_kind].set_pressed_no_signal(tab_kind == kind)
	directory.set_selected(type_id)
	_search.placeholder_text = Global.localization.text("almanac.search.buff", "名称 / 效果 / 来源") if kind == "buff" else Global.localization.text("almanac.search.name", "搜索名称")
	_tier_rail.visible = type_id != 0 and (kind == "plant" or kind == "zombie")
	for index: int in _tier_buttons.size(): # 选择状态与实际展示同步。
		_tier_buttons[index].set_pressed_no_signal(index + 1 == tier)

## 横排分类只需几项；文本搜索沿用原生清空和可访问性操作。
func _build_navigation() -> void:
	if not boss_only:
		var kinds := PackedStringArray(["plant", "zombie", "boss", "buff"]) # 与旧入口保持同一分类顺序。
		var titles := PackedStringArray(["植物", "僵尸", "Boss", "状态"]) # 使用功能名说明当前目录收录的内容。
		for index: int in kinds.size(): # 每个按钮绑定自己的稳定键。
			var kind: String = kinds[index] # 不使用本地化标题作路由键。
			var title: String = Global.localization.text("almanac.tab.%s" % kind, titles[index]) # 继续使用现有翻译条目。
			var tab: Button = Style.tab(self, Rect2(34 + index * 74, 88, 71, 38), title, kind_requested.emit.bind(kind), Style.accent_for(kind)) # 分类色和底线同时指明当前章节。
			for state: String in ["normal", "hover", "pressed", "hover_pressed"]: # 分类短标签优先给完整字形预留宽度。
				var box: StyleBox = tab.get_theme_stylebox(state) # 不改变场景其他按钮的公共内边距。
				box.content_margin_left = 4
				box.content_margin_right = 4
			if Global.mobile.enabled:
				tab.position = Vector2(23 + index * 77, 79)
				tab.size = Vector2(76, 63)
				tab.add_theme_font_size_override("font_size", 24 if kind == "boss" else 27)
			_tabs[kind] = tab
	var search_y: float = 96.0 if boss_only else 143.0 # 专页省去重复分类按钮。
	var frame := Style.panel(self, Rect2(34, search_y, INDEX_WIDTH, 42), Style.SURFACE, Style.LINE, 5) # 深色搜索槽内保留现有图记。
	var magnifier: TextureRect = Art.image(frame, "icons/search_magnifier.png", Vector2(12, 11), Vector2(20, 20)) # 提亮原本用于浅底的棕色素材。
	magnifier.self_modulate = Color(2.55, 2.4, 2.1)
	_search = LineEdit.new()
	_search.flat = true
	_search.clear_button_enabled = true
	_search.accessibility_name = Global.localization.text("almanac.search.name", "搜索名称")
	_search.add_theme_color_override(&"font_color", Style.INK)
	_search.add_theme_color_override(&"font_placeholder_color", Style.MUTED)
	_search.add_theme_color_override(&"caret_color", Style.ACCENT)
	_search.add_theme_color_override(&"clear_button_color", Style.MUTED)
	_search.add_theme_color_override(&"clear_button_color_pressed", Style.INK)
	_search.add_theme_color_override(&"font_selected_color", Style.TITLE_INK)
	_search.add_theme_color_override(&"selection_color", Color("675038"))
	_search.add_theme_font_size_override(&"font_size", Style.META_SIZE)
	var focus := Style.surface(Color.TRANSPARENT, Style.ACCENT) # 轮廓同时表明键盘焦点。
	focus.draw_center = false
	focus.set_border_width_all(2)
	_search.add_theme_stylebox_override(&"focus", focus)
	_search.text_changed.connect(search_changed.emit)
	frame.add_child(_search)
	_search.position = Vector2(38, 3)
	_search.size = Vector2(INDEX_WIDTH - 44, 36)
	if Global.mobile.enabled:
		frame.position.y = 89 if boss_only else 151
		frame.size.y = 62
		magnifier.position.y = 21
		_search.size.y = 56
		_search.add_theme_font_size_override("font_size", mini(30, roundi(22 * Global.mobile.text_scale)))
		_search.text_submitted.connect(func(_value: String) -> void: _search.release_focus())

## 阶级与页签同行并靠右，标题和正文各有自己的纵向位置。
func _build_tier_rail() -> void:
	_tier_rail = Control.new()
	_tier_rail.position = DETAIL_ORIGIN + Vector2(674, Style.TAB_Y)
	_tier_rail.size = Vector2(356, 42)
	_tier_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tier_rail)
	Style.label(_tier_rail, Rect2(0, 0, 76, 42), Global.localization.text("almanac.tier", "阶级"), Style.META_SIZE, Style.MUTED)
	for tier: int in range(1, 6): # 同等宽度使阶级一眼可比较。
		var caption: String = Global.localization.format_text("almanac.tier.number", "{tier} 阶", {"tier": tier}) # 辅助功能读取数字和对应的量级名称。
		var button: Button = Style.button(_tier_rail, Rect2(75 + (tier - 1) * 57, 0, 49, 42), str(tier), tier_requested.emit.bind(tier), true) # 按钮显示数字，完整读法供辅助功能使用。
		button.add_theme_font_override(&"font", theme.default_font)
		button.accessibility_name = caption
		if Global.mobile.enabled:
			_tier_rail.position = DETAIL_ORIGIN + Vector2(599, Style.TAB_Y)
			_tier_rail.size.x = 431
			button.position = Vector2(78 + (tier - 1) * 71, -13)
			button.size = Vector2(63, 62)
			button.add_theme_font_size_override("font_size", 29)
		_tier_buttons.append(button)
