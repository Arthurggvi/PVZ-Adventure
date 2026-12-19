## 下层木台的静态装饰和上层台座。台面只在换景时重绘，绝不对每一格运行独立节点。
extends Node2D

## 剧院统一的配色和嵌花画笔。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 斜台的可交互坐标，来自本关的正式棋盘。
const Rake := preload("res://scripts/adventure/carnival/rake.gd")
## 实木地板原稿，横向铺板。
var _wood := load("res://assets/adventure/carnival/house/deck.webp") as Texture2D
## 与本局碰撞体共用的资源。
var rake: Rake
## 演播厅由暖光转为夜灯时，脚边的绒布也会变色。
var late := false

## 侧台进出过道的灯带，不压过植物、僵尸、弹道与落点预告。
var footlights := Node2D.new()
## 当前确实有演员通过的入口和逼近左端的行，两个方向分别用五位。
var _crossing := Vector2i.ZERO
## 每一路两端独立记住点灯时刻。只在刚登台时追一次。
var _struck := PackedFloat64Array()
## 最近一拍的演出时间。
var _time := 0.0
## 最后一盏灯什么时候结束追逐。
var _settled := 0.0

## 跑马灯使用一个画层。只在 [member rake] 已就位时接上。
func _ready() -> void:
	if rake!=null:
		_struck.resize(rake.dimensions.x*2)
		footlights.draw.connect(_light)

## 先铺地板，再装台缘和上层台口。每排网格留出僵尸入场的净宽。
func _draw() -> void:
	if rake == null:
		return
	draw_rect(Rect2(-50,366,1700,554),Color("0c0813"))
	draw_texture_rect(_wood,Rect2(0,371,1600,480),false,Color("c89992") if not late else Color("b59abd"))
	_edges()
	for r: int in rake.dimensions.x: # 先落暗格，最后一次画完整分界。
		for c: int in rake.dimensions.y: # 同排共享前后边。
			var corners := rake.outline(Vector2i(r,c)) # 由游戏判定提供的实际边线。
			var fill := Color("e6b16439") if (c+r)%2 == 0 else Color("430d182d") # 交替薄清漆。
			if late:
				fill = Color("d690b538") if (c+r)%2 == 0 else Color("35134159")
			draw_colored_polygon(corners,fill)
	for c: int in 10: # 纵缝与铜条。
		_seam(rake.point(c,0),rake.point(c,5),c in [0,9])
	for r: int in 6: # 每排出入口到排灯处仍有引导线。
		_seam(rake.point(0,r),rake.point(9,r),r in [0,5])
	for r: int in 5: # 双层舞台只在演员经过时接通入口。
		var edge := rake.point(0,r+0.5) # 左侧台车停靠位。
		var other := rake.point(9,r+0.5) # 演员入场端。
		for end: Vector2 in [edge,other]: # 外侧进深使用舞台上相同的投影。
			var sign_x := -1 if end == edge else 1 # 左右对称的条带方向。
			_threshold(end,sign_x,r)
	_apron()
	_stage()

## [param edge] 是第 [param row] 路格外侧的接点。[param side] 指向左右帷幕。前排的入口更宽。
func _threshold(edge: Vector2, side: int, row: int) -> void:
	var depth := 19.0+row*1.45 # 绒布两侧压线跟着最前排向镜头展开。
	var velvet := Color("4f102a6b") if side<0 else Color("1d1c3856") # 左端车道与入场过道只使用内嵌的绒布。
	if late:
		velvet = Color("69183055") if side<0 else Color("44134c75")
	draw_set_transform(edge,0,Vector2(side,1))
	var border := PackedVector2Array([Vector2(11,0),Vector2(31,-depth),Vector2(314,-depth),Vector2(314,depth),Vector2(31,depth),Vector2(11,0)]) # 凹槽在格界前收尖。
	draw_colored_polygon(border.slice(0,5),velvet)
	draw_polyline(border,Color("b0886c34"),1.4,true)
	draw_set_transform(Vector2.ZERO)

## [param traffic] 取自记者在现场的采样，[param now] 是暂停可冻结的同一时钟。空行不跑灯。
func follow(traffic: Vector2i, now: float) -> void:
	var changed := traffic!=_crossing # 只有演员真正从帘后撞进这一排，才从头点亮。
	var sweep := _time<_settled and floori(now*20)!=floori(_time*20) # 最后一格后不再请求绘制。
	_time = now
	if changed:
		for d: int in 2: # 入场端在前，左侧危机灯在后。
			var rising := traffic[d]&(~_crossing[d]) # 只对从暗变亮的入口刻印时间。
			for i: int in rake.dimensions.x: # 多排可以同时亮。
				if (rising&(1<<i))!=0:
					_struck[i*2+d] = now
					_settled = now+0.92
		_crossing = traffic
	if changed or sweep:
		footlights.queue_redraw()

## 登台依次接亮五对小灯泡。逼近防线时朝推车方向跑一遍红灯，敌人退场后熄灭。
func _light() -> void:
	for d: int in 2: # 入口和防线的真实朝向。
		var side := 1 if d==0 else -1 # 发光部件全部在格外。
		var tone := (Color("ffb051") if not late else Color("ff6bc4")) if d==0 else Color("ff4353") # 车道永远使用红灯。
		for i: int in rake.dimensions.x: # 只画当前确实有敌人经过的过道。
			if (_crossing[d]&(1<<i))==0:
				continue
			var edge := rake.point(rake.dimensions.y if d==0 else 0,i+0.5) # 两边金属框架的水平基点。
			var age := _time-_struck[i*2+d] # 第一盏到最后一盏用不到半秒。
			for j: int in 5: # 一次收束，长时间站在入口不频闪。
				var t := age-0.084*(4-j if d==0 else j) # 从入口向内部依次点灯。
				if t<0:
					continue
				var pulse := 1.0-smoothstep(0.0,0.47,t) # 灯芯回到低亮常明。
				for flank: int in [-1,1]: # 两条灯槽同时响应。
					var bulb := edge+Vector2(side*(45+j*30),flank*(15+i*1.45)) # 不跟随僵尸抖动。
					Art.halo(footlights,bulb,11.0+pulse*7.0,Color(tone,0.26+0.31*pulse))
					footlights.draw_circle(bulb,2.45,Color(tone,0.57+0.43*pulse))
					if pulse>0.01:
						footlights.draw_circle(bulb,1.74,Color(Art.IVORY,pulse))

## [param a] 到 [param b] 的铜条阴影。外框 [param outer] 另加粗边。
func _seam(a: Vector2, b: Vector2, outer: bool) -> void:
	draw_line(a,b,Color("381d24bd"),6.0 if outer else 3.25,true)
	draw_line(a-Vector2(0.6,1),b-Vector2(0.6,1),Color("eec27aad") if outer else Color("ffda9b7b"),2.4 if outer else 1.1,true)

## 远排和前排的包边，向两侧延伸到帘后。
func _edges() -> void:
	for r: int in [0,5]: # 两端的铜条沿格界外侧展开。
		var a := rake.point(0,r) # 左边线。
		var b := rake.point(9,r) # 右边线。
		var step_y := -1.0 if r == 0 else 1.0 # 格线外侧朝向。
		var delta := Vector2(0,step_y*3.6) # 收边只留一条亮漆。
		draw_line(a+delta-Vector2(170,0),b+delta+Vector2(242,0),Color("d99e8359"),2.7,true)
	for r: int in range(1,5): # 加深出入口的纵向透视。
		draw_line(rake.point(-3,r),rake.point(12,r),Color("180a1491"),3,true)
		draw_line(rake.point(-3,r)+Vector2.DOWN,rake.point(12,r)+Vector2.DOWN,Color("edb57751"),1,true)

## 靠观众的乐池外缘，给原生波次和字幕留出下方暗场。
func _apron() -> void:
	draw_rect(Rect2(0,814,1600,86),Color("110919"))
	draw_rect(Rect2(0,811,1600,7),Color("542036"))
	draw_line(Vector2(0,812),Vector2(1600,812),Color("e89c7b"),1.7)

## 上层前沿。实灯的亮条和地面反射由根幕统一调光。
func _stage() -> void:
	draw_rect(Rect2(0,363,1600,36),Color("160717"))
	draw_rect(Rect2(0,365,1600,11),Color("390d23"))
	draw_rect(Rect2(0,376,1600,4),Color("5c1529"))
	draw_rect(Rect2(0,388,1600,8),Color("0d0916"))
	draw_line(Vector2(0,365),Vector2(1600,365),Color("b35551"),1.7)
