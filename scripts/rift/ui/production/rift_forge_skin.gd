## 铁匠工位的无框铸字、通用刻度与真实物件详情。
extends RefCounted
class_name RiftForgeSkin

## 悬停使用与图鉴和背包同源的卡片图示。
const ReadoutData:=preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")
## 工位开放式按钮和只读详情沿用同一套字面反馈。
const Ink:=preload("res://scripts/rift/ui/production/rift_forge_ink_action.gd")

## [param parent] 宿主，[param caption] 短操作，[param call] 原生点击回调，[param px] 字号，[param top] 字面上方可点的实体高度。
static func ink(parent: Control,caption: String,call: Callable,px: int=18,top: float=0.0) -> Ink:
	var button:=Ink.new() # 本身只提供热区和刻字，模型或结果同一处显示。
	parent.add_child(button)
	button.build(px,top)
	button.text=caption
	if call.is_valid(): button.pressed.connect(call)
	return button

## [param node] 要摆放的标签或按钮，[param at] 左上角，[param extent] 固定设计尺寸。
static func place(node: Control,at: Vector2,extent: Vector2) -> void:
	node.position=at
	node.size=extent

## [param parent] 父控件，[param caption] 文字，[param px] 字号，[param tint] 文字颜色。
static func label(parent: Control,caption: String,px: int=19,tint: Color=Color("eadbbb")) -> Label:
	var out:=RiftUiStyle.label(parent,caption,px,tint) # 描边使文字在铜皮和木面上都可辨。
	out.add_theme_constant_override("outline_size",3)
	out.add_theme_color_override("font_outline_color",Color("29251e"))
	out.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	return out

## [param b] 目标按钮，[param payload] 详情，[param pointer_hint] 是否在鼠标停留时自动展开。工具仍可长按读说明。
static func info(b: Button,payload: Dictionary,pointer_hint: bool=true) -> void:
	var detail: Dictionary=payload # 铭牌、工具与书保留自己的详情结构。
	if str(payload.get("kind","")) in ["base","projectile"]:
		detail={"kind":"readout","title":payload.name,"color":payload.color,"readout":ReadoutData.assembly(payload)} # 真卡名称不在标题拼进副本号。
	if not b.has_meta("forge_hint"):
		b.set_meta("forge_hint",true)
		if pointer_hint: RiftAssemblyHover.bind(b,detail)
		var hold:=RiftCommerceHold.new() # 控制长按消费点击。
		b.add_child(hold)
		hold.setup(b)
	RiftAssemblyHover.change(b,detail)

## [param host] 原生控件，[param key] 背包已有图案或库存纸面，[param pixels] 显示尺寸。
## 返回不拦截点击的图形，用在工序余量和材料结算上。
static func stamp(host: Control,key: String,pixels: int) -> Control:
	var size:=Vector2(pixels,pixels) # 同一方形口径保持两侧基线稳定。
	match key:
		"book": return RiftUiArt.picture(host,"book",size)
		"stars","affix","slots": return RiftAssemblyGlyph.marks(host,key,1,1,[],pixels-3)
	return RiftAssemblyGlyph.icon(host,key,pixels)
