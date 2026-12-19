## 约翰「坍星」的世界空间吸积盘、装甲接地和偏轴内爆。
extends Node2D
const Batch=preload("res://scripts/character/zombie_boss/john/aa_canvas_batch.gd")
## 同一吸积盘的前后两半共用着色器，使用独立、可阻光的混合层。
const ACCRETION = preload("accretion_disk.gdshader")
## 约翰原有的三通道等离子密度，用于物质团大轮廓、织纹和热侧裂线。
const FLOW_ATLAS = preload("res://assets/adventure/zombies/john/plasma_noise.png")
## 供料、剪流和最终抽空与镜头、姿态及原生击穿共用的秒点。
const Charge = preload("charge_score.gd")
## 真实桥面的炉灰、断板与掠镜炉壳。
const DeckEjecta = preload("deck_ejecta.gd")
## 主爆时才绘制的外抛层，使用普通透明混合使黑色板面确实遮光。
var _ejecta := DeckEjecta.new()
var _batch:Batch=Batch.new()
const DURATION:float=11.6
const HIT:float=Charge.CLIP_HIT
var origin:Vector2
var core:Vector2
var hands:PackedVector2Array
var feet:Vector2
var clock:float=0.
var phase_two:bool=false
var airborne:bool=false
var deck_feet:Vector2
var _gain:float=1.
var _dirs:Array[Vector3]=[]
## 相对于实际姿态摆放的后盘、前盘。飞散的真实甲片位于两者上方。
var _disc_faces: Array[ColorRect] = []
## 独占镜头时可把视效铺得更宽；另一名兄弟续战时保持局部尺度。
var _solo := true
## 真实秒数控制物质运动，延长演出时物质仍以正常速度进料。
var _motion_clock := 0.
## 统一的蓄力拍点，在旧短版入口中按同样的阶段比例推进。
var _charge_clock := 0.
## 有边界的实际栈桥列，各股卷料从对应桥上剥离。
var _charge_rails: Array[Vector3] = []
func _ready()->void:
	var mat:=CanvasItemMaterial.new();mat.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=mat
	var world: MainGameManager = get_parent().get_parent() as MainGameManager if get_parent() is CanvasLayer else null # 正式姿态与碎片所在的世界画布。
	if is_instance_valid(world):
		_solo = world.zombie_manager.get_living_bosses().is_empty()
		if is_instance_valid(world.board):
			for row: int in world.board.extent.x: # 铁屑与桥灰的原始来源。
				var cells: Array[PlantCell] = world.board.row_cells(row) # 某些预览可以没有该行。
				if not cells.is_empty():
					var lo := cells[0].get_spawn_global_position() # 真实桥面左端。
					var hi := cells[-1].get_spawn_global_position() # 真实桥面右端。
					_charge_rails.append(Vector3(lo.x,hi.x,lo.y-35.))
	add_child(_ejecta)
	_ejecta.z_index = 3
	_ejecta.bind(world,_solo)
	for face: int in 2: # 先后盘，再前盘。
		var plane := ColorRect.new() # 有界局部着色面，不读取 HUD 或整屏缓存。
		plane.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var disc_mat := ShaderMaterial.new() # 每个画布面保留自己的深度选择。
		disc_mat.shader = ACCRETION
		disc_mat.set_shader_parameter("near_side", face == 1)
		disc_mat.set_shader_parameter("flow_atlas",FLOW_ATLAS)
		plane.material = disc_mat
		plane.hide()
		if is_instance_valid(world):
			world.add_child(plane)
			plane.z_as_relative = false
			plane.z_index = 3901 if face == 1 else 3887
		else:
			add_child(plane)
			plane.z_index = 1 if face == 1 else -1
		_disc_faces.append(plane)
	for i:int in range(38):
		var a:float=float(i)*2.399963
		var z:float=lerpf(-.7,1.4,rand(i*3.15))
		var p:=Vector3(cos(a)*1.45,sin(a)*.75,z)
		_dirs.append(p.normalized())
func rand(s:float)->float:return fposmod(sin(s*127.1+311.7)*43758.5453,1.)
## 用 [param t] 采样已编排的姿态、[param centre] / [param points] / [param foot] 给出世界锚点。
## [param p2] 和 [param air] 区分战斗来源，[param wall_time] 是可选真实时间，未传时运动沿原时钟。
func present(t:float,centre:Vector2,points:PackedVector2Array,foot:Vector2,p2:bool,air:bool=false,wall_time:float=-1.)->void:
	clock=t;core=centre;hands=points;feet=foot;phase_two=p2;airborne=air;_gain=1.22 if p2 else .9
	_motion_clock = wall_time if wall_time>=0. else t
	_charge_clock = wall_time if wall_time>=0. else (t if t<Charge.DRAW else remap(t,Charge.DRAW,HIT,Charge.DRAW,Charge.HIT))
	_update_accretion(t,centre)
	_ejecta.sample(t-HIT,centre,foot)
	queue_redraw()

## [param t] 为原生死亡音轨时间，[param centre] 为实时胸甲爆心。压扁、破裂与余像只推动这两片世界画布。
func _update_accretion(t: float, centre: Vector2) -> void:
	var age := t-HIT # 相对内爆的秒数。
	var visible_disc := t>2.12 and age<3.30 # 超出这个窗口不提交任何吸积盘像素。
	for plane: ColorRect in _disc_faces: # 两个世界材质保持同一位置、同一轮廓。
		plane.visible = visible_disc
	if not visible_disc:
		return
	var load := smoothstep(2.12,3.10,t)*(.32+.68*smoothstep(3.78,5.15,t)) # 第一次跪地后才出现微弱引力像。
	var aperture := smoothstep(3.74,5.86,t) # 装甲过载期间吸积带横向扩张。
	var pinch := smoothstep(6.04,6.58,t)*(1.-smoothstep(0.,.24,age)) # 掐断前压到一条狭缝。
	var opening := smoothstep(.015,.30,age) # 真实甲片开始飞散后，余像向外退。
	var radius := lerpf(47.,235.,aperture)*(1.-.66*pinch) # 吸积盘世界半径。
	var memory := opening*smoothstep(.24,.89,age) # 厚盘消散，剩下引力透镜的半弧。
	var impact := 0. if age<0. else exp(-age*3.65)*(1.-smoothstep(.62,1.19,age)) # 横向破裂锋的寿命。
	var light := load*(1.-.52*pinch) # 临界寂静时，狭缝仍有一个光子环。
	if age>=0.:
		radius = lerpf(82.,359.,opening)+96.*smoothstep(.28,1.18,age)
		light = (1.14-.69*memory)*(1.-smoothstep(.72,2.49,age))
	radius *= (1. if _solo else .69)*(1. if phase_two else .88)
	var area := radius*Vector2(2.32,1.26) # 对应材质实际覆盖范围。
	var recoil := Vector2(-42.,8.)*opening*exp(-maxf(0.,age)*.65) # 破面在水平冲量中向左偏移。
	var tilt := lerpf(-.36,-.16,aperture)-.12*pinch+.19*opening # 同一盘面随扭矩侧翻。
	var incidence := lerpf(.39,.24,aperture)+.05*sin(t*1.73)*aperture # 盘面相对镜位的俯仰缩短。
	var pulse := 0. # 每次咽下物质都会在近胸转折处变宽，过心时外翼短暂失压。
	var finish := 0. # 外侧受撕扯的物质最终收成低亮针点。
	var supply := 0. # 炉桥物质实际进入近胸场的程度。
	if age<0.:
		pulse = _swallow(_charge_clock,Charge.SHEAR,.60)+_swallow(_charge_clock,Charge.SHOULDER,.69)*.81+_swallow(_charge_clock,Charge.BREAK,.83)*1.15
		finish = smoothstep(13.76,15.39,_charge_clock)
		supply = (.24+.82*smoothstep(3.64,6.38,_charge_clock))*(1.-smoothstep(14.0,15.14,_charge_clock))
		light = (smoothstep(2.12,3.67,t)*.34+.77*smoothstep(3.74,7.12,_charge_clock)+.22*pulse)
		var spread := 49.+157.*smoothstep(3.59,8.22,_charge_clock)+29.*smoothstep(9.62,12.23,_charge_clock) # 吸卷自脚边扩大到数座桥。
		radius = spread*(1.+.16*pulse)*(1.-.89*finish)*(1. if _solo else .69)*(1. if phase_two else .88)
		area = radius*Vector2(3.,1.78)
		tilt = -.09-.24*smoothstep(4.42,8.03,_charge_clock)+.094*sin((_motion_clock-3.8)*.67)*supply+.21*finish
		recoil = Vector2(-12.*supply+7.*pulse,-5.*supply)*(1.-finish)
	for plane: ColorRect in _disc_faces: # 正式节点与姿态同处世界坐标；独立预览继承自身局部变换。
		plane.size = area
		plane.pivot_offset = area*.5
		plane.position = centre+recoil-area*.5
		plane.rotation = tilt
		var disc_mat := plane.material as ShaderMaterial # 近远材质共用时间与辐射，但不读取其它画布。
		disc_mat.set_shader_parameter("score_time",t)
		disc_mat.set_shader_parameter("inclination",incidence)
		disc_mat.set_shader_parameter("radiance",light)
		disc_mat.set_shader_parameter("pinch",pinch)
		disc_mat.set_shader_parameter("impact",impact)
		disc_mat.set_shader_parameter("memory",memory)
		if age<0.:
			disc_mat.set_shader_parameter("material_time",_motion_clock)
			disc_mat.set_shader_parameter("feeding",supply)
			disc_mat.set_shader_parameter("gulp",pulse)
			disc_mat.set_shader_parameter("collapse",finish)

## 计算真实时刻 [param t] 距离进料相位 [param strike] 的单次起伏，半宽 [param width] 以秒计。
func _swallow(t: float, strike: float, width: float) -> float:
	var distance := (t-strike)/width # 不把独立的三次重压做成周期振荡。
	return exp(-distance*distance*2.)

## 随导演释放两个挂在真实战场的吸积面；独立展示时子面随本节点一起释放。
func _exit_tree() -> void:
	for plane: ColorRect in _disc_faces: # 正式战场可能先于本特效开始卸载。
		if is_instance_valid(plane) and plane.get_parent()!=self and not plane.is_queued_for_deletion():
			plane.hide()
			plane.queue_free()
	_disc_faces.clear()
func project(p:Vector3)->Vector2:
	var f:float=1./maxf(.35,1.+p.z/680.)
	return core+Vector2(p.x,p.y)*f
## Four-point tapered energy ribbons. Project each endpoint with independent Z.
func ribbon(a:Vector3,b:Vector3,w:float,alpha:float,heat:float=1.)->void:
	var p:Vector2=project(a);var q:Vector2=project(b)
	var direction:Vector2=(q-p).normalized()
	if direction.length_squared()<.01:return
	var n:Vector2=direction.orthogonal()
	var s:float=w/maxf(.35,1.+a.z/680.)
	var e:float=w*.07/maxf(.35,1.+b.z/680.)
	var poly:=PackedVector2Array([p+n*s,p-n*s,q-n*e,q+n*e])
	var col:=Color(.64,.09,1.,alpha*.24)
	_batch.polygon(poly,PackedColorArray([col,col,Color(.9,.3,1.,0.),Color(.9,.3,1.,0.)]))
	var points:=PackedVector2Array([p,q])
	# Keep the subpixel white core on the engine's exact native AA path.
	_batch.polyline(points,Color(.75,.25,1.,alpha*.5),maxf(.7,s*.38))
	draw_polyline(points,Color(1.,.82+.12*heat,1.,alpha*.76),maxf(.65,s*.11),true)
func _bolt(a:Vector2,b:Vector2,seed:float,w:float,alpha:float)->void:
	var pts:=PackedVector2Array([a]);var n:Vector2=(b-a).orthogonal().normalized()
	for j:int in range(1,7):
		var f:float=j/7.
		pts.append(a.lerp(b,f)+n*(rand(seed+j*9.)-.5)*sin(f*PI)*minf(46.,a.distance_to(b)*.36))
	pts.append(b)
	# Sparse hydraulic arcs are already cheap, retain all their exact native edges.
	if clock<3.8:
		draw_polyline(pts,Color(.66,.14,1.,alpha*.20),w*4.,true)
		draw_polyline(pts,Color(.82,.39,1.,alpha*.70),w,true)
	else:
		_batch.polyline_layers(pts,[Color(.66,.14,1.,alpha*.20),Color(.82,.39,1.,alpha*.70)],[w*4.,w])
	draw_polyline(pts,Color(1.,.95,1.,alpha),maxf(.6,w*.24),true)
## Planted boot/gauntlet impact. A depth-flattened pressure sheet travels
## laterally along the bridge; steel chips and sparks follow separate ballistic arcs.
func _landing()->void:
	if not airborne:return
	var a:float=clock-.82
	if a<0.:
		var u:float=clampf(clock/.82,0.,1.)
		if u>.23:
			for i:int in range(13):
				var seed:float=float(i)*18.4
				var p:Vector2=core+Vector2((rand(seed)-.5)*125.,-35.+rand(seed+1.)*95.)
				var len:float=(40.+rand(seed+3.)*105.)*u*u
				draw_line(p-Vector2(-9.,len),p,Color(.65,.30,1.,u*u*.45),1.0+rand(seed+2.)*1.5,true)
		return
	if a>1.18:return
	var intensity:float=exp(-a*4.9)
	# Force is transmitted along the actual steel, not a top-down circle.
	for side:float in [-1.,1.]:
		var run:float=(50.+a*410.)*(1.2 if side<0. else .74)
		var p:Vector2=feet+Vector2(side*run,0.)
		var q:Vector2=feet+Vector2(side*run*.22,-2.)
		var poly:=PackedVector2Array([q+Vector2(0.,-6.),p+Vector2(0.,-1.),p+Vector2(0.,4.),q+Vector2(0.,9.)])
		_batch.polygon(poly,PackedColorArray([Color(1.,.51,.15,intensity*.40),Color(1.,.74,.40,0.),Color(1.,.74,.40,0.),Color(.8,.27,.08,intensity*.22)]))
		draw_line(q,p,Color(1.,.78,.42,intensity*.66),maxf(.8,3.8*intensity),true)
	for i:int in range(31):
		var seed:float=float(i)*31.9
		var side:float=-1. if i%3!=0 else 1.
		var v:=Vector2(side*lerpf(100.,425.,rand(seed)),-lerpf(45.,215.,rand(seed+1.)))
		var pos:Vector2=feet+v*a+Vector2(0.,230.*a*a)
		var velocity:Vector2=v+Vector2(0.,460.*a)
		var streak:Vector2=velocity.normalized()*lerpf(7.,29.,rand(seed+2.))
		draw_line(pos-streak,pos,Color(1.,.44+.3*rand(seed+3.),.12,intensity),1.1+2.*rand(seed+4.),true)
		if i%5==0:
			var edge:Vector2=Vector2.from_angle(a*10.+seed)*4.
			draw_line(pos-edge,pos+edge,Color(.76,.47,.28,intensity*.8),3.,true)
func _draw()->void:
	_batch.begin(self)
	_draw_field()
	_batch.end()

func _draw_field()->void:
	_landing()
	var t:float=clock;var age:float=t-HIT
	# Hydraulic knee contact: a flat *directional* shower along the steel deck.
	for cue:float in [2.28,3.65]:
		var q:float=t-cue
		if q>=0. and q<.85:
			for i:int in range(19):
				var seed:float=i*31.7+cue
				var v:=Vector2(-1. if i%3!=0 else 1.,-.12-rand(seed)*.40)
				var pos:Vector2=feet+v*(45.+rand(seed+2.)*220.)*q+Vector2(0,130.*q*q)
				draw_line(pos-v*(12.+rand(seed+3.)*26.),pos,Color(1.,.53,.13,exp(-q*5.)*.85),1.3+rand(seed)*2.,true)
	if t<3.8:
		var failure:float=(1.-smoothstep(3.2,3.8,t))*(.4+.6*absf(sin(t*15.)))
		for i:int in range(5):
			var a:Vector2=hands[i%hands.size()] if not hands.is_empty() else core
			_bolt(a,core,i*31.4+floor(t*9.),1.2,failure*.45*_gain)
		return
	if age<0.:
		var inward := smoothstep(3.78,5.46,_charge_clock)*(1.-smoothstep(13.78,15.22,_charge_clock)) # 先出现在桥缝，最后的物质才离开远处的桥。
		if inward>.005:
			_draw_infall(_motion_clock,inward)
		return
	if age>1.38:
		return
	var release := exp(-age*3.63)*(1.-smoothstep(.80,1.38,age)) # 爆心后方留给碎甲，不再用满幅直线盖住它们。
	for i: int in 10: # 一侧掀出少数薄碎片，另一侧只有小反冲。
		var seed := float(i)*47.73 # 抛射物固定身份。
		var delay := rand(seed+8.)*.092 # 长短碎面分次剥开。
		var flight := age-delay # 该薄片的飞行时间。
		if flight<=0.:
			continue
		var v := _dirs[i*3] # 沿原有三维抛射方向投影。
		v.x = -(.65+.82*absf(v.x)) if i<7 else .38+.27*absf(v.x)
		v.y *= .54
		var distance := (140.+rand(seed)*440.)*(1.-exp(-flight*4.1))*_gain # 开裂当帧形成快速偏轴冲量。
		var tip := v*distance # 光片前沿。
		tip.y += 105.*flight*flight
		var tail := tip-v*(50.+85.*rand(seed+2.))*exp(-flight*2.35) # 薄片的尾迹比真实甲板更短。
		ribbon(tail,tip,2.+9.*rand(seed+3.)*release,release*.58)

## [param t] 为实际运动时间；[param gain] 决定摄入的物质量。灰屑从真实桥面先贴地滑移，再被扯进内云。
func _draw_infall(t: float, gain: float) -> void:
	var span := 1. if _solo else .61 # 兄弟同场时以约翰一侧的桥段为限。
	var total := 18 if _solo else 10 # 多道桥灰共用单批绘制。
	for i: int in total: # 长飞屑保留真实钢桥出处，而非始终在胸口环绕。
		var seed := float(i)*12.91+.61 # 每团灰和铁锈选择固定的桥与剪流方向。
		var right := i%5==1 # 主进料来自桥左，远肩处有少数反卷。
		var rail := Vector3(feet.x-600.,feet.x+310.,feet.y+float(i%3-1)*83.) if _charge_rails.is_empty() else _charge_rails[i%_charge_rails.size()] # 实际地图或独立预览下的起点。
		var sign_x := 1. if right else -1. # 贴地阶段从对应方向汇入。
		var source := Vector2(clampf(feet.x+sign_x*(152.+rand(seed)*529.)*span,rail.x,rail.y),rail.z-2.-rand(seed+1.)*8.) # 取材位置在桥板上。
		if not _solo and absf(source.y-feet.y)>150.:
			continue
		var turn := fposmod((t-3.78)*(.22+.145*rand(seed+2.))+rand(seed+3.),1.) # 同一条物质流连续前进；离开视野后才重入。
		var intensity := smoothstep(.0,.12,turn)*(1.-smoothstep(.76,.98,turn))*gain # 两端淡出，近胸处消失在云内。
		if intensity<.009:
			continue
		var ctl1 := source+Vector2(-sign_x*(58.+rand(seed+4.)*56.)*span,-10.*span) # 初期先沿真实钢桥松动。
		var ctl2 := core+Vector2(sign_x*(139.+rand(seed+5.)*115.)*span,(-104.+float(i%4)*51.)*span) # 旋流进入不同深度，最后转侧向接上云带。
		var end := core+Vector2(-sign_x*18.,-8.)*span # 物质隐入偏心压缩区。
		var head := source.bezier_interpolate(ctl1,ctl2,end,turn) # 当帧被剥离的钢材尖端。
		var last := source.bezier_interpolate(ctl1,ctl2,end,maxf(0.,turn-.028-.033*rand(seed+6.))) # 上一小段轨迹较暗。
		var axis := (head-last).normalized() # 让铁屑和拖尾都指向同一力线。
		if axis.length_squared()<.1:
			continue
		var half_width := axis.orthogonal()*(.84+rand(seed+7.)*2.6)*span # 薄铁片侧面受光。
		var heat := smoothstep(.19,.86,turn) # 脱离栈桥时是黄褐尘土，越接近内云越紫。
		var tint := Color(.88,.61,.35).lerp(Color(.86,.47,1.),heat) # 远近色温连续。
		var corner := head-axis*(2.8+5.*rand(seed+8.))*span # 保留能看见形状的三角碎屑。
		_batch.polygon(PackedVector2Array([last,corner+half_width,head,corner-half_width*.56]),PackedColorArray([Color(tint,0.),Color(tint,intensity*.63),Color(1.,.86,.72,intensity*.93),Color(tint,intensity*.32)]))

