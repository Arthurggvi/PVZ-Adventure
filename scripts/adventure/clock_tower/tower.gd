## 钟楼共用的双镜头实景。战斗模式固定近景投影，观景镜头可以环绕机匣。
extends Node2D

## 近景物理尺寸。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 竖井和生产线。
const Hall := preload("res://scripts/adventure/clock_tower/foundry.gd")
## 双层升降桥。
const Lift := preload("res://scripts/adventure/clock_tower/carriage.gd")
## 整组传动与升降曲线。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 独立演出镜头。
const Tour := preload("res://scripts/adventure/clock_tower/tour.gd")
## 美术标准模式的深度接触阴影。
const CONTACT := preload("res://shaders/adventure/clock_tower/contact.gdshader")
## 原曲整秒拍时基。
const Pulse := preload("res://scripts/adventure/clock_tower/pulse.gd")
## 近景合成。
const FINISH := preload("res://shaders/adventure/clock_tower/exposure.gdshader")
## 窄带和宽带泛光。
const BLOOM := preload("res://shaders/adventure/clock_tower/radiance.gdshader")
## 在战斗中设置为真，保持近景可拾取。
@export var battle := false
## 仅装配当前场的机械音响。
var resonator := preload("res://scripts/adventure/clock_tower/resonator.gd").new()
## 背景摄影机。
var far_camera: Camera3D
## 种植台摄影机。
var lens: Camera3D
## 画幅在棋盘像素中的边界。降临后扩大画幅，所有原生角色与碰撞仍使用原坐标。
var aperture := Rect2(Vector2.ZERO,Deck.VIEW)
## 井壁、机台及近景的共用曝光平面。
var plate: ColorRect
## 竖井组件。
var hall: Hall
## 升降台组件。
var lift: Lift
## 共享画面收尾处理。
var output := ShaderMaterial.new()
## 光晕采样目标，受特效开关控制。
var glow: Array[SubViewport] = []
## 两层对应的接触阴影面，移动端使用烘焙遮蔽和机台投影。
var shadow_views: Array[MeshInstance3D] = []
## 第一遍高亮提取。
var highlights: ShaderMaterial
## 只看井筒的模式。
var empty := false
## 实景累计时钟。
var elapsed := 0.
## 手动观景计时，避免与实拍覆盖交错。
var directed := false
## 供原生角色读取的本帧热量、暮光、钟面日光和日食量。
var illumination := Vector4.ZERO
## 是否暂停单独观景。
var hold := false
## 近远镜头彻底被钟廊挡住时，只保持机械时钟运转。
var obscured := false
## 用户的特效开关需跨越镜头交接。
var economical := false
## 单独观景的运镜控制器。
var tour: Tour
## 独立演出的本地播放器。战斗走原生选曲逻辑。
var music: AudioStreamPlayer
## 观景模式是否选择噩梦曲。
var nightmare := false
## 观景播放时钟。
var pulse := Pulse.new()

## 装配按幕内视频分辨率采样；不在主菜单声明这些资源。
func _ready() -> void:
	add_child(resonator)
	var size := Vector2i(1920,1080) if not OS.has_feature("mobile") else Vector2i(1280,720) # 两个镜头统一的像素范围。
	var shaft := _view(size,false,"Nave") # 广角井筒。
	var press := _view(size,true,"Calibre") # 透底的可交互机台。
	hall = Hall.new(_space(shaft))
	far_camera = _camera(hall.pivot,1000.)
	lift = Lift.new(_space(press),true)
	lens = _camera(lift.pivot,Deck.FOCAL)
	hall.assemble()
	lift.assemble(battle)
	if not OS.has_feature("mobile"):
		_contact(far_camera,false)
		_contact(lens,true)
	var h1 := _blur(shaft,Vector2i(640,360),Vector2(1.48/640.,0.),press) # 低分辨率提取并横向扩散。
	var v1 := _blur(h1,h1.size,Vector2(0.,1.48/360.)) # 窄带轮廓。
	var h2 := _blur(v1,Vector2i(240,135),Vector2(2./240.,0.)) # 次级曝光。
	var v2 := _blur(h2,h2.size,Vector2(0.,2./135.)) # 远端光雾。
	output.shader = FINISH
	output.set_shader_parameter("nave",shaft.get_texture())
	output.set_shader_parameter("engine",press.get_texture())
	output.set_shader_parameter("halo",v1.get_texture())
	output.set_shader_parameter("veil",v2.get_texture())
	plate = _rect(self,Deck.VIEW,output)
	if not battle:
		scale = Vector2(1066.,600.)/Deck.VIEW
		tour = Tour.new(far_camera,lens)
		if not directed:
			music = AudioStreamPlayer.new()
			music.bus = &"BGM Track"
			add_child(music)
			_change_track()
	set_reduced(false)
	sample(0.,0.)

## [param size] 为目标像素范围，[param transparent] 决定能否看见后景，[param title] 为镜头名。
func _view(size: Vector2i, transparent: bool, title: String) -> SubViewport:
	var view := SubViewport.new() # 所有离屏空间随场景释放。
	view.name = title
	view.size = size
	view.transparent_bg = transparent
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	return view

## 给 [param view] 建独立米制工作空间。
func _space(view: SubViewport) -> Node3D:
	var root := Node3D.new() # 父节点同时拥有相机和照明参数。
	view.add_child(root)
	var sky := WorldEnvironment.new() # 深井底色。
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("#06101d")
	root.add_child(sky)
	return root

## [param host] 上的透视相机使用逻辑焦距 [param focal]。
func _camera(host: Node3D, focal: float) -> Camera3D:
	var view := Camera3D.new() # 两层统一画幅比例。
	view.fov = rad_to_deg(2.*atan(Deck.VIEW.y*.5/focal))
	view.near = .3
	view.far = 310.
	view.keep_aspect = Camera3D.KEEP_HEIGHT
	host.add_child(view)
	return view

## 读取 [param view] 自己的深度，按 [param near_view] 选择小机件或大型机构的遮挡半径。
func _contact(view: Camera3D, near_view: bool) -> void:
	var screen := MeshInstance3D.new() # 固定在相机前方，遮挡只作用在本视口。
	var sheet := QuadMesh.new() # 着色器直接映射到裁剪空间。
	sheet.size = Vector2(2.,2.)
	screen.mesh = sheet
	screen.position.z = -1.
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var effect := ShaderMaterial.new() # 先绘制接触投影，再叠加光点。
	effect.shader = CONTACT
	effect.render_priority = -8
	effect.set_shader_parameter("carriage",near_view)
	screen.material_override = effect
	view.add_child(screen)
	shadow_views.append(screen)

## 全画幅渲染到 [param host]，不接收点按。[param size] 是渲染尺寸，[param surface] 为专用合成材质。
func _rect(host: Node, size: Vector2, surface: ShaderMaterial) -> ColorRect:
	var rect := ColorRect.new() # 不参与原生控件布局。
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = size
	rect.material = surface
	host.add_child(rect)
	return rect

## 同时退开两台相机的机台画幅。[param gate] 是战斗相机的可见矩形。偏心距在近裁面上测量，落盘投影保持不变。
func frame_deck(gate: Rect2) -> void:
	aperture = gate
	lift.extend()
	plate.position = gate.position
	plate.size = gate.size
	var offset := (gate.get_center()-Deck.VIEW*.5)*Vector2(1.,-1.) # Godot 的正 Y 朝上。
	var gauge := lens.near/Deck.FOCAL # 从战斗坐标到近裁面米制长度。
	lens.set_frustum(gate.size.y*gauge,offset*gauge,lens.near,lens.far)

## [param src] 的降采样扩散，[param pixels] 是工作像素范围，[param step_uv] 是抽样增量。
## 第一次抽样有 [param near_view]，提取前景和背景中的高亮区域。
func _blur(src: SubViewport, pixels: Vector2i, step_uv: Vector2, near_view: SubViewport = null) -> SubViewport:
	var target := SubViewport.new() # 降采样纹理。
	target.disable_3d = true
	target.size = pixels
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(target)
	glow.append(target)
	var fx := ShaderMaterial.new() # 每次只做一个方向。
	fx.shader = BLOOM
	fx.set_shader_parameter("source",src.get_texture())
	fx.set_shader_parameter("step_uv",step_uv)
	fx.set_shader_parameter("extract",near_view!=null)
	if near_view:
		highlights=fx
		fx.set_shader_parameter("carriage",near_view.get_texture())
	_rect(target,Vector2(pixels),fx)
	return target

## [param reduced] 只关光晕和镜头附加光效，机械运动及落点完整保留。
func set_reduced(reduced: bool) -> void:
	economical = reduced
	hall.air.set_reduced(reduced)
	for screen: MeshInstance3D in shadow_views: # 精简模式不读取深度。
		screen.visible = not reduced
	for view: SubViewport in glow: # 关闭后停止绘制。
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED if reduced or obscured else SubViewport.UPDATE_ALWAYS
	output.set_shader_parameter("effects",not reduced)

## [param closed] 为真时停止被挡住的两块大画布。退场、跳过、改画质都恢复当前的开关。
func shutter(closed: bool) -> void:
	if closed==obscured:
		return
	obscured = closed
	for camera: Camera3D in [far_camera,lens]: # 战斗镜头和钟楼远景由同一画幅接管。
		var view := camera.get_viewport() as SubViewport # 只改变绘制，机械动画照常沿实际时钟取样。
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED if closed else SubViewport.UPDATE_ALWAYS
	for view: SubViewport in glow: # 关掉两次降采样留下的四个中间视口。
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED if closed or economical else SubViewport.UPDATE_ALWAYS

## 把 [param center] 的世界球心和半径 [param radius] 投影到后景 UV，第三量为相对屏高的半径。
func _disc(center: Vector3, radius: float) -> Vector3:
	var extent := far_camera.get_viewport().get_visible_rect().size # 使用实际视口，不能借用前景逻辑像素。
	var screen := far_camera.unproject_position(center)/extent # 镜头中可见的圆心。
	var top := far_camera.unproject_position(center+far_camera.global_basis.y*radius)/extent # 相机上方向的外缘。
	return Vector3(screen.x,screen.y,screen.distance_to(top))

## 依据真实的星体遮挡计算天色。[param day] 是星仪所在区段，[param noon] 为钟室的透光强度。
func _backlight(day: float, noon: float) -> void:
	var dim := 0. # 满足前后次序时才允许食相发生。
	var transit := Vector3(8.,8.,0.) # 用太阳视半径作单位，把遮光球心和大小投到升降台上的观测盘。
	if day>0.:
		var sun := hall.planets[0] # 发光球。
		var planet := hall.planets[1] # 天青石行星。
		var solar := _disc(sun.global_position,sun.scale.x) # 球心及视半径。
		output.set_shader_parameter("sun_disc",solar)
		if (planet.global_position-sun.global_position).dot(far_camera.global_basis.z)>0.:
			var body := _disc(planet.global_position,planet.scale.x) # 近端投影。
			var offset := (body-solar)*Vector3(16./9.,1.,0.) # 以画幅高度为等距单位。
			var scale_sun := maxf(solar.z,.001) # 避免侧面目镜把半径压到零。
			transit = Vector3(offset.x,offset.y,body.z)/scale_sun
			dim = day*(1.-smoothstep(.09,1.861,offset.length()/scale_sun))
	if noon>0.:
		output.set_shader_parameter("solar_glass",_disc(hall.meridian.global_position,22.8))
	illumination.w = dim
	hall.surface.set_shader_parameter("eclipse",dim)
	lift.surface.set_shader_parameter("eclipse",dim)
	lift.surface.set_shader_parameter("occultation",transit)
	output.set_shader_parameter("eclipse",dim)

## 在远镜内保持 [param point] 的投影位于 [param height] 的相对画面高度，返回俯仰和水平角。
## 目镜位于正在上升的实物吊架，校准过程不改动天体世界坐标。
func _level(point: Vector3, height: float) -> Vector2:
	var direction := (point-far_camera.global_position).normalized() # 镜头到实际光源的向量。
	var tangent := tan(deg_to_rad(far_camera.fov)*.5) # 竖直半视场角的正切。
	return Vector2(asin(direction.y)-atan((1.-height*2.)*tangent),atan2(-direction.x,-direction.z))

## 实战的第三层镜头。只在实际进入噩梦时装入，原五座工艺层仍连续运行。
const Cathedral := preload("res://scripts/adventure/clock_tower/eternity/cathedral.gd")
## 月食状态与坠落行程，跟随当前关卡销毁。
var cathedral: Cathedral

## 只随噩梦首帧装配一次，续战及直达噩梦共用当前机台。
## [param when] 是实际进入噩梦的演出秒，续战时不会沿用预览的零点。
func nightfall(when := .0) -> void:
	nightmare = true
	if cathedral==null:
		cathedral = Cathedral.new(hall,far_camera,when)

## [param seconds] 驱动仪表，[param action] 驱动机匣。[param ascent] 可单独指定升程，选卡阶段暂留井底。
func sample(seconds: float, action: float, ascent: float = -1.) -> void:
	var travel := seconds if ascent<0. else ascent # 选卡和暂停不会空过楼层。
	var passage := Motion.station_time(Motion.climb(travel)) # 只有悬链卷动时景物才下沉。
	var t := fposmod(passage,120.) # 一次五层。
	var altitude := passage*2.5 + 2. # 相机与近景吊点共用同一条升程曲线。
	var heat := smoothstep(21.,29.,t)*(1.-smoothstep(42.,51.,t)) # 热工层反射随楼层衔接。
	var astral := smoothstep(46.,53.,t)*(1.-smoothstep(68.,75.,t)) # 背光行星。
	var dusk := smoothstep(68.,74.,t)*(1.-smoothstep(91.,99.,t)) # 铜钟外的暮色。
	var zenith := smoothstep(94.,103.,t)*(1.-smoothstep(115.,120.,t)) # 日光穿过主钟玻璃。
	var drift := .078 * sin(seconds*.176-.76) # 广角镜头缓慢跟随传动轴。
	hall.advance(seconds,altitude,travel)
	if battle:
		var sight := smoothstep(46.91,54.91,t)*(1.-smoothstep(70.,78.16,t)) # 与天球同高时由两侧星架校准远镜。
		var meridian := smoothstep(94.27,102.349,t)*(1.-smoothstep(115.99,120.,t)) # 同一架长焦镜对准主钟的轴。
		var angle := -.196+.043*sin(seconds*.239) # 穿过各层高窗的无载俯角。
		var x := lerpf(2.98*sin(seconds*.121),14.37,sight) # 在过中天的时刻，蓝星、日轮与目镜共线。
		var z := 9.617*meridian # 避开近处的发条和主钟框口。
		far_camera.position = Vector3(x,altitude,z)
		var target := Vector2(angle,drift) # 瞄准时只调整井筒视线，近景的棋盘投影完全不变。
		if sight>.0:
			target = target.lerp(_level(hall.planets[0].global_position,.259),sight)
		if meridian>.0:
			target = target.lerp(_level(hall.meridian.global_position,.282),meridian)
		far_camera.rotation = Vector3(target.x,target.y,0.)
		drift = target.y
		lens.transform = Deck.camera()
	else:
		drift = tour.travel(travel,altitude)
		# 观测盘拼成后远镜对准天球。近景继续沿轨道取景，两处食相能在同一画面中对读。
		var watch := fposmod(travel,120.) # 每一圈的子午线观测窗口。
		var aim := smoothstep(59.196,63.371,watch)*(1.-smoothstep(65.9,69.147,watch)) # 慢慢脱开从动瞄准。
		if aim>.0:
			var level := _level(hall.planets[0].global_position,.257) # 星体投影上方留出外冕的亮度余量。
			far_camera.rotation = far_camera.rotation.lerp(Vector3(level.x,level.y,.0),aim)
			drift = far_camera.rotation.y
	lift.advance(action,seconds)
	if cathedral!=null:
		cathedral.advance(seconds,altitude,lift,output)
	_contacts()
	if not directed:
		resonator.advance(action,lift.motion)
	illumination = Vector4(heat,dusk,zenith,0.)
	if cathedral!=null:
		var forecast := cathedral.weather # 原生二维角色也接受同一份夜色与月食环境光。
		heat = heat*.241+.25*forecast.y
		dusk = 1.-.438*forecast.y
		astral = .0
		zenith = .0
		illumination = Vector4(heat,dusk,zenith,.751+.187*forecast.z)
	_backlight(astral,zenith)
	for material: ShaderMaterial in [hall.surface,lift.surface,output,hall.air.powder]: # 同一次取样使用相同色调和时间。
		material.set_shader_parameter("heat",heat)
		material.set_shader_parameter("zenith",zenith)
		material.set_shader_parameter("beat",seconds)
		material.set_shader_parameter("astral",astral)
		material.set_shader_parameter("dusk",dusk)
	output.set_shader_parameter("drift",drift)
	output.set_shader_parameter("empty",empty)
	output.set_shader_parameter("unfold",0. if empty else lift.motion.spread*.298)
	highlights.set_shader_parameter("empty",empty)

## 先让金属接收点光，再把该入射点投影给镜头。侧转时光晕与反射不会留在屏幕固定位置。
func _contacts() -> void:
	var gear := lift.input_gear # 位置由两根连杆实际行程决定。
	var frame := lens.get_viewport().get_visible_rect().size # 卷扬机视口的像素范围。
	for i: int in range(2): # 左右两侧。
		var point := gear.contact[i] # 世界坐标和光强。
		var hit := lens.unproject_position(Vector3(point.x,point.y,point.z))/frame # 投影到合成画面。
		var key := &"drive_left" if i==0 else &"drive_right" # 两个材质同名的接触参数。
		lift.surface.set_shader_parameter(key,point)
		output.set_shader_parameter(key,Vector3(hit.x,hit.y,point.w))
	lift.surface.set_shader_parameter("signal_tint",gear.tint)
	output.set_shader_parameter("signal_tint",gear.tint)

## 观景按 [param delta] 的画面秒数自动巡航，战斗由原生入口同步主时钟。
func _process(delta: float) -> void:
	if battle or directed or hold:
		return
	elapsed = pulse.step(elapsed,delta)
	sample(elapsed,elapsed)

## 按当前 [member nightmare] 选择原曲，只装入当前要听的一首。
func _change_track() -> void:
	var name_hint := "nightmare" if nightmare else "normal" # 与阶段资源中的两条路径相同。
	music.stream = load("res://resources/adventure/audio/clock_tower_%s.ogg"%name_hint) as AudioStream
	pulse.follow(music)
	_seek()

## 跳层时同步移动播放器，音轨长度与升降周期互相独立。
func _seek() -> void:
	if music.stream != null:
		resonator.reset()
		music.play(fposmod(elapsed,music.stream.get_length()))
		music.stream_paused = hold

## [param event] 只在单独观景时接受跳层、暂停、换曲与手动取景。
func _unhandled_input(event: InputEvent) -> void:
	if battle or directed:
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		match event.keycode:
			KEY_SPACE:
				hold = not hold
				music.stream_paused = hold
				resonator.held = hold
			KEY_TAB:
				empty = not empty
			KEY_LEFT, KEY_RIGHT, KEY_HOME:
				elapsed = maxf(0.,elapsed+(-24. if event.keycode==KEY_LEFT else 24.))
				if event.keycode==KEY_HOME:
					elapsed = 0.
					tour.manual = false
				_seek()
			KEY_C:
				tour.manual = not tour.manual
				tour.angles = Vector2(Deck.PITCH,0.)
				tour.distance = Deck.DISTANCE
			KEY_N:
				nightmare = not nightmare
				_change_track()
			_: return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouse:
		tour.orbit(event)
	else:
		return
	if hold:
		sample(elapsed,elapsed)
