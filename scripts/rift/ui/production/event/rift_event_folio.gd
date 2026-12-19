## 事件纸页的排版和纸张外观。内容自然收紧，长文保留同一阅读列。
extends Control

## 以选关舞台为单位的纸宽、边距和最高可视区。
const WIDTH: float = 946.0
const INSET: Vector2 = Vector2(62.0,48.0)
const MAX_HEIGHT: float = 810.0
## 正文和辅助墨色在浅纸上保持可读对比。
const INK: Color = Color("282e24")
const MUTED: Color = Color("605849")
const ACTION: Color = Color("38483b")

## 标题、正文和可操作内容的同一列。
var content: VBoxContainer
## 超长章节也能在同一张纸上完整阅读。
var scroll: ScrollContainer
## 双层纸边及落桌阴影，只在尺寸变动时重画。
var _stock: StyleBoxFlat
var _underleaf: StyleBoxFlat
## 纸面的明暗渐变。
var _light: TextureRect
## 布局改变的短补间，视口缩放不重新播放。
var _sizing: Tween
## 已经在靠近的高度，容器重排触发同一尺寸时不再启动补间。
var _target_height: float
## 纸的静止左边与中心线。
var _at: Vector2

## [param at] 纸页左侧及垂直中心，采用与实体路线牌相同的舞台坐标。
func setup(at: Vector2) -> void:
	_at = at
	position = Vector2(at.x,at.y-200.0)
	size = Vector2(1060 if Global.mobile.enabled else WIDTH,400.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stock = RiftAssemblyTheme.flat(Color("e5d8ba"),Color("c9b88f"),5)
	_stock.shadow_color = Color("#10140cb3")
	_stock.shadow_size = 34
	_stock.shadow_offset = Vector2(2,18)
	_underleaf = RiftAssemblyTheme.flat(Color("ab9874"),Color("c2ad83"),4)
	_light = TextureRect.new()
	_light.position = Vector2(3,3)
	_light.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_light.name = "PaperLight"
	var tone := Gradient.new() # 桌灯从左上落在纸面，边缘仍保留温暖的旧纸色。
	tone.colors = PackedColorArray([Color("f3ead3"),Color("e4d6b7")])
	var ramp := GradientTexture2D.new() # 低分辨率线性渐层，只占一张很小的纹理。
	ramp.gradient = tone
	ramp.width = 64
	ramp.height = 64
	ramp.fill_to = Vector2(.82,1)
	_light.texture = ramp
	add_child(_light)
	scroll = ScrollContainer.new()
	scroll.name = "ReadingArea"
	if Global.mobile.enabled:
		scroll.scroll_deadzone = 9
	scroll.position = INSET
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.follow_focus = true
	add_child(scroll)
	content = VBoxContainer.new()
	content.name = "TextColumn"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation",16)
	scroll.add_child(content)
	resized.connect(_layout)
	content.minimum_size_changed.connect(fit)
	_layout()

## 根据字形与段落的实际高度收纸，不给短事件留出大块无意义空白。
func fit() -> void:
	var height: float = clampf(ceilf(content.get_combined_minimum_size().y)+2.0*INSET.y+5.0,322.0,MAX_HEIGHT) # 给字体整像素取整留余量。
	if is_equal_approx(_target_height,height):
		return
	_target_height = height
	if _sizing!=null and _sizing.is_running():
		_sizing.kill()
	if absf(size.y-height)<1.0:
		return
	_sizing = create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_sizing.tween_property(self,"size:y",height,.23)
	_sizing.tween_property(self,"position:y",_at.y-height*.5,.23)

## 垂直缩放时滚动区与纸边保持同一边距。
func _layout() -> void:
	_light.size = size-Vector2(6,6)
	scroll.size = size-2.0*INSET
	queue_redraw()

## 叠纸和一根细书脊，纸面阴影与玻璃温室的方向一致。
func _draw() -> void:
	if _stock==null:
		return
	draw_style_box(_underleaf,Rect2(Vector2(5,8),size-Vector2(0,3)))
	draw_style_box(_stock,Rect2(Vector2.ZERO,size))

## [param host] 阅读列，[param text] 已公开的段落，[param px] 舞台字号，[param ink] 纸上墨色。
static func words(host: Control,text: String,px: int,ink: Color=INK) -> Label:
	var label := Label.new() # 固定宽度下自由换行，两段之间留足呼吸。
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",Global.mobile.font_size(px,maxi(px,33),maxi(43,px)))
	label.add_theme_color_override("font_color",ink)
	label.add_theme_constant_override("line_spacing",11)
	host.add_child(label)
	return label

## [param host] 页内操作区，[param text] 实际选择，[param action] 经原生按钮发送的意图。
static func link(host: Control,text: String,action: Callable=Callable()) -> Button:
	var button := Button.new() # 带键盘焦点的书页行动，触摸热区与可见行一致。
	button.text = text
	button.custom_minimum_size.y = 96 if Global.mobile.enabled else 62
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",Global.mobile.font_size(29,35,43))
	for mode: String in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]: # 悬停和键盘使用同样的墨色。
		button.add_theme_color_override(mode,ACTION)
	button.add_theme_color_override("font_disabled_color",Color("928673"))
	button.add_theme_stylebox_override("normal",_line(Color("#88653313") if Global.mobile.enabled else Color.TRANSPARENT,Color("#786b4960") if Global.mobile.enabled else Color("#786b492e")))
	button.add_theme_stylebox_override("hover",_line(Color("#59654812"),Color("818860")))
	button.add_theme_stylebox_override("pressed",_line(Color("#59654823"),Color("586644")))
	button.add_theme_stylebox_override("focus",_line(Color.TRANSPARENT,Color("526953")))
	button.add_theme_stylebox_override("disabled",_line(Color.TRANSPARENT,Color("#786b4924")))
	host.add_child(button)
	if action.is_valid():
		button.pressed.connect(action)
	return button

## [param fill] 行的底色，[param line] 边缘细线。静止时不会形成厚重按钮框。
static func _line(fill: Color,line: Color) -> StyleBoxFlat:
	var skin := RiftAssemblyTheme.flat(fill,line,3) # 仅保留下沿的书签式强调。
	skin.set_border_width_all(0)
	skin.border_width_bottom = 1
	skin.content_margin_left = 12
	skin.content_margin_right = 12
	skin.content_margin_top = 8
	skin.content_margin_bottom = 8
	return skin

## [param copy] 配置中的叙事或谜题提示。按段落及自然句停顿，保留引号和原标点。
static func sentences(copy: String) -> PackedStringArray:
	var beats := PackedStringArray() # 每段只出现一次，换行从一开始就排好。
	var pending: String = "" # 暂存正在输入的一句话。
	for character: String in copy.replace("\\n","\n"): # 保留资源里已有的显式分段。
		if character=="\n":
			if not pending.strip_edges().is_empty():
				beats.append(pending.strip_edges())
			pending = ""
			continue
		if not pending.is_empty() and (pending[-1] in ["。","！","？","」","”"]) and character not in ["」","”","。","！","？"]:
			beats.append(pending.strip_edges())
			pending = ""
		pending += character
	if not pending.strip_edges().is_empty():
		beats.append(pending.strip_edges())
	return beats
