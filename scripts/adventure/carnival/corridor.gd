## 右屏里的换装通道。演出进入逃跑差分才搭景。机位、演员和滑门有各自的纵深，室内按米计。
## 这是转播片源，不创建第二个战斗场景。四张背跑原画不会被缩放成正面人物的翻转。
extends SubViewport

## 漆面、钢柜和灯槽用同一批顶点色模型，颜色来自更衣室镜头。
const Steel := preload("res://scripts/adventure/carnival/joinery.gd")
## 四格都是背面，帽子向前拉，衣尾最后才跟上。
var _back := load("res://assets/adventure/carnival/rush/heels.webp") as Texture2D
## 两侧柜门前缘离轴线的距离。
const WIDTH := 1.76
## 高度固定不变，跟拍时只改变机身运动。
const ROOF := 2.92
## 通道尽头的门槛。
const LIMIT := -13.14
## 追拍摄像机。镜头慢半步，真空间中看着她越跑越远。
var _chase := Camera3D.new()
## 脚心的接触点始终按地面定位。
var _runner := Sprite3D.new()
## 着地的暗影，避免窜进屏幕后看起来像飘走。
var _shadow := Node3D.new()
## 关到一半先看不见手，最后剩下帽尖。
var _sliders: Array[Node3D] = []

## 片源长宽与现场跟机相同。非过场时间完全停止刷新。
func _init() -> void:
	size = Vector2i(1080,440)
	own_world_3d = true
	gui_disable_input = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_DISABLED

## 空间由十二对薄钢柜、天花板、地面、光管和尽头的一扇门构成。
func _ready() -> void:
	_chase.fov = 42.0
	_chase.near = 0.06
	_chase.far = 52.0
	add_child(_chase)
	_chase.make_current()
	var room := Steel.new() # 单块固定网格。
	for i: int in 12: # 两端之外再多留两米给短焦的边缘。
		var z := 4.0-1.47*i # 向着柜底递减。
		_bay(room,z,i)
	_portal(room)
	Steel.fit(self,room.bake(),Steel.paint())
	add_child(_shadow)
	var ink := Steel.new() # 椭圆形接触阴影。
	var contour := PackedVector3Array() # 不启用昂贵的动态阴影贴图。
	for i: int in 30: # 长靴的宽度比肩窄。
		contour.append(Vector3(0.35*cos(TAU*i/30),0.009,0.54*sin(TAU*i/30)))
	ink.cap(contour,Color("0d0715"))
	Steel.fit(_shadow,ink.bake(),Steel.paint())
	_runner.texture = _back
	_runner.hframes = 4
	_runner.pixel_size = 0.00243
	_runner.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_runner.shaded = false
	add_child(_runner)
	track(0.0,0.0)

## 在地板或顶面铺一块矩形。[param room] 为钢架，[param x]、[param y]、[param z] 是靠近镜头的角。
## [param width] 可为负，[param depth] 向远处延伸。[param front] 和 [param back] 确定沿过道的明暗。
func _slab(room: Steel, x: float, y: float, z: float, width: float, depth: float, front: Color, back: Color = Color.TRANSPARENT) -> void:
	room.face(Vector3(x,y,z),Vector3(x+width,y,z),Vector3(x+width,y,z-depth),Vector3(x,y,z-depth),front,back)

## 画 [param room] 任意一侧的金属立面。角点为 [param x]、[param y]、[param z]，
## [param depth] 沿走廊方向，[param height] 向上，[param lower]、[param upper] 是上下受光。
func _panel(room: Steel, x: float, y: float, z: float, depth: float, height: float, lower: Color, upper: Color = Color.TRANSPARENT) -> void:
	room.face(Vector3(x,y,z),Vector3(x,y,z-depth),Vector3(x,y+height,z-depth),Vector3(x,y+height,z),lower,upper)

## 在立面 [param z] 上，以 [param x]、[param y] 为左下角建造 [param width] × [param height] 的带状门框。
## [param room] 也可为独立的门扇，明暗按 [param tint] 和 [param top] 渐变。
func _band(room: Steel, x: float, y: float, z: float, width: float, height: float, tint: Color, top: Color = Color.TRANSPARENT) -> void:
	room.face(Vector3(x,y,z),Vector3(x+width,y,z),Vector3(x+width,y+height,z),Vector3(x,y+height,z),tint,top)

## [param room] 中以 [param z] 为本跨起点。每隔一段 [param index] 会有一根灯管。
func _bay(room: Steel, z: float, index: int) -> void:
	var lit := index%3!=0 # 明暗带不是全屏明灭，来自头顶的光管。
	var top := Color("3d8975") if lit else Color("205853") # 加一圈局部顶光。
	var wet := Color("285451") if lit else Color("142937") # 只有湿地上留下同色反射。
	_slab(room,-2,ROOF,z,4,1.48,Color("0c181e"),Color("16302f"))
	_slab(room,-2,0,z,4,1.48,Color("111726"),wet)
	_slab(room,-2,0.004,z,4,0.041,Color("090f18"))
	_band(room,-2,ROOF-0.118,z,4,0.118,Color("050e19"))
	for side: int in [-1,1]: # 空间左右两面维持相同节距。
		var x := side*WIDTH # 面向行人一侧的最前缘。
		_panel(room,x,0,z,1.48,ROOF,Color("060d1b"),Color("0a232b"))
		_panel(room,x-0.016*side,0.112,z-0.027,1.409,2.44,Color("0a1c28"),top)
		_panel(room,x-0.024*side,0.138,z-0.032,0.034,2.408,Color("1c3944"),Color("5aa28a"))
		_band(room,x,0,z,0.174*side,ROOF,Color("060a16"),Color("163a3b"))
		_panel(room,x-0.057*side,0.95,z-0.211,0.076,0.383,Color("03081b"))
		_panel(room,x-0.063*side,1.24,z-0.211,0.076,0.065,Color("96d7bb"))
		for i: int in 3: # 棚内铁皮柜上沿开三道气窗。
			_panel(room,x-0.043*side,2.119+0.102*i,z-0.471,0.52,0.065,Color("021725"),Color("103739"))
		if lit:
			_slab(room,0.819*side,ROOF-0.143,z-0.161,0.42*side,1.213,Color("3f836e"))
			_slab(room,0.893*side,ROOF-0.155,z-0.192,0.26*side,1.141,Color("a8fcd4"),Color("fefff2"))
			_slab(room,0.884*side,0.005,z-0.141,0.19*side,1.131,Color("26474b"),Color("467669"))
		_slab(room,1.56*side,0.005,z,0.032*side,1.43,Color("35746d"))

## [param room] 尽头留出实际洞口，透过两扇门仍能看见亮着的里屋。
func _portal(room: Steel) -> void:
	_band(room,-5,0,LIMIT,4.17,ROOF,Color("0d161d"),Color("3c8376"))
	_band(room,0.83,0,LIMIT,4.17,ROOF,Color("0d161d"),Color("3c8376"))
	_band(room,-1,2.28,LIMIT+0.031,2,0.84,Color("040b13"))
	_band(room,-0.47,2.45,LIMIT+0.051,0.94,0.173,Color("f25349"),Color("ffb375"))
	_band(room,-7,-3,LIMIT-2.8,14,9,Color("ef5962"),Color("fff3be"))
	for side: int in [-1,1]: # 两扇金属滑门有各自的把手和边缘反光。
		var leaf := Node3D.new() # 标准位置为关严。
		var metal := Steel.new() # 单扇门独立运动。
		var w := side*0.842 # 门扇宽度。
		_band(metal,0.0,0,0,w,2.303,Color("0d1f27"),Color("589688"))
		_band(metal,0.0,0,0.012,0.023*side,2.303,Color("020619"))
		_band(metal,0.084*side,0.902,0.025,0.07*side,0.349,Color("bdbab3"))
		_band(metal,0.162*side,1.54,0.034,0.531*side,0.57,Color("080e1c"),Color("1f4749"))
		_sliders.append(leaf)
		add_child(leaf)
		Steel.fit(leaf,metal.bake(),Steel.paint())

## [param progress] 从撞破幕面到柜门锁住，[param steps] 沿用台上奔跑的拍数。门关后停在空景。
func track(progress: float, steps: float) -> void:
	var t := clampf(progress,0,1) # 深度位置用连续时间，跑姿用抽格时间。
	var walk := floori(steps*2.0) # 两次接触、两次过渡。
	var foot := int(steps)%2 # 双脚不能同时落地。
	var flight := 1.0-smoothstep(0.0,0.47,absf(fmod(steps,1.0)-0.48)) # 两步的腾空量。
	var z := -15.28*t # 双扇门关闭前先让靴子过门槛。
	var x := (0.19*(1-t)*sin(t*TAU)+0.068*cos(steps*PI)) # 重心左右腾挪。
	_runner.frame = walk%4
	_runner.position = Vector3(x,0.852+0.113*flight,z)
	_runner.rotation.z = -0.079 if foot==0 else 0.079
	_runner.modulate = Color("77adb4").lerp(Color("f2fff2"),0.43+0.41*cos(z*TAU/4.41))
	_shadow.position = Vector3(x,0,z)
	_shadow.scale = Vector3.ONE*(1.0-0.13*flight)
	for i: int in 2: # 前后各留一格反弹。
		var latch := 1.0-smoothstep(0.884,0.957,t)+0.051*exp(-1549.0*pow(t-0.971,2.0)) # 推门关严。
		_sliders[i].position = Vector3((2*i-1)*latch*0.856,0,LIMIT+0.052)
	var speed := 12.73*t-1.64*t*t # 摄影机追到光管下，滑门还差几米。
	var swing := (0.133*cos(PI*steps)+0.82*sin(3.9*t))*(1.0-t) # 沿柜边斜穿，摆动逐渐减弱。
	_chase.position = Vector3(swing,0.955+0.087*cos(steps*TAU)*(1.0-t),2.56-speed)
	_chase.look_at(Vector3(x*0.82,0.904,maxf(LIMIT,z)),Vector3.UP)
	_chase.rotate_object_local(Vector3.BACK,0.121*sin(3*PI*t)*(1.0-t))
	render_target_update_mode = SubViewport.UPDATE_ONCE
