## 半血时两副卷扬机失载。夹爪、锁销、曳引链和留下的卷筒共用同一次脱扣。
extends "res://scripts/adventure/clock_tower/eternity/rig.gd"

## 只借用本场两只后肩的受力点。
const Carriage := preload("res://scripts/adventure/clock_tower/carriage.gd")
## 起始棘响到悬索甩离的间隔，与断索近声、镜头和铜屑一致。
const SNAP := .247
## 卷扬链的齿距。每段有八节，最下端位于组原点以下 4.32 米。
const PITCH := .6
## 两端各两只勾爪，绕自己的横销翻开。
var jaws: Array[Node3D] = []
## 链条离开时剪断的四枚锁销。
var keys: Array[MeshInstance3D] = []
## 剪断时的卷链行程。飞轮此后不再接收换层机芯的角度。
var final_travel := INF
## 允许直接进入失速后的静止姿态，亮面和翻开的勾爪只结算一次。
var settled := false

## 夹爪和上楔分别安装在 [param deck] 的底座和滑链。外侧横梁展开后才允许接合。
func _init(deck: Carriage) -> void:
	super(deck.pivot)
	surface.set_shader_parameter("night",.89)
	for belt: Node3D in deck.belts: # 左、右两条钢索，取实际滑链座的装配坐标。
		var cable := belt.get_parent() as Node3D # 上楔随悬索升离。
		var footing := axis(root,root.to_local(cable.global_position)) # 底座和夹爪留在卷轮上。
		put(footing,"shackle_seat")
		put(cable,"draw_head")
		for side: float in [-1.,1.]: # 两块钢爪对称开合。
			var eye := Vector3(side*.825,.235,.0) # 空心耳轴。
			var dog := axis(footing,eye) # 沿本地正 Z 绕销转动。
			put(dog,"catch_dog",Vector3.ZERO,Basis(Vector3.UP,PI if side<.0 else .0))
			jaws.append(dog)
			keys.append(put(footing,"cotter",eye+Vector3.BACK*.635))

## [param fall] 为半血后的实际秒，之前为负。[param deck] 每帧先走升程，脱开后单独覆盖卷轮惯性。
func release(deck: Carriage,fall: float) -> void:
	var t := maxf(.0,fall-SNAP) # 锁销断口只在锤击声后暴露。
	if fall<2.:
		for belt: Node3D in deck.belts: # 整齿平移，让链条的下端藏在上楔内，抽走时没有多穿过卷筒的半截。
			belt.position.y = 4.32+fposmod(belt.position.y-4.32,PITCH)
	if fall<.0:
		return
	if t>.0:
		if not is_finite(final_travel):
			final_travel = deck.motion.altitude
		var coast := 2.889*(1.-exp(-3.16*t))+.244*exp(-2.173*t)*sin(9.47*t) # 卷筒失载后空转，不再随上层空架换向。
		for i: int in range(deck.belts.size()): # 按装配次序，后肩小轮在裙板四枚表盘之后。
			var drum := deck.pinions[deck.pinions.size()-deck.belts.size()+i] # 由原机芯持有。
			drum.rotation.z = (-1. if i==0 else 1.)*(final_travel/.789+coast)
	if settled:
		return
	var flash := smoothstep(.017,.201,fall)*(1.-smoothstep(SNAP,.557,fall)) # 受压的倒角先亮。
	surface.set_shader_parameter("strike",flash*.493)
	surface.set_shader_parameter("pressure",flash)
	surface.set_shader_parameter("plunge",smoothstep(.0,2.37,fall))
	settled = fall>=2.37
	for i: int in range(jaws.size()): # 先绷紧，两侧勾爪在 42 毫秒内相继崩开。
		var side := -1. if i%2==0 else 1. # 相对于当前吊耳的开口方向。
		var age := maxf(.0,fall-SNAP+.049-.014*i) # 由左向右释放。
		var stretch := .051*smoothstep(.0,.161,fall)*(1.-smoothstep(.0,.053,age)) # 落销前的弹性压紧。
		var settle := maxf(.0,age-.169) # 撞到承托面的时刻。
		var turn := 1.516*smoothstep(.0,.192,age)-.218*sin(23.64*settle)*exp(-6.94*settle) # 止动器接一次回弹。
		jaws[i].rotation.z = side*(stretch-turn)
		var pin := keys[i] # 先轴向抽出，脱离钢爪后才翻滚。
		var free := maxf(.0,age-.089) # 离开耳轴后受到同一股上冲气流。
		pin.visible = free<.871
		if pin.visible:
			var distance := 1.438*smoothstep(.0,.134,age) # 沿销轴正向。
			pin.position = jaws[i].position+Vector3(side*free*4.313,free*(2.283+19.41*free),.635+distance+free*1.73)
			pin.basis = Basis(Vector3(.214,side,.147).normalized(),(13.71+i*1.655)*free)
