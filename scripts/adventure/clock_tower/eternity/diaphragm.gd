## 坠井时掠过的十三叶光阑。王座升到穹顶背面，凹镜先显出主眼，第一簇落石使簧片合拢。
## 镜像消失后，外圈连杆把所有叶片拉回护套，悬台从打开的通孔中穿过。
extends "res://scripts/adventure/clock_tower/eternity/rig.gd"

## 透视、螺旋井节距、日轮和下坠行程均取自当前塔井。
const Vault := preload("res://scripts/adventure/clock_tower/eternity/cathedral.gd")
## 最后一节保留原尺寸。这个距离内不会把井壁当成背景缩小。
const PITCH := Vault.SECTION
## 从出招起算，升降台在第几秒越过镜筒。
const PASSAGE := 3.647
## 全部扇叶合拢的时间。止销、收光、镜头与回声共用此时刻。
const CLICK := 2.953
## 每根肋柱对应一扇叶片。
const COUNT := 13
## 轴钉在叶片内侧，留出外圈的啮合深度。
const PIVOT := 11.39
## 每片扇叶的铜皮、筋线和刃口。
const BLUED := preload("res://shaders/adventure/clock_tower/diaphragm.gdshader")
## 唯一的井筒，不在机台前方叠一层镜头。
var vault: Vault
## 遮光器与框景共用的合成材质。只在通过光阑的这一刻改变对焦距离。
var sky: ShaderMaterial
## 同一处光在铜件上的镜面倒影。折桥只改变自己的法线。
var surface_below: ShaderMaterial
## 镜心在当前画幅上的归一化坐标，合闸声与机台反震从此处出发。
var center := Vector2(.5,.291)
## 直视镜筒时，外面两圈的偏心销带动叶片开合。
var wheel: MeshInstance3D
## 叶片的公共扭矩由同一件钢环传递。
var blades := MultiMesh.new()
## 覆盖叶片上表面的蓝钢和刻槽。
var steel := ShaderMaterial.new()
## 同一具眼睑和角膜模具，光阑合拢后隐去镜中像。
var mirror: MeshInstance3D
## 与本体共享角膜着色器和纹理，单独控制焦点和反光。
var vitreous: ShaderMaterial
## 随动曲柄从环槽向各个枢轴传力。
var levers: Array[MeshInstance3D] = []

## [param room] 是失速后的塔井，[param cornea] 供给主眼的镜像材质，[param plate] 在井底取景。
## [param trays] 根据每块翻动的表镜法线接收光阑的反射。
## 整套机构只在完整光效下装配一次，叶片与销钉共用一套局部坐标。
func _init(room: Vault,cornea: ShaderMaterial,plate: ShaderMaterial,trays: ShaderMaterial) -> void:
	super(room.tunnel)
	vault = room
	sky = plate
	surface_below = trays
	root.hide()
	surface.set_shader_parameter("night",1.)
	surface.set_shader_parameter("plunge",1.)
	put(root,"epoch",Vector3(.0,.0,.246),Basis.IDENTITY,1.069)
	wheel = put(root,"thirteen",Vector3(.0,.0,.772),Basis.IDENTITY,4.351)
	put(root,"nimbus",Vector3(.0,.0,.196),Basis.IDENTITY,3.211)
	vitreous = cornea.duplicate() as ShaderMaterial
	vitreous.set_shader_parameter("consecration",-1.)
	vitreous.set_shader_parameter("overflight",-1.)
	vitreous.set_shader_parameter("eclipse",1.)
	vitreous.set_shader_parameter("injury",.0)
	mirror = put(root,"living_eye",Vector3(.0,.0,-9.568),Basis.from_scale(Vector3(13.63,9.1,8.33)))
	mirror.material_override = vitreous
	var assembly := MultiMeshInstance3D.new() # 十三叶只提交一组网格。
	steel.shader = BLUED
	assembly.material_override = steel
	assembly.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blades.transform_format = MultiMesh.TRANSFORM_3D
	blades.mesh = _leaf()
	blades.instance_count = COUNT
	assembly.multimesh = blades
	root.add_child(assembly)
	for i: int in range(COUNT): # 外圈十三个定轴，每个轴有一根摇臂。
		var frame := Basis(Vector3.BACK,TAU*i/COUNT) # 销孔均匀安放在铜质卡圈内。
		put(root,"ratchet",frame*Vector3(PIVOT,.0,.671),frame,2.762)
		levers.append(put(root,"gnomon"))

## 镜筒离开视野或战斗被提前终止时，立刻交还远景焦点和近景反射。
func dim() -> void:
	if is_instance_valid(root):
		root.hide()
	sky.set_shader_parameter("objective",Vector4.ZERO)
	surface_below.set_shader_parameter("iris_light",Vector4.ZERO)

## 由 [param t] 这次高飞中的秒数解算，按两节每秒的极限落速穿过曲轴。
## [param stopped] 为负时正常经过。若中途战败，锁住最后的开度再收光，镜像先于本体退场。
## 转场中镜头还没有俯视塔底时让出通道。跨越升降台以后不再转动或提交叶片。
func expose(t: float,stopped: float = -1.) -> void:
	if t<=1.106 or t>=PASSAGE+.253 or vault.weather.z<=.813:
		if root.visible:
			dim()
		return
	root.show()
	# 与真实井壁相同的透视收束，过镜前后速度连续。
	var axial := 2.*PITCH*(t-PASSAGE) # 向下为负，正值表示悬台已经通过。
	root.transform = Transform3D(UP,Vector3(.0,vault._recede(axial),.0))
	var reading := minf(t,stopped) if stopped>=.0 else t # 死亡时刻之后，不再向玩家转眼或打开镜筒迎敌。
	var hold := 1.-smoothstep(.0,.371,t-reading) # 失去牵引后，簧片从当前角度回落。井壁仍会从镜头前掠过。
	var force := smoothstep(1.474,1.941,reading)*(1.-smoothstep(CLICK-.286,CLICK,reading))*hold # 镜下受光的一次收放。
	var open := smoothstep(CLICK+.043,PASSAGE-.078,t) # 合拢一瞬后，材料回收到侧壁。
	var angle := .883*force+1.198*open # 叶片围绕侧销的转角，弧度。
	var glint := hold*exp(-15.2*absf(t-CLICK)) # 交叠时的刃口反光。
	wheel.rotation.z = -.091+.264*angle
	surface.set_shader_parameter("seconds",t)
	surface.set_shader_parameter("pressure",.116+.427*force)
	surface.set_shader_parameter("strike",.519*glint)
	steel.set_shader_parameter("pivot",Vector3(PIVOT,cos(angle),sin(angle)))
	steel.set_shader_parameter("strain",Vector4(t,force,glint,open))
	for i: int in range(COUNT): # 叶片藏在支承环下，曲柄在环上方。
		var base := Basis(Vector3.BACK,TAU*i/COUNT) # 枢轴的固定角位置。
		var turn := base*Basis(Vector3.BACK,angle) # 传动环对称张开，轴座本身不转。
		blades.set_instance_transform(i,Transform3D(turn,base*Vector3(PIVOT,.0,-.271)))
		levers[i].transform = Transform3D((base*Basis(Vector3.BACK,3.753+angle)).scaled(Vector3.ONE*1.463),base*Vector3(PIVOT,.0,.971))
	var sensor := vault.camera # 在同一帧根据真实失重视角提取光阑口径。
	var viewport := sensor.get_viewport().get_visible_rect().size # 远景独立渲染分辨率。
	var focus := Vector4.ZERO # 清空时恢复失重时的运动模糊。
	if axial< -2.:
		var location := root.global_position # 簧片汇拢处，越过它之后不可反投影。
		center = sensor.unproject_position(location)/viewport # 可能随塔身轻微倾斜。
		var lip := sensor.unproject_position(location+sensor.global_basis.y*PIVOT)/viewport # 口径顶点。
		var sight := smoothstep(1.582,2.132,reading)*(1.-smoothstep(2.977,3.292,t))*hold # 抢焦后逐步退回远处井壁。
		focus = Vector4(center.x,center.y,center.distance_to(lip),sight)
	sky.set_shader_parameter("objective",focus)
	surface_below.set_shader_parameter("iris_light",Vector4(center.x,center.y,focus.z,force*focus.w))
	mirror.visible = t<CLICK+.02 and hold>.0
	if not mirror.visible:
		return
	var reveal := smoothstep(1.578,1.889,reading)*(1.-smoothstep(CLICK-.235,CLICK-.007,t))*hold # 最后几片退让后才张开。
	var direct := smoothstep(2.13,2.194,reading) # 先看向落石，再直视穿过井底的相机。
	vitreous.set_shader_parameter("breath",t)
	vitreous.set_shader_parameter("tension",reveal)
	vitreous.set_shader_parameter("speculum",reveal)
	vitreous.set_shader_parameter("fixation",Vector4(.144-.149*direct,-.08+.076*direct,1.-.937*reveal,.217))

## 按半径裁出一片带斜刃的薄钢。下缘低于相邻上缘，合拢时向同一方向压住下一片。
static func _leaf() -> ArrayMesh:
	var tool := SurfaceTool.new() # 单叶两侧微弯，表面用卷边受光。
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(18): # 从轴心到外圈的曲线，十八小段。
		for j: int in range(8): # 片面边缘单独压出浅沟。
			for delta: Vector2i in [Vector2i(0,0),Vector2i(1,1),Vector2i(1,0),Vector2i(0,0),Vector2i(0,1),Vector2i(1,1)]: # 顺时针两个面。
				var u := (i+delta.x)/18. # 沿半径的距离。
				var v := (j+delta.y)/8. # 从刃口到压边的横截面位置。
				var r := lerpf(-.337,12.843,u) # 尖端要越过镜心，避免收口漏光。
				var bevel := .037*smoothstep(.82,1.,1.-v) # 研磨斜面。
				var w := .318+6.845*u # 根部宽，轴心窄。
				var curved := .349*sin(u*PI) # 同手性的微弧留下螺旋接缝。
				tool.set_uv(Vector2(u,v))
				tool.set_normal(Vector3.BACK)
				tool.add_vertex(Vector3(r-PIVOT,-curved-v*w,-.19*v-bevel+.033*sin(PI*v)))
	tool.index()
	return tool.commit()
