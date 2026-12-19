## 战斗动作与炉体的局部反馈。一次共用画布绘制，有限并发，不添加全屏缓冲。
extends Node2D
const CAP := 18 # 重击、冰雾、车轮共享上限。
var _events: Array[Dictionary] = [] # 原始接触点、时间与类型。
var _glow: GradientTexture2D # 生成一次的小径向纹理。
var _low := false # 低开销档。
var emitted := 0 # 验收计数。
var counts := [0,0,0,0] # 各真实行为触发次数。
## [param kind] 和 [param point] 是真实局部接触，混音器独立控制并发。
signal contact_audio(kind: int, point: Vector2)
var _rng := RandomNumberGenerator.new() # 独立视觉随机源。

## [param low] 低档限制蒸汽粒子，声音由本局统一混音器接管。
func configure(low: bool) -> void:
	_low = low
	_rng.seed = 81291
	var g := Gradient.new() # 平滑的点扩散函数。
	g.offsets = PackedFloat32Array([0.0,.22,.55,1.0])
	g.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.65),Color(1,1,1,.12),Color(1,1,1,0)])
	_glow = GradientTexture2D.new()
	_glow.width = 32
	_glow.height = 32
	_glow.gradient = g
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(.5,.5)
	_glow.fill_to = Vector2(1,.5)

## [param point] 实际爆心或脚点；[param kind] 0 冲击，1 冰雾，2 轮迹，3 叶屑。
func emit_contact(point: Vector2, kind: int) -> void:
	if _events.size()>=CAP or not point.is_finite():
		return
	_events.append({"point":to_local(point),"kind":kind,"age":0.0,"phase":_rng.randf()*TAU})
	emitted += 1
	counts[kind] += 1
	if kind<=2:
		contact_audio.emit(kind,point)

## [param delta] 游戏秒，暂停不更新。
func advance(delta: float) -> void:
	var dirty := not _events.is_empty() # 清除最后一帧绘制。
	for i in range(_events.size()-1,-1,-1): # 限定生命周期。
		var e: Dictionary = _events[i] # 当前接触。
		e.age += delta
		var life: float = 2.1 if e.kind==1 else (.42 if e.kind==2 else .85)
		if e.age>=life:
			_events.remove_at(i)
	if dirty:
		queue_redraw()

func _draw() -> void:
	if _glow==null:
		return
	for e in _events: # 小批次局部光斑。
		var p: Vector2 = e.point # 实际接触位置。
		var age: float = e.age # 已过去的秒数。
		if e.kind==1:
			var k := smoothstep(0.0,.13,age)*exp(-age*1.45) # 热蒸汽起落。
			for j in range(9 if _low else 18): # 不同体积的冷凝团。
				var f := float(j)/18.0 # 错开升腾相位。
				var offset := Vector2(sin(e.phase+j*2.4+age*2.0)*(14.0+age*21.0)+age*18.0,-age*(52.0+f*50.0)-f*10.0)
				var size := Vector2(52.0+age*48.0,34.0+age*44.0) # 蒸汽随高度扩散。
				draw_texture_rect(_glow,Rect2(p+offset-size*.5,size),false,Color(.75,.82,.88,k*.35))
		elif e.kind==3:
			for j in range(7): # 极少量死亡叶屑，仅局部绘制。
				var angle: float = e.phase+j*2.399963
				var pos := p+Vector2(cos(angle)*52.0,-34.0+sin(angle)*20.0)*age+Vector2(84.0*age*age,-age*18.0)
				var a := maxf(0.0,1.0-age/.85)
				draw_circle(pos,1.5+float(j%3),Color(.48,.31,.13,a*.65),true,-1.0,true)
		else:
			var life := .42 if e.kind==2 else .85 # 冲击寿命。
			var q := age/life # 归一化时间。
			var fade := exp(-age*9.0) # 地面反光短暂。
			var size := Vector2(85.0,24.0)*(1.0+q*.7)*(0.45 if e.kind==2 else 1.0)
			draw_texture_rect(_glow,Rect2(p-size*.5,size),false,Color(1,.63,.21,fade*.85))
			for j in range(4 if e.kind==2 else (8 if _low else 15)): # 从真实接触点释放碎屑。
				var theta: float = e.phase+j*2.399963 # 黄金角错开。
				var v := Vector2(cos(theta)*95.0,-absf(sin(theta))*70.0-20.0) # 抛散速度。
				var pos := p+v*age+Vector2(age*age*30.0,age*age*125.0)
				var radius := 2.0+float(j%3)*.9 # 高温核的大小。
				draw_texture_rect(_glow,Rect2(pos-Vector2.ONE*radius,Vector2.ONE*radius*2),false,Color(1,.68,.26,(1.0-q)*.95))

func reset() -> void:
	_events.clear()
	queue_redraw()
