## 飞羽在腕骨转向或空气相对速度突变时脱落。脱离的一刻取得自己的惯性，此后不再跟随母翼。
extends MultiMeshInstance3D

## 与机台及飞行骨架共用同一套坐标。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 飞羽的活动槽位，裁去超出舞台或落定的记录。
const CAP := 38
## 最近一次因高速展翼脱落的飞羽序号，按每趟三个腕部顺序释放。
var molt := -1
## 最后一次掠过腕骨的时刻。
var released := .0
## 回绕时绝不再从场景对象采样已经脱落的羽片。
var flakes: Array[Dictionary] = []
## 与战斗随机流独立的羽序。
var variation := RandomNumberGenerator.new()
## 解体后的一次集中脱落。
var shattered := false

## 使用与母翼同一层的 [param mesh]、盐白材质 [param coat] 和光照通道 [param lights]。
func _init(mesh: Mesh,coat: ShaderMaterial,lights: int) -> void:
	variation.seed = 727132
	multimesh = MultiMesh.new()
	multimesh.mesh = mesh
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.instance_count = CAP
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3.ONE*-60.,Vector3.ONE*120.)
	material_override = coat
	layers = lights
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true

## 第 [param t] 秒从 [param wings] 某一侧剥离；急飞和失速的初速度由 [param rush] 给出。
func _cast(t: float,wings: Array[MeshInstance3D],rush: float) -> void:
	if flakes.size()>=CAP:
		return
	var index := variation.randi_range(0,5) # 一次下扑只在一侧逸出，没有对称重复的粒子。
	var bone := wings[index].global_transform # 当时腕骨的世界位置和朝向。
	var side := 1. if index<3 else -1. # 左右翼沿镜像方向张开。
	var length := variation.randf_range(2.61,5.31) # 次级到初级覆羽。
	var place := bone*Vector3(length,variation.randf_range(-1.448,-.436),-.13) # 贴着下沿脱离。
	var frame := Deck.camera().basis # 镜头空间只决定迎面气流，羽毛始终在三维场景内。
	var velocity := bone.basis.x.normalized()*(1.71+2.58*rush) # 从母翼获得的腕部切向速度。
	velocity += frame*Vector3(side*variation.randf_range(1.81,3.73),variation.randf_range(-2.2,1.24),variation.randf_range(1.72,6.83))
	var length_scale := variation.randf_range(.19,.814)*bone.basis.x.length() # 从小绒羽到初级飞羽。
	flakes.append({"time":t,"previous":t,"updraft":.0,"origin":place,"velocity":velocity,"frame":bone.basis.orthonormalized(),
		"seed":variation.randf_range(.0,TAU),"scale":length_scale,"side":side})

## 在 [param t] 秒从 [param wings] 接过脱离的飞羽。按 [param leg] 分三次收放，
## [param speed] 给出瞳孔在画面上的瞬时像素速度，[param depth] 将其折算成母翼的世界速度。
func shed(t: float,wings: Array[MeshInstance3D],leg: float,speed: Vector2,depth: float) -> void:
	if shattered or leg<.0 or leg>=6.:
		return
	var u := fposmod(leg,1.) # 本趟进入前景至飞离的进度。
	var lap := floori(leg) # 末两趟带起更多根飞羽。
	var index := floori((u-.401)/.073) # 两翼各三枚腕部先后承接阻力。
	if index<0 or index>2 or lap*3+index<=molt:
		return
	molt = lap*3+index
	var camera := Deck.camera().basis # 向下为正的像素速度转换到三维舞台。
	var tangent := camera*Vector3(speed.x,-speed.y,.0)*depth/Deck.FOCAL # 俯冲时的惯性，米每秒。
	var radial := tangent.normalized().cross(camera.z) # 两股反向的翼尖涡沿这根轴分离。
	for i: int in range(2+int(lap>=3)): # 后排主翼多脱落一根细羽。
		if flakes.size()>=CAP:
			return
		var joint := wings[(2-index)+((i+lap+index)%2)*3].global_transform # 下、中、上翼依次掠过同一层空气。
		var local := Vector3(variation.randf_range(2.053,5.233),variation.randf_range(-1.44,-.551),.067) # 从羽片下缘滑出。
		var side := signf(joint.basis.x.dot(radial)) # 以翼面朝向决定向外偏折的力。
		var velocity := tangent*variation.randf_range(.52,.938)+radial*side*variation.randf_range(5.,19.) # 带走母翼的一部分速度。
		velocity += camera.z*variation.randf_range(-6.37,4.24)
		var size := variation.randf_range(.194,.513)*joint.basis.x.length() # 覆羽比静止时飘落的主羽短。
		flakes.append({"time":t,"previous":t,"updraft":.0,"origin":joint*local,"velocity":velocity,"frame":joint.basis.orthonormalized(),
			"seed":variation.randf_range(.0,TAU),"scale":size,"side":side,"wind":radial*side,"drag":variation.randf_range(4.13,6.56)})

## 在 [param t] 秒读取 [param wings] 的下压 [param rush]。相对落速由 [param plunge] 决定，[param collapse] 令羽根一次脱出。
func drift(t: float,wings: Array[MeshInstance3D],rush: float,plunge: float,collapse: float) -> void:
	if collapse>.003 and not shattered:
		shattered = true
		for i: int in range(19): # 退场时遗留在原处的羽片。
			_cast(t,wings,1.96)
	if t>released and t>1.01 and not shattered:
		_cast(t,wings,rush)
		released = t+variation.randf_range(.41,1.067)/(1.+2.697*rush)
	var frame := Deck.camera().basis # 向上掠过的井壁在失速时会带起飞羽。
	var draw := 0 # 淘汰到寿命的项，保持 MultiMesh 紧凑。
	for i: int in range(flakes.size()-1,-1,-1): # 倒序可以原位移除。
		var flake: Dictionary = flakes[i] # 这一片羽毛的初始条件。
		var age := t-float(flake.time) # 离开翼骨后的时间。
		var fast := flake.has("wind") # 失去母翼的俯冲惯性后，卷流把这些短羽带散。
		var life := 1.346 if fast else 3.827 # 避免上趟的羽片在下趟前遮住种植区。
		if age>=life:
			flakes.remove_at(i)
			continue
		var seed := float(flake.seed) # 正反翻滚之间伴随横向摆动。
		var side := float(flake.side) # 与原侧翼保持初始速度同向。
		var arc := age*4.18+seed # 摆动相位与翻转的空气阻力同相。
		var drag := float(flake.get("drag",1.373)) # 上扬的羽片迎风面大，更快失去初速度。
		var inertial := (1.-exp(-drag*age))/drag # 指数阻尼的积分。
		var pos: Vector3 = flake.origin+flake.velocity*inertial # 接续母翼之前的世界速度。
		# 把井口流速逐帧积入位移。翻转风向的一刻，旧羽片不会按照新风速重算过去的路程。
		var dt := maxf(.0,t-float(flake.previous)) # 本次积分的实际步长。
		flake.previous = t
		flake.updraft += dt*13.33*plunge*(1.-exp(-1.373*age))
		pos += frame*Vector3(side*.674*(cos(arc)-cos(seed)),-4.11*(age-inertial)+float(flake.updraft),2.411*(age-inertial))
		var swivel := Basis(Vector3.BACK,side*(1.076*age+.446*sin(arc)))*Basis(Vector3.RIGHT,2.96*age+sin(arc)) # 绕羽轴不匀速翻滚。
		if fast:
			var turn := side*TAU*(1.-exp(-3.53*age)) # 靠近涡心先翻面，离开后随空气减速。
			pos += Vector3(flake.wind)*(1.-exp(-3.81*age))*(1.9+.713*sin(turn+seed))
			pos += frame.z*1.018*(cos(seed)-cos(turn+seed))
			swivel = Basis(Vector3.UP,turn)*swivel
		var diameter := float(flake.scale)*(1.-smoothstep(life*.738,life,age)) # 远处被井雾吞没。
		multimesh.set_instance_transform(draw,Transform3D((flake.frame*swivel).scaled(Vector3.ONE*diameter),pos))
		draw += 1
	multimesh.visible_instance_count = draw
