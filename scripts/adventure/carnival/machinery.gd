## 实体机关，位于战斗对象之前、原生掉落和手持物之后。预警和正式命中使用同一份锁定格址。
extends Node2D

## 共享的原画与铜色。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 手持道具和屏幕按同一张实体站位图投放。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 上两行为魔术烟，后两行为奖杯炸出的纸礼花。
var _confetti := load("res://assets/adventure/carnival/house/confetti.webp") as Texture2D
## 彩排量身机外壳，玻璃灯列和指针实时绘制。
const HEIGHT_GAUGE := preload("res://assets/adventure/carnival/house/height.svg")
## 本次落杯真实达到了遗体奖门槛，才飞出相应的笑脸纹章。
var crowned := false
## 用于沿真实格界画线，不能在此复制棋盘尺寸。
const Rake := preload("res://scripts/adventure/carnival/rake.gd")
## 不可变的台面几何。
var rake: Rake
## 当前节目机关。
var kind: StringName
## 票选名单。只在正式预警时冻结，移动的植物不修改它。
var cells: Array[Vector2i] = []
## 彩排登场者不会因被追光灯跟随而延长寿命。
var _debut: WeakRef
## 量身尺的灯列读数，空场为零，巨人为满格。
var _stature := 0.0
## 落点几何中心，供奖杯、召唤阵和玫瑰使用。
var focus := Vector2.ZERO
## 礼帽跟随被选中的演员，仅存弱引用；消失的实例不应被持续引用。
var covered: Array[WeakRef] = []
## 最后一格烟雾的位置。
var puffs: Array[Vector2] = []
## 从台后到台前的绘制次序。抽出的演员列表单独保存，落帽顺序和换人不受遮挡顺序影响。
var _layers: Array[int] = []
## 预警以来的实秒。
var age := 0.0
## 剩余的最低预警时长，实际表演可能更长。
var lead := 0.0
## 道具在空中的时长，停放时为零。
var flight := 0.0
## 当前是悬挂、下降还是已经接地。
var moving := false
## 命中后的余韵。负数表示尚未落地。
var landed := -1.0
## 只作用于战斗层的烟雾与追光。
var _scrim := ColorRect.new()
## 当前雾量和落点，不用全屏采样后处理。
var _filter: ShaderMaterial
## 显像管内领结云的嘴心，只在开闸时取一次舞台坐标。
var _spout := Vector2.ZERO
## 飞行时间，独立于预警秒数。
var _air := 0.0
## 静态落点的中心列表。
var _points: Array[Vector2] = []
## 使用亮金区分获奖，艳粉区分刀具，冰蓝区分冰雹。
var _color := Art.GOLD
## 滚筒与爆点共用一张金星和蛋壳原画。
var _eggs := load("res://assets/adventure/carnival/rush/eggs.webp") as Texture2D
## 使用本场道具，绘制时不再查找纹理或向脚本常量挂图。
var _scenery := Art.new()

## 连接 [param layout] 的真实种植格，渲染层鼠标穿透。
func build(layout: Rake) -> void:
	rake = layout
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_scrim.show_behind_parent = true
	_filter = Art.gel(_scrim,preload("res://scripts/adventure/carnival/effects.gdshader"),Rect2(0,268,1600,558))
	add_child(_scrim)
	clear()

## [param mechanism] 为本次道具，[param addresses] 决定所有固定落点，[param seconds] 为最少预告时间。
func mark(mechanism: StringName, addresses: Array, seconds: float = 0.0) -> void:
	clear()
	kind = mechanism
	lead = seconds
	cells.assign(addresses)
	_color = {&"knife":Color("ff3355"),&"ice":Color("70eaff"),&"magic":Color("b3e7ff"),
		&"portal":Color("ff5597")}.get(kind,Art.GOLD)
	focus = Vector2.ZERO
	for address: Vector2i in cells: # 同一块木板的几何中心，避免摄像机缩放产生偏移。
		var p := rake.point(address.y+0.5,address.x+0.5) # 行、列地址变换成舞台像素。
		_points.append(p)
		focus += p
	if not _points.is_empty():
		focus /= _points.size()
	if kind == &"portal":
		focus = rake.foot(cells[0])
	var mode: int = {&"fog":1,&"cup":2,&"portal":3,&"sun":4}.get(kind,0) # 机关独占局部投影。
	_scrim.visible = mode>0
	_filter.set_shader_parameter(&"mode",mode)
	_filter.set_shader_parameter(&"foot",focus)
	_filter.set_shader_parameter(&"tint",_color)
	_filter.set_shader_parameter(&"amount",0.0)
	visible = true
	queue_redraw()

## [param targets] 是同一批合法活体，礼帽从上层落下，演员移动时帽子也跟着走。
func cover(targets: Array[Zombie000Base]) -> void:
	mark(&"magic",[])
	for actor: Zombie000Base in targets: # 不给原生演员添加需要清理的子节点。
		_layers.append(puffs.size())
		covered.append(weakref(actor))
		puffs.append(actor.global_position)
	_layers.sort_custom(_upstage)

## [param a] 比 [param b] 的起始脚点更靠后就先画。同一排由左到右，整段不交换层次。
func _upstage(a: int, b: int) -> bool:
	if puffs[a].y==puffs[b].y:
		return a<b if puffs[a].x==puffs[b].x else puffs[a].x<puffs[b].x
	return puffs[a].y<puffs[b].y

## [param seconds] 是道具距命中的剩余秒数，释放后才播放抛物线。[param spout] 只指定冰雹离开天气牌的位置。
func release(seconds: float, spout := Vector2.ZERO) -> void:
	_spout = spout
	moving = true
	flight = seconds
	_air = 0.0

## 只由节目结算帧调用，视觉爆点与逻辑走同一时钟。
func hit() -> void:
	landed = 0
	moving = false
	queue_redraw()

## [param dt] 为表演秒，暂停时不进。道具结束后不再逐帧重绘。
func advance(dt: float) -> void:
	if kind.is_empty():
		return
	age += dt
	if landed>=0:
		landed += dt
		if landed>(2.6 if kind==&"portal" else 1.24):
			clear()
			return
	if moving:
		_air += dt
	if _scrim.visible:
		var amount := smoothstep(0,0.52,age) # 追光落下和天气消退都不突闪。
		if kind == &"fog" and lead>0:
			_filter.set_shader_parameter(&"guest",get_local_mouse_position())
			amount *= 1.0-smoothstep(lead-1.2,lead,age)
		if landed>=0:
			amount *= 1.0-smoothstep(0.0,0.59,landed)
		_filter.set_shader_parameter(&"amount",amount)
		_filter.set_shader_parameter(&"clock",age)
	if kind == &"magic":
		for i: int in covered.size(): # 只有帽子锁定现场演员，奖杯和飞刀都不追踪。
			var actor := covered[i].get_ref() as Zombie000Base # 保存最后一次有效的落点。
			if is_instance_valid(actor) and not actor.is_death and not actor.is_queued_for_deletion():
				puffs[i] = actor.global_position
	queue_redraw()

## 清场只销毁当前节目的视图状态，与原生演员的所有权隔离。
func clear() -> void:
	kind = &""
	crowned = false
	_debut = null
	_stature = 0.0
	visible = false
	_scrim.hide()
	cells.clear()
	covered.clear()
	puffs.clear()
	_layers.clear()
	_points.clear()
	moving = false
	age = 0
	landed = -1.0
	flight = 0
	_air = 0

## 在布景、风雪等之后画高对比的地块警示；只在道具接地的一拍切成爆点。
func _draw() -> void:
	if kind.is_empty():
		return
	var k := clampf(_air/maxf(flight,0.001),0,1) # 该拍内的飞行比例。
	if landed<0 and kind in [&"knife",&"ice",&"cup"]:
		for i: int in cells.size(): # 所有落点有独立的轮廓，覆盖格边，格心仍可见。
			_mark_tile(cells[i],_points[i])
	match kind:
		&"knife",&"ice":
			for i: int in _points.size(): # 一次齐射的不同出手方向。
				var target := _points[i] # 命中判定冻结的格心。
				if landed>=0:
					_burst(target,landed,0.69 if kind==&"knife" else 0.51)
					if kind==&"knife" and landed<0.75:
						var lean := 0.16*cos(12*i)+0.23*sin(39*landed)*exp(-11*landed) # 红心道具砸入地板后短促回弹。
						_scenery.prop(self,3,target+Vector2(0,-60).rotated(lean),151,lean,Color(1,1,1,1.0-smoothstep(0.38,0.71,landed)))
				elif moving:
					_fall(target,i,k)
		&"cup": _prize()
		&"portal":
			_circle()
			if moving or landed>=0.0:
				_shell(k)
		&"magic": _hats()
		&"rose": _flower(k)
		&"wind": _wind()
		&"sun": _shafts()
		&"arrival":
			for p: Vector2 in _points: # 后台进入时的铜纸屑或白花。
				_shower(p,age)

## [param address] 的地面描边与实际判定完全一致，[param p] 为该格落点。
func _mark_tile(address: Vector2i, p: Vector2) -> void:
	var ring := rake.outline(address) # 不把梯形误画成 HUD 的平行矩形。
	var pulse := 0.5+0.5*cos(age*6.0) # 低频亮度变化，警示不会突然熄灭。
	draw_colored_polygon(ring,Color(_color,0.14+0.085*pulse))
	ring.append(ring[0])
	draw_polyline(ring,Color("27121ad9"),7.4,true)
	draw_polyline(ring,_color,4.5,true)
	for i: int in 4: # 四角亮边向格心折入。
		var a := ring[i].lerp(p,0.13) # 铜线端点。
		var b := ring[(i+1)%4].lerp(p,0.13) # 沿下一条短边。
		draw_line(a,a.lerp(b,0.21),Art.IVORY,2,true)
	if kind != &"cup":
		var fraction := 1.0 if moving else clampf(age/maxf(lead,0.1),0,1) # 持续收紧的圆环。
		var r := lerpf(30,21,fraction) # 保证不出格。
		draw_arc(p,r,0,TAU,36,Color("33112ab3"),4.5,true)
		draw_arc(p,r,-PI*0.5,TAU*fraction-PI*0.5+0.01,38,Art.IVORY,2.3,true)
		if kind==&"ice":
			for ray: int in 6: # 各格以雪花代替刀靶，暗底上仍能看清枝尖。
				var axis := Vector2.UP.rotated(ray*PI/3.0) # 六条主脉。
				draw_line(p,p+axis*14,_color,2.7,true)
				for edge: int in [-1,1]: # 倒折的冰棱。
					draw_line(p+axis*7,p+axis*11.7+axis.orthogonal()*4*edge,Color("caffff"),1.8,true)
		else:
			draw_line(p+Vector2(-8,-8),p+Vector2(8,8),_color,4,true)
			draw_line(p+Vector2(8,-8),p+Vector2(-8,8),_color,4,true)
		Art.print_at(self,p-Vector2(0,43),"!",30,_color,0,4)

## [param p] 是固定地址。[param index] 分离投掷弧度，[param k] 为同一截止帧的进度。
func _fall(p: Vector2, index: int, k: float) -> void:
	if kind == &"knife":
		var origin := Plan.monitor(-1 if index%2==0 else 1,Vector2(0.74-0.24*(posmod(floori(index*0.5),3)),0.59)) # 两扇玻璃交替出手。
		var travel := pow(k,1.36) # 模拟末段重力加速。
		var at := origin.lerp(p-Vector2(0,60),travel)-Vector2(0,168*sin(PI*travel)) # 各自的弧顶。
		var tilt := (1.0-k)*(TAU+1.0+index*0.43)+0.16*cos(index*12) # 落地时刀尖朝下。
		var extent := lerpf(67.0,151.0,k) # 从屏幕后方透视放大。
		Art.oval(self,p,Vector2(19,7)*(0.45+k),Color("2e0c2188"))
		draw_line(at,at+Vector2(0,-72*k),Color("ffe2d482"),3.4,true)
		_scenery.prop(self,3,at,extent,tilt)
	else:
		_hail(p,index,k)

## [param p] 是一粒雹核的格心，[param index] 区分两排扇面，[param k] 从吐出到接地。
## 前段冲出显像管，横过台前再砸向格心。同一列前后两颗走不同弧线，绝不在空中叠成一串。
func _hail(p: Vector2, index: int, k: float) -> void:
	var front := index*2>=_points.size() # 近排的冰粒抛得更远，先发齐落。
	var side := 1 if front else -1 # 后排先向左拐开。
	var u := clampf((k-(0.0 if front else 0.124))/(1.0 if front else 0.876),0,1) # 所有格子在同一拍触发。
	if u<=0:
		return
	var a := _spout+Vector2(-101+side*45+(index%4)*24,159+side*41) # 第一个弯完全离开玻璃。
	var b := Vector2(p.x+side*55,312+side*24+12*sin(index)) # 脚灯槽前散开后分别向下。
	var head := _spout.bezier_interpolate(a,b,p,u) # 雹核的亮面。
	var back := _spout.bezier_interpolate(a,b,p,maxf(0,u-0.128)) # 与镜头远近一起伸缩的冰尾。
	var unit := (head-back).normalized() # 雨丝方向。
	var edge := unit.orthogonal() # 转向时不让拖尾横穿晶体。
	var radius := lerpf(7.5,19.0 if front else 16.0,sqrt(u)) # 前后排在同一焦面内仍有尺寸变化。
	var tilt := 4.1*u*side-0.43*index # 晶体不一起翻面。
	if head.distance_squared_to(back)>1.0:
		draw_colored_polygon(PackedVector2Array([head+edge*radius*0.62,back,head-edge*radius*0.62]),Color("9dedff9f"))
		draw_line(back+edge*radius,head+edge*radius,Color("dcffffc5"),1.65,true)
		Art.gleam(self,back-edge*radius*0.64,4.6+2.0*cos(index*3+u*19))
	Art.halo(self,head,radius*2.0,Color("8deaff80"))
	_crystal(head,radius,tilt)
	# 只在吐出的一瞬间照亮屏内打领结的云。
	if index==0 and k<0.45:
		Art.gleam(self,_spout,28.0*sin(PI*k/0.45))

## [param p] 处半径 [param r] 的冰晶。按 [param angle] 翻转的切面延续天气牌上青绿色的手绘菱形。
func _crystal(p: Vector2, r: float, angle: float) -> void:
	draw_set_transform(p,angle,Vector2.ONE*r)
	var contour := PackedVector2Array([Vector2(-0.16,-1.18),Vector2(0.71,-0.74),Vector2(0.89,0.13),
		Vector2(0.59,0.85),Vector2(-0.26,1.13),Vector2(-0.91,0.38),Vector2(-0.78,-0.52)]) # 有意保留手切的不规则外轮廓。
	var center := Vector2(0.14,-0.13) # 斜向的断口。
	var faces := [Color("bdfbfb"),Color("6ac3d8"),Color("4695be"),Color("81e1e7"),
		Color("347896"),Color("6ecacb"),Color("e6ffff")] # 高光掠过靠左的短边。
	contour.append(contour[0])
	draw_colored_polygon(contour.slice(0,7),Color("b1edeb"))
	for j: int in 7: # 从中心折向七个外面。
		draw_colored_polygon(PackedVector2Array([center,contour[j],contour[j+1]]),faces[j])
	draw_polyline(contour,Color("161331"),0.235,true)
	draw_polyline(contour,Color("dcfffc"),0.108,true)
	draw_polyline(PackedVector2Array([contour[6],center,contour[3]]),Color("f3ffff"),0.09,true)
	draw_set_transform(Vector2.ZERO)
	Art.gleam(self,p+Vector2(-0.41,-0.65).rotated(angle)*r,r*0.41)

## 台板上的落点和照亮它的跑马灯只出现一次，和获奖实况不是两套判定。
func _prize() -> void:
	print_cup(self)
	if landed>=0:
		_burst(focus,landed,1.29)
		_shower(focus,landed)
		return
	var corners := PackedVector2Array() # 由左上起顺时针绕过四条外边。
	for i: int in 4: # 地址横坐标是行，纵坐标是列。
		corners.append(rake.outline(cells[[0,2,3,1][i]])[i])
	for i: int in 4: # 周边灯泡，透视与台板共线，约每隔十五像素一盏。
		var a := corners[i] # 第一颗归起点。
		var b := corners[(i+1)%4] # 终点那颗灯留给下一条边。
		var count := 16 if i%2==0 else 12 # 四为一组追灯。
		for j: int in count: # 以脱手为加速点。
			var p := a.lerp(b,float(j)/count) # 台板上的灯坐标。
			var on := posmod(j-floori(10*age+16*_air),4)<2 # 两亮两暗。
			draw_circle(p,4.2,Art.INK,true,-1,true)
			draw_circle(p,3.31,Art.IVORY if on else Color("ce521d"),true,-1,true)
			if on:
				Art.halo(self,p,14.4,Color("ffce5589"))

## [param canvas] 为场边实况，只拍下本次的道具，不重绘警告文字与棋盘。
func telecast(canvas: Node2D) -> void:
	if kind==&"cup":
		print_cup(canvas)
	elif kind==&"rose":
		_pitch(canvas,clampf(_air/maxf(flight,0.001),0,1))

## 为 [param canvas] 上这一格印出飞行的实物或爆开的花。转播摄影机与真实台口走同一条曲线。
func print_cup(canvas: Node2D) -> void:
	if kind!=&"cup":
		return
	if landed>=0:
		_rosette(canvas)
		return
	if not moving:
		return
	var k := clampf(_air/maxf(flight,0.001),0,1) # 脱手后按台上的秒数结算，不以帧计。
	var side := signf(focus.x-Plan.BURDEN.x) # 靠近中心时也保持偏心转矩。
	var turn := 1.0-pow(1.0-k,2.6) # 杯身先绕过演员，再落向四格中心。
	var crown := Plan.BURDEN.lerp(focus,k*k) # 高度只服从重力项。
	crown.x = lerpf(Plan.BURDEN.x,focus.x,turn)
	crown.y += -63.0*sin(PI*k)-40.0*k*(1.0-k)
	var height := Plan.PRIZE+64.0*smoothstep(0.0,0.76,k) # 离开主持台后透视放大。
	var slope := side*TAU*smoothstep(0.007,0.72,k) # 整整一圈，停转后竖直砸下。
	if k>0.5:
		Art.oval(canvas,focus,Vector2(60.0,21.0)*k,Color("34071f8d"))
		for x: int in range(-3,4): # 周围几根明暗不一的高速线。
			var tail := crown+Vector2(x*19.0,-26.0-38*cos(x*5.7)) # 固定在底座之上。
			var trail := Vector2(0,-height*(0.59+0.78*k)-x*16) # 切到落地格立刻断尾。
			canvas.draw_line(tail,tail+trail,Color(1,0.86,0.51,0.89*smoothstep(0.55,0.79,k)),2.6,true)
	Art.halo(canvas,crown-Vector2(0,height*0.5).rotated(slope),131,Color("ffae2369"))
	_scenery.trophy(canvas,crown,height,slope,cos(age*13.1))

## 留住刚刚到场的 [param guest] 的弱引用。仅 [param giant] 且实际到场的嘉宾能把量身尺顶满。
func measure(guest: Zombie000Base, giant: bool) -> void:
	_debut = weakref(guest) if is_instance_valid(guest) else null
	_stature = 1.0 if giant else 0.29
	if _debut==null:
		_stature = 0.0
	hit()

## 沿出场口升起庙会打力机式的量身尺。鼓点把灯一路推到顶，揭晓后指针跌到真实体型相应的一档。
func _gauge() -> void:
	var up := smoothstep(0.0,0.37,age)*(1.0-smoothstep(2.2,2.58,landed)) # 升降台进出，中央的演员不动。
	if up<0.01:
		return
	var base := focus+Vector2(109,0) # 位于棋盘最右边线以外，留出完整预警区域。
	var level := smoothstep(0.15,1.68,age) # 倒数前先吹足牛皮。
	if landed>=0:
		var fall := smoothstep(0.075,0.41,landed) # 先停两格，再突然下坠。
		level = lerpf(1.0,_stature,fall)
		if landed>0.41 and _stature<0.9:
			level += 0.12*sin((landed-0.41)*22.0)*exp(-(landed-0.41)*7.0)
	var shrink := clampf((base.y-321.0)/220.0,0.55,1.0) # 最上一行不能遮住主持台的人。
	draw_set_transform(base,0,Vector2(shrink,shrink*up))
	draw_texture_rect(HEIGHT_GAUGE,Rect2(-34,-220,68,224),false)
	for i: int in 10: # 十粒小灯逐颗熄掉。
		var p := Vector2(0,-33-15.7*i) # 留出上端五角星。
		var on := level>i/10.0 # 空场时一粒都不亮。
		draw_circle(p,4.0,Color("ffc452") if on else Color("57373b"))
		if on:
			draw_circle(p-Vector2(0,0.75),2.5,Art.IVORY)
	var center := Vector2(0,-32.0-148.0*clampf(level,0,1)) # 活动表针版本只停在三种读数。
	draw_rect(Rect2(center-Vector2(16,4),Vector2(32,8)),Color("64102b"))
	draw_rect(Rect2(center-Vector2(15,2),Vector2(30,4)),Color("ff693a"))
	draw_colored_polygon(PackedVector2Array([center-Vector2(38,0),center-Vector2(13,7),center-Vector2(13,-7)]),Art.GOLD)
	draw_line(center-Vector2(28,0),center+Vector2(14,0),Art.IVORY,1.5,true)
	if level>0.99:
		Art.gleam(self,Vector2(0,-200),11.0+2*cos(5*age),Art.IVORY)
	draw_set_transform(Vector2.ZERO)
	if landed<0 or _debut==null:
		return
	var actor := _debut.get_ref() as Zombie000Base # 若玩家抢先解决演员，追光随之熄灭。
	if not is_instance_valid(actor) or actor.is_death or actor.retiring_from_battle:
		return
	var foot := actor.global_position # 原生角色持续向左行走，台下的追光也应随之移动。
	var radius := 64.0 if _stature==1.0 else 37.0 # 照明面积只包住该演员。
	Art.oval(self,foot,Vector2(radius,10),Color(1.0,0.72,0.33,0.18*up))
	draw_set_transform(foot,0,Vector2(1,0.26))
	draw_arc(Vector2.ZERO,radius,0,TAU,42,Color(1.0,0.87,0.53,0.82*up),3.2,true)
	draw_set_transform(Vector2.ZERO)

## 地面召唤阵含两个反转三角和沿场地透视压低的轨道。
func _circle() -> void:
	_gauge()
	if landed>=0:
		_burst(focus-Vector2(0,43),landed,1.08)
		return
	draw_set_transform(focus,0,Vector2(1,0.46))
	draw_circle(Vector2.ZERO,112,Color("351433b0"))
	for r: int in [78,98,105,114]: # 同心镀金唱片。
		draw_arc(Vector2.ZERO,r,0,TAU,94,Art.IVORY if r==105 else _color,3.4,true)
	for s: int in [-1,1]: # 相反方向转动。
		var line := PackedVector2Array() # 三角形各自有闭合边线。
		for j: int in 4: # 下一个顶点回到起点。
			line.append(Vector2.RIGHT.rotated(s*age+TAU*j/3.0)*86)
		draw_polyline(line,Art.GOLD,3.4,true)
	draw_set_transform(Vector2.ZERO)
	for i: int in 21: # 自下而上蒸腾的星点以落点为根。
		var h := fmod(age*0.78+i*0.67,1.0) # 升降周期。
		Art.gleam(self,focus+Vector2(89*cos(i*1.77),-142*h),4+sin(h*PI)*7,Color(_color,1.0-h))

## 原画礼帽倒置扣下。烟雾遮住换角的一刻，散开时只能见到已成功替换的演员。
func _hats() -> void:
	for i: int in _layers: # 演员在被罩住期间可能走动，也可能被玩家提前打掉。
		var foot := puffs[i] # 上一次有效着地点。
		if landed>=0:
			_smoke(foot-Vector2(0,46),landed,i)
			continue
		var actor := covered[i].get_ref() as Zombie000Base # 无效演员直接撤帽，不产生替身。
		if not is_instance_valid(actor) or actor.is_death or actor.is_hypno or actor.is_queued_for_deletion():
			continue
		var run := age-0.059*i # 一顶从另一顶帽里跃出。最末一顶出手时仍在持帽原画上。
		var k := clampf(run/0.78,0,1) # 对齐演员脚下的遮罩。
		Art.oval(self,foot,Vector2(65,15),Color("92ecff56"))
		if run<=0:
			continue
		var apart := _spacing(i) # 同一排挤在一起时只把帽冠错开，不移动演员和影子。
		var goal := foot+Vector2(apart,-65.0) # 贴地时遮住身体。
		var send := Plan.TOP_HAT+Vector2(-79+11*i,97+6*i) # 帽沿从手里翻出，甩过圆台前方。
		var curl := Vector2(goal.x+42*cos(i*2.3),lerpf(285,goal.y,0.16)) # 扇面展开后各自扣向鞋子。
		var p := Plan.TOP_HAT.bezier_interpolate(send,curl,goal,k) # 落下的帽子逐个接住在走动的演员。
		var pop := 1.0-smoothstep(0.0,0.18,absf(run-0.78)) # 帽檐碰地时短促拍扁。
		var extent := lerpf(36.0,152.0,smoothstep(0,0.85,k))+7.0*pop # 由主持台穿过脚灯靠近镜头。
		var lean := (-PI+0.25*sin(i))*(1.0-smoothstep(0.0,0.94,k))+0.08*sin(age*8+i)+apart*0.005 # 倒扣后带一点服帖的余势。
		if k<1.0:
			var trace := Plan.TOP_HAT.bezier_interpolate(send,curl,goal,maxf(k-0.14,0.0)) # 仅留几粒白星。
			Art.gleam(self,trace,5.9+3.2*sin(age*13+i),Art.GOLD)
		draw_colored_polygon(PackedVector2Array([Vector2(foot.x-5,326),Vector2(foot.x+5,326),
			foot+Vector2(73,1),foot+Vector2(-73,1)]),Color(0.85,0.92,1.0,k*0.155))
		_scenery.prop(self,1,p,extent,lean)
		Art.gleam(self,p+Vector2(0.29,-0.22).rotated(lean)*extent,extent*(0.06+0.027*sin(age*9+i)))
		if age>1.52:
			_smoke(foot-Vector2(0,46),age-1.97,i)

## [param index] 对应帽子和烟幕的原始编号。净横移最多为帽檐半宽的四成。
func _spacing(index: int) -> float:
	var bias := 0.0 # 两顶相邻的帽子各向对方的外侧退让。
	for j: int in _layers: # 只比较同排或相邻道上靠得很近的演员。
		if j==index:
			continue
		var separation := puffs[index]-puffs[j] # 斜台上左右两人的真实距离。
		var close := 1.0-smoothstep(0.0,143.0,separation.length()) # 不改变宽松队形。
		var side := signf(separation.x) if absf(separation.x)>0.001 else signf(float(index-j)) # 同一锚点时使用出场先后。
		bias += side*close*25.0
	return clampf(bias,-27,27)

## [param center] 对准脚边的匣口。[param elapsed] 在落帽时用负时间，换人那格必须罩满，随后才能散开。
## [param index] 让并排演员的卷云方向和扬起时间稍微错开，不能提前看见帽下的结果。
func _smoke(center: Vector2, elapsed: float, index: int) -> void:
	var k := elapsed-0.02*(index%3) # 只有碎烟的时机允许错开。
	if k>0.74:
		return
	var n := 0 if k< -0.24 else (1 if k< -0.1 else 2) # 靴底漏出一小股烟，再遮住整个演员。
	if k>=0.11:
		n = 3 if k<0.26 else (4 if k<0.47 else 5)
	var size: float = [141,169,189,207,223,238][n] # 遮盖范围先扩再空，升起时边缘让开前后演员。
	var lift := float([1,9,16,24,40,55][n]) # 每格有独立的重心。
	_flourish(n,center-Vector2(0,lift),size,index%2==1,1.0-smoothstep(0.48,0.74,k))

## [param canvas] 在真正宣读遗体奖的那一次才印骷髅纹章。无伤和拒奖都只喷出空礼花。
func _rosette(canvas: Node2D) -> void:
	if landed>0.83:
		return
	var cel := 6 if landed<0.056 else 7 # 一小格冲击白、一大格金色爆点。
	if crowned and landed>=0.117 and landed<0.5:
		cel = 8 if landed<0.333 else 9
	elif landed>=0.19:
		cel = 10 if landed<0.6 else 11
	var size: float = [211,241,303,274,294,326][cel-6] # 峰值停五格供读图，彩纸一拍散开。
	var center := focus-Vector2(0,10.0+minf(0.52,landed)*94.0) # 烟花冒起，固定判定点和冲击环不动。
	var source := Rect2(cel%3*352,floori(cel/3.0)*352,352,352) # 共用机关画册下两行。
	var frame := Rect2(center-Vector2.ONE*size*0.5,Vector2.ONE*size) # 以落地时定下的四格为中心。
	canvas.draw_texture_rect_region(_confetti,frame,source,Color(1,1,1,1.0-smoothstep(0.60,0.83,landed)))

## 从三列烟花图中取第 [param cel] 格，按 [param width] 和 [param flip] 放在 [param center]，尾烟透明度为 [param alpha]。
func _flourish(cel: int, center: Vector2, width: float, flip: bool, alpha: float) -> void:
	var source := Rect2(cel%3*352,floori(cel/3.0)*352,352,352) # 每格含八像素出血。
	var target := Rect2(-width*0.5,-width*0.5,width,width) # 在格心对齐。
	draw_set_transform(center,0,Vector2(-1 if flip else 1,1))
	draw_texture_rect_region(_confetti,target,source,Color(1,1,1,alpha))
	draw_set_transform(Vector2.ZERO)

## 玫瑰只命中头顶的视觉锚点，进度 [param k] 不触发任何战斗接口。
func _flower(k: float) -> void:
	_pitch(self,k)
	if landed>=0:
		return
	for j: int in 6: # 断开为六点，拖尾从回身轨迹跳到植物头顶。
		var phase := maxf(0,k-j*0.025) # 花瓣比花头慢半拍。
		var point := _fastball(phase)+Vector2(0,11*sin(6*phase+j*2.6)) # 沿法线甩出。
		Art.gleam(self,point,10.0-j,Art.RED if j%2==0 else Art.IVORY)

## [param u] 是出手到落点的实秒进度，球路先冲镜头，再沿重力弯向头顶。只影响送花。
func _fastball(u: float) -> Vector2:
	var head := focus-Vector2(0,42) # 最终接花位置。
	var launch := Plan.MARK+Vector2(37,-143) # 投手的掌心在台口中线偏右。
	return launch.bezier_interpolate(launch+Vector2(-43,-140),head+Vector2(44,-291),head,u)

## [param canvas] 是真实场地或台上镜头，[param k] 为飞行进度。落地会在台板上弹一次。
func _pitch(canvas: Node2D, k: float) -> void:
	if landed<0:
		var size := 63.0+32*k+96*pow(sin(PI*clampf(k*1.238,0.0,1.0)),2.0) # 从观众眼前擦过，不长期遮挡。
		var turn := k*TAU*1.19 # 单圈多一点，花头先砸下。
		_scenery.prop(canvas,4,_fastball(k),size,turn)
	else:
		var p := focus-Vector2(0,42) # 碰撞不递归进入伤害流程。
		var b := minf(1.0,landed/0.74) # 弹起到花朵落地。
		_scenery.prop(canvas,4,p+Vector2(45*b,62*b-43*sin(b*PI)),86,1.23+2.3*b,Color(1,1,1,1-smoothstep(0.68,1.18,landed)))
		if landed<0.38:
			Art.print_at(canvas,p-Vector2(38,13+landed*44),"♥",32,Art.RED,0,3)

## 顺风线始终从生成端指向防线。
func _wind() -> void:
	for i: int in 25: # 错开周期的拖尾。
		var phase := fmod(age*0.66+i*0.173,1.0) # 每个风带的相对进度。
		var p := Vector2(1400-1210*phase,399+i*47%390+sin(age*3+i)*9) # 位于真实棋盘的攻击行上。
		var tail := p+Vector2(86+14*(i%5),0) # 远端逐渐褪去。
		draw_line(p,tail,Color(0.89,0.94,1,0.37*sin(PI*phase)),1.9,true)
		if i%3==0:
			draw_arc(p-Vector2(0,9),9,PI/2,TAU-1,19,Color(1,0.94,0.83,0.66*sin(PI*phase)),1.8,true)

## 晴天只有暖光照在格面，不加阳光或战斗属性。
func _shafts() -> void:
	for i: int in 29: # 斜光中的金尘。
		var p := Vector2(233+i*83%1001,418+fmod(372.0+i*49-age*13,363)) # 只在台下。
		Art.gleam(self,p,6+sin(i+age*2)*4,Color("ffdf8ebc"))

## [param center] 发出 [param elapsed] 秒的彩纸雨，适用于开奖、谢幕。
func _shower(center: Vector2, elapsed: float) -> void:
	var k := minf(elapsed/1.23,1) # 纸片先被抛起，然后受重力下坠。
	for j: int in 21: # 纸片复用三个油墨色。
		var p := center+Vector2(cos(j*4)*118*k,137*k-sin(PI*k)*(154+j*7%108)) # 每张略有速度差。
		var ink: Color = [Art.IVORY,Art.GOLD,Art.RED][j%3] # 按面朝向改变正反面宽度。
		draw_set_transform(p,k*8+j,Vector2(1,maxf(0.15,absf(cos(j+k*13)))))
		draw_rect(Rect2(-2,-6,6,12),Color(ink,1.0-k*k))
	draw_set_transform(Vector2.ZERO)

## 在 [param p] 播放 [param time] 秒的放射爆点。[param size] 决定投影尺度，不能改变伤害范围。
func _burst(p: Vector2, time: float, size: float) -> void:
	if time>0.82:
		return
	var k := time/0.82 # 以偏快的首段进行冲击。
	var r := size*(1.0-pow(1.0-k,4))*94.0 # 放射扩展半径。
	var color := Color(_color,(1-k)*(1-k)) # 消失前给战斗轮廓让位。
	if time<0.24:
		Art.gleam(self,p,54*size+11,Color(1,1,0.94,1.0-time/0.24))
	# 落杯信号与绘制可能同帧。半径尚为零时只曝光星芒，避开面积为零的射线三角形。
	if r<1.0:
		return
	for j: int in 12: # 放射线逐段抽短，尖尾使用三角轮廓。
		var a := PI*j/6.0 # 两两相对的角度。
		var end := p+Vector2.RIGHT.rotated(a)*r*(1.04+0.33*sin(j*17)) # 隔条伸长。
		var trail := p.lerp(end,0.23+0.72*k) # 朝外侧飞散。
		var n := Vector2.UP.rotated(a)*3.4*size # 尾部宽度。
		draw_colored_polygon(PackedVector2Array([trail+n,trail-n,end]),color)
	draw_arc(p,maxf(0.9,r*0.75),0,TAU,49,Color(1,0.85,0.62,color.a),3.0,true)

## 金星玻璃球从玻璃孔里脱出，完整落在法阵上。[param k] 为导播记下的放球行程。
## 沿接缝扣开两片蛋壳，利用和滚筒一致的原画，绝不预报这一轮实际召唤结果。
func _shell(k: float) -> void:
	if landed>0.63:
		return
	var point := focus-Vector2(0.0,48.0) # 两脚之间的台板与量尺一致。
	if moving:
		var travel := minf(1.0,k*1.15) # 落地与爆点之间留出三帧。
		var at := _spout.lerp(point,travel) # 旋钮中心经过完整的弧线。
		at.y -= 99.0*sin(PI*travel)
		var width := smoothstep(0.0,0.101,k)*153.0*(1.0+0.736*sin(PI*travel)) # 抛向摄影机。
		if width<=0.5:
			return
		Art.oval(self,Vector2(at.x,focus.y),Vector2(width*0.37,9),Color("1807217a"))
		Art.halo(self,at,width*0.81,Color("ffb01663"))
		var contact := 1.0-0.31*sin(PI*clampf((k-0.864)/0.136,0,1)) # 壳先着地压扁。
		draw_set_transform(at+Vector2(0,(1.0-contact)*43.0),-TAU*(1.0-travel),Vector2(1.0+0.42*(1-contact),contact))
		draw_texture_rect_region(_eggs,Rect2(Vector2.ONE*width*-0.5,Vector2.ONE*width),Rect2(627,627,627,627))
	else:
		var t := maxf(0.0,landed)/0.63 # 离开格内的速率。
		var alpha := 1.0-smoothstep(0.39,1.0,t) # 前六格基本不透。
		for side: int in [-1,1]: # 上壳向左飞，下壳向右扫过台板。
			var shell := point+Vector2(side*143*t,118*t*t-(252 if side<0 else 98)*t) # 左片弧线更大。
			draw_set_transform(shell,side*t*5.72,Vector2.ONE*(1.0-0.57*t))
			draw_texture_rect_region(_eggs,Rect2(-76.5,-76.5 if side<0 else 0.0,153.0,76.5),
					Rect2(627,627 if side<0 else 940.5,627,313.5),Color(1,1,1,alpha))
	draw_set_transform(Vector2.ZERO)
