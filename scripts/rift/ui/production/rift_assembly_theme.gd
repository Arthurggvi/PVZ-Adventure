## 背包专用视觉令牌。字体按设备系统解析，不重复导入字体文件。
extends RefCounted
class_name RiftAssemblyTheme

const TEXT: Color=Color("e9e1d4")
const MUTED: Color=Color("b4a794")
const DIM: Color=Color("9c8e7a")
const GOLD: Color=Color("d7b882")
const LINE: Color=Color("4d4135")
const TIER: Array[Color]=[Color("c9c4b8"),Color("8fb5d1"),Color("bb9ed5"),Color("e0bb78")]
const SEMANTIC: Dictionary={"damage":Color("db8f7d"),"heal":Color("93b88a"),"ice":Color("92c9dc"),"capacity":Color("ceb47f"),"special":Color("aca2d5"),"fire":Color("daa16b"),"speed":Color("a7c4ba"),"defense":Color("a6bac8"),"economy":Color("dbc38e"),"link":Color("b4acd7"),"death":Color("ba9eaf"),"control":Color("91bdc3"),"positive":Color("9bc39b"),"negative":Color("cf8278")}

static func create() -> Theme:
	var result:=Theme.new()
	var normal:=SystemFont.new()
	normal.font_names=PackedStringArray(["Noto Sans SC","Microsoft YaHei","Noto Sans CJK SC","sans-serif"])
	normal.font_weight=400
	var fallback:=load("res://assets/fonts/方正少儿_GBK.ttf") as Font
	if fallback!=null: normal.fallbacks=[fallback]
	var medium:=normal.duplicate() as SystemFont
	medium.font_weight=600
	var numbers:=SystemFont.new()
	numbers.font_names=PackedStringArray(["Cascadia Mono","Roboto Mono","monospace"])
	numbers.font_weight=500
	numbers.fallbacks=[normal]
	result.default_font=normal
	result.default_font_size=20
	result.set_font("font","Button",medium)
	result.set_font("normal_font","RichTextLabel",normal)
	result.set_font("bold_font","RichTextLabel",medium)
	result.set_type_variation("AssemblyHeading","Label")
	result.set_type_variation("AssemblyNumber","Label")
	result.set_font("font","AssemblyHeading",medium)
	result.set_font("font","AssemblyNumber",numbers)
	for kind: String in ["Label","Button","OptionButton","RichTextLabel"]:
		result.set_color("font_color",kind,TEXT)
	result.set_color("default_color","RichTextLabel",TEXT)
	result.set_color("font_disabled_color","Button",DIM)
	result.set_color("font_hover_color","Button",Color("f2e7d3"))
	for key: String in ["normal","hover","pressed","disabled","focus"]:
		var panel:=flat({"normal":Color("382e25"),"hover":Color("504031"),"pressed":Color("49392c"),"disabled":Color("25211e"),"focus":Color(0,0,0,0)}[key],LINE,5)
		if key=="focus":
			panel.draw_center=false
			panel.border_color=GOLD
		result.set_stylebox(key,"Button",panel)
		result.set_stylebox(key,"OptionButton",panel)
	var track:=flat(Color("201a16"),Color(0,0,0,0),4)
	var grab:=flat(Color("76634d"),Color(0,0,0,0),4)
	track.content_margin_left=3
	track.content_margin_right=3
	grab.content_margin_left=3
	grab.content_margin_right=3
	result.set_stylebox("scroll","VScrollBar",track)
	for key: String in ["grabber","grabber_highlight","grabber_pressed"]: result.set_stylebox(key,"VScrollBar",grab)
	result.set_stylebox("panel","PanelContainer",flat(Color("251f1b"),LINE,4))
	result.set_constant("separation","HBoxContainer",8)
	result.set_constant("separation","VBoxContainer",8)
	return result

static func flat(fill: Color,edge: Color=Color(0,0,0,0),radius: int=5) -> StyleBoxFlat:
	var panel:=StyleBoxFlat.new()
	panel.bg_color=fill
	panel.border_color=edge
	panel.set_border_width_all(1 if edge.a>0 else 0)
	panel.set_corner_radius_all(radius)
	panel.content_margin_left=8
	panel.content_margin_right=8
	panel.content_margin_top=4
	panel.content_margin_bottom=4
	return panel

static func tier(score: int) -> Color:
	return TIER[clampi(RiftRarity.tier(score),0,3)]

static func rarity(score: int) -> String:
	var grade: int=RiftRarity.tier(score)
	return Global.localization.text("rift.rarity.%s" % RiftRarity.IDS[grade], RiftRarity.LABELS[grade]) if grade >= 0 else Global.localization.text("rift.rarity.unknown", "未配置")

static func color(key: String) -> Color:
	return SEMANTIC.get(key,TEXT)

static func heading(parent: Node,value: String,px: int=26,tint: Color=TEXT) -> Label:
	var node:=RiftUiStyle.label(parent,value,px,tint)
	node.theme_type_variation=&"AssemblyHeading"
	return node

static func number(parent: Node,value: String,px: int=30,tint: Color=TEXT) -> Label:
	var node:=RiftUiStyle.label(parent,value,px,tint)
	node.theme_type_variation=&"AssemblyNumber"
	node.autowrap_mode=TextServer.AUTOWRAP_OFF
	return node

static func rule(parent: Node) -> void:
	var line:=ColorRect.new()
	line.color=LINE
	line.custom_minimum_size.y=1
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

static func rich(parent: Node,content: String,px: int=20) -> RichTextLabel:
	var label:=RichTextLabel.new()
	label.bbcode_enabled=true
	label.fit_content=true
	label.scroll_active=false
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("normal_font_size",px)
	label.add_theme_font_size_override("bold_font_size",px)
	label.add_theme_color_override("default_color",TEXT)
	label.text=content
	parent.add_child(label)
	return label

static func emphasis(value: String,key: String) -> String:
	return "[color=#"+color(key).to_html(false)+"][b]"+value+"[/b][/color]"

## [param menu] 保留原生菜单的滚动、选择和取消。物料匣与行囊使用相同的深木色和触摸行距。
static func mobile_menu(menu: PopupMenu) -> void:
	var background := flat(Color("251f1b"), GOLD, 8) # 为首尾选项留出完整行距。
	background.content_margin_top = 10
	background.content_margin_bottom = 10
	menu.add_theme_stylebox_override("panel", background)
	menu.add_theme_stylebox_override("hover", flat(Color("55432c"), Color.TRANSPARENT, 5))
	menu.add_theme_color_override("font_color", TEXT)
	menu.add_theme_color_override("font_hover_color", Color("ffdfa8"))
	menu.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 23, 28))
	menu.add_theme_constant_override("v_separation", 24)
	menu.add_theme_constant_override("h_separation", 10)

## 收据及旧存档文本保持源语言，展示层才解析语言。
static func source_rarity(score: int) -> String:
	var grade: int = RiftRarity.tier(score)
	return RiftRarity.LABELS[grade] if grade >= 0 else "未配置"
