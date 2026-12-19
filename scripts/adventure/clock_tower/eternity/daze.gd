## 织布机卡齿。八足、遮光片和表冠读取同一段受力曲线，眩晕期限只取战斗实体的时钟。
extends RefCounted

## 三枚切面金星、穿梭的双股金丝与铜火共用一次绘制。
const FILIGREE := preload("res://shaders/adventure/clock_tower/daze.gdshader")
## 全场共用静态拓扑，顶点在各自的擒纵轮坐标系中展开。
static var _mesh: ArrayMesh
## 由本机根节点托管，第一次卡齿时才装配。
var crown: MeshInstance3D
## 本机独立的相位与受击余量。
var enamel: ShaderMaterial
## 连续停摆的秒数。再次受击时金星继续沿原轨道走。
var elapsed := .0
## 上一帧原生计时器的剩余秒数，用于识别续期与解除。
var left := .0
## 自最近一次卡齿起经过的战斗秒，驱动余震和迸出的铜火。
var since := .0
## 髋部压低与悬空足着地的权重，范围 0 至 1。
var crouch := .0
## 金属受冲后衰减的扭转量，有正反两向。
var recoil := .0
## 六只遮光片的闭合量，抬身之后才复明。
var shutter := .0

## [param host] 是机体的承重轴。[param delta] 只推进演出，[param remaining] 是停摆实际余秒。
## 返回本帧是否刚卡齿，反复命中只重发冲击，避免整机先站起再蹲下。
func advance(host: Node3D,delta: float,remaining: float) -> bool:
	if remaining<=.0:
		if left>.0:
			crown.hide()
			elapsed = .0
			left = .0
			crouch = .0
			recoil = .0
			shutter = .0
		return false
	if crown==null:
		crown = MeshInstance3D.new()
		crown.name = "StalledEscapement"
		crown.mesh = geometry()
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		enamel = ShaderMaterial.new()
		enamel.shader = FILIGREE
		enamel.render_priority = 5
		crown.material_override = enamel
		host.add_child(crown)
	var strike := remaining>left # 续期时刻与两秒截止时间均由战斗层裁定。
	since = .0 if strike else since+delta
	elapsed += delta
	left = remaining
	crouch = smoothstep(.0,.183,elapsed)*smoothstep(.0,.314,left)
	recoil = sin(36.*since)*exp(-8.6*since)*smoothstep(.0,.113,left)
	shutter = smoothstep(.014,.129,elapsed)*smoothstep(.0,.167,left)
	var open := smoothstep(.0,.248,elapsed)*smoothstep(.0,.207,left) # 从背板吐丝，解除前收回最后一圈。
	if not crown.visible:
		crown.show()
	enamel.set_shader_parameter("timing",Vector4(elapsed,since,open,smoothstep(.0,.141,left)))
	return strike

## 绘制卡齿的静态模具。UV 的横坐标为工件类别，纵坐标为轨道或火星编号。
## 弧带在三维空间绕过额甲，金星的外框、斜切面与尖顶共用同一条轮廓。
static func geometry() -> ArrayMesh:
	if _mesh!=null:
		return _mesh
	var mold := SurfaceTool.new() # 只在第一次使用时写入静态顶点和索引。
	mold.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 3: # 三束互相追逐的金丝及内侧刻度。
		_strip(mold,0,i,40)
		_strip(mold,1,i,40)
	for i: int in 24: # 制动时从轮边飞出的短促铜火。
		_strip(mold,2,i,1)
	for i: int in 3: # 先铺柔光，再用不透明切面压住中心。
		_strip(mold,3,i,1)
		for j: int in 10: # 一枚五角星的十条棱，谷底与星尖交替。
			var a := _point(j) # 顺时针边的起点。
			var b := _point(j+1) # 与下一片共用顶点位置。
			mold.set_uv(Vector2(4.,i))
			mold.add_vertex(Vector3.ZERO)
			mold.add_vertex(a)
			mold.add_vertex(b)
			mold.set_uv(Vector2(5.,i))
			mold.add_vertex(Vector3.BACK*.38)
			mold.add_vertex(a*.805+Vector3.BACK*.054)
			mold.add_vertex(b*.805+Vector3.BACK*.054)
		_strip(mold,6,i,1)
	mold.index()
	_mesh = mold.commit()
	_mesh.custom_aabb = AABB(Vector3(-6.,-4.,-6.),Vector3(12.,10.,12.))
	return _mesh

## [param j] 取一个外尖或内角，返回局部坐标。星尖稍长，保留十二点指针的轮廓。
static func _point(j: int) -> Vector3:
	var ray := Vector2.from_angle(PI*.5-PI*.2*j) # 正尖从机芯的十二点方向起排。
	return Vector3(ray.x,ray.y,.0)*(.481 if j%2 else (1.14 if j%10==0 else 1.))

## [param mold] 中的 [param kind] 类工件，[param index] 为本组序号。[param count] 段沿轨道展开，单段用作火星截面。
static func _strip(mold: SurfaceTool,kind: int,index: int,count: int) -> void:
	mold.set_uv(Vector2(kind,index))
	for j: int in count: # 两端参数相同的顶点会由索引合并。
		var a := float(j)/count # 上一段的末端。
		var b := float(j+1)/count # 下一段的起点。
		mold.add_vertex(Vector3(a,-1.,.0))
		mold.add_vertex(Vector3(a,1.,.0))
		mold.add_vertex(Vector3(b,-1.,.0))
		mold.add_vertex(Vector3(b,-1.,.0))
		mold.add_vertex(Vector3(a,1.,.0))
		mold.add_vertex(Vector3(b,1.,.0))
