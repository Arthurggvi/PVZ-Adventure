## 极简标题与页边距，容量含义按需访问。
extends RefCounted
class_name RiftAssemblyChrome

static func header(host: Node,compact: bool,close: Callable) -> Label:
	var row:=HBoxContainer.new()
	host.add_child(row)
	RiftAssemblyTheme.heading(row,"构筑背包",29 if compact else 34)
	var spacer:=Control.new()
	spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var b:=Button.new()
	row.add_child(b)
	b.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color(0,0,0,0)))
	var content:=HBoxContainer.new()
	content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RiftAssemblyGlyph.icon(content,"capacity",24 if compact else 28)
	var capacity:=RiftAssemblyTheme.number(content,"",23 if compact else 27,RiftAssemblyTheme.GOLD)
	b.custom_minimum_size=Vector2(142 if compact else 168,40)
	RiftAssemblyHover.bind(b,{"kind":"fact","title":"战场容量","body":"限制战斗部署，不限制收纳物品数量。"},true)
	var button:=RiftUiStyle.button(row,Global.localization.revision_text("ui.rift.ui.production.rift_assembly_chrome.header", "返回"),close)
	button.custom_minimum_size.y=38 if compact else 44
	button.add_theme_font_size_override("font_size",18 if compact else 21)
	button.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color(0,0,0,0)))
	return capacity

static func separator(host: Node) -> void:
	var space:=Control.new()
	space.custom_minimum_size.x=1
	space.mouse_filter=Control.MOUSE_FILTER_IGNORE
	host.add_child(space)

## 同一对基座切换按钮供旅程袋体和备战装配视图复用。
static func base_navigation(host: Node,compact: bool,change: Callable) -> void:
	var nav:=HBoxContainer.new()
	nav.alignment=BoxContainer.ALIGNMENT_CENTER
	host.add_child(nav)
	for direction: int in [-1,1]:
		var b:=RiftUiStyle.button(nav,"‹" if direction<0 else "›",change.bind(direction))
		b.custom_minimum_size=Vector2(48,39 if not compact else 32)
		RiftAssemblyHover.bind(b,{"kind":"fact","title":"上一株" if direction<0 else "下一株","body":"切换当前展示基座。"})
		b.add_theme_font_size_override("font_size",19 if not compact else 16)
		b.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color(0,0,0,0)))

## 创建现有三栏布局；只负责节点结构，输入信号及数据仍由控制器绑定。
static func panes(host: Control,compact: bool,close: Callable) -> Dictionary:
	host.add_theme_constant_override("separation",12 if not compact else 8)
	var capacity: Label=header(host,compact,close)
	var split:=HBoxContainer.new()
	split.add_theme_constant_override("separation",18 if not compact else 10)
	split.size_flags_vertical=Control.SIZE_EXPAND_FILL
	host.add_child(split)
	var collection:=RiftAssemblyCollection.new()
	collection.custom_minimum_size.x=260 if compact else 350
	split.add_child(collection)
	separator(split)
	var center:=VBoxContainer.new()
	center.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation",3)
	split.add_child(center)
	var stage:=RiftAssemblyStage.new()
	center.add_child(stage)
	separator(split)
	var detail:=RiftAssemblyInspector.new()
	detail.custom_minimum_size.x=240 if compact else 300
	split.add_child(detail)
	return {"capacity":capacity,"collection":collection,"stage":stage,"detail":detail}
