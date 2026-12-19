## 左侧差速轮和落点预览。玩家可在机芯闭合前拨动行齿比，同时切换两枚止逆齿的位置。
extends Node2D

## 机台投影与时速规则。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 运动状态。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 原生棋盘映射。
const Machine := preload("res://scripts/adventure/clock_tower/turntable.gd")
## 字体与仪表一致。
const FONT := preload("res://assets/fonts/方正少儿_GBK.ttf")
## 月轨的白银。
const COLD := Color("c8e2ff")
## 常速落点和轮缘的象牙色反光。
const WHITE := Color("f5e7c9")
## 增速表圈。
const GOLD := Color("ffc477")
## 预警漆。
const RED := Color("ff6745")
## 透明油墨。
const INK := Color("071522ef")
## 由同一承载端同步时序。
var motor: Motion
## 悬停格由实际多边形命中。
var board: Machine
## 盘面指拨范围的半宽和半高，包含上下突出的机座与两枚轨号。
const DIAL_EXTENT := Vector2(103, 119)
## 拨盘位置，单位为逻辑像素。
var dial := Vector2.ZERO
## 投影后的指拨范围，包含两个高出机壳的挡位。战斗镜头固定，只在装配时取一次凸包。
var bezel := PackedVector2Array()
## 两个凸起轨号的拾取边界。点中对应的轨号直接选轨，不会误翻到另一边。
var seats: Array[PackedVector2Array] = [PackedVector2Array(),PackedVector2Array()]
## 最近一次输入在机台上的实际位置。多视口及不同分辨率都使用本次事件的坐标。
var cursor := Vector2(-1.,-1.)
## 当前指向的物理格，负值表示未命中。
var hover := -1
## 光标是否位于拨轮。
var pointing := false
## 首选 V，若已被占用则键帽与输入一起换到首个空闲字母。
var phase_key := KEY_V
## 按住 Ctrl 时展开悬停种植点的完整八步轨道。
var tracing := false
## 上次显示的刻度和预警节拍。
var stamp := -1

## 将操作盘接到 [param mechanism] 和 [param field] 上，不拦截种植区的任何鼠标事件。
func setup(mechanism: Motion, field: Machine) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().mouse_exited.connect(_leave)
	if is_instance_valid(Global.config_service):
		Global.config_service.tool_shortcuts_changed.connect(_choose_key)
		_choose_key()
	motor = mechanism
	board = field
	dial = Deck.project(Motion.REGULATOR+Vector3.UP*.59)
	var stops := PackedVector2Array() # 钮盖和弧尺都略高于外圈，直接取三维边缘的合并投影。
	var half := Deck.STEP.x*.5 # 两个止点相距整整一列，分别位于主轴两侧。
	var offset := sqrt(Motion.RADIUS*Motion.RADIUS-half*half) # 弦中点到轴心的距离。
	for i: int in range(36): # 沿盘面取样，包含扫过中间位置时露出机壳的针环。
		var theta := TAU*i/36. # 一圈内的采样角。
		var radial := Vector3(cos(theta),.0,-sin(theta)) # 秒轮在 XZ 平面内。
		stops.append(Deck.project(Motion.REGULATOR+radial*1.69+Vector3.UP*.34))
		if radial.z<.0:
			stops.append(Deck.project(Motion.REGULATOR+radial*1.718+Vector3.UP*.997))
		for side: int in [-1,1]: # 刻有两条轨号的突起。
			var pin := Deck.project(Motion.REGULATOR+Vector3(half*side,1.076,-offset)+radial*.49) # 顶面边缘。
			seats[0 if side<0 else 1].append(pin)
			stops.append(pin)
	bezel = Geometry2D.convex_hull(stops)
	hide()

## 避开玩家重绑的铲子、技能、暂停与倍速。保留点按左侧轮盘的等效操作。
func _choose_key() -> void:
	var reserved := PackedStringArray() # 当前键盘布局上的显示字符。
	for action: StringName in Global.config_service.TOOL_SHORTCUTS: # 与配置页读取同一个动作表。
		reserved.append(Global.config_service.get_tool_shortcut_label(action).to_upper())
	for candidate: Key in [KEY_V,KEY_F,KEY_T,KEY_G,KEY_B,KEY_X,KEY_C,KEY_Z]: # 比全套战斗快捷键多留一项。
		if not reserved.has(OS.get_keycode_string(candidate)):
			phase_key = candidate
			queue_redraw()
			return

## 只有装配前八秒可以换相，锁止后红色目标不变。
func available() -> bool:
	return is_visible_in_tree() and motor!=null and not motor.unbound and not get_tree().paused and motor.beat<Deck.OPEN

## 从 [param event] 读取与点击同一帧的机台位置。控件消费过的移动仍能让预告离开盘面。
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		cursor = get_global_transform_with_canvas().affine_inverse()*event.position

## 鼠标离开窗口时结束悬停。演出中仍保留已卡住的托盘，下一轮采用最新的鼠标位置。
func _leave() -> void:
	cursor = Vector2(-1.,-1.)

## [param event] 允许触摸或按键操作。只在没有模拟鼠标时直接响应首指，避免一次点按换向两次。
func _unhandled_input(event: InputEvent) -> void:
	if not available() or not event.is_pressed() or event.is_echo():
		return
	var key: bool = event is InputEventKey and event.keycode==phase_key # 不抢卡片数字和铲子键。
	var mouse: bool = event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT # 原生与模拟的左键使用同一入口。
	var touch: bool = event is InputEventScreenTouch and event.index==0 and not Input.emulate_mouse_from_touch # 不抢多指或拖动。
	var at := get_global_transform_with_canvas().affine_inverse()*(event as InputEventScreenTouch).position if touch else cursor # 点按不需要悬停。
	var click := (mouse or touch) and _over_dial(at) # 只消费拨盘范围内的输入。
	if key or click:
		var request := _gear_at(at) if click else -1 # 快捷键切相与鼠标是否正好掠过轨号无关。
		motor.inverse = (request==1) if request>=0 else not motor.inverse
		stamp = -1
		get_viewport().set_input_as_handled()

## [param at] 命中上方挡位时直接选轨。点中轴或下方触点返回负数，沿用轮换规则。
func _gear_at(at: Vector2) -> int:
	for i: int in range(seats.size()): # 拨杆套在轨号上时仍可按同一个位置。
		if Geometry2D.is_point_in_polygon(at,seats[i]):
			return i
	return -1

## 返回界面坐标下的轮盘占位，与实际点击共用同一投影，供侧栏避让。
func mobile_dial_rect() -> Rect2:
	return get_global_transform_with_canvas() * Rect2(dial - DIAL_EXTENT, DIAL_EXTENT * 2.0)

## 判断 [param at] 是否在秒轮、两枚挡位或其下方触点内。
func _over_dial(at: Vector2) -> bool:
	var d := at-dial # 画布内偏移。
	return Rect2(-43.,42.,86.,29.).has_point(d) or (absf(d.x)<DIAL_EXTENT.x and absf(d.y)<DIAL_EXTENT.y and Geometry2D.is_point_in_polygon(at,bezel))

## [param _delta] 不参与运行时计时。指向、齿偏和预警节拍变化时重画。
func _process(_delta: float) -> void:
	if not is_visible_in_tree() or board==null or get_tree().paused:
		return
	if motor.unbound and cursor!=Vector2(-1.,-1.):
		# 领主冲击改变的是相机。静止指针也要按同一帧的画布反投影。
		cursor = BattleEnvironmentLens.mouse_position(self,false)
	var focus := -1 # 锁止和移动期间不预告下一组。
	var over := _over_dial(cursor) # 先检查换相按钮。
	if not over and motor.beat<Deck.OPEN:
		var cell := board.grid.pick_cell(cursor) # 精确落在四边形内才显示终点。
		if is_instance_valid(cell):
			focus = cell.row_col.x*7+cell.row_col.y
	if motor.beat<Deck.OPEN:
		motor.tracked = focus
	var track := Input.is_key_pressed(KEY_CTRL) # 不占用原界面按键事件。
	var tick := floori(motor.beat*4.)+int(motor.inverse)*64+int(motor.unbound)*128+motor.turn*256 # 每四分之一秒更新一段轮缘。
	if focus!=hover or tick!=stamp or pointing!=over or track!=tracing:
		tracing = track
		stamp = tick
		hover = focus
		pointing = over
		queue_redraw()

## [param exponent] 决定主动查询落点时的刻度色。
func _hue(exponent: int) -> Color:
	return COLD if exponent<0 else (GOLD if exponent>0 else WHITE)

## 压住 Ctrl 才查看整圈。把步数放在托盘外沿，不跨过植物连线。
func _orbit() -> void:
	var route := motor.forecast(motor.source[hover]) # 只展开当前还能够预报的轨迹。
	var seen := {} # 同一位置二次入座时把数字并排刻在一处。
	for n: int in range(1,route.size()): # 从下一次落座开始。
		var point := route[n] # 不折返时一站只出现一次。
		var offset := int(seen.get(point,0)) # 相邻两次访问的字距。
		if offset>2:
			continue
		var edge := Deck.project(Deck.rest(point)+Vector3(-.42,.0,.577))+Vector2(offset*17.,.0) # 压在前裙板内侧。
		var tint := RED if Deck.pressed(point,motor.inverse) else _hue(Deck.power(point,motor.inverse)) # 红色标记确实会落入闩靴的站。
		seen[point] = offset+1
		draw_circle(edge,9.21,INK,true,-1.,true)
		draw_string(FONT,edge+Vector2(-8.,5.),str(n),HORIZONTAL_ALIGNMENT_CENTER,16.,15,tint)

## [param corner] 是格心，[param hue] 是危险压齿或落点的反光颜色。仅点亮四角，不遮住单位。
func _brackets(corner: Vector2i,hue: Color) -> void:
	var bean := Deck.rest(corner) # 使用实体外框坐标，避免透视漂移。
	for x: float in [-1.,1.]: # 机座的左右前沿。
		for z: float in [-1.,1.]: # 近两角和远两角。
			var point := bean+Vector3(x*1.098,.049,z*.697) # 避开边缘铜铆钉。
			var path := PackedVector2Array([Deck.project(point-Vector3.RIGHT*x*.223),Deck.project(point),Deck.project(point-Vector3.BACK*z*.199)]) # 两段短线。
			draw_polyline(path,Color(INK,.741),3.74,true)
			draw_polyline(path,hue,1.77,true)

## 秒轮沿实体外圈逐拍熄灭。闭锁后用暗钢和锁舌提示等待，悬停时才露出实际键位。
func _regulator() -> void:
	var open := motor.beat<Deck.OPEN # 第一段倒数到锁止，第二段倒数到重新落座。
	var live := open and not motor.unbound # 失控期间拨轮已被首领卡住。
	var left := (Deck.OPEN if open else Deck.PERIOD)-motor.beat # 与机械分度轴共用战斗秒。
	var teeth := roundi(Deck.OPEN if open else Deck.PERIOD-Deck.OPEN) # 每段分度按实际行程划分。
	var light := COLD if motor.inverse else GOLD # 两处止点的嵌石。
	if not live:
		light = Color("b4c6ce")
	elif left<=2.:
		light = RED
	var span := PI/teeth # 半周的单齿角。
	draw_set_transform(dial,.0,Vector2(1.,.706))
	draw_arc(Vector2.ZERO,76.,-.139,PI+.139,48,INK,7.,true)
	for i: int in range(teeth): # 光沿机匣的黄铜沟槽退去，亮段的长度表示剩余时间。
		var start := i*span+.029 # 两端露出齿间的钢缝。
		var lit := clampf(left-i,.0,1.) # 正在咬合的那一齿可在整秒之间变化。
		draw_arc(Vector2.ZERO,76.,start,start+span-.058,8,Color("354351"),3.58,true)
		if lit>.01:
			var stop := start+(span-.058)*lit # 实际亮起的弧度。
			draw_arc(Vector2.ZERO,76.,start,stop,8,light,4.16,true)
			draw_arc(Vector2.ZERO,75.42,start,stop,8,WHITE,1.34,true)
	draw_set_transform((dial+Vector2(.0,53.)).round())
	if not live:
		draw_circle(Vector2.ZERO,11.,INK,true,-1.,true)
		draw_arc(Vector2(.0,-2.),5.,PI,TAU,16,light,2.2,true)
		draw_rect(Rect2(-6.,-2.,12.,9.5),light)
		draw_circle(Vector2(.0,2.),1.75,INK,true,-1.,true)
	elif pointing and not DisplayServer.is_touchscreen_available() and not OS.has_feature("android"):
		draw_circle(Vector2.ZERO,11.,INK,true,-1.,true)
		draw_string(FONT,Vector2(-9.,5.),OS.get_keycode_string(phase_key),HORIZONTAL_ALIGNMENT_CENTER,18.,15,WHITE)
	draw_set_transform(Vector2.ZERO)

## 跨格种植仍占原来的两块托盘。用相同的双环标记寄存的副脚，按住 Ctrl 并悬停时才画两端的连线。
func _mountings() -> void:
	for cell: PlantCell in board.cells: # 同一株只由主格绘制一次。
		for plant: Plant000Base in cell.living_plants(): # 保留原生死亡清理的时序。
			if plant.plant_cell!=cell or plant.battle_placement_cells.size()<2:
				continue
			var primary := cell.row_col.x*7+cell.row_col.y # 主格的稳定编号。
			for foot: PlantCell in plant.battle_placement_cells: # 其余占用与主脚相连。
				if not is_instance_valid(foot) or foot==cell:
					continue
				var secondary := foot.row_col.x*7+foot.row_col.y # 独立移动的副托盘。
				var p := Deck.project(motor.frames[primary].origin+Vector3(-.796,.066,.493)) # 主格前角。
				var q := Deck.project(motor.frames[secondary].origin) # 副格中央不能误种。
				if tracing and (hover==primary or hover==secondary):
					draw_dashed_line(p,q,GOLD,1.79,4.,true,true)
				for pin: Vector2 in [p,q]: # 成对的双环扣。
					draw_circle(pin,11.,INK)
					for sign_dir: int in [-1,1]: # 互扣的内外圈。
						draw_arc(pin+Vector2(3.4*sign_dir,.0),4.63,.0,TAU,20,GOLD,1.664,true)

## 压齿由托盘材质显示。悬停只补充一格的落点，按住 Ctrl 才叠加长路径。
func _draw() -> void:
	if motor==null:
		return
	_regulator()
	if motor.sliding:
		return
	_mountings()
	if motor.beat>=Deck.OPEN:
		return
	if hover<0:
		return
	var point := motor.source[hover] # 触及格的原像。
	var target := motor.destination(point) # 当前真实落点。
	_brackets(target,RED if motor.danger(point) else _hue(Deck.power(target,motor.inverse)))
	if tracing and not motor.unbound:
		_orbit()

## 偏轴机位变更时立即用新投影取一次静止的指针，不等玩家再次移动。
func reframe() -> void:
	cursor = BattleEnvironmentLens.mouse_position(self,false)
	stamp = -1
