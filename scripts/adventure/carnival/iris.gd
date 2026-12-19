## 深夜孔雀扇的六只铜框眼睛。开幕时从楼梯外侧各摆进一扇，先看机关再看冲在最前面的演员。
extends Node2D

## 指挥谱只依赖唱针，也可由各画层共享。
const Rhythm := preload("res://scripts/adventure/carnival/rhythm.gd")

## 装饰灯片和输入穿透规则。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 一只拨动轴上有三束羽毛，眼球和眼睑另在原画的铜框里曝光。
var _fan := load("res://assets/adventure/carnival/house/plume.webp") as Texture2D
## 设计图上羽轴最下方的铆钉，原图为 1024 × 1536。
const HINGE := Vector2(476,1513)
## 右扇上三枚孔雀眼的光心、长短径和眼尾角。左扇只镜像道具。
const LENSES := [
	[Vector2(517,491),Vector2(278,139),-0.041],
	[Vector2(725,874),Vector2(208,85),-0.236],
	[Vector2(287,874),Vector2(208,85),0.236],
]
## 零向量让观众切回主持人，其他值为实景中的节目落点或演员脚底。
var target := Vector2.ZERO
## 全台共享的乐句和当拍分频。只读当前演出，不累加第二只节拍器。
var music: Rhythm
## 底座铆死在两边的金色压条上，换景时只旋转羽轴。
var _fans: Array[Node2D] = []
## 顺次传递开合状态，不借全局着色器时间，暂停、跳过或重来都不会错拍。
var _frames: Array[ShaderMaterial] = []
## 上次曝光格。重拍用每秒二十四格，平时视线固定。
var _stamp := -1

## 两盏扇灯铆在阶前，图集在转轴自身坐标系里只定位一次。
func _init() -> void:
	for side: int in [1,-1]: # 右到左各一支撑架。
		var axle := Node2D.new() # 本侧三只眼共用一根转轴。
		axle.position = Vector2(800+side*108,299)
		add_child(axle)
		_fans.append(axle)
		var feather := Sprite2D.new() # 用原稿坐标表示光心，导入尺寸可以缩放。
		feather.texture = _fan
		feather.centered = false
		feather.position = -HINGE
		feather.scale = Vector2(1024,1536)/_fan.get_size()
		axle.add_child(feather)
		for lens: Array in LENSES: # 局部光纤覆盖原画中的瞳孔，保留金色外框。
			var size: Vector2 = lens[1]*Vector2(1.15,1.375) # 边沿保留抗锯齿所需空间。
			var surface := ColorRect.new() # 仅覆盖眼球的矩形区域。
			var aperture := Rect2(lens[0]-HINGE-size*0.5,size) # 扇子局部画布上的开孔。
			var glass := Art.gel(surface,preload("res://scripts/adventure/carnival/iris.gdshader"),aperture) # 羽眼的珐琅和虹膜。
			surface.pivot_offset = size*0.5
			surface.rotation = lens[2]
			glass.set_shader_parameter(&"aspect",lens[1].x/lens[1].y)
			axle.add_child(surface)
			_frames.append(glass)

## [param now] 是实景秒，[param curtain] 从合幕的零到开幕的一。轨迹根据开度计算，直接跳过也能完全展开。
func expose(now: float, curtain: float) -> void:
	var cel := floori(now*24) # 转轴与眼皮都只在曝光点动一次。
	if not visible or cel==_stamp:
		return
	_stamp = cel
	var spread := smoothstep(0.40,0.98,curtain) # 演员先露面，再从机箱和吊景后面竖起羽扇。
	for i: int in _fans.size(): # 旋转轴在两侧以相反方向收起。
		var side := 1 if i==0 else -1 # 右侧在先。
		var axle := _fans[i] # 在构造时已经铆接的那三盏灯。
		var angle := side*(0.98-1.045*spread-0.17*sin(PI*spread)) # 开到尽头一小段回摆。
		if music.live:
			angle += spread*(0.039*sin(music.beat*PI*0.5)+side*(0.072*music.thump+0.145*music.bloom-0.097*music.hush))
		axle.transform = Transform2D(angle,Vector2(side*0.146,0.146),0,axle.position)
		for j: int in LENSES.size(): # 从上到下的大眼与两盏小灯。
			_look(i*3+j,axle,cel)

## [param index] 对应的羽眼朝向场内。按 [param axle] 的实际构图解算视线，[param cel] 控制眼皮。
func _look(index: int, axle: Node2D, cel: int) -> void:
	var lens: Array = LENSES[index%3] # 当前这颗眼睛的倾角和中心。
	var gaze_frame := transform*axle.transform # 转轴与机位相互独立。
	var center := gaze_frame*(Vector2(lens[0])-HINGE) # 铜框相对于剧院的真实位置。
	var phase := posmod(cel-index*4,143) # 六秒一巡，在两扇上做一圈眨眼的波浪。
	var lid := 1.0 if phase>6 else float([0.72,0.32,0.0,0.0,0.22,0.69,0.92][phase]) # 眼皮快合，后两格才回正。
	if music.live:
		var wave := fposmod(music.beat-index*0.242,16.0) # 六片眼睑前后错开四分之一拍。
		lid *= 1.0-smoothstep(0.13,0.35,wave)*(1.0-smoothstep(0.37,0.65,wave))
		if music.caesura:
			lid = 0.0
	var gaze := Vector2.ZERO # 偶尔回看正前方的玩家。
	if target!=Vector2.ZERO:
		gaze = ((target-center)/Vector2(603,499)).limit_length(1.0)
	elif phase<87:
		gaze = (Vector2(800,162)-center).normalized()*0.49
	var normal := gaze_frame.affine_inverse().basis_xform(gaze).normalized()*gaze.length() # 消去镜像和转轴，不重复放大位移。
	var glass := _frames[index] # 六个材质只在这一关存在。
	glass.set_shader_parameter(&"glance",normal.rotated(-lens[2])*Vector2(0.65,0.31))
	glass.set_shader_parameter(&"lid",lid)
	glass.set_shader_parameter(&"brilliance",(1.03 if target!=Vector2.ZERO else 0.84)+0.23*music.meters.w+0.48*music.bloom)
