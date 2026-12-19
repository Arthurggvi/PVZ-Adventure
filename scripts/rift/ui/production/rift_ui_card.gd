## 共用正式卡面：哑光状态底板、可见页图标、真实文字与输入独立。
extends Button
class_name RiftUiCard

## 标题下方可挂载卡牌共有的数值块。
var _words: VBoxContainer

## [param heading] 标题，[param detail] 明细，[param accent] 品质色，[param dimensions] 最小尺寸；
## [param emblem] 房间插画身份，[param portrait] 基座/弹药/书缩略图身份。
func setup(heading: String,detail: String,accent: Color,dimensions: Vector2,callback: Callable,enabled: bool=true,emblem: String="",portrait: String="",selected: bool=false) -> void:
	custom_minimum_size=dimensions
	clip_contents=true
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	disabled=not enabled
	tooltip_text=heading+"\n"+detail
	for state: String in ["normal","hover","pressed","disabled","focus"]:
		var base: Color=(Color("46372b") if selected else Color("362a22")) if enabled else Color("2d2926")
		if state=="hover":
			base=base.lightened(0.12)
		elif state=="pressed":
			base=base.darkened(0.12)
		var skin:=RiftUiStyle.style(base,(Color("9c825b") if selected else Color("6b5740")) if enabled else Color("51483b"),9)
		if state=="focus":
			skin.draw_center=false
			skin.border_color=Color("c4b08c")
		add_theme_stylebox_override(state,skin)
	var margin:=MarginContainer.new()
	margin.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,12 if dimensions.y>=180 else 9)
	var body:=VBoxContainer.new()
	body.alignment=BoxContainer.ALIGNMENT_CENTER
	body.mouse_filter=Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation",5 if dimensions.y>=180 else 3)
	margin.add_child(body)
	var portrait_texture: Texture2D=RiftUiArt.texture(portrait) if not portrait.is_empty() else null
	if not emblem.is_empty():
		var art:=RiftRoomEmblem.new()
		body.add_child(art)
		art.setup(emblem,accent,116.0)
		_text(body,heading,detail,accent,true,dimensions.y>=180)
	elif portrait_texture!=null:
		var row:=HBoxContainer.new() # 小卡横向图文，避免挤占三行背包。
		row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		row.alignment=BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation",8)
		body.add_child(row)
		var icon:=RiftUiArt.picture(row,portrait,Vector2(68,68))
		icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var words:=VBoxContainer.new()
		words.mouse_filter=Control.MOUSE_FILTER_IGNORE
		words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		words.alignment=BoxContainer.ALIGNMENT_CENTER
		words.add_theme_constant_override("separation",3)
		row.add_child(words)
		_text(words,heading,detail,accent,false,false)
	else:
		_text(body,heading,detail,accent,true,dimensions.y>=180)
	if not enabled:
		body.modulate.a=0.48
	RiftUiFeedback.bind_button(self,margin,"card")
	pressed.connect(callback)
	if not emblem.is_empty():
		RiftUiFeedback.route_card.call_deferred(margin,get_index())

## 稀有度仅强调标题与短色条，不整卡发光。保留原生文本与工具提示。
func _text(parent: VBoxContainer,heading: String,detail: String,accent: Color,centered: bool,large: bool) -> void:
	_words=parent
	var title:=RiftUiStyle.label(parent,heading,29 if large else 23,accent)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	var rule:=ColorRect.new()
	rule.color=Color(accent,0.55)
	rule.custom_minimum_size=Vector2(0,1)
	rule.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)
	if not detail.is_empty():
		var description:=RiftUiStyle.label(parent,detail,22 if large else 19,RiftUiStyle.CREAM)
		description.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT

## [param detail] 真实卡牌或书籍的展示投影。长按只看效果，短按仍执行原操作。
func set_item_details(detail: Dictionary) -> void:
	RiftAssemblyPopover.item_metrics(_words,detail)
	RiftAssemblyHover.bind(self,detail)
	var hold := RiftCommerceHold.new() # 复用原生货品的触屏和长按行为。
	add_child(hold)
	hold.setup(self)

## 创建真实按钮；不在卡牌级缓存所有物种。
static func create(parent: Node,heading: String,detail: String,accent: Color,dimensions: Vector2,callback: Callable,enabled: bool=true,emblem: String="",portrait: String="",selected: bool=false) -> RiftUiCard:
	var node:=RiftUiCard.new()
	parent.add_child(node)
	node.setup(heading,detail,accent,dimensions,callback,enabled,emblem,portrait,selected)
	return node
