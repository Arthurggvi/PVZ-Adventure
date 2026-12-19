## 压在原生暂停石牌后面的电话特写。左页是实拍的后台，右页留给应答。长停只保留一张静止的画。
extends Node2D

## 按下退场时，从对白原文取整张退票收据。
const Book := preload("res://scripts/adventure/carnival/libretto.gd")
## 与正片共用手绘原画、视线和七张嘴片。
const Shutter := preload("res://scripts/adventure/carnival/shutter.gd")
## 影厅宋体和珠光。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 每句按前后两次曝光安排。语气重音由嘴片和眼神承担。
const PAIRS := {
	&"PA01": [&"anchor",&"ma"], &"PA02": [&"check",&"peek"], &"PA03": [&"pulse",&"peek"],
	&"PA04": [&"ohdear",&"tantrum"], &"PA05": [&"breakroom",&"tantrum"], &"PA06": [&"quiet",&"peek"],
	&"EX01": [&"loophole",&"payday"], &"EX02": [&"ohdear",&"breakroom"],
	&"EX03": [&"small",&"tantrum"], &"EX04": [&"brim",&"peek"], &"EX05": [&"breakroom",&"anchor"],
	&"EX06": [&"check",&"genuine"],
}
## 断行字位，零表示整行居中。只在停顿和语意之间另起一行。
const BREAKS := {
	&"PA01_02":4, &"PA02_01":3, &"PA02_02":2, &"PA03_02":7, &"PA04_02":3,
	&"PA05_01":3, &"PA05_02":3, &"PA06_02":3,
	&"EX02_02":2, &"EX03_02":3, &"EX04_02":4,
}
## 石牌浮雕的局部上漆材质，不改菜单的原始纹理。
const METAL := preload("res://scripts/adventure/carnival/receiver.gdshader")
## 画框在虚拟电影画幅中的屏幕尺寸。
const PANEL := Vector2(823,613)
## 跨切镜连续对眼的摄影机。
var _portrait := Shutter.new()
## 骷髅眼睛的小灯。退场时整套材质随本局菜单销毁。
var _skull := ShaderMaterial.new()
## 两个原生命令键共用暗红背漆。
var _rest: StyleBoxFlat
## 经过或手柄聚焦时亮起的朱漆。
var _fired: StyleBoxFlat
## 画框从左侧闯入时的轴点。
var _axis := Vector2.ZERO
## 侧门向右上挑的角度。
var _angle := 0.0
## 声音爆破时稍稍撑大的画幅。
var _punch := 0.0
## 右页的字幕。干音停下后仍保留最后几个字。
var _copy := ""
## 从第几个字开始换行。
var _split := 0
## 断开的一刻，画上大号咔嗒纹。
var _slam := false
## 点得比她说得快时，退票收条上把两句话一起印出来。不补播被切掉的声音。
var _receipt: Array = []
## 每次只画一条背绳，跟着听筒画框抖动。
var _wire := PackedVector2Array()

## 只装饰传入的 [param panel] 和原生返回键。两层均为直通输入，不占用底层音量和点击事件。
func hang(panel: BattlePauseMenu) -> void:
	_skull.shader = METAL
	_skull.set_shader_parameter(&"telephone",true)
	if panel.material==null:
		panel.material = _skull
	var back := panel.get_node(^"Return") as TextureButton # 原生返回游戏按钮与暂停板同一副铸模。
	if back.material==null:
		var base := ShaderMaterial.new() # 不给底座添另一双眼睛。
		base.shader = METAL
		back.material = base
	_switchboard(panel)
	_portrait.size = PANEL
	_portrait.pivot_offset = PANEL*0.5
	add_child(_portrait)
	_fit()
	get_viewport().size_changed.connect(_fit)
	for i: int in 275: # 黑胶电话线用弯曲的螺旋松垂到桌下。
		var t := float(i)/274.0 # 从听筒到接线口。
		var curl := t*TAU*16.0 # 连续绕过十六圈。
		_wire.append(Vector2(278+1351*t+15.0*sin(curl),621+229*sin(PI*t)+117*t+13.0*cos(curl)))

## [param label] 仍显示原菜单的本地化文本。[param size] 和 [param color] 只改字面。
## 印版字库没有收的译文沿用原字体，长译文由原布局排版。
func _type(label: Label, size: int, color: Color) -> void:
	label.add_theme_color_override(&"font_color",color)
	label.add_theme_color_override(&"font_shadow_color",Color.TRANSPARENT)
	label.add_theme_color_override(&"font_outline_color",Color("1a0514"))
	label.add_theme_constant_override(&"outline_size",0)
	for i: int in label.text.length(): # 特别留意运行时在返回地图和主菜单间替换的几个字。
		if not Art.TYPE.has_char(label.text.unicode_at(i)):
			return
	if label.text.length()<=4:
		label.add_theme_font_override(&"font",Art.TYPE)
		label.add_theme_font_size_override(&"font_size",size)

## [param tint] 是漆面，[param edge] 是压边。[param depth] 为槽宽，保留原生按钮和滑块的命中区。
func _lacquer(tint: Color, edge: Color, depth := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new() # 菜单私有的样式，不写到共享主题中。
	box.bg_color = tint
	box.set_corner_radius_all(4)
	box.border_color = edge
	box.set_border_width_all(depth)
	return box

## [param glow] 区分按住时的亮芯。滑杆的铜质滚珠画在原先的拖动坐标上。
func _bead(glow: bool) -> GradientTexture2D:
	var coin := GradientTexture2D.new() # 透明底，内圈是珐琅红，不靠文字标音量。
	var face := Gradient.new() # 正中反光、红芯、铜包边、深色底。
	face.offsets = PackedFloat32Array([0.0,0.146,0.33,0.56,0.59,0.75,0.83,0.94,1.0])
	face.colors = PackedColorArray([Color.WHITE if glow else Color("ff96a8"),Art.RED,Color("e73050"),
			Color("740e32"),Art.IVORY if glow else Art.GOLD,Color("fbcb80"),Color("582032"),Art.INK,Color.TRANSPARENT])
	coin.width = 21
	coin.height = 21
	coin.fill = GradientTexture2D.FILL_RADIAL
	coin.fill_from = Vector2(0.5,0.5)
	coin.fill_to = Vector2(1.0,0.5)
	coin.gradient = face
	return coin

## [param panel] 拥有自己的滑杆和原生按键。滚珠和金面只在这一台电话上出现。
func _switchboard(panel: BattlePauseMenu) -> void:
	var rail := _lacquer(Color("150711"),Color("914533")) # 音量槽下陷。
	var line := _lacquer(Color("ffce87"),Color("ec7650")) # 实际音量对应发光的金条。
	var lit := _lacquer(Color("ffeed1"),Color("ffbd72")) # 热区经过时加亮。
	var small := _bead(false) # 两根旋钮共用一个样张。
	var bright := _bead(true) # 原生拖动和悬停仍由滑块自己处理。
	for groove: StyleBoxFlat in [rail,line,lit]: # 轨道高度与铸扣上的槽口匹配。
		groove.content_margin_top = 3
		groove.content_margin_bottom = 3
	for slot: String in ["Music","Sound"]: # 原来的总线、步长和即时音量保存均保持。
		var lever := panel.get_node("Audio/"+slot+"Volume") as HSlider # 位置固定在金属网下方。
		_type(panel.get_node("Audio/"+slot+"Label") as Label,18,Art.IVORY)
		lever.add_theme_stylebox_override(&"slider",rail)
		lever.add_theme_stylebox_override(&"grabber_area",line)
		lever.add_theme_stylebox_override(&"grabber_area_highlight",lit)
		lever.add_theme_icon_override(&"grabber",small)
		lever.add_theme_icon_override(&"grabber_highlight",bright)
	_rest = _lacquer(Color("5b122d"),Color("bd6d47"))
	_fired = _lacquer(Color("b31640"),Color("ffdd92"),2)
	for path: NodePath in [^"Actions/RestartButton",^"Actions/ExitButton",^"Return"]: # 同步按钮亮面和键盘焦点。
		var button := panel.get_node(path) as BaseButton # 保留原按钮的按下、抬起、重开和地图逻辑。
		var main := button is TextureButton # 最大的一块金底留给返回游戏。
		_type(button.get_node(^"Label") as Label,38 if main else 20,Art.INK if main else Art.IVORY)
		var update := _select.bind(button) # 开关菜单时不留上次的亮边。
		for changed: Signal in [button.mouse_entered,button.mouse_exited,button.focus_entered,button.focus_exited,button.visibility_changed]:
			changed.connect(update)
		if not main:
			var plate := button.get_node(^"Panel") as Panel # 金色指针和铭牌使用同一块石牌的平移与按压动画。
			plate.draw.connect(_studs.bind(plate))
		_select(button)

## [param button] 只换涂层。游戏手柄、鼠标和键盘经过同一盏灯。
func _select(button: BaseButton) -> void:
	var hot := button.is_visible_in_tree() and (button.is_hovered() or button.has_focus()) # 悬停不等于按下。
	var caption := button.get_node(^"Label") as Label # 只有字面变亮，避免整体过曝。
	if button is TextureButton:
		caption.add_theme_color_override(&"font_color",Color("82042a") if hot else Color("290d1c"))
	else:
		var plate := button.get_node(^"Panel") as Panel # 普通按钮反色，和主按钮一眼区分。
		plate.add_theme_stylebox_override(&"panel",_fired if hot else _rest)
		caption.add_theme_color_override(&"font_color",Color("fff6e0") if hot else Color("ffda9d"))

## [param plate] 的两侧各镶一枚菱形铆钉。长译文占满面板时让给文字。
func _studs(plate: Panel) -> void:
	var label := plate.get_node(^"../Label") as Label # 以实际字宽判断左右留白。
	if label.get_minimum_size().x>plate.size.x-52.0:
		return
	for side: float in [17.0,plate.size.x-17.0]: # 菱心正对按钮中线。
		var p := Vector2(side,plate.size.y*0.5) # 上下尖角稍细长，与袖口方片呼应。
		plate.draw_colored_polygon(PackedVector2Array([p+Vector2(0,-5),p+Vector2(3.6,0),p+Vector2(0,5),p+Vector2(-3.6,0)]),Art.GOLD)

## 原生菜单总在视口中央。用同一原点换算出血区，适配不同窗口和移动设备。
func _fit() -> void:
	scale = get_viewport_rect().size/Vector2(1600,900)
	position = -get_parent().global_position

## [param key] 是镜号，[param copy] 是实际台词。无停顿的短句整幅印出。
func compose(key: StringName, copy: String) -> void:
	_copy = copy
	_split = BREAKS.get(key,0)
	_slam = false

## [param code] 是本次回话，[param part] 是面板正反，[param mouth] 为独立的发音帧。
## [param age] 是这次暂停的实秒，[param t] 为这一张画的实秒，[param down] 为手指已经压下退出或重开。
func expose(code: StringName, part: int, mouth: int, age: float, t: float, down: bool) -> void:
	var shot: StringName = PAIRS[code][part] # 入场和最后一格都按这一套原画安排。
	var frame := floori(24.0*t) # 服从与正片一致的曝光表。
	var kick := 1.0-smoothstep(0.0,0.108,t) # 第一个字留两格拍击。
	var pop := smoothstep(0.0,0.158,age) # 电话从左边甩进来。
	var head := (1.0-smoothstep(0.0,0.3,age))*sin(22.5*age) # 甩过头后回一次弹簧。
	_slam = down
	if down:
		_receipt = Book.LINES[code]
	_punch = (0.163 if down else 0.076*kick)+0.033*head
	_axis = Vector2(248.0-694*(1.0-pop)+58*head,433.0+91.0*(1.0-pop)-11*kick)
	_angle = -0.132-0.19*(1.0-pop)-0.082*head+0.026*kick
	_portrait.position = _axis-PANEL*0.5
	_portrait.scale = Vector2.ONE*(1.0+_punch)
	_portrait.rotation = _angle
	if down:
		shot = &"cheese" if code!=&"EX03" else &"grimace"
	var center := Vector2(0.511,0.515) # 视线稍靠画面中央，眉眼均留出一圈出血。
	var zoom := 1.57 # 全屏单眼镜头改为半版双眼。
	match shot:
		&"ma": center = Vector2(0.478,0.577)
		&"pulse": center = Vector2(0.605,0.505)
		&"breakroom": zoom = 1.84
		&"peek",&"brim": zoom = 1.72
		&"genuine",&"tantrum",&"undertaker": center.x = 0.53
		&"loophole",&"ohdear",&"maskoff",&"small": center.y = 0.564
		&"anchor": center.y = 0.473
		&"payday": center.x = 0.548
	var look := Vector2(7.0,0.75) if part==0 else Vector2(-2.7,1.3) # 第一拍看按钮，第二拍找玩家。
	_portrait.look = look*(0.35+0.65*smoothstep(0.142,0.194,t))
	_portrait.expose(shot,center,Vector3(zoom+0.135*kick,0.014-0.035*kick,0.136),mouth,frame)
	_skull.set_shader_parameter(&"ear",0.342+0.46*float(mouth>0)+0.292*kick)
	queue_redraw()

## 在 [param center] 周围用超椭圆压出斜切的印版。半径 [param span] 是两根半轴，[param tint] 是套印色。
func _cartouche(center: Vector2, span: Vector2, tint: Color) -> void:
	var rim := PackedVector2Array() # 手写气泡边缘故意保留两段不匀的转折。
	for i: int in 80: # 圆周上每个圆角留足取样点。
		var phi := TAU*i*0.0125 # 顺时针投影角。
		var unit := Vector2.from_angle(phi) # 弱化短边曲率，留出上下两行铅字的宽度。
		var raw := Vector2(signf(unit.x)*pow(absf(unit.x),0.735),signf(unit.y)*pow(absf(unit.y),0.826)) # 较扁的卵形。
		rim.append(center+raw*span*(1.0+0.014*sin(phi*3.0)+0.009*cos(phi*5.0)))
	draw_colored_polygon(rim,tint)

## 听筒另一头的回话，最后半句摔到亮纸上。原生按钮和音量条始终画在气泡前。
func _print() -> void:
	var p := Vector2(1345.0,414.0) # 字面中心避开墓碑最宽的两个角。
	var twist := -0.1+_punch*0.56 # 回答出场时压一拍。
	draw_set_transform(p,twist,Vector2.ONE*(1.0+_punch*0.35))
	var paper := Color("ffefce") # 烫金花纸和片头请帖共用暖白。
	var shadow := Color("cf1446") # 朱印叠错一版。
	var field := Vector2(238,169 if _split>0 or _slam else 134) # 双行和短句使用不同的高度。
	_cartouche(Vector2(-6,17),field+Vector2(13,10),Art.INK)
	_cartouche(Vector2(-2,13),field+Vector2(8,6),shadow)
	_cartouche(Vector2.ZERO,field+Vector2(6,7),Art.INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-251,58),Vector2(-323,151),Vector2(-128,103)]),Art.INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-234,50),Vector2(-302,137),Vector2(-106,88)]),paper)
	_cartouche(Vector2.ZERO,field,paper)
	if _slam:
		Art.print_at(self,Vector2(-3,-48),_receipt[0][0],66,Art.INK,379)
		Art.print_at(self,Vector2(2,42),_receipt[1][0],79,Color("aa123e"),396)
	elif _split>0:
		Art.print_at(self,Vector2(-4,-50),_copy.left(_split),69,Art.INK,376)
		Art.print_at(self,Vector2(0,41),_copy.substr(_split),85,Color("aa123e"),397)
	else:
		Art.print_at(self,Vector2(-2,-1),_copy,87,Art.INK,399)
	draw_set_transform(Vector2.ZERO)
	for i: int in 3: # 最后一个感叹号有三道上挑的墨锋。
		var ray := Vector2.from_angle(-2.122+0.295*i) # 三道墨锋不占用游戏中的按键区。
		var tail := p+ray*(field.y+27.0+17.0*absf(ray.x)) # 从椭圆上缘发出。
		var point := tail+ray*(91.0 if i==1 else 50.0) # 正中一道与红灯同色。
		draw_colored_polygon(PackedVector2Array([tail,point-ray.orthogonal()*13,point+ray.orthogonal()*13]),
				Art.RED if i==1 else Art.IVORY)

## 只保留一张脸、一句应答和一根电话线。停下后不在屏幕上加倒计时或额外操作提示。
func _draw() -> void:
	draw_rect(Rect2(-4,-4,1608,908),Color("100816ec"))
	draw_rect(Rect2(-4,817,1608,91),Color("100816"))
	var page := PackedVector2Array([Vector2(131,361),Vector2(1605,21),Vector2(1605,667),Vector2(121,904)]) # 红幕一直铺到右缘。
	draw_polygon(page,PackedColorArray([Color("1e071b"),Color("7e1031"),Color("320a26"),Color("8b1034")]))
	draw_line(page[0],page[1],Color("b95a52"),4.0,true)
	draw_line(page[2],page[3],Color("b95a52"),4.0,true)
	Art.halo(self,Vector2(787,329),633,Color("e61454a2"))
	draw_polyline(_wire,Color("090310"),14.0,true)
	draw_polyline(_wire,Color("7b2241"),7.0,true)
	draw_polyline(_wire,Color("d0575c"),1.6,true)
	draw_set_transform(_axis,_angle,Vector2.ONE*(1.0+_punch))
	var frame := Rect2(-PANEL*0.5,PANEL) # 轮廓朝向与实拍片门完全一致。
	draw_rect(frame.grow(16),Color("0c0710"))
	draw_rect(frame.grow(10),Art.RED if _slam else Art.GOLD)
	draw_rect(frame.grow(6),Color("250819"))
	draw_set_transform(Vector2.ZERO)
	if not _copy.is_empty():
		_print()
