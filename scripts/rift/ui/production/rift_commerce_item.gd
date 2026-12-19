## 没有方框的实物按钮；固定命中范围，立绘轻抬，长按查看且不会触发松手操作。
extends Button
class_name RiftCommerceItem

## 长按已进入详情；正常点击与长按互斥。
signal held
## 动画器可读取或复制的可见立绘。
var art: TextureRect
## 手写价签或当前物料用途。
var _price: Label
## 大展品和横排抽屉才显示的名称。
var _caption: Label
## 此物品的品质，常态不发光。
var _tint: Color=Color("d6ba83")
## 当前选中状态。
var _selected: bool=false
## 本次完整名称，用于详情与可访问文本。
var _title: String=""
## 仅第一次初始化时安装的手势服务。
var _hold: RiftCommerceHold
## 标记悬停服务只绑定一次。
var _hint_bound: bool=false
## 当前立绘的基础位置。
var _rest: Vector2
## 立绘悬停的独立补间，不改变整个命中范围。
var _hover: Tween

## [param texture] 实物图，[param title] 真实名称，[param tint] 品质，[param detail] 完整属性，[param price] 常驻价格。可原位反复更新。
func setup(texture: Texture2D,title: String,tint: Color,detail: String="",price: String="") -> void:
	if art==null: _mount()
	_tint=tint
	_title=title
	art.texture=texture
	_caption.text=title
	set_price(price)
	var payload: Dictionary={"kind":"fact","title":title,"body":detail if not detail.is_empty() else title} # 只展示可公开数据。
	if not _hint_bound and RiftAssemblyHover.find_for(self)!=null:
		RiftAssemblyHover.bind(self,payload)
		_hint_bound=true
	RiftAssemblyHover.change(self,payload)
	_layout()
	queue_redraw()

## 只安装一次节点和信号，避免加工后叠加手势和声音。
func _mount() -> void:
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	focus_mode=Control.FOCUS_ALL
	for state: String in ["normal","hover","pressed","disabled","focus"]: # 实物无面板边框。
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	art=TextureRect.new()
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(art)
	_caption=_label(21)
	_price=_label(22)
	_hold=RiftCommerceHold.new()
	add_child(_hold)
	_hold.setup(self)
	_hold.held.connect(held.emit)
	resized.connect(_layout)
	mouse_entered.connect(_lift.bind(-5.0))
	mouse_exited.connect(_lift.bind(0.0))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

## [param px] 字号。无输入阻挡的浅色木面标签。
func _label(px: int) -> Label:
	var label:=Label.new() # 描边提升木纹上的易读性。
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",Color("f2e1bc"))
	label.add_theme_color_override("font_outline_color",Color("271d16"))
	label.add_theme_constant_override("outline_size",5)
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(label)
	return label

## 横向抽屉显示名称，桌面小物仅保留价签；大物件占据主体空间。
func _layout() -> void:
	if art==null: return
	var wide: bool=size.x>size.y*1.7 and size.y<170 # 横排库存不浪费空白。
	var large: bool=size.y>250 # 中心大图才常驻品名。
	_caption.visible=wide or large or art.texture==null
	if wide:
		art.position=Vector2(8,8)
		art.size=Vector2(size.y-16,size.y-16)
		_caption.position=Vector2(size.y+8,8)
		_caption.size=Vector2(maxf(40,size.x-size.y-16),size.y-16)
		_caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
		_price.hide()
	else:
		var foot: float=38.0 if large else (32.0 if not _price.text.is_empty() else 12.0) # 给必要文字保留独立落点。
		art.position=Vector2(12,4)
		art.size=Vector2(maxf(1,size.x-24),maxf(1,size.y-foot-8))
		_caption.position=Vector2(0,size.y-40 if large else size.y*.4)
		_caption.size=Vector2(size.x,36)
		_caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		_caption.add_theme_font_size_override("font_size",27 if large else 19)
		_price.position=Vector2(0,size.y-34)
		_price.size=Vector2(size.x,32)
		_price.visible=not _price.text.is_empty()
	_rest=art.position
	queue_redraw()

## [param value] 报价或物料标记；空值不留文本区。
func set_price(value: String) -> void:
	if _price==null: return
	_price.text=value
	_price.visible=not value.is_empty()
	_layout()

## [param value] 当前选择。品质仅以脚下小段光圈提示。
func set_selected(value: bool) -> void:
	_selected=value
	queue_redraw()

## 返回与当前立绘大小一致的独立副本；调用方拥有其生命周期。
func ghost() -> TextureRect:
	var copy:=TextureRect.new() # 不复制输入、文字、详情或业务信号。
	copy.texture=art.texture
	copy.size=art.size
	copy.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	copy.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	copy.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return copy

## [param offset] 相对原位的轻抬量，不叠加上一次的未完位移。
func _lift(offset: float) -> void:
	if not is_instance_valid(art) or disabled: return
	if _hover!=null and _hover.is_valid(): _hover.kill()
	_hover=create_tween()
	_hover.tween_property(art,"position",_rest+Vector2(0,offset),.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## 画出低对比接地阴影和选态；静止时不启用逐帧刷新。
func _draw() -> void:
	if art==null: return
	var center:=Vector2(size.x*.5,size.y-36) # 阴影保持贴地。
	if size.x>size.y*1.7 and size.y<170: center=Vector2(size.y*.5,size.y-14)
	if art.texture!=null:
		draw_set_transform(center,0,Vector2(1,.20))
		draw_circle(Vector2.ZERO,minf(54,size.x*.32),Color(0,0,0,.24))
		if _selected or has_focus(): draw_arc(Vector2.ZERO,minf(65,size.x*.38),.1,PI-.1,28,Color(_tint,.75),3,true)
		draw_set_transform(Vector2.ZERO)
