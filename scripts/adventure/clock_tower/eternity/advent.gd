## 神降专用实景镜头。只在最后一波退净、下一批尚未投放时接管画面，镜头越过每一圈轴承，神座留在塔心。
extends CanvasLayer

## 刻盘、链柱与主指针属于同一具空间装配。
const Gate := preload("res://scripts/adventure/clock_tower/eternity/archivolt.gd")
## 主眼和六翼的唯一场景实例。
const Angel := preload("res://scripts/adventure/clock_tower/eternity/flight.gd")
## 开眼后由瞳孔与月蚀同心切回战斗的时间点。
const CUT := Angel.HOME
## 收回专用摄影机后留一拍承接降程，首招仍从第八秒开始。
const SPAN := 8.
## 游戏中真实的塔与机台。
var seat: Angel
## 与机台共享三维世界，保持灯、骨骼与视线的一致性。
var theatre := SubViewport.new()
## 降临镜头与原始的战斗镜头。
var lens := Camera3D.new()
## 返回战斗时还原原有图层。
var original: Camera3D
## 入场前的可见层位。
var previous_mask := 0
## 只在钟廊摄影机内部使用的短快门与真实焦平面。
var shutter := ShaderMaterial.new()
## 轴承上剥落的微小金尘，入场时只提交一批。
var motes := ShaderMaterial.new()
## 维持主镜头的画幅与用户画质。
var hall: Tower
## 镜头暂时进入主塔的专用视口。
const Tower := preload("res://scripts/adventure/clock_tower/tower.gd")
## 与战斗镜头共用阻尼行程；廊内的回弹沿镜头光轴发生。
const Spring := preload("res://scripts/adventure/clock_tower/eternity/resonance.gd")
## 真实的十二时钟廊。
var aisle: Gate
## 画面曝光、遮光与云层合成。
var plate := ShaderMaterial.new()
## 战斗云海的材质。遮住战斗画面期间，借同一张纹理计算镜头到翼尖的雾柱。
var mist: ShaderMaterial
## 已经播出的时间。
var age := .0
## 任意一次主动操作都可提前回到甲板。
var skipped := false
## 停针时机台原有音效的开关。
var chimes: Node
## 入场前的声部状态。
var held := false
## 已经回到真实机台上。
var returned := false
## 装台时只向小画幅绘制三帧。正式揭幕前不拦截玩家点击。
var live := false
## 透镜的最终显影面。
var shot := ColorRect.new()

## [param bird] 与 [param tower] 位于同一场景。[param cloud] 是塔井的云层，由 [param vapour] 按镜头位置求积。
func prepare(bird: Angel,tower: Tower,cloud: Texture2D,vapour: ShaderMaterial) -> void:
	mist = vapour
	layer = 59
	seat = bird
	hall = tower
	var camera := hall.lens # 临时由前景相机接管。
	original = camera
	previous_mask = camera.cull_mask
	chimes = hall.resonator
	set_process_input(false)
	# 把本体暂时只交给降临镜头。回到棋盘时不发生二次实例化。
	original.cull_mask &= ~(Gate.AISLE|Angel.Daylight.MASK)
	theatre.name = "Sanctuary"
	theatre.size = Vector2i(144,81)
	theatre.transparent_bg = true
	theatre.world_3d = camera.get_world_3d()
	theatre.msaa_3d = (camera.get_viewport() as SubViewport).msaa_3d
	theatre.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(theatre)
	theatre.add_child(lens)
	lens.keep_aspect = Camera3D.KEEP_HEIGHT
	lens.cull_mask = Gate.AISLE|Angel.Daylight.MASK
	lens.near = .167
	lens.far = 501.
	lens.make_current()
	aisle = Gate.new(bird.root.get_parent() as Node3D,9,true)
	aisle.root.global_transform = bird.root.global_transform
	if not hall.economical and not OS.has_feature("mobile"):
		_focus()
		shutter.set_shader_parameter("spindrift",cloud)
	add_child(shot)
	shot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.shader = preload("res://shaders/adventure/clock_tower/epiphany.gdshader")
	plate.set_shader_parameter("vault",theatre.get_texture())
	plate.set_shader_parameter("landing",Vector2(Angel.EGRESS,CUT))
	plate.set_shader_parameter("banks",shutter.shader!=null)
	plate.set_shader_parameter("air",cloud)
	plate.set_shader_parameter("beyond",hall.far_camera.get_viewport().get_texture())
	shot.material = plate
	aim(.0,Vector2(.5,.22))
	RenderingServer.frame_post_draw.connect(_near,CONNECT_ONE_SHOT)

## 保持透明揭幕，从远景移到正交阴影的近侧。只移动离屏相机，不驱动时间、音轨或玩家输入。
func _near() -> void:
	if live or returned or not is_inside_tree():
		return
	var path := _path(3.212) # 让主眼和羽翼的受光面都落进阴影范围内。
	lens.global_transform = _framing(3.212,path,Vector2(.5,.22))
	lens.fov = path.w
	# 第一枚飞羽在第 1.01 秒脱落。先画一个实例，不消耗羽毛序列，也不改任何真实起落帧。
	seat.plume.multimesh.set_instance_transform(0,seat.root.global_transform)
	seat.plume.multimesh.visible_instance_count = 1
	# 六翼落座时反照灯会切换受光着色路径。沿用第二帧近景覆盖，只照离屏镜头内的眼与羽。
	if not hall.economical:
		var bounce := Spring.make_bounce() # 预绘后即回收，不占实战的光源名额。
		lens.add_child(bounce)
		bounce.global_position = seat.root.global_position
		RenderingServer.frame_post_draw.connect(bounce.queue_free,CONNECT_ONE_SHOT)
	theatre.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(_side,CONNECT_ONE_SHOT)

## 织布机同时在场时，投影灯会改变整幅画面的灯光排列，即使本体不在它的照明层里。
func _side() -> void:
	if live or returned or not is_inside_tree():
		return
	var lamp := preload("res://scripts/adventure/clock_tower/eternity/illumination.gd").new() # 按实战灯序装配第三盏灯。
	lamp.hang(lens,hall.far_camera)
	lamp.show()
	lens.cull_mask |= lamp.light_cull_mask
	theatre.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(lamp.queue_free,CONNECT_ONE_SHOT)
	RenderingServer.frame_post_draw.connect(_rest,CONNECT_ONE_SHOT)

## 预绘之后保留实际的六翼与转轴，释放绘制。直接读档进入首领战时，首帧也可能已经在放映。
func _rest() -> void:
	lens.cull_mask = Gate.AISLE|Angel.Daylight.MASK
	if live or returned or not is_inside_tree():
		return
	seat.plume.multimesh.visible_instance_count = 0
	visible = false
	if is_instance_valid(original):
		original.cull_mask = previous_mask
	_presence(false)

## [param awake] 同步控制三维实体、光源与钟廊，选卡时不产生影子。
func _presence(awake: bool) -> void:
	aisle.root.visible = awake
	seat.root.visible = awake
	seat.sun.window.visible = awake
	seat.sun.eclipse.visible = awake

## 大画幅、声部与输入只在首领被实际接纳后启用。
func raise_curtain() -> void:
	live = true
	held = chimes.get("held")
	chimes.set("held",true)
	_presence(true)
	original.cull_mask = previous_mask&~(Gate.AISLE|Angel.Daylight.MASK)
	theatre.size = original.get_viewport().get_visible_rect().size
	theatre.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	shot.mouse_filter = Control.MOUSE_FILTER_STOP
	set_process_input(true)
	visible = true
	aim(.0,Vector2(.5,.22))

## 只把接收深度的感光平面交给当前镜头，别的战斗与低特效不付这笔代价。
func _focus() -> void:
	var glass := MeshInstance3D.new() # 与镜头一起越过轴承。
	var plate_mesh := QuadMesh.new() # 顶点在裁剪空间覆盖整幅画面。
	plate_mesh.size = Vector2(2.,2.)
	glass.mesh = plate_mesh
	glass.position.z = -1.
	glass.layers = Gate.AISLE
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shutter.shader = preload("res://shaders/adventure/clock_tower/shutter.gdshader")
	shutter.render_priority = 5
	glass.material_override = shutter
	lens.add_child(glass)
	var air := MultiMeshInstance3D.new() # 真实位置随塔钟的局部轴进入世界。
	var dust := MultiMesh.new() # 共享一块感光平面，距离和尺寸由每个实例的位置确定。
	dust.mesh = glass.mesh
	dust.transform_format = MultiMesh.TRANSFORM_3D
	dust.use_custom_data = true
	dust.instance_count = 1331
	dust.custom_aabb = AABB(Vector3(-16.,-16.,-.5),Vector3(32.,32.,139.))
	var drift := RandomNumberGenerator.new() # 不影响波次或技能选择的固定分布。
	drift.seed = 172131
	for i: int in range(dust.instance_count): # 越接近井口，斜射光下的积尘越密集。
		var p := Vector2.from_angle(drift.randf_range(.0,TAU))*sqrt(drift.randf())*15. # 机械中轴周围的圆截面。
		dust.set_instance_transform(i,Transform3D.IDENTITY)
		dust.set_instance_custom_data(i,Color(p.x,p.y,2.7+133.*pow(drift.randf(),1.876),drift.randf()))
	air.multimesh = dust
	motes.shader = preload("res://shaders/adventure/clock_tower/incunabula.gdshader")
	motes.render_priority = 9
	air.material_override = motes
	air.layers = Gate.AISLE
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aisle.root.add_child(air)

## [param t] 为实拍时间，返回通过钟门和靠近眼球的各自进度、轴向距离及垂直视角。
func _path(t: float) -> Vector4:
	var corridor := smoothstep(-.193,3.474,t) # 按视角大小推进，各圈真正穿过相机后失去焦点。
	var near := smoothstep(4.134,6.485,t) # 停针后视线越过最后一对眼睛。
	var z := exp(lerpf(log(139.3),log(29.817),corridor)) # 八个穹顶之间保持感知速度。
	z = 3.142+exp(lerpf(log(z-3.142),log(1.118),near))
	return Vector4(corridor,near,z,lerpf(52.717,46.122,corridor))

## [param t] 的机位由 [param path] 决定。[param eclipse] 与切出前的瞳孔对齐，供钟面日蚀接走反光。
func _framing(t: float,path: Vector4,eclipse: Vector2) -> Transform3D:
	var lean := smoothstep(.0,3.598,t) # 起始从下仰望，落到水平的中轴。
	var camera := Vector3(-3.74*(1.-lean)+.476*sin(PI*path.y),-3.817+2.461*lean+1.439*path.y,path.z) # 缓慢绕过一侧的翼尖。
	var center := Vector3(.0,.123,1.687) # 初始视线靠近中心瞳。
	var window := 2.*(path.z-3.147)*tan(deg_to_rad(path.w)*.5) # 角膜切平面上的视锥高度。
	var offset := ((eclipse-Vector2(.5,.5))*Vector2(-1.7775,1.)).clamp(Vector2(-.277,-.399),Vector2(.277,.0)) # 角膜映出的塔钟。
	center = center.lerp(Vector3(offset.x*window,offset.y*window+.052,3.147),path.y*path.y)
	var frame := Basis.looking_at(center-camera,Vector3.UP)*Basis(Vector3.BACK,.071*(1.-lean)) # 只有入口偏转四度。
	if not hall.economical:
		var stop := Spring.stroke((t-3.547)*1.266) # 最后一枚锁齿到站。
		var recoil := Spring.stroke((t-3.973)*.839) # 主眼睁开，近压先到、重梁后回。
		var push := smoothstep(3.958,4.139,t)*(1.-smoothstep(4.196,4.894,t)) # 观者被推离后重新靠近。
		camera += frame.z*window*(.021*stop+.033*recoil+.043*push)
		frame = frame*Basis(Vector3.RIGHT,.0046*stop-.0117*recoil)*Basis(Vector3.BACK,.0037*stop+.0023*recoil)
	return (aisle.root.global_transform*Transform3D(frame,camera)).orthonormalized()

## [param t] 是入场后的秒数，[param eclipse] 是主钟经过投影的月蚀中心。
func aim(t: float,eclipse: Vector2) -> void:
	age = t
	if t>=CUT:
		lower()
		return
	hall.shutter(t>.554 and t<6.117)
	var path := _path(t) # 在固定地标上推轨，两次停顿不受帧率影响。
	var strike := smoothstep(3.906,4.133,t)*(1.-smoothstep(4.192,4.806,t)) # 眼睑抬起时只亮一次。
	lens.fov = path.w
	lens.global_transform = _framing(t,path,eclipse)
	# 钟面已经遮过最后一片睫羽，开放战斗透镜的六翼层。板面与手牌仍由上层曝光保护。
	var turn := smoothstep(Angel.EGRESS,CUT,t) # 投向观察者的视线离开共轴镜头，接回甲板透视。
	if t>=Angel.EGRESS:
		original.cull_mask = previous_mask&~Gate.AISLE
	seat.observer = lens.global_position.lerp(original.global_position,turn)
	aisle.procession(t,path.z,strike)
	if shutter.shader!=null:
		var prior := t-1./96. # 曝光跨度固定，慢机器不会比快机器拍出更长的拖尾。
		var before := _path(prior) # 快门开启时的镜头位置和视角。
		var travel := _framing(prior,before,eclipse).affine_inverse()*lens.global_transform # 此前相机空间中的当前镜头。
		var ratio := tan(deg_to_rad(path.w)*.5)/tan(deg_to_rad(before.w)*.5) # 变焦导致的边缘放大。
		var focal := lens.global_position.distance_to(aisle.root.to_global(Vector3(.0,.052,3.133))) # 角膜平面，视口世界单位。
		for surface: ShaderMaterial in [shutter,motes]: # 铜尘按同一个焦平面和胶片位移成像。
			surface.set_shader_parameter("previous",Projection(travel))
			surface.set_shader_parameter("exposure",Vector3(focal,ratio,path.y))
		motes.set_shader_parameter("hour",t)
		var bands := t>1.15 and t<5.86 # 闸门前和极近特写仍沿用钟井原有的背景。
		var local_eye := Projection(aisle.root.global_transform.affine_inverse()*lens.global_transform) # 机位、羽尖和积云共用拱顶坐标。
		mist.set_shader_parameter("nave_fov",tan(deg_to_rad(path.w)*.5) if bands else .0)
		mist.set_shader_parameter("nave_from_eye",local_eye)
		shutter.set_shader_parameter("nave_from_eye",local_eye)
		shutter.set_shader_parameter("hour",t if bands else .0)
	plate.set_shader_parameter("hour",Vector4(t,path.x,path.y,strike))
	plate.set_shader_parameter("aperture",eclipse)

## 按下 [param event] 返回战斗。鼠标松开、悬停和连发按键不会把演出误关。
func _input(event: InputEvent) -> void:
	if returned or age<.301 or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch or event is InputEventJoypadButton:
		skipped = true
		get_viewport().set_input_as_handled()

## 结束和离关均可以调用；不能改变游戏的实际暂停状态或播放器设置。
func lower() -> void:
	if returned:
		return
	returned = true
	mist.set_shader_parameter("nave_fov",.0)
	visible = false
	if is_instance_valid(hall) and hall.is_inside_tree():
		hall.shutter(false)
	if is_instance_valid(original):
		original.cull_mask = previous_mask
	seat.observer = Vector3.INF
	if is_instance_valid(chimes):
		chimes.set("held",held)
	if is_instance_valid(aisle.root):
		aisle.root.visible = false
		aisle.root.queue_free()
	theatre.render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process_input(false)
