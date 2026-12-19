## 乱流共享视觉令牌与轻量控件工厂；不拥有玩法数据或全局缓存。
extends RefCounted
class_name RiftUiStyle

## 暖纸、木色、金属描边及品质颜色。
const INK: Color=Color("36271c")
const PAPER: Color=Color("dfc18c")
const GOLD: Color=Color("c4b08c")
const CREAM: Color=Color("e3d7c1")
const WOOD: Color=Color("49382b")
const TIER: Array[Color]=[Color("b4b6aa"),Color("92b0c4"),Color("b69bc8"),Color("d0b07c")]

## 本场景独占主题；共享原项目字体，不复制字体文件。
static func make_theme() -> Theme:
	var theme:=preload("res://scripts/adventure/island_ui.gd").make_theme() # 复用中文字体回退。
	theme.default_font_size=25
	theme.set_color("font_color","Label",CREAM)
	for name: String in ["normal","hover","pressed","disabled","focus"]: # 按钮各状态。
		var fill: Color={"normal":WOOD,"hover":Color("6c5038"),"pressed":Color("2e261d"),"disabled":Color("3b3833"),"focus":Color("6c5038")}[name]
		var fallback: StyleBoxFlat=style(fill,Color("8b7657") if name=="hover" or name=="focus" else Color("66533d"),8)
		if name=="focus":
			fallback.draw_center=false
		theme.set_stylebox(name,"Button",fallback)
	theme.set_color("font_color","Button",CREAM)
	theme.set_color("font_hover_color","Button",Color("f1e6d0"))
	theme.set_color("font_disabled_color","Button",Color("8c8377"))
	theme.set_stylebox("panel","PanelContainer",style(Color("32271f"),Color("66533d"),10))
	theme.set_constant("separation","VBoxContainer",12)
	theme.set_constant("separation","HBoxContainer",12)
	return theme

## [param fill] 底色，[param edge] 描边，[param radius] 圆角。独立样式无纹理依赖。
static func style(fill: Color,edge: Color,radius: int=8) -> StyleBoxFlat:
	var result:=StyleBoxFlat.new() # 独立可编辑样式。
	result.bg_color=fill
	result.border_color=edge
	result.set_border_width_all(2)
	result.set_corner_radius_all(radius)
	result.content_margin_left=14
	result.content_margin_right=14
	result.content_margin_top=8
	result.content_margin_bottom=8
	return result

## [param parent] 宿主，[param text] 可读内容，[param font_size] 设计字号，[param color] 可选颜色。
static func label(parent: Node,text: String,font_size: int=25,color: Color=CREAM) -> Label:
	var node:=Label.new() # 原生文字层，不烘焙文本。
	node.text=text
	node.autowrap_mode=TextServer.AUTOWRAP_OFF if parent is HBoxContainer else TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size",font_size)
	node.add_theme_color_override("font_color",color)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

## [param parent] 宿主，[param text] 行动，[param callback] 真实意图，[param enabled] 可操作性。
static func button(parent: Node,text: String,callback: Callable,enabled: bool=true) -> Button:
	var node:=Button.new() # 统一触屏热区。
	node.text=text
	node.custom_minimum_size=Vector2(0,54)
	node.autowrap_mode=TextServer.AUTOWRAP_OFF
	node.disabled=not enabled
	RiftUiFeedback.bind_button(node)
	node.pressed.connect(callback)
	parent.add_child(node)
	return node

## [param parent] 纵向唯一滚动区宿主；用于物品页，不用于路线卡。
static func scroll(parent: Node) -> VBoxContainer:
	var scroll_box:=ScrollContainer.new() # 限制横向滚动。
	scroll_box.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll_box.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll_box)
	var body:=VBoxContainer.new() # 当前页内容。
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll_box.add_child(body)
	return body

## [param parent] 旧节点宿主；立即移出输入树，延迟释放。
static func clear(parent: Node) -> void:
	for child: Node in parent.get_children(): # 不留旧信号控件。
		parent.remove_child(child)
		child.queue_free()
