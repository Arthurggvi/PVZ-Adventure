## 一台相机从壕沟移至阵地上方。场景、航迹、光源均使用米，粒子按同一投影落到战场。
extends Node

## 编队与地平线上的预备军共用警报起点。
const Plan := preload("res://scripts/adventure/haze/plan.gd")

## 编队航迹和对空炮火的公共空间。
const Flak := preload("res://scripts/adventure/haze/flak.gd")

## 模型随关卡准备。编队使用简化机体，共享一个 MultiMesh。
const FLEET := preload("res://assets/adventure/haze/formation.glb")
## 满幅低飞机。
const HEAVY := preload("res://assets/adventure/haze/bomber.glb")
## 弹体。
const BOMB := preload("res://assets/adventure/haze/ordnance.glb")
## 开伞的镁弹。
const SILK := preload("res://assets/adventure/haze/canopy.glb")
## 目标画幅。
const FRAME := Vector2(1066,600)
## 真实三维战场输出。
var view := SubViewport.new()
## 场景相机。
var camera := Camera3D.new()
## 远方云层。
var sky := ShaderMaterial.new()
## 物体着色。
var iron := ShaderMaterial.new()
## 活动骨架共享的正交投影视口。
var cast := preload("res://scripts/adventure/haze/cast.gd").new()
## 在场、选卡和倒地的士兵共用本次战场的环境光，退出时不改写原材质。
var ink := preload("res://resources/adventure/stages/environments/haze_ink.tres").duplicate() as ShaderMaterial
## 起伏的湿泥。
var clay := ShaderMaterial.new()
## 断木保留扫描几何原来的纹理坐标。
var timber := ShaderMaterial.new()
## 阵地的屏幕调色与地雾。
var air := ShaderMaterial.new()
## 视野后方的图层。
var horizon := ColorRect.new()
## 三维视口的展示区域。
var picture := TextureRect.new()
## 全屏空气透视。
var veil := ColorRect.new()
## 雨水覆铝皮，四台发动机与弹舱共用机体坐标。
var aircraft := ShaderMaterial.new()
## 旋桨的弧形拖影材质。
var shutter := ShaderMaterial.new()
## 近机四副桨盘。
var blades: MultiMesh
## 近机实例。
var hero: Node3D
## 近机和螺旋桨共用坐标，开场能在水面倒映，实战掠过植物上方。
var close_flight := Node3D.new()
## 过境编队。
var fleet: MultiMesh
## 投弹弹群。
var bombs: MultiMesh
## 单独落下的伞。
var chutes: Array[Node3D] = []
## 供粒子层绘制的发光点，第三通道表示强度。
var lights := PackedVector3Array()
## 开伞后的发光体，树枝与烟团可从中间挡住它。
var magnesium: MultiMesh
## 加法辉光，只提交仍在燃烧的几个实例。
var radiance := ShaderMaterial.new()
## 当帧的两处亮源，世界坐标和强度。
var strike := Vector4.ZERO
## 第二处光源。
var secondary := Vector4.ZERO
## 每帧当前的曝光参数。
var white := 0.
## 低空火光。
var red := 0.
## 染色时刻。独立于系统时间和暂停。
var time := 0.
## 拉回棋盘的完成程度。
var settle := 1.
## 实际画幅与设计画幅的差额。
var margin := Vector2.ZERO
## 移动端保留几何与读图信息，降低内部渲染尺寸。
var compact := false
## 倒影只绘制一次低分辨率的实体场景，不包含地表自身。
var pool := SubViewport.new()
## 水平镜像的相机，剔除种植区和水面。
var reflected := Camera3D.new()
## 坍塌时绕支座倾覆的钟室。
var roof: Node3D
## 飞散的墙砖，每块有固定的初速度和自转。
var stones: MultiMesh
## 低机位时近旁的草茎、弹链与被掩埋的碎木。
var bank: Node3D
## 保留最近十六处炮坑，超过后最早一处淤平。
var pits := PackedVector4Array()
## 镜头回到阵地后塔楼维持在被炸毁的状态。
var wrecked := false
## 全场光源和正在移动的云影。
var smoke := ShaderMaterial.new()
## 预备队只有一组深度写入，画面里能看见其被瓦砾和壕沟遮住。
var ranks := ShaderMaterial.new()
## 跑兵、被炸飞后的身体和浅水运动。
var crossing := preload("res://scripts/adventure/haze/crossing.gd").new()
## 第一人称受力与黏在镜片上的污迹。
var impact := preload("res://scripts/adventure/haze/impact.gd").new()
## 胶片平面上的位移，按画幅归一化，不改变棋盘交互坐标。
var recoil := Vector2.ZERO
## 触地冲量造成的速度，随镜头阻尼回零。
var velocity := Vector2.ZERO
## 在开场水坑旁啄食、被脚步惊起的三只秃鼻乌鸦。
var birds: MultiMesh
## 防止材质变体与其它实体的骨骼编号冲突。
var feathers := ShaderMaterial.new()


## 在 [param base] 和 [param overlay] 安装本场景的渲染层。
func setup(base: CanvasLayer, overlay: CanvasLayer) -> void:
	compact = OS.has_feature("mobile") or Global.config_service.optional_rendering_disabled
	view.size = Vector2i(960,540) if compact else Vector2i(1920,1080)
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.handle_input_locally = false
	add_child(view)
	camera.near = .105
	camera.far = 216.
	view.add_child(camera)
	var source := FastNoiseLite.new() # 共享的密度场仅生成一次。
	source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	source.frequency = .024
	source.fractal_octaves = 5
	var image := source.get_seamless_image(384,384) # 保持可重复接缝。
	image.generate_mipmaps()
	var density := ImageTexture.create_from_image(image) # 雨泥、云层、烟墙共用。
	aircraft.shader = preload("res://scripts/adventure/haze/airframe.gdshader")
	aircraft.set_shader_parameter(&"plate",preload("res://assets/adventure/haze/metal_plate_02_diff_1k.jpg"))
	shutter.shader = preload("res://scripts/adventure/haze/propeller.gdshader")
	sky.shader = preload("res://scripts/adventure/haze/sky.gdshader")
	iron.shader = preload("res://scripts/adventure/haze/iron.gdshader")
	clay.shader = preload("res://scripts/adventure/haze/mud.gdshader")
	timber.shader = iron.shader
	timber.set_shader_parameter(&"log_mesh",true)
	timber.set_shader_parameter(&"wood",preload("res://assets/adventure/haze/dead_tree_trunk_02_diff_1k.jpg"))
	smoke.shader = preload("res://scripts/adventure/haze/plume.gdshader")
	smoke.set_shader_parameter(&"grain",density)
	feathers.shader = preload("res://scripts/adventure/haze/rook.gdshader")
	ranks.shader = preload("res://scripts/adventure/haze/rank.gdshader")
	air.shader = preload("res://scripts/adventure/haze/air.gdshader")
	add_child(impact)
	impact.setup(air)
	for mat: ShaderMaterial in [sky,iron,clay,timber,air,aircraft]: # 不改变其它关卡资源。
		mat.set_shader_parameter(&"grain",density)
	clay.set_shader_parameter(&"stone",preload("res://assets/adventure/haze/brown_mud_rocks_01_diff_1k.jpg"))
	clay.set_shader_parameter(&"stone_n",preload("res://assets/adventure/haze/brown_mud_rocks_01_nor_gl_1k.jpg"))
	clay.set_shader_parameter(&"stone_h",preload("res://assets/adventure/haze/brown_mud_rocks_01_disp_1k.jpg"))
	iron.set_shader_parameter(&"relief",preload("res://assets/adventure/haze/brown_mud_03_disp_1k.jpg"))
	iron.set_shader_parameter(&"beam",preload("res://assets/adventure/haze/weathered_peeling_timber_diff_1k.jpg"))
	if not compact:
		pool.size = Vector2i(640,360)
		pool.transparent_bg = true
		pool.handle_input_locally = false
		pool.world_3d = view.find_world_3d()
		pool.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		pool.add_child(reflected)
		reflected.cull_mask = 1
		reflected.far = 195.
		add_child(pool)
		clay.set_shader_parameter(&"reflection",pool.get_texture())
		clay.set_shader_parameter(&"mirror",true)
	else:
		pool.free()
		reflected.free()
	clay.set_shader_parameter(&"earth_diff",preload("res://assets/adventure/haze/brown_mud_03_diff_1k.jpg"))
	clay.set_shader_parameter(&"earth_n",preload("res://assets/adventure/haze/brown_mud_03_nor_gl_1k.jpg"))
	clay.set_shader_parameter(&"relief",preload("res://assets/adventure/haze/brown_mud_03_disp_1k.jpg"))
	iron.set_shader_parameter(&"masonry",preload("res://assets/adventure/haze/damaged_plaster_diff_1k.jpg"))
	iron.set_shader_parameter(&"plate",preload("res://assets/adventure/haze/metal_plate_02_diff_1k.jpg"))
	sky.set_shader_parameter(&"overcast",preload("res://assets/adventure/haze/wasteland_clouds_puresky_2k.hdr"))
	add_child(cast)
	cast.setup(self)
	air.set_shader_parameter(&"reduced",float(Global.config_service.optional_rendering_disabled))
	for rect: Control in [horizon,picture,veil]: # 不参与触摸和卡片拖拽。
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizon.material = sky
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.texture = view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.material = air
	base.add_child(horizon)
	base.add_child(picture)
	overlay.add_child(veil)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_land(Vector2(58,38),-10.,136 if compact else 242)
	_land(Vector2(202,80),-69.,28)
	_model(preload("res://assets/adventure/haze/blocks.glb"))
	_model(preload("res://assets/adventure/haze/tower.glb"))
	roof = _model(preload("res://assets/adventure/haze/belfry.glb"))
	stones = _instances(preload("res://assets/adventure/haze/mortar.glb"),136)
	_model(preload("res://assets/adventure/haze/elms.glb"))
	bank = _model(preload("res://assets/adventure/haze/bank.glb"))
	_model(preload("res://assets/adventure/haze/margin.glb"))
	_model(preload("res://assets/adventure/haze/debris.glb"))
	_model(preload("res://assets/adventure/haze/ruins.glb"))
	_model(preload("res://assets/adventure/haze/trench.glb"))
	_model(preload("res://assets/adventure/haze/rubble.glb"))
	# 坦克退在预备壕后。相机离地时能看见炮耳、履带和侧面储物箱。
	for pose: Vector3 in [Vector3(7.75,-25.3,.92),Vector3(-15.4,-28.,-1.21),Vector3(22.3,-30.,.46)]: # 分散在废墟两侧的装甲轮廓。
		var tank := _model(preload("res://assets/adventure/haze/wrecks.glb")) # 同一底盘的三个真实机位。
		tank.position = Vector3(pose.x,.0,pose.y)
		tank.rotation.y = pose.z
		tank.rotation.z = -.042 if pose.x>0. else .121
	var trunk := _model(preload("res://assets/adventure/haze/splinter.glb")) # 壕沟断木。
	trunk.position = Vector3(-3.07,.018,3.63)
	trunk.rotation.y = -.115
	trunk.scale = Vector3.ONE*.79
	for part: MeshInstance3D in trunk.find_children("*","MeshInstance3D",true,false): # 保留树皮纹理。
		part.material_override = timber
	_gather()
	var gun := _model(preload("res://assets/adventure/haze/carriage.glb")) # 缺轮的野炮、钩网和碎布占据靠近玩家的一侧。
	gun.position = Vector3(-.12,.012,.18)
	birds = _instances(preload("res://assets/adventure/haze/rook.glb"),3,feathers)
	view.add_child(crossing)
	crossing.setup(self,base.get("score"))
	view.add_child(close_flight)
	hero = _model(HEAVY)
	hero.reparent(close_flight,false)
	for part: MeshInstance3D in hero.find_children("*","MeshInstance3D",true,false): # 机体与远机同一套光照。
		part.material_override = aircraft
	if hero is MeshInstance3D:
		hero.material_override = aircraft
	fleet = _instances(FLEET,78,aircraft,close_flight)
	blades = _batch(shutter,4,close_flight)
	bombs = _instances(BOMB,49)
	radiance.shader = preload("res://scripts/adventure/haze/magnesium.gdshader")
	radiance.set_shader_parameter(&"grain",density)
	magnesium = _batch(radiance,5)
	for i: int in 5: # 两枚近伞与三枚远伞。
		chutes.append(_model(SILK))

## 为 [param material] 分配 [param count] 个具有独立相位的实体面，返回实例数据。[param parent] 可指定另一个成像层。
func _batch(material: ShaderMaterial, count: int,parent: Node=null) -> MultiMesh:
	var draw := MultiMeshInstance3D.new() # 受正常场景深度测试和镜面相机约束。
	var batch := MultiMesh.new() # 仅改变实例矩阵与附加数据。
	batch.mesh = QuadMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.instance_count = count
	draw.multimesh = batch
	draw.material_override = material
	draw.extra_cull_margin = 18.
	(parent if parent!=null else view).add_child(draw)
	return batch

## 将火源聚集在断裂的两条街道。低地只留几缕被风吹散的冷烟。
func _gather() -> void:
	var seats := [ # 独立的火源中心与烟柱高度。
		Vector3(-39.,-43.,18.),Vector3(-27.,-52.,22.),Vector3(-25.,-45.,10.),
		Vector3(-10.,-46.,6.),Vector3(-9.,-43.,9.),Vector3(-7.,-43.,4.6),
		Vector3(8.,-44.,13.),Vector3(14.,-51.,33.),Vector3(13.,-42.,16.),
		Vector3(19.,-43.,11.),Vector3(21.,-45.,18.),Vector3(34.,-46.,9.),
		Vector3(12.,-29.,8.),Vector3(-17.,-29.,8.), Vector3(9.,-30.,3.6)
	]
	var fires := _batch(smoke,seats.size()) # 城区上升烟柱。
	for i: int in seats.size(): # 错开火舌高低与速度。
		var pos: Vector3 = seats[i] # x、z 和高度。
		var size := Vector3(pos.z*(.55+fposmod(.87*i,.46)),pos.z,1.) # 保留局部天空的空隙。
		fires.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(size),Vector3(pos.x,.02,pos.y)))
		fires.set_instance_custom_data(i,Color(fposmod(.73*i,1.),float(i),.0,1.))
	var mist := _batch(smoke,9) # 低洼处横向地雾。
	for i: int in 9: # 透视方向从城墙前铺到集结壕。
		var z := -49.+i*4.23 # 逐渐靠近阵地。
		var width := 55.-i*2.4 # 远处低雾更宽。
		var basis := Basis.IDENTITY.scaled(Vector3(width,5.+.35*i,1.)) # 上沿有消散距离。
		mist.set_instance_transform(i,Transform3D(basis,Vector3(sin(i*9.01)*13.,-.44,z)))
		mist.set_instance_custom_data(i,Color(fposmod(.722*i,1.),float(i),1.,.76))
	var count := 32 if compact else 57 # 远景网格在移动端保留两排。
	var troops := _instances(preload("res://assets/adventure/haze/reserve.glb"),count,ranks) # 预备队只负责场面。
	for i: int in count: # 各排有自己的高度和前后间距。
		var u := fposmod(i*.381966+.113,1.) # 低差异序列固定站位。
		var depth := fposmod(i*.715134,1.) # 壕内站位和越壕延迟。
		var size := .92+.21*u # 与坦克舱口同一比例。
		var x := fposmod(i*3.949,48.)-22.+cos(1.267*i)*1.44 # 打破等距。
		var z := -22.56-depth*7.4 # 沙袋后方。
		var axis := Basis(Vector3.UP,.62+u*.87).scaled(Vector3.ONE*size) # 大部向镜头前进。
		troops.set_instance_transform(i,Transform3D(axis,Vector3(x,.06,z)))
		troops.set_instance_custom_data(i,Color(u,depth,fposmod(u*11.263+depth*.741,1.),1.))
	troops.visible_instance_count = count

## [param t] 与近处脚步同步，惊飞的乌鸦从水面离开。
func _debris(t: float) -> void:
	birds.visible_instance_count = 3 if t>=0. and t<4.49 else 0
	for i: int in 3: # 分开落在一顶钢盔和两块泥岸上。
		var rise := maxf(0.,t-.87-i*.108) # 有先后顺序的起飞。
		var seat := [Vector3(-11.02,.402,-4.09),Vector3(-10.61,.148,-4.11),Vector3(-8.322,.08,-4.77)][i] as Vector3 # 每只乌鸦的落脚点。
		var yaw := [-.29,2.42,.71][i] as float # 朝向。
		var pos := seat+Vector3(-cos(yaw)*2.8*rise*rise,rise*1.26+rise*rise*1.61,-1.37*rise) # 飞离镜头。
		var axis := Basis.from_euler(Vector3(.0,yaw,-.36*smoothstep(.0,.46,rise))) # 翅膀由蒙皮着色器处理。
		birds.set_instance_transform(i,Transform3D(axis.scaled(Vector3.ONE*.78),pos))
		birds.set_instance_custom_data(i,Color(rise,t+i,.0,1.))

## 按当前窗口原点定位场景。
func _layout() -> void:
	var size := get_viewport().get_visible_rect().size # 宽屏保持操作区中心。
	margin = (size-FRAME)*.5
	horizon.size = size
	picture.size = size
	veil.size = size

## 在三维视口放置 [param packed] 中的实体模型。
func _model(packed: PackedScene) -> Node3D:
	var model := packed.instantiate() as Node3D # 根层保留原始局部轴。
	for node: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false): # 单材质统一受光。
		node.material_override = iron
	if model is MeshInstance3D:
		model.material_override = iron
	view.add_child(model)
	return model

## [param packed] 提供网格，按 [param amount] 分配实例。[param surface] 提供关节时间或弹道参数，[param parent] 选择渲染空间。
func _instances(packed: PackedScene, amount: int, surface: ShaderMaterial=null,parent: Node=null) -> MultiMesh:
	var model := _model(packed) # 临时实体只用于取几何。
	var part := model if model is MeshInstance3D else model.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D # 主网格。
	var batch := MultiMesh.new() # 相同的机群共用一次提交。
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = part.mesh
	batch.use_custom_data = surface!=null
	batch.instance_count = amount
	batch.visible_instance_count = 0
	var draw := MultiMeshInstance3D.new() # 由三维场景管理。
	draw.multimesh = batch
	draw.material_override = surface if surface!=null else iron
	draw.extra_cull_margin = 14.
	(parent if parent!=null else view).add_child(draw)
	model.free()
	return batch

## 将 [param point] 投影到设计画幅；机后物体不参与绘制。
func project(point: Vector3) -> Vector2:
	if camera.is_position_behind(point):
		return Vector2(-5000,-5000)
	return camera.unproject_position(point)*FRAME/Vector2(view.size)

## 在相机下将 [param pixel] 反投射到零高度平面。
func ground(pixel: Vector2) -> Vector3:
	var direction := camera.project_ray_normal(pixel*Vector2(view.size)/FRAME) # 与三维地面的交点。
	return camera.position+direction*camera.position.y/maxf(.04,-direction.y)

## 一次性将地面 [param point] 及其 [param strength] 记入当前光照。
func light(point: Vector3, strength: float) -> void:
	var glow := Vector4(point.x,point.y,point.z,strength) # 强度最高的两团火参与逐像素照明。
	if strength>strike.w:
		secondary = strike
		strike = glow
	elif strength>secondary.w:
		secondary = glow

## 铺设 [param size] 米的湿地，在 [param z] 附近用 [param cuts] 等分，远处降低密度。
func _land(size: Vector2, z: float, cuts: int) -> void:
	var land := MeshInstance3D.new() # 镜面相机不渲染地面，防止递归。
	var mesh := PlaneMesh.new() # 水坑边缘由位移过的真实三角面组成。
	mesh.size = size
	mesh.subdivide_width = cuts
	mesh.subdivide_depth = cuts
	land.mesh = mesh
	land.material_override = clay
	land.layers = 2
	land.position = Vector3(0,-.011,z)
	view.add_child(land)

## 按屏幕落点 [param at] 的透视深度换算弹坑长短轴，[param scale_factor] 是相对口径。
func crater(at: Vector2, scale_factor: float) -> void:
	var center := ground(at) # 弹坑中央下陷，边沿抬起。
	var delta := ground(at+Vector2(39,22)*scale_factor)-center # 在当前俯角下与格子宽度吻合。
	deform(center,Vector2(absf(delta.x),absf(delta.z)))

## 按照 [param center] 的世界位置和 [param radii] 的米制长短轴修改地面几何。
func deform(center: Vector3,radii: Vector2) -> void:
	pits.append(Vector4(center.x,center.z,1./maxf(.16,radii.x),1./maxf(.21,radii.y)))
	if pits.size()>16:
		pits.remove_at(0)
	clay.set_shader_parameter(&"pits",pits.size())
	clay.set_shader_parameter(&"holes",pits)

## 轰炸后钟室先侧倾，再沿断面下滑。[param elapsed] 为第一枚命中钟楼的航弹落地后的秒数。
func _collapse(elapsed: float) -> void:
	var dt := maxf(0.,elapsed) # 前半秒仅有很小的位移。
	var origin := Vector3(-21.6,8.7,-53.) # 支座的世界位置。
	var pitch := minf(1.64,.21*dt+.374*dt*dt) # 朝向广场的倾角。
	roof.position = origin+Vector3(2.45*pitch,-maxf(.0,dt-.71)*maxf(.0,dt-.71)*5.31,pitch*.93)
	roof.rotation = Vector3(.34*pitch,.16*pitch,-pitch)
	roof.visible = dt<2.92
	var visible_count := 0 # 已落在城墙后的砖块不再上传。
	if elapsed>=0. and elapsed<4.65:
		for i: int in (62 if compact else 136): # 先落碎石再落屋脊。
			var age := dt-fposmod(i*.931,1.34) # 射出时刻。
			if age<0.:
				continue
			var spin := float(i)*27.432 # 断口上的发射方向。
			var velocity := Vector3(sin(spin)*7.64+3.21,cos(i*13.1)*6.35+2.7,sin(i*.36)*6.3) # 离开断口后的惯性。
			var spot := origin+Vector3(2.54*sin(i),fposmod(i*3.5,11.),1.6)+velocity*age-Vector3.UP*6.87*age*age # 重力抛物线。
			if spot.y<=0.:
				continue
			var basis := Basis.from_euler(Vector3(age*4.1,spin+age*6.21,spin*age)).scaled(Vector3.ONE*(.66+fposmod(i*.723,1.64))) # 砖石长边翻转。
			stones.set_instance_transform(visible_count,Transform3D(basis,spot))
			visible_count += 1
	stones.visible_instance_count = visible_count

## [param age] 由左侧积水边起，追飞机后返回栽种视点。负数代表镜头已交接。
func frame(age: float) -> void:
	var drop := smoothstep(10.98,16.84,age) if age>=0. else 1. # 拉升到战斗位置。
	var track := smoothstep(1.94,4.32,age) # 由倒影上摇至机腹。
	var pan := smoothstep(3.91,9.8,age) # 从左翼向炮坑中心横移。
	var low := Vector3(-9.86+pan*4.83,.54+.73*track,-1.41-3.12*track) # 摄像机避开铁丝网。
	var down := smoothstep(5.46,8.21,age) # 钟塔倒下时重新看向街面。
	var tilt := lerpf(-.072+.598*track-.398*down,-deg_to_rad(15.8),drop) # 低机位保留倒影和暗部。
	var yaw := lerpf(-.11+.129*track-.036*down,0.,drop) # 钟楼偏左，给燃烧区留出空间。
	camera.position = low.lerp(Vector3(0,3.83,8.84),drop)
	camera.fov = lerpf(48.+track*18.-down*11.,43.,drop)
	camera.rotation = Vector3(tilt,yaw,(-.022+.082*sin(track*PI)-.053*sin(down*PI))*(1.-drop))
	impact.begin(age)
	if age>=.0:
		impact.hit(Vector2(1187,438),age-6.23,.236,.069)
		impact.hit(project(Vector3(-21.6,8.65,-49.7)),age-7.06,.307,.139)
		impact.hit(project(Flak.route(Flak.DAMAGED,Flak.CRASH,true).origin),age-Flak.CRASH,.672,.102)
		impact.hit(project(Vector3(5.72,.04,-18.5)),age-9.37,.513,.085)
		impact.hit(project(Vector3(-1.67,.04,-10.2)),age-12.55,1.206,.053)
		impact.move_camera(camera)
		tilt = camera.rotation.x
		yaw = camera.rotation.y
	sky.set_shader_parameter(&"roll",camera.rotation.z)
	sky.set_shader_parameter(&"lens",Vector3(tilt,2.*tan(deg_to_rad(camera.fov)*.5),yaw))
	if not compact:
		reflected.position = camera.position*Vector3(1,-1,1)-Vector3.UP*.081
		reflected.rotation = Vector3(-tilt,yaw,-camera.rotation.z)
		reflected.fov = camera.fov
	settle = smoothstep(.88,1.,drop)
	var firestorm := smoothstep(5.12,7.73,age)*(1.-smoothstep(8.39,9.44,age))*.77 # 镁光点燃前的城火。
	firestorm += .78*smoothstep(10.05,13.4,age)*(1.-smoothstep(14.78,17.49,age)) # 伞灯沉降，地火反客为主。
	air.set_shader_parameter(&"redout",firestorm)
	air.set_shader_parameter(&"story",age)
	air.set_shader_parameter(&"opening",1.-smoothstep(2.63,4.23,age) if age>=0. else .0)
	# 缆线和倒木同一组铰点。跳过镜头也保留落地状态。
	iron.set_shader_parameter(&"fracture",age-12.58 if age>=0. else (5. if wrecked else -1.))
	if age>=7.06:
		wrecked = true
	_collapse(age-7.06 if age>=0. else (8. if wrecked else -1.))

## [param intro] 为镜头秒数，[param sortie] 为实战编队飞行时间，负值为大队先遣时间。
func flight(intro: float, sortie: float) -> void:
	var scene_time := intro if intro>=0. else (18. if wrecked else -1.) # 越过过场后保存已倒下的身体。
	bank.visible = intro>=0. and intro<5.34
	crossing.advance(scene_time)
	_debris(scene_time)
	var first := intro>=0. # 开场从机腹下方观察，实战只允许远处机群。
	var s := intro if first else sortie # 本次进场时刻。
	ranks.set_shader_parameter(&"siren",sortie+Plan.APPROACH)
	var flyover := s-2.58 # 战斗中第一轮轰炸低空横切上沿。
	hero.visible = (first and s<4.86) or (not first and absf(flyover)<1.19)
	blades.visible_instance_count = 4 if hero.visible else 0
	aircraft.set_shader_parameter(&"pass_time",intro)
	if hero.visible:
		if first:
			hero.position = Vector3(7.25-s*4.83,8.24+.13*s,-74.1+s*17.94)
			hero.rotation = Vector3(.034,-.256,.236*sin(s*1.24)-.133)
			hero.scale = Vector3.ONE
		else:
			hero.position = Vector3(-27.71*flyover,3.37-.099*flyover,.91+9.57*flyover)
			hero.rotation = Vector3(.049,-1.238,-.187+.273*flyover)
			hero.scale = Vector3.ONE*.309
		shutter.set_shader_parameter(&"clock",time)
		for i: int in 4: # 同轴转动的桨毂和桨叶覆盖区。
			var outer := float(i%2) # 每侧靠翼尖的一台位置更高。
			var offset := Vector3((3.6+4.1*outer)*(-1. if i<2 else 1.),-.38+.51*outer,6.17-.88*outer) # 桨根。
			blades.set_instance_transform(i,hero.transform*Transform3D(Basis.IDENTITY.scaled(Vector3(3.76,3.76,1.)),offset))
			blades.set_instance_custom_data(i,Color(float(i+1),0.,0.,1.))
	var seen := 0 # 只提交视锥前的编队。
	var released := 0 # 落体在地面截断。
	if s>=(-3.01 if not first else .0) and s<14.2:
		for i: int in (78 if first else 69): # 三层楔形编队从城后穿过。
			if not first and ((i<15 and s<0.) or (i>=15 and s>6.94)):
				continue
			if first and i==Flak.DAMAGED and s>=Flak.CRASH:
				continue
			var pose := Flak.route(i,s,first) # 侧倾和受创航迹均由实景路径控制。
			var p := pose.origin # 相机前方为负 Z。
			if (not first and i>=15 and p.z< -43.) or p.z>6. or absf(p.x)>absf(p.z)*1.35+31.:
				continue
			fleet.set_instance_transform(seen,pose)
			seen += 1
			if not first or i>=33 or p.z< -83. or released>=46 or i==Flak.DAMAGED:
				continue
			for j: int in 3: # 脱离后先保留机腹的方向与速度，再被重力拉下。
				var drop := 4.06+.174*j+.29*(i%9)+.26*floorf(i/11.) # 各机的投弹时间。
				var life := s-drop # 离架后秒数。
				if life<.0 or life>2.5:
					continue
				var hang := Flak.route(i,drop,true) # 本机弹舱起点。
				var fall := hang*Vector3(.0,-1.36,1.97-j*1.13)+Flak.SPEED*life-Vector3(.0,6.7,3.14)*life*life # 航速、空气阻力与下坠。
				if fall.y<.0:
					continue
				var rotation_fx := Vector3(-atan2(15.,life*17.),-.164+life*.73,.14*exp(-life*2.)) # 尾翼逐渐朝上。
				bombs.set_instance_transform(released,Transform3D(Basis.from_euler(rotation_fx).scaled(Vector3.ONE*1.16),fall))
				released += 1
	fleet.visible_instance_count = seen
	bombs.visible_instance_count = released

## [param launch] 为照明弹点燃后的秒数。[param opening] 控制编队和高度。
func illuminate(launch: float, opening: bool) -> void:
	lights.clear()
	var visible_lights := 0 # 包含画面外但能照亮雾气的火头。
	radiance.set_shader_parameter(&"clock",time)
	white = smoothstep(0.,.275,launch)*(1.-smoothstep(8.6,11.7,launch))
	if opening:
		white *= 1.-smoothstep(4.7,8.71,launch)
	var at := Vector3(-4.,7.,-10.) # 熄灭时保持光线方向非零。
	for i: int in chutes.size(): # 各自独立摆动和下沉。
		var age := launch-i*.36 # 依次开伞。
		var strength := smoothstep(0.,.32,age)*(1.-smoothstep(8.4,10.4,age))*(1.-smoothstep(5.4,8.36,launch) if opening else 1.) # 镁光淡出。
		var item := chutes[i] # 对应的三维伞体。
		item.visible = strength>.005 and (opening or i<3)
		if not item.visible:
			continue
		var x := [-10.,7.,-1.,15.6,-26.][i] as float # 指定从左至右的扩散顺序。
		var pos := Vector3(x+.53*age+sin(age*.92+i),10.9+1.72*sin(i*2.76)-1.35*age,-16.-(i%3)*8.) # 落向战壕外侧。
		if not opening:
			pos = Vector3((i-1)*11.2+age*.43,4.6-age*.321,-10.4-i*2.25)
		item.position = pos
		item.rotation.z = sin(age*1.61+i)*.142+.12*exp(-age*3.9)*cos(age*19.+i)
		item.rotation.y = i+age*.419
		var open := .133+.85*smoothstep(.0,.473,age)+.194*sin(age*7.3)*exp(-age*2.67) # 伞衣先抖开，再吃满风。
		var width := (.373+.492*strength)*open # 下降时保持伞绳长度。
		item.scale = Vector3(width,.564+.31*strength,width)
		var size := (3.85 if opening else 3.16)*(.71+.42*strength) # 火头周围的湿雾散射。
		magnesium.set_instance_transform(visible_lights,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),pos))
		magnesium.set_instance_custom_data(visible_lights,Color(i*.743,strength,float(opening),age))
		visible_lights += 1
		var uv := project(pos) # 发光中心与伞索共用坐标。
		if uv.y>=-250.:
			lights.append(Vector3(uv.x,uv.y,strength))
		if i==0:
			at = pos
	magnesium.visible_instance_count = visible_lights
	var src := Vector4(at.x,at.y,at.z,white*(.72+.46*exp(-pow(abs(launch-.37)*3.1,2.)))) # 动态光源。
	for mat: ShaderMaterial in [clay,iron,timber,smoke,ranks,aircraft]: # 泥水和机腹同时受光。
		mat.set_shader_parameter(&"flare",src)

## 由 [param pixel] 的投影方向和 [param force] 的重量触发偏移，密集落土时限制总冲量。
func kick(pixel: Vector2,force: float) -> void:
	var sign_x := clampf((pixel.x-533.)/447.,-1.,1.) # 偏向撞击点，允许正面近爆只有上下跳动。
	velocity = (velocity+Vector2(.319*sign_x,-.672)*force).limit_length(1.04)

## 用阻尼振子在 [param dt] 秒内消化冲量，独立于曝光与听觉恢复。
func recoil_step(dt: float) -> void:
	var left := minf(.22,dt) # 卡顿时限制单帧迭代。
	while left>.00001:
		var delta := minf(left,.007) # 以小步长保持回弹的极值稳定。
		velocity -= (recoil*2032.+velocity*23.1)*delta
		recoil += velocity*delta
		left -= delta
	air.set_shader_parameter(&"recoil",recoil)

## 在当前三维视点下提交 [param shock] 曝光及所有动态光源。
func expose(shock: float) -> void:
	impact.finish(time)
	crossing.light()
	for mat: ShaderMaterial in [clay,iron,timber,smoke,ranks,aircraft]: # 着色只读局部战场时钟。
		mat.set_shader_parameter(&"clock",time)
		mat.set_shader_parameter(&"flash_a",strike)
		mat.set_shader_parameter(&"flash_b",secondary)
		mat.set_shader_parameter(&"raid",red)
		mat.set_shader_parameter(&"settle",settle)
		mat.set_shader_parameter(&"gleam",shock)
	var focus := project(Vector3(strike.x,strike.y,strike.z))/FRAME # 最亮的航弹在云底照出火光。
	var lamp := Vector2(514.,-245.) if lights.is_empty() else Vector2(lights[0].x,lights[0].y) # 主伞下降时照射角也逐渐变低。
	air.set_shader_parameter(&"canopy_light",lamp)
	ink.set_shader_parameter(&"sky_light",Vector4(lamp.x,lamp.y,white,red))
	ink.set_shader_parameter(&"blaze",Vector3(focus.x*FRAME.x,focus.y*FRAME.y,strike.w))
	sky.set_shader_parameter(&"clock",time)
	sky.set_shader_parameter(&"raid",red)
	sky.set_shader_parameter(&"white",white*.73)
	sky.set_shader_parameter(&"ignition",Vector3(focus.x,focus.y,strike.w))
	air.set_shader_parameter(&"clock",time)
	air.set_shader_parameter(&"whiten",white)
	air.set_shader_parameter(&"concussion",shock)
	air.set_shader_parameter(&"ember",red)
	air.set_shader_parameter(&"playing",settle)
	strike = Vector4.ZERO
	secondary = Vector4.ZERO
