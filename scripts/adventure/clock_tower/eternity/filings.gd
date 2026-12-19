## 浮灰与被铆缝剥下的金属薄片。受力前附着在真实机台，离开后完全按惯性行进。
extends Node3D

## 在承板的三维局部空间发射，沿屏幕方向求传力先后。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 翻转、上升、换向过程中都取当前刻的格面。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 离地粒子上限，快速重复施法时先留给新一记冲击。
const LIMIT := 264
## 粉尘与金箔共享同一入射光，但一个只散射，另一个按真实棱面反光。
const COAT := preload("res://shaders/adventure/clock_tower/filings.gdshader")

## 存活时间只取决于发力的那一帧，避免随刷新率改变散布与掉落轨迹。
class Flake:
	## 绝对舞台秒，压力到达这道缝才可离地。
	var release: float
	## 粒子消散前的秒数。
	var life: float
	## 机台序号，负数表示已经自由飞行。
	var seat: int
	## 起初是承板局部坐标，脱离后记入世界坐标。
	var origin: Vector3
	## 脱离时的速度，米每秒。
	var velocity: Vector3
	## 回拨波汇入的光心。到真正离开承板时才根据最新位置求初速度。
	var destination: Vector3
	## 重力减去气流和机台加速度后的竖向加速度。
	var fall: float
	## 阻力和速度的比例，单位每秒。
	var drag: float
	## 金属薄片的转轴。
	var axis: Vector3
	## 离地时的自旋速度，弧度每秒。
	var spin: float
	## 标准尺寸。尘团在飞出后会扩散。
	var size: float
	## 尘团只用散射，金属片转向时才反射硬光。
	var dust: bool
	## 每片固定的色阶和涡旋初相。
	var tone: float

## 借用本局形变后的承台矩阵。
var motor: Motion
## 各自只占一次实例化提交。
var flakes: MultiMesh
## 遮蔽由甲板深度决定的薄尘。
var ash: MultiMesh
## 尚在等待波抵达或已经离开的各片。
var drifts: Array[Flake] = []
## 不取用战斗、召唤或回溯的随机流。
var die := RandomNumberGenerator.new()

## [param mechanism] 在切换关卡时随平台一起释放。
func _init(mechanism: Motion) -> void:
	motor = mechanism
	die.seed = 67620517
	flakes = _cast(_foil(),false)
	ash = _cast(QuadMesh.new(),true)

## 一块有脊、背面可见的弯折铆边，按折线取法向。碎片翻转时横截面连续变窄。
static func _foil() -> ArrayMesh:
	var strip := SurfaceTool.new() # 同一份几何只生成一次。
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	strip.set_smooth_group(-1)
	var points := PackedVector3Array([Vector3(-.773,.093,-.181),Vector3(.552,-.163,-.173),
		Vector3(-.451,.149,.038),Vector3(.751,-.017,.047),Vector3(-.583,-.033,.24),Vector3(.516,-.038,.181)]) # 两边卷曲的薄片。
	for i: int in [0,1,2,2,1,3,2,3,4,4,3,5]: # 以中部折线分割两侧刻面。
		strip.add_vertex(points[i])
	strip.generate_normals()
	return strip.commit()

## 建立 [param shape] 的实例批次，[param soft] 区分可扩散的粉尘和坚硬的金属断面。
func _cast(shape: Mesh,soft: bool) -> MultiMesh:
	var batch := MultiMesh.new() # 有界池，静止时不提交任何面。
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = shape
	batch.instance_count = LIMIT
	batch.visible_instance_count = 0
	batch.custom_aabb = AABB(Vector3(-38.,-16.,-32.),Vector3(76.,62.,64.))
	var part := MultiMeshInstance3D.new() # 以机座为原点，参与遮挡。
	part.multimesh = batch
	# 两层透明池同原点、同包围盒。只为铜屑固定 1 毫米的排序偏移，避免提交次序改变叠色，不动几何和深度。
	part.sorting_offset = 0.0 if soft else 0.001
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var finish := ShaderMaterial.new() # 不读取屏幕，也不改变金属板上的交互判断。
	finish.shader = COAT
	finish.set_shader_parameter("soft",soft)
	part.material_override = finish
	add_child(part)
	return batch

## [param cue] 决定传播方式，[param point] 是真实投影，[param axis] 是屏幕方向。
## [param when] 已含落索延迟；[param power] 调整发射速度，重复命中不超过池容量。
func strike(cue: StringName,point: Vector2,axis: Vector2,when: float,power: float) -> void:
	var roof := cue==&"break" # 高处石灰和铜箍先于沉重的楔石到达甲板。
	var snap := cue==&"plunge" # 半血先在两处卷扬机剥落。
	var wake := cue==&"wake" # 翼下只扰动航线旁的细尘。
	var retreat := cue==&"rewind" # 逆流把台面浮灰重新拉回光心。
	var end := cue==&"finale" # 停摆后向天井上升。
	var plate := cue==&"pier" # 小块砸地已有实体碎石，只补局部灰。
	var count := 112 # 离台前按到达范围裁减，局部落石只扬起少量尘土。
	match cue:
		&"break":
			count = 193
		&"plunge":
			count = 163
		&"finale",&"rewind":
			count = 118
		&"wake":
			count = 83
		&"pier":
			count = 43
	var camera := Deck.camera() # 折算上方拱顶和视线处的纵深。
	var sink := camera*(Vector3(point.x-711.,400.-point.y,-Deck.FOCAL)*39./Deck.FOCAL) # 汇入瞳心的延长线。
	var across := axis.orthogonal() # 航迹横切方向。
	for i: int in range(count): # 锁在边缝上，一次敲击只释放一部分边缝。
		var grain := Flake.new() # 脱离后不再从机台读取姿态。
		grain.seat = die.randi_range(0,Deck.COUNT-1)
		var edge := die.randf_range(-.86,.86) # 沿边缘的位置。
		var side := -.936 if die.randf()<.5 else .936 # 左右卡槽或上下卡槽。
		grain.origin = Vector3(side,.119,edge) if i%2==0 else Vector3(edge,.119,side)
		var seat := motor.frames[grain.seat] # 首次估计抵达时间；离台时再按当时姿态采样。
		var p := seat*grain.origin # 机座坐标。
		var cable := snap and i<87 # 除了机台上的灰，链扣还会带出刮片。
		if roof:
			var q := Vector2(edge*795.,-637.-46.*side) # 散落的碎片分布在断开的上弧。
			p = camera*(Vector3(q.x,-q.y,-Deck.FOCAL)*(die.randf_range(44.6,59.)/Deck.FOCAL))
			grain.seat = -1
			grain.origin = p
		elif cable:
			var x := -12.42 if i%2==0 else 13.527+motor.outrigger # 两侧滑轮沿扩展轴的真实间距。
			p = Deck.CENTER+Vector3(x+edge*.65,die.randf_range(.643,2.73),-5.71)
			grain.seat = -1
			grain.origin = p
		var delta := (Deck.project(p)-point)/800. # 纵横共用单位，以屏高量投影距离。
		var lateral := delta.dot(across) # 离航道的有向距离。
		if (wake and absf(lateral)>.401) or (plate and delta.length()>.317):
			continue
		var aim := (across*signf(lateral)+axis*.307) if wake else delta.normalized() # 飞掠后形成两股分流。
		var delay := delta.length()*.34 # 台面先承压，远侧稍后。
		if roof:
			delay = absf(edge)*.181+die.randf_range(-.074,.217)
		elif snap:
			delay = .0 if cable else die.randf_range(.047,.227)
		elif wake:
			delay = maxf(.0,delta.dot(axis)*.236+absf(lateral)*.214)
		elif retreat:
			delay = -.918+clampf(.31-delta.length()*.246,.0,.29)
		grain.release = when+delay+die.randf_range(.0,.079)
		grain.tone = die.randf()
		grain.dust = plate or i%3==1
		grain.life = die.randf_range(.562,1.034)*(1.329 if snap or end else 1.)
		grain.axis = Vector3(die.randf_range(-1.,1.),.217,die.randf_range(-1.,1.)).normalized()
		grain.spin = die.randf_range(6.541,27.193)*signf(side)
		grain.drag = 3.63 if grain.dust else 1.691
		grain.size = die.randf_range(1.117,2.926) if grain.dust else die.randf_range(.064,.178)*(.58+power*.573)
		var speed := die.randf_range(2.144,5.39)*(1.983 if wake else 1.) # 尘粒随气流更快侧移。
		grain.velocity = Vector3(aim.x,.0,aim.y)*speed+grain.axis*1.796
		grain.velocity.y += die.randf_range(3.396,7.837)*power
		grain.fall = -6.92 if grain.dust else -23.8
		if roof:
			grain.velocity = Vector3(edge*4.81,die.randf_range(-26.,-14.273),die.randf_range(-3.,1.744))
			grain.drag = .67 if grain.dust else .321
			grain.fall = -11.283 if grain.dust else -25.319
			grain.life = die.randf_range(.926,1.529)
			grain.size *= 1.472
		if not grain.dust and grain.tone>.724:
			grain.size *= 1.467 # 宽一些的铆片在翻滚到迎光面时才反光。
		if cable:
			grain.size *= 1.76
			grain.velocity.x -= signf(p.x)*die.randf_range(4.,11.)
		if snap or end:
			grain.fall = 27.71 if snap else 15.33
		if retreat:
			grain.life = when-grain.release # 抵达光心与逆流落锁同一刻。
			grain.drag = -2.61 # 时间翻转，越接近光心速度越高。
			grain.destination = sink
			grain.fall = .0
		if drifts.size()>=LIMIT:
			drifts.pop_front()
		drifts.append(grain)

## [param now] 为舞台秒，[param gleam] 是入射光最亮处的相对强度。积分线性阻力，快进时不积累数值误差。
func expose(now: float,gleam: float) -> void:
	if drifts.is_empty():
		return
	var chips := 0 # 有效硬片数。
	var fumes := 0 # 可见粉尘数。
	var screen := Deck.camera().basis # 空气中的薄雾总有一定有效厚度。
	for i: int in range(drifts.size()-1,-1,-1): # 已过曝光期的槽位原地丢弃。
		var grain := drifts[i] # 本次的固体或尘团。
		var age := now-grain.release # 负数仍等待楼板接收压力。
		if age<.0:
			continue
		if age>=grain.life:
			drifts.remove_at(i)
			continue
		if grain.seat>=0:
			var seat := motor.frames[grain.seat] # 受压时读取翻转中的实际朝向。
			grain.origin = seat*grain.origin
			if grain.drag>.0:
				grain.velocity += seat.basis.y*1.417
			else:
				grain.velocity = (grain.destination-grain.origin)*(grain.drag/(1.-exp(-grain.life*grain.drag)))
			grain.seat = -1
		var drift := (1.-exp(-age*grain.drag))/grain.drag # 受阻力时初速度的有效行程秒数。
		var at := grain.origin+grain.velocity*drift+Vector3.UP*grain.fall*(age-drift)/grain.drag # 含重力的解析轨迹。
		var fraction := age/grain.life # 由颗粒寿命控制消散。
		var alpha := smoothstep(.0,.059,age)*(1.-smoothstep(.349,1.,fraction)) # 刚离地时不穿帮。
		var shine := gleam # 普通碎片由机芯和天窗照亮，逆流的碎片接近瞳心才遇到强光。
		if grain.drag<.0:
			alpha = smoothstep(.0,.081,age)*(1.-smoothstep(.687 if not grain.dust else .384,1.,fraction))
			shine += smoothstep(.323,.847,fraction)*1.113
		var tint := Color(grain.tone,alpha,shine,fraction) # 保留实时时间与照度。
		if grain.dust:
			var plume := screen*Basis(Vector3.BACK,grain.spin*(.145+.033*age)) # 随涡旋缓慢展开。
			var radius := grain.size*(.238+1.526*sqrt(fraction)) # 温和扩散。
			ash.set_instance_transform(fumes,Transform3D(plume.scaled(Vector3(radius,radius*.653,1.)),at))
			ash.set_instance_custom_data(fumes,tint)
			fumes += 1
		else:
			var rot := Basis(grain.axis,grain.spin*(drift+.312*age)+grain.tone*TAU) # 薄片翻滚时反射角连续变化。
			flakes.set_instance_transform(chips,Transform3D(rot.scaled(Vector3.ONE*grain.size),at))
			flakes.set_instance_custom_data(chips,tint)
			chips += 1
	ash.visible_instance_count = fumes
	flakes.visible_instance_count = chips

## 撤去 [param now] 后才会离开板缝的尘粒。飞行中的仍保留脱离时的速度。
func coast(now: float) -> void:
	for i: int in range(drifts.size()-1,-1,-1): # 倒序剔除还没抵达的压力。
		if drifts[i].release>now:
			drifts.remove_at(i)

## 关闭增强表现时撤下已在视锥中的碎片。
func clear() -> void:
	drifts.clear()
	ash.visible_instance_count = 0
	flakes.visible_instance_count = 0
