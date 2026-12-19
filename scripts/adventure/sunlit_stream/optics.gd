## 浮光专用的反射相机、微距镜头与水下实景。所有视口只属于当前溪流，不改变项目渲染设置。
extends RefCounted

## 取景和战场统一使用的逻辑分辨率。
const FRAME := Vector2(1066,600)
## 与主机位共享世界的漂浮层，只有水面以上的薄片、花和昆虫进入此镜。
const FLOATERS := 2
## 只有存在真实水面主火时才打开的第二个镜面层。
const FLAMES := 4
## 岸边相对于镜头的退行速度，单位米/秒。
const BANK_SPEED := .255
## 远林作为叶隙的环境光，也用于细碎的透射光。
const WOOD := preload("res://assets/adventure/sunlit_stream/woods.webp")
## 当前渲染树的所有者。
var scene: CanvasLayer
## 由用户特效选项或移动平台决定辅助缓冲分辨率。
var compact: bool
## 含河床、鱼、水和近处植物的独立世界。
var view: SubViewport
## 独立的最近焦外层，小画幅也能保留被叶片挡住的水光。
var branches: SubViewport
## 与主机位等焦距，单独摄影最近的虚焦枝叶。
var branch_camera: Camera3D
## 近物的散焦光圈。叶片在画面中间依然离焦。
var near_stop: ShaderMaterial
## 只渲染天光、树梢和远处枝条的倒影世界。
var reflection: SubViewport
## 当前视点，俯仰和视角由入场、漂流、离场共同控制。
var camera: Camera3D
## 绕水面镜像的第二个机位。
var mirror: Camera3D
## 只取近物的透明倒影。天光随粗糙度大幅扭动，近物在水线上保持相连。
var close_view: SubViewport
## 与水面相机等焦距的低机位，排除水面、河底和远林。
var close_lens: Camera3D
## 控制近物镜头的启停，空河面不会多画第二遍。
var reflecting := false
## 当前主火余量为零就停止在战斗远景取样低机位。
var burning := false
## 当前帧的小波谱，不使用预烘帧动画。
var spectrum: ShaderMaterial
## 只清除并重画局部激励的视口。
var impacts: SubViewport
## 接触阴影和水线的动态缓冲。
var contacts: SubViewport
## 阳光与涡眼的局部能量，场上没有此类对象时关闭更新。
var traces: SubViewport
## 景深与碎光沿用同一份预滤画面，亮晕在小画幅积分。
var glow: ShaderMaterial
## 低分辨率的离焦圆盘，与最终镜头同步光圈。
var diaphragm: ShaderMaterial
## 片尾和拍摄阶段的景深。
var lens: ShaderMaterial
## 波面着色器，额外接收爆炸与寒冰。
var water: ShaderMaterial
## 连续时钟和统一的阳光强度。
var materials: Array[ShaderMaterial] = []
## 主镜头对焦目标，米。
var target := Vector3.ZERO
## 当前林隙透光倍率。
var sun := 1.0
## 此刻树冠的中轴、宽度、倾角和遮挡比例，世界米制。
var arch := Vector4.ZERO
## 当前云量、夜幕浓度、乐句反光与阵风，由实景导演逐帧投递。
var sky := Vector4.ZERO
## 追踪的岸线里程，单位米。
var distance := 0.0
## 局部扰动的显示比例，每米对应的纹素数量。
var impact_scale: Vector2
## 仅暂停时暂存当前活跃的绘制策略。禁用和只更新一次的视口不在其中。
var suspended: Dictionary[SubViewport,SubViewport.UpdateMode] = {}
## 上一次设置的相机与光圈。取景不动时，漂流、风、反射和天气仍然逐帧计算。
var last_aperture := INF
## 光照出场和沉入水面分别影响视角与虚化范围。
var last_finish := INF
## 水下镜头修改了相机，下一次曝光必须重建基础机位。
var last_sink := INF
## 同一帧可能先架设相机再潜入水下，最终姿态确定后只更新一次裁切面。
var reframe := true
## 当前主机位的六个裁切面。
var limits: Array[Plane] = []
## 向上取景的六个裁切面，画外树枝仍可能出现在水中。
var sky_limits: Array[Plane] = []

## [param host] 为承载背景的画布。[param small] 控制辅材分辨率，所有档位都有真实倒影和水下景物。
func install(host: CanvasLayer, small: bool) -> void:
	scene = host
	compact = small
	impacts = _viewport("Disturbance",Vector2i(600,480) if compact else Vector2i(900,720),false)
	impacts.transparent_bg = true
	contacts = _viewport("Shadows",impacts.size,false)
	contacts.transparent_bg = true
	traces = _viewport("LightWells",impacts.size,false)
	traces.transparent_bg = true
	traces.render_target_update_mode = SubViewport.UPDATE_DISABLED
	impact_scale = Vector2(impacts.size)/Vector2(15,12)
	var wind := _viewport("Capillaries",Vector2i(256,256) if compact else Vector2i(384,384),false) # 短波谱。
	spectrum = ShaderMaterial.new()
	spectrum.shader = preload("res://shaders/adventure/sunlit_stream/spectrum.gdshader")
	var synth := ColorRect.new() # 一个小型全域光栅，合成可平铺的当帧坡度。
	synth.size = Vector2(wind.size)
	synth.material = spectrum
	synth.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wind.add_child(synth)
	reflection = _viewport("LookingUp",Vector2i(640,360) if compact else Vector2i(960,540))
	mirror = _camera(reflection)
	var canopy := material(preload("res://shaders/adventure/sunlit_stream/high_wood.gdshader")) # 远处树梢的接光平面。
	_plane(reflection,"SkyWindow",Vector3(0.,6.3,-45.),Vector2(190,150),Vector2i(2,2),canopy)
	var display := DisplayServer.window_get_size() # 限制离屏工作量，避免桌面高分屏创建数个超大缓冲。
	var width := 1280 if compact else clampi(display.x,1440,1920) # 原生交互始终由外层视口绘制。
	var size := Vector2i(width,roundi(width*9./16.)) # 与交互区域相同的宽高比。
	close_view = _viewport("NearReflection",Vector2i(480,270) if compact else Vector2i(768,432),false)
	close_view.transparent_bg = true
	close_view.disable_3d = false
	close_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view = _viewport("Creek",size)
	close_view.world_3d = view.find_world_3d()
	close_lens = _camera(close_view)
	close_lens.cull_mask = FLOATERS
	close_lens.environment.background_color = Color(.0,.0,.0,.0) # 预乘透明黑，避免无覆盖区域的白色渗入高光。
	if not compact:
		# 只给主摄影机开二倍覆盖采样，便于分辨极细的足、根须和逆光叶缘。
		view.msaa_3d = Viewport.MSAA_2X
	camera = _camera(view)
	var stones := material(preload("res://shaders/adventure/sunlit_stream/bed.gdshader")) # 河底材料。
	stones.set_shader_parameter(&"gravel",preload("res://assets/adventure/sunlit_stream/gravel.webp"))
	_plane(view,"Channel",Vector3(0.,-.96,-6.),Vector2(30.,39.),Vector2i(66,75) if compact else Vector2i(91,97),stones)
	water = material(preload("res://shaders/adventure/sunlit_stream/glass.gdshader"))
	water.set_shader_parameter(&"grove",reflection.get_texture())
	water.set_shader_parameter(&"occlusion",contacts.get_texture())
	water.set_shader_parameter(&"near_image",close_view.get_texture())
	water.set_shader_parameter(&"marks",traces.get_texture())
	_plane(view,"Surface",Vector3(0.,0.,-3.4),Vector2(18.5,21.),Vector2i(103,94) if compact else Vector2i(145,124),water)
	var small_size := size/(4 if compact else 3) # 圆形光圈在小画幅取样。
	branches = _viewport("Overhead",size/(3 if compact else 2))
	branches.transparent_bg = true
	branch_camera = _camera(branches)
	branch_camera.environment.background_color = Color(.0,.0,.0,.0)
	var veil := _viewport("NearBokeh",small_size,false) # 与远景同尺寸的前景光圈。
	veil.transparent_bg = true
	near_stop = ShaderMaterial.new()
	near_stop.shader = preload("res://shaders/adventure/sunlit_stream/close_leaves.gdshader")
	near_stop.set_shader_parameter(&"reduced",1. if compact else 0.)
	_panel(veil,Vector2(small_size),branches.get_texture(),near_stop)
	var reduction := _viewport("Prefilter",small_size,false) # 去除高频边缘的重影。
	var pre := ShaderMaterial.new() # 小画幅先在高清图上旋转采样。
	pre.shader = preload("res://shaders/adventure/sunlit_stream/iris.gdshader")
	pre.set_shader_parameter(&"pitch",Vector2.ONE/Vector2(small_size))
	_panel(reduction,Vector2(small_size),view.get_texture(),pre)
	var soft := _viewport("Scatter",size/5,false) # 光晕只需五分之一的边长。
	glow = ShaderMaterial.new()
	glow.shader = preload("res://shaders/adventure/sunlit_stream/glow.gdshader")
	glow.set_shader_parameter(&"reduced",1. if compact else 0.)
	_panel(soft,Vector2(soft.size),reduction.get_texture(),glow)
	var blur := _viewport("Bokeh",small_size,false) # 离焦层。
	diaphragm = ShaderMaterial.new()
	diaphragm.shader = preload("res://shaders/adventure/sunlit_stream/aperture.gdshader")
	diaphragm.set_shader_parameter(&"reduced",1. if compact else 0.)
	_panel(blur,Vector2(small_size),reduction.get_texture(),diaphragm)
	lens = ShaderMaterial.new()
	lens.shader = preload("res://shaders/adventure/sunlit_stream/lens.gdshader")
	lens.set_shader_parameter(&"bloom",soft.get_texture())
	lens.set_shader_parameter(&"foliage",veil.get_texture())
	lens.set_shader_parameter(&"blurred",blur.get_texture())
	_panel(scene,FRAME,view.get_texture(),lens)


## 构造 [param title] 对应的 [param size] 区域，仅 [param space] 启用时拥有三维空间。
func _viewport(title: String, size: Vector2i, space: bool = true) -> SubViewport:
	var buffer := SubViewport.new() # 随当前场景释放，所有渲染目标互不递归。
	buffer.name = title
	buffer.size = size
	buffer.handle_input_locally = false
	buffer.gui_disable_input = true
	buffer.disable_3d = not space
	if space:
		buffer.own_world_3d = true
	buffer.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	scene.add_child(buffer)
	return buffer

## [param freeze] 时保持最后一帧的纹理，不让菜单背后的树影、水体、透镜重复渲染。放开后原样恢复局部事件策略。
func pause_drawing(freeze: bool) -> void:
	if freeze:
		if not suspended.is_empty():
			return
		for child: Node in scene.get_children(): # 仅处理当前溪流的离屏目标，字迹和未点亮的涡流保持独立。
			var pass_view := child as SubViewport # 其余控制节点继续维护菜单输入。
			if pass_view!=null and pass_view.render_target_update_mode>SubViewport.UPDATE_ONCE:
				suspended[pass_view] = pass_view.render_target_update_mode
				pass_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		for buffer: SubViewport in suspended: # 退出时不重新创建摄像机和渲染目标。
			if is_instance_valid(buffer):
				buffer.render_target_update_mode = suspended[buffer]
		suspended.clear()

## 为 [param viewport] 安装独立的可见相机和清屏色。
func _camera(viewport: SubViewport) -> Camera3D:
	var eye := Camera3D.new() # 使用透视投影，近摄时能在同一场景内改变透视缩短。
	eye.near = .055
	eye.far = 116.
	eye.environment = Environment.new()
	eye.environment.background_mode = Environment.BG_COLOR
	eye.environment.background_color = Color("2597c7")
	viewport.add_child(eye)
	eye.current = true
	return eye

## [param shader] 定义一种共享光照和运动的材料，每个场景拥有独立材质参数。
func material(shader: Shader) -> ShaderMaterial:
	var entry := ShaderMaterial.new() # 只给本场实例赋值。
	entry.shader = shader
	entry.set_shader_parameter(&"wood",WOOD)
	entry.set_shader_parameter(&"disturbance",impacts.get_texture())
	entry.set_shader_parameter(&"breeze",scene.get_node("Capillaries").get_texture())
	materials.append(entry)
	return entry

## 把宽深 [param size]、细分 [param cuts] 的 [param title] 放在 [param viewport] 内的 [param center]，使用 [param surface]。
func _plane(viewport: SubViewport, title: String, center: Vector3, size: Vector2, cuts: Vector2i, surface: Material) -> void:
	var mesh := PlaneMesh.new() # 横向 X、纵向 Z，局部原点对准平面中心。
	mesh.size = size
	mesh.subdivide_width = cuts.x
	mesh.subdivide_depth = cuts.y
	var plane := MeshInstance3D.new() # 顶点起伏留出包围盒余量。
	plane.name = title
	plane.mesh = mesh
	plane.material_override = surface
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plane.position = center
	plane.extra_cull_margin = .6
	viewport.add_child(plane)

## 向 [param parent] 合成 [param input_texture]，目标区域 [param size]，使用 [param effect]，不参与任何拾取。
func _panel(parent: Node, size: Vector2, input_texture: Texture2D, effect: Material) -> void:
	var image := TextureRect.new() # 真实渲染目标，生命周期跟随视口树。
	image.name = "Lens"
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.texture = input_texture
	image.material = effect
	image.size = size
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)

## 投影 [param logical] 到平静水面，用于碰水、浮物、睡莲和鱼共用的真实世界落点。
func footprint(logical: Vector2) -> Vector2:
	var ray := camera.project_ray_normal(logical/FRAME*Vector2(view.size)) # 透视相机的拾取射线。
	var p := camera.position-ray*camera.position.y/minf(ray.y,-.01) # 在水面交点，兼容片头低角度。
	return Vector2(p.x,p.z)

## 把水面 [param p] 投影回逻辑像素。与 [method footprint] 共用相机。
func project(p: Vector2) -> Vector2:
	return camera.unproject_position(Vector3(p.x,0.,p.y))/Vector2(view.size)*FRAME

## 演出中主相机可能再次向下入水，完成最终姿态后再缓存两组裁切面。
func frame() -> void:
	if not reframe:
		return
	reframe = false
	branch_camera.transform = camera.transform
	branch_camera.fov = camera.fov
	limits = camera.get_frustum()
	sky_limits = mirror.get_frustum()

## [param close_up] 控制近物镜面的覆盖率，[param nearby] 表示当前有可反射的物件。
## 与溪水共用同一份三维模型和顶点动画，不让水面自身进入采样。
func reflect_near(close_up: float, nearby: bool) -> void:
	var energy := smoothstep(.058,.55,close_up)*smoothstep(.22,.87,camera.position.y) if nearby else .0 # 远景的薄影由接水层接替。
	var layers := FLOATERS if energy>.001 else 0 # 战场视角的叶影由接触层承担。
	if burning:
		layers |= FLAMES
		energy = 1.
	if close_lens.cull_mask!=layers:
		close_lens.cull_mask = layers
	var active := energy>.001 # 无火的战斗远景不提交这组投影。
	if active!=reflecting:
		reflecting = active
		close_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if reflecting else SubViewport.UPDATE_DISABLED
	water.set_shader_parameter(&"near_energy",energy)
	if reflecting:
		close_lens.position = camera.position*Vector3(1.,-1.,1.)
		close_lens.rotation.x = -camera.rotation.x
		close_lens.fov = camera.fov

## 用 [param center] 与带形变余量的 [param radius] 保守包围单个实例。
## [param sky] 为真时按倒影机位判断，返回真才需要把实例写进当帧批次。
func visible(center: Vector3, radius: float, sky: bool = false) -> bool:
	var border := sky_limits if sky else limits # 六个朝外法线。
	for bound: Plane in border: # 只要整颗包围球在任一面外，便可以跳过提交。
		if bound.distance_to(center)>radius:
			return false
	return true

## [param time] 为环境时钟。[param close_up] 为近摄权重，[param aim] 为注视点，[param finish] 为迎光出场，[param sink] 为失守。
func expose(time: float, close_up: float, aim: Vector3, finish: float, sink: float) -> void:
	distance = BANK_SPEED*time
	sun = (1.08+.34*sin(time*.255+.28)+.11*sin(time*.533+.75))*(1.+.119*sky.z)
	# 比较原始输入，避免把极小的焦距变化取整。固定战斗机位无需重复通知渲染服务器。
	var adjusted := close_up!=last_aperture or finish!=last_finish or sink!=last_sink # 变焦或演出时立即恢复逐帧更新。
	if adjusted or target!=aim:
		reframe = true
		target = aim
		var pitch := deg_to_rad(40.5-17.*close_up-10.3*maxf(0.,close_up-1.)+finish*8.) # 相机由叶尖逐渐抬高。
		var arm := maxf(2.61,lerpf(18.4,5.1,close_up)) # 相机与水面注视点的距离。
		camera.position = target+Vector3(0.,sin(pitch),cos(pitch))*arm
		camera.fov = 18.55+close_up*2.6
		camera.rotation.x = -pitch
		mirror.position = camera.position*Vector3(1.,-1.,1.)
		mirror.rotation.x = pitch
		mirror.fov = camera.fov*1.30
	spectrum.set_shader_parameter(&"seconds",time)
	lens.set_shader_parameter(&"seconds",time)
	if adjusted:
		last_aperture = close_up
		last_finish = finish
		last_sink = sink
		lens.set_shader_parameter(&"aperture",close_up)
		glow.set_shader_parameter(&"aperture",close_up)
		near_stop.set_shader_parameter(&"aperture",close_up)
		diaphragm.set_shader_parameter(&"aperture",close_up)
		diaphragm.set_shader_parameter(&"curtain",maxf(finish,sink))
		lens.set_shader_parameter(&"focus",.50+.032*close_up)
		lens.set_shader_parameter(&"fade",finish)
		lens.set_shader_parameter(&"submerge",sink)
		lens.set_shader_parameter(&"underwater",0.)
		water.set_shader_parameter(&"compression",close_up)
	lens.set_shader_parameter(&"weather",sky)
	for surface: ShaderMaterial in materials: # 每种材质只写一次，不随实例数量增长。
		surface.set_shader_parameter(&"seconds",time)
		surface.set_shader_parameter(&"travel",distance)
		surface.set_shader_parameter(&"luminance",sun)
		surface.set_shader_parameter(&"arch",arch)
		surface.set_shader_parameter(&"weather",sky)

## 在 [param focus] 附近，将主机位按 [param amount] 从贴水移到水下。
## 用真实的三维相机看河床，穿过水线时只用一段窄的散焦过渡。
func dive(focus: Vector3, amount: float) -> void:
	last_sink = INF
	reframe = true
	var path := amount*amount*(2.-amount) # 临近界面加快，入水后减速。
	camera.position = camera.position.lerp(focus+Vector3(-.116,-.173,1.17),path)
	camera.rotation.x = lerpf(camera.rotation.x,deg_to_rad(-21.9),amount)
	camera.fov = lerpf(camera.fov,39.4,amount)
	var wet := 1.-smoothstep(-.091,.227,camera.position.y) # 镜头从半浸到完全入水。
	lens.set_shader_parameter(&"underwater",wet)
	diaphragm.set_shader_parameter(&"curtain",maxf(4.*wet*(1.-wet),.37*wet))
