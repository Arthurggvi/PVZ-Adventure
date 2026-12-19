## 图鉴阅读样式。正文、控件状态和间距在各页共用一套规则。
extends RefCounted

## 图鉴的思源黑体正文子集随窗口准备。
const FONT_PATH := "res://assets/adventure/ui/almanac/almanac_text.otf"
## 沿用游戏原有字形绘制标题、按钮和目录，也为正文补齐少见字。
const DISPLAY_FONT := preload("res://assets/fonts/方正少儿_GBK.ttf")
## 图鉴内所有滚动区沿用游戏的触摸与键盘滚动逻辑。
const ContentScroll = preload("res://scripts/ui/content_scroll.gd")
## 暖炭色阅读底面，为每类内容提供安静的正文区。
const PAPER := Color("2c2723")
## 深松绿色书脊，明确拉开目录与正文的功能边界。
const INDEX := Color("202927")
## 中性控件背面，给选中态留出色相和明度区别。
const SURFACE := Color("34302b")
## 正文的哑光暖灰；低亮度底色上保持足够对比。
const INK := Color("dfd5c3")
## 仍需阅读的上下文与次级标签。
const MUTED := Color("b7aa97")
## 标题的暖象牙色只用于当前条目的姓名。
const TITLE_INK := Color("f0e0c5")
## 轻边界不争夺阅读注意力。
const LINE := Color("514538")
## 以现有肖像铜框为参考，只强调焦点、页签和具体主题。
const ACCENT := Color("e1b082")
## 首阅标记使用与章节色区分的亮金文字。
const REWARD_GOLD := Color("ffe29a")
## 深色目录内的黄铜描边和金色动效基色。
const REWARD_EDGE := Color("bd9054")
## 首阅标记的深棕底色。
const REWARD_FILL := Color("35291d")
## 飞行动效使用原有金币正面贴图，不装配战斗拾取场景。
const COIN_ICON := "res://assets/reanim/coin_gold_dollar.png"
## 植物档案的枝叶绿，与插图和转职标题对应。
const PLANT_ACCENT := Color("bbd58f")
## 僵尸档案的雾紫，与暗色人体肖像区分。
const ZOMBIE_ACCENT := Color("c9b8df")
## 状态档案的灰蓝，用于页签与可以扫读的规则名称。
const BUFF_ACCENT := Color("a6d0e2")
## 数值用独立的青灰色面，实战读数可直接与叙述区区分。
const METRIC_FILL := Color("293a38")
## 数值条的压边，不和目录选中描边争抢。
const METRIC_EDGE := Color("506c63")
## 数值标签是可读的浅灰青，主数字保留更高明度。
const METRIC_CAPTION := Color("aec5b9")
## 数值的可见前景，包含关键条件、倍率和单位。
const METRIC_INK := Color("dee9db")
## 正文字号按思源黑体的有效字面设置；紧凑窗口中仍保有行距。
const BODY_SIZE := 25
## 简短导航和说明标签的字号。
const META_SIZE := 21
## 可扫读主题的字号。
const SECTION_SIZE := 28
## 选中条目的主标题字号。
const TITLE_SIZE := 50
## 右侧详情共用尺寸。
const DETAIL_SIZE := Vector2(1030, 736)
## 两列读数能容纳常见的中文单位和几个符号组成的条件。
const ASIDE_WIDTH := 386.0
## 页签占据独立导航行，与正文之间留出一个段落的间隔。
const TAB_Y := 125
## 主标题下方短副标题的位置。
const CONTEXT_Y := 68
## 阅读区域的顶部及有效高度；预览也遵循同一留白。
const CONTENT := Rect2(0, 190, 1030, 546)
## 查找自然段末的汉字词尾，供自动换行时保留最后几个字。
static var _han_tail: RegEx = RegEx.create_from_string(r"(\p{Han})(\p{Han})(\p{Han})(\p{Han})([。！？；」』）”’]*)$")

## 返回 [param kind] 对应的章节强调色，未知类别沿用首领铜色。
static func accent_for(kind: String) -> Color:
	match kind:
		"plant": return PLANT_ACCENT
		"zombie": return ZOMBIE_ACCENT
		"buff": return BUFF_ACCENT
	return ACCENT

## 返回有 [param accent] 色相的暗面；[param strength] 是强调色混入深灰的比例。
static func tinted(accent: Color, strength: float) -> Color:
	return Color("1f2221").lerp(accent, strength)

## 返回仅在本窗口继承的阅读主题；一次构造正文与标题字体。
static func make_theme() -> Theme:
	var theme := Theme.new() # 固定颜色与字号作用于本图鉴。
	var body := FontVariation.new() # 正文以干净的无衬线字形呈现较长说明。
	var bundled := load(FONT_PATH) as Font # 公开入口已准备此资源，直接打开时仍可独立构建。
	body.base_font = bundled if bundled != null else DISPLAY_FONT
	if bundled != null:
		body.fallbacks = [DISPLAY_FONT]
	theme.default_font = body
	theme.default_font_size = BODY_SIZE
	var heading := FontVariation.new() # 标题和控件沿用背包等游戏界面的方正少儿字形。
	heading.base_font = DISPLAY_FONT
	if bundled != null:
		heading.fallbacks = [bundled]
	theme.set_type_variation(&"AlmanacHeading", &"Label")
	theme.set_font(&"font", &"AlmanacHeading", heading)
	theme.set_font(&"font", &"Button", heading)
	return theme

## 返回 [param fill]、[param edge] 指定的平整纸面；[param radius] 按逻辑像素取值。
static func surface(fill: Color, edge: Color = LINE, radius: int = 8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new() # 色块与单边描线避免纹样压住字。
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box

## 在 [param parent] 的 [param bounds] 放置以 [param fill] 承托的纯背景，不接管任何输入。
static func panel(parent: Control, bounds: Rect2, fill: Color, edge: Color = LINE, radius: int = 8) -> Panel:
	var background := Panel.new() # 可与有输入的内容安全重叠。
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_theme_stylebox_override(&"panel", surface(fill, edge, radius))
	parent.add_child(background)
	background.position = bounds.position
	background.size = bounds.size
	return background

## 在 [param parent] 的 [param bounds] 创建 [param caption] 标签；[param points]、[param ink]、[param heading] 表达层级。
static func label(parent: Control, bounds: Rect2, caption: String, points: int, ink: Color = INK, heading: bool = false) -> Label:
	var node := Label.new() # 固定区的文字过长时用省略号保持行宽。
	node.text = caption
	node.clip_text = true
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if heading:
		node.theme_type_variation = &"AlmanacHeading"
	if Global.mobile.enabled and points <= BODY_SIZE and bounds.size.y >= 38.0:
		points = mini(30, roundi(points * minf(1.27, Global.mobile.text_scale)))
	node.add_theme_font_size_override(&"font_size", points)
	node.add_theme_color_override(&"font_color", ink)
	parent.add_child(node)
	node.position = bounds.position
	node.size = bounds.size
	return node

## 在 [param parent] 的固定页首摆放 [param caption] 及可选的 [param context]，返回主标题供阶段更新。
## [param accent] 只用于辨认档案类别，主标题与正文保持独立字色。
static func header(parent: Control, caption: String, context: String = "", accent: Color = ACCENT) -> Label:
	var nameplate: Label = label(parent, Rect2(2, 0, DETAIL_SIZE.x - 63, 65), caption, TITLE_SIZE, TITLE_INK, true) # 窗口关闭素材占用标题区最右侧。
	if not context.is_empty():
		label(parent, Rect2(4, CONTEXT_Y, DETAIL_SIZE.x - 70, 30), context, META_SIZE, accent)
	divider(parent, Rect2(0, TAB_Y + 44, DETAIL_SIZE.x, 1))
	return nameplate

## 在 [param parent] 添加完整可换行的 [param caption]；[param points]、[param ink] 与 [param heading] 控制语义层级。
static func paragraph(parent: Container, caption: String, points: int = BODY_SIZE, ink: Color = INK, heading: bool = false) -> Label:
	var node := Label.new() # 高度由内容撑开，不把正文挤进固定行数。
	node.text = caption
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if heading:
		node.theme_type_variation = &"AlmanacHeading"
	if Global.mobile.enabled:
		points = roundi(maxi(23, points) * Global.mobile.text_scale)
	node.add_theme_font_size_override(&"font_size", points)
	node.add_theme_color_override(&"font_color", ink)
	node.add_theme_constant_override(&"line_spacing", 10)
	parent.add_child(node)
	return node

## 按资料中已有的分段添加 [param caption]，段距由 [param parent] 控制。
## 换行由文本排版器按标点和可用列宽处理，避免机械断句留下孤字。
static func prose(parent: Container, caption: String, points: int = BODY_SIZE, ink: Color = INK) -> void:
	for block: String in caption.split("\n", false): # 原文换行表示语义停顿，空行由版式提供。
		var text: String = block.strip_edges() # 不让缩进或空格占据动态行宽。
		if not text.is_empty():
			var copy: Label = paragraph(parent, readable_text(text), points, ink) # 仅在排版副本里防止末行出现一个孤字。
			copy.accessibility_name = text

## 在较长的 [param caption] 的汉字词尾加零宽连接符，避免末尾一两个字单独折行。
## 不添加强制换行，原始字段与辅助功能继续保留源文。
static func readable_text(caption: String) -> String:
	return _han_tail.sub(caption, "$1\u2060$2\u2060$3\u2060$4$5") if caption.length() > 18 else caption

## 在 [param parent] 的 [param bounds] 放置 [param caption] 按钮并绑定 [param action]。
## [param toggle] 表示单选状态入口；普通操作有相同焦点样式。
static func button(parent: Control, bounds: Rect2, caption: String, action: Callable, toggle: bool = false) -> Button:
	var node := Button.new() # 键盘、触摸与鼠标均使用原生信号。
	node.text = caption
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.toggle_mode = toggle
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.add_theme_font_size_override(&"font_size", mini(27, roundi(META_SIZE * Global.mobile.text_scale)) if Global.mobile.enabled else META_SIZE)
	node.add_theme_color_override(&"font_color", INK)
	node.add_theme_color_override(&"font_hover_color", TITLE_INK)
	node.add_theme_color_override(&"font_pressed_color", ACCENT)
	node.add_theme_color_override(&"font_hover_pressed_color", ACCENT)
	node.add_theme_color_override(&"font_focus_color", TITLE_INK)
	node.add_theme_color_override(&"font_disabled_color", MUTED)
	node.add_theme_stylebox_override(&"normal", surface(SURFACE))
	node.add_theme_stylebox_override(&"hover", surface(tinted(ACCENT, 0.19), ACCENT))
	node.add_theme_stylebox_override(&"pressed", surface(tinted(ACCENT, 0.19), ACCENT))
	node.add_theme_stylebox_override(&"hover_pressed", surface(tinted(ACCENT, 0.19), ACCENT))
	node.add_theme_stylebox_override(&"disabled", surface(INDEX))
	var focus := surface(Color.TRANSPARENT, ACCENT) # 轮廓与背景选择态同时可见。
	focus.draw_center = false
	focus.set_border_width_all(2)
	focus.set_expand_margin_all(3)
	node.add_theme_stylebox_override(&"focus", focus)
	node.pressed.connect(action)
	parent.add_child(node)
	node.position = bounds.position
	node.size = bounds.size
	return node

## 在 [param bounds] 添加 [param caption] 页签并绑定 [param action]，选中时使用 [param accent] 和下划线。
static func tab(parent: Control, bounds: Rect2, caption: String, action: Callable, accent: Color = ACCENT) -> Button:
	var node: Button = button(parent, bounds, caption, action, true) # 保留原生焦点与选择操作。
	var active: StyleBoxFlat = surface(tinted(accent, 0.23), accent, 4) # 书签式低亮底色，只有底边强调当前页。
	active.set_border_width_all(0)
	active.border_width_bottom = 2
	node.add_theme_stylebox_override(&"normal", surface(Color.TRANSPARENT, Color.TRANSPARENT, 4))
	node.add_theme_stylebox_override(&"hover", surface(SURFACE, Color.TRANSPARENT, 4))
	node.add_theme_stylebox_override(&"pressed", active)
	node.add_theme_stylebox_override(&"hover_pressed", active)
	node.add_theme_color_override(&"font_color", MUTED)
	node.add_theme_color_override(&"font_pressed_color", accent)
	node.add_theme_color_override(&"font_hover_pressed_color", accent)
	return node

## 为目录或技能列表的 [param item] 设置带 [param accent] 竖边的选中样式，保留原生焦点。
static func list_state(item: Button, accent: Color = ACCENT) -> void:
	var selected := surface(tinted(accent, 0.2), accent, 4) # 左侧竖线让选中位置在灰阶下也清楚。
	selected.set_border_width_all(0)
	selected.border_width_left = 3
	item.add_theme_stylebox_override(&"normal", surface(Color.TRANSPARENT, Color.TRANSPARENT, 4))
	item.add_theme_stylebox_override(&"hover", surface(SURFACE, Color.TRANSPARENT, 4))
	item.add_theme_stylebox_override(&"pressed", selected)
	item.add_theme_stylebox_override(&"hover_pressed", selected)
	item.add_theme_color_override(&"font_pressed_color", accent)
	item.add_theme_color_override(&"font_hover_pressed_color", accent)

## 在 [param parent] 为 [param bounds] 创建统一滚动区；[param keyboard_reading] 表示无按钮的正文也应可获得焦点。
static func scroll(parent: Control, bounds: Rect2, keyboard_reading: bool = true) -> ScrollContainer:
	var node := ContentScroll.new() # 保留原生拖动、方向键和滚轮。
	node.style_vertical_bar(Color("302922"), Color("84705a"), ACCENT, 9)
	node.follow_focus = true
	if keyboard_reading:
		node.focus_mode = Control.FOCUS_ALL
		node.accessibility_name = Global.localization.text("almanac.reading_area", "阅读区")
		node.draw_focus_border = true
		var focus := surface(Color.TRANSPARENT, ACCENT) # 长正文获得焦点时显示所在区域。
		focus.draw_center = false
		focus.set_border_width_all(2)
		node.add_theme_stylebox_override(&"focus", focus)
		node.gui_input.connect(_scroll_keys.bind(node))
	parent.add_child(node)
	node.position = bounds.position
	node.size = bounds.size
	return node

## 将 [param event] 的翻页操作施加到获得焦点的 [param target]，其他按键继续走原生导航。
static func _scroll_keys(event: InputEvent, target: ScrollContainer) -> void:
	if not event is InputEventKey or not event.pressed or not target.has_focus():
		return
	var step: int = maxi(1, floori(target.size.y - 56.0)) # 前后两页保留一行上下文。
	var next: int = target.scroll_vertical # 滚动量使用与版面相同的逻辑像素。
	match event.keycode:
		KEY_UP: next -= 42
		KEY_DOWN: next += 42
		KEY_PAGEUP: next -= step
		KEY_PAGEDOWN: next += step
		KEY_HOME: next = 0
		KEY_END: next = ceili(target.get_v_scroll_bar().max_value)
		_: return
	target.scroll_vertical = next
	target.accept_event()

## 在 [param parent] 中放入按内容增长的阅读列，返回列供调用方添加内容。
static func column(parent: Container, spacing: int = 18) -> VBoxContainer:
	var body := VBoxContainer.new() # 同一列由段落高度决定，避免固定卡片截断正文。
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", spacing)
	parent.add_child(body)
	return body

## 给 [param parent] 的正文加滚动内边距，返回纵向内容列；[param spacing] 是段落间的额外停顿。
static func reading_column(parent: ScrollContainer, spacing: int = 28) -> VBoxContainer:
	var inset := MarginContainer.new() # 文末留白滚得出，文字和滚动滑块之间始终有间隔。
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override(&"margin_left", 4)
	inset.add_theme_constant_override(&"margin_right", 25)
	inset.add_theme_constant_override(&"margin_top", 4)
	inset.add_theme_constant_override(&"margin_bottom", 25)
	parent.add_child(inset)
	return column(inset, spacing)

## 在 [param parent] 的 [param bounds] 画一条 [param ink] 色的静态分隔线，保留底层输入通路。
static func divider(parent: Control, bounds: Rect2, ink: Color = LINE) -> void:
	var line := ColorRect.new() # 页面结构使用统一的低调铜灰细线。
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.color = ink
	parent.add_child(line)
	line.position = bounds.position
	line.size = bounds.size

## 为正文和 [param aside_width] 宽的旁栏预留可见列间距，依次返回两列。
static func reading_split(parent: Container, aside_width: float = ASIDE_WIDTH) -> Array[VBoxContainer]:
	var row := HBoxContainer.new() # 同一首屏最多一处主文与肖像或数据的并排分工。
	row.add_theme_constant_override(&"separation", 52)
	parent.add_child(row)
	var body: VBoxContainer = column(row, 20) # 左列接受剩余宽度。
	var aside: VBoxContainer = column(row, 24) # 旁栏定宽，数值和肖像有稳定对齐。
	aside.size_flags_horizontal = Control.SIZE_FILL
	aside.custom_minimum_size.x = aside_width
	return [body, aside]

## 在 [param parent] 添加带边线的资料组，返回按行增长的正文列。
## [param title] 非空时显示栏头，[param accent] 继承分类颜色，[param prominent] 标记当前选中的级别。
static func section(parent: Container, title: String, accent: Color = ACCENT, prominent: bool = false) -> VBoxContainer:
	var frame := PanelContainer.new() # 组内的栏头、行线和边线围出完整的阅读范围。
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rule: Color = PAPER.lerp(accent, 0.55 if prominent else 0.32) # 临近区块均保有边界，当前阶的线更清楚。
	var border: StyleBoxFlat = surface(PAPER.lerp(accent, 0.035), rule, 5) # 略抬高正文底面，跟随章节的冷暖。
	border.set_content_margin_all(2)
	border.border_width_left = 3 if prominent else 2
	border.content_margin_left = border.border_width_left
	frame.add_theme_stylebox_override(&"panel", border)
	parent.add_child(frame)
	var contents: VBoxContainer = column(frame, 0) # 各行连续排版，边线可以在转角处接上。
	contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not title.is_empty():
		var header := PanelContainer.new() # 栏头横贯整组，作为进入下一阶或下一机制的停顿。
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var strip: StyleBoxFlat = surface(PAPER.lerp(accent, 0.21 if prominent else 0.10), rule, 0) # 深浅区分当前阶与已读低阶。
		strip.set_border_width_all(0)
		strip.border_width_bottom = 2
		strip.content_margin_left = 16
		strip.content_margin_right = 16
		strip.content_margin_top = 5
		strip.content_margin_bottom = 6
		header.add_theme_stylebox_override(&"panel", strip)
		contents.add_child(header)
		paragraph(header, title, 25, TITLE_INK.lerp(accent, 0.62))
	var rows: VBoxContainer = column(contents, 0) # 行的计数与可选栏头分开，首行直接承接栏头底边。
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rows

## 向 [param parent] 添加有分隔线的资料行，返回右侧自动换行的正文列。
## [param accent] 区分阅读锚点；[param width] 是逻辑像素中的主题宽度，空标题不占此宽度。
static func topic(parent: Container, caption: String, accent: Color, width: float = 174) -> VBoxContainer:
	var band := PanelContainer.new() # 同一行的标题与多行说明始终共用上下边界。
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seam: StyleBoxFlat = surface(Color.TRANSPARENT, PAPER.lerp(accent, 0.26), 0) # 弱于分组边线，强于正文底色。
	seam.set_content_margin_all(0)
	seam.set_border_width_all(0)
	if parent.get_child_count() > 0:
		seam.border_width_top = 2
		seam.content_margin_top = 2
	band.add_theme_stylebox_override(&"panel", seam)
	parent.add_child(band)
	var row := HBoxContainer.new() # 标签栏和说明栏相接，使纵线贯穿整行。
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 0)
	band.add_child(row)
	if not caption.is_empty():
		var cell := PanelContainer.new() # 标签底色沿整行延伸，第二行正文仍和同一条目相连。
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.custom_minimum_size.x = width
		var rail: StyleBoxFlat = surface(PAPER.lerp(accent, 0.08), seam.border_color, 0) # 右边线对齐同组每一条说明的起点。
		rail.set_border_width_all(0)
		rail.border_width_right = 2
		rail.content_margin_left = 15
		rail.content_margin_right = 13
		rail.content_margin_top = 9
		rail.content_margin_bottom = 9
		cell.add_theme_stylebox_override(&"panel", rail)
		row.add_child(cell)
		var key: Label = paragraph(cell, caption, BODY_SIZE, accent, true) # 多行说明仍从标签的第一行起读。
		key.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var inset := MarginContainer.new() # 页内字号保持统一，列距来自容器留白。
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override(&"margin_left", 19)
	inset.add_theme_constant_override(&"margin_right", 20)
	inset.add_theme_constant_override(&"margin_top", 9)
	inset.add_theme_constant_override(&"margin_bottom", 10)
	row.add_child(inset)
	var text_column: VBoxContainer = column(inset, 10) # 多段说明可按源文自然断行。
	text_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return text_column

## 在 [param parent] 中创建 [param accent] 色调的肖像承托，返回居中的裁切区域。
static func art_mount(parent: Container, accent: Color) -> Control:
	var frame := PanelContainer.new() # 主文保持哑光暖灰，肖像只在旁栏获得独立色面。
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate: StyleBoxFlat = surface(tinted(accent, 0.12), tinted(accent, 0.27), 7) # 暗面与铜框、原始角色用色兼容。
	plate.content_margin_top = 13
	plate.content_margin_bottom = 13
	frame.add_theme_stylebox_override(&"panel", plate)
	parent.add_child(frame)
	var center := CenterContainer.new() # 不同角色在同样的可视范围内居中。
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(center)
	var art := Control.new() # 裁切只作用在肖像与角色立绘。
	art.custom_minimum_size = Vector2(218, 218)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.clip_contents = true
	center.add_child(art)
	return art

## 用 [param columns] 个并排的稳定槽位对齐短数值；较长的说明可以完整换行。
static func metric_grid(parent: Container, columns: int = 2) -> GridContainer:
	var grid := GridContainer.new() # 每个槽位的标签和读数在自身列内相邻。
	grid.columns = columns
	grid.add_theme_constant_override(&"h_separation", 22)
	grid.add_theme_constant_override(&"v_separation", 20)
	parent.add_child(grid)
	return grid

## 在 [param parent] 中放入 [param caption] 与 [param value]，并返回可更新的读数。
## [param prominent] 用于首要数值；普通读数也可包含单位、条件或简短说明。
static func metric(parent: GridContainer, caption: String, value: String, prominent: bool = false) -> Label:
	var cell := PanelContainer.new() # 细顶边独立分隔读数，减少横向盒面与字边的干扰。
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge: StyleBoxFlat = surface(METRIC_FILL, METRIC_EDGE, 3) # 冷一点的绿灰读数面与暖暗正文分离。
	edge.set_border_width_all(0)
	edge.border_width_top = 1
	edge.content_margin_left = 7
	edge.content_margin_right = 5
	edge.content_margin_top = 8
	edge.content_margin_bottom = 8
	cell.add_theme_stylebox_override(&"panel", edge)
	parent.add_child(cell)
	var body: VBoxContainer = column(cell, 4) # 标签和读数只留一个紧凑的组内间隔。
	paragraph(body, caption, META_SIZE, METRIC_CAPTION)
	return paragraph(body, value, 29 if prominent else 24, METRIC_INK)

## 当帧移除 [param parent] 的动态子节点，随后释放其本地预览资源。
static func clear(parent: Node) -> void:
	for child: Node in parent.get_children(): # 隐藏页也不会留下旧动画或信号输入。
		parent.remove_child(child)
		child.queue_free()
