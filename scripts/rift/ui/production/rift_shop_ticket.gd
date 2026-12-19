## 实体货品的透明命中区。价签、选中箭头和焦点框独立于三维印画。
extends Button

## [param active] 指针或键盘正在检视此货位；同一来源重复到达不重启轻抬。
signal attention_changed(active: bool)

## 货位下方的短标牌。
var tag: Label
## 卡边和标签采用的品质色。
var tint: Color
## 灯下所对应的货位。
var selected: bool=false
## 货架价签贴在真实支座前；抽屉沿用同一种铜纹但保留长标签空间。
var _shelf: bool=false
## 指出当前热区是否需要亮边或实体反馈。
var _attention: bool=false

## [param detail] 卡片或书的详情载荷，[param price] 常驻价签，[param accent] 印记颜色，[param shelf] 是否在实体货托前。
func setup(detail: Dictionary,price: String,accent: Color,shelf: bool=false) -> void:
	tint=accent
	_shelf=shelf
	accessibility_name="%s %s"%[str(detail.get("title","")),price]
	focus_mode=Control.FOCUS_ALL
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	for style: String in ["normal","hover","pressed","disabled","focus"]: # 保持三维货品可见。
		add_theme_stylebox_override(style,StyleBoxEmpty.new())
	tag=Label.new()
	tag.text=price
	tag.mouse_filter=Control.MOUSE_FILTER_IGNORE
	tag.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tag.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size",Global.mobile.font_size(18,23,27))
	tag.add_theme_color_override("font_color",Color("#e8d7ac"))
	tag.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(tag)
	resized.connect(_layout)
	_layout()
	RiftAssemblyHover.bind(self,detail)
	var hold:=RiftCommerceHold.new() # 长按后消费按钮的释放。
	add_child(hold)
	hold.setup(self)
	for change: Signal in [focus_entered,focus_exited,mouse_entered,mouse_exited]: # 不使用空闲帧刷新。
		change.connect(_light)

## 将标签钉在命中框下沿。
func _layout() -> void:
	var height := 40.0 if Global.mobile.enabled else 26.0 # 价格标签与原货托中心对齐。
	tag.position=Vector2(3,size.y-16-height*.5)
	tag.size=Vector2(size.x-6,height)

## 亮边和实物都沿用同一个原生鼠标或焦点状态。
func _light() -> void:
	var active: bool=is_hovered() or has_focus() # 指针离开时仍保留键盘选中的检视感。
	if active!=_attention:
		_attention=active
		attention_changed.emit(active)
	queue_redraw()

## [param active] 此牌是否对应当前托盘选择。
func set_selected(active: bool) -> void:
	if active==selected:
		return
	selected=active
	queue_redraw()

## 画价牌阴影、铜钉和选态；同一控件可作抽屉册号标签。
func _draw() -> void:
	if tag==null: return
	var half: float=minf(size.x*.49,maxf(43.0 if _shelf else 40.0,tag.get_minimum_size().x*.5+12.0)) # 抽屉的名称保留与原标签相同空间。
	if Global.mobile.enabled:
		half=minf(size.x*.49,maxf(65.0,half))
	var at:=Vector2(size.x*.5,size.y-16) # 价签正钉在货托前缘下方。
	var rise := 19.0 if Global.mobile.enabled else 12.0 # 增高底板，避免数字压到折边。
	var plate:=Rect2(at-Vector2(half,rise),Vector2(half*2,rise*2)) # 给阳光数字保留独立深色底。
	var brass:=Color("bda579") if selected or _attention else Color("796648") # 悬停只强调当前格。
	var skin:=StyleBoxFlat.new() # 描边连续压在原有木色旁边。
	skin.bg_color=Color("353e31") if selected else (Color("38352a") if _attention else Color("30291f"))
	skin.border_color=brass
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(3)
	skin.shadow_color=Color(.09,.055,.035,.35)
	skin.shadow_size=2
	skin.shadow_offset=Vector2(0,2)
	draw_style_box(skin,plate)
	for side: float in [-1.0,1.0]: # 两只固定铜钉压住价签，边光与纸芯一致。
		draw_circle(at+Vector2(side*(half-6.0),0),1.35,brass)
	if selected or has_focus():
		draw_line(at+Vector2(-17,rise),at+Vector2(17,rise),brass.lerp(tint,.22),2,true)
