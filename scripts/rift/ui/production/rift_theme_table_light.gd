## 温室的实体照明台。正交相机兼容设计画布尺寸，选择区与实际相纸共用摆位。
extends TextureRect

## 由原木纹的局部高差提取的切线空间法线。
const GRAIN := "res://assets/rift/ui/theme_photos/table_grain.webp"
## 触区相纸的尺寸与枢轴。
const Photo := preload("res://scripts/rift/ui/production/rift_theme_photo.gd")
## 桌面设计像素转换为世界单位。
const UNIT := .01
## 圆锥垂直落在桌面，半径为设计像素。
const RADIUS := 487.0
## 灯珠到木面的距离，单位为世界长度。
const HEIGHT := 7.2
## 聚焦后仍保留室内散射光，让另一张照片可供比较。
const ROOM := .47
## 光锥外的工具及铭签保持的最低墨色亮度。
const INK_FLOOR := .57
## 渲染器已画过木面、相纸和阴影图集的组合，后续桌面复用同一套着色器。
static var _shader_warmed := false

## 只在前一张签契桌暖场时，这个低分辨率视口在首帧完成后自行释放。
var _warmup_only := false
## 摄影机与阴影图集均只属于当前桌面。
var _view: SubViewport
## 包含实际模型与光源的独立世界挂点。
var _world: Node3D
## 垂直追光，沿设计画布平移。
var _lamp: SpotLight3D
## 与原木纹同坐标的漫反射和法线材质。
var _wood: StandardMaterial3D
## 候选顺序与触区一致，相纸实体根节点保存平移、旋转与缩放。
var _prints: Array[Node3D]=[]
## 单独投下接触影的纸芯托板。
var _backs: Array[MeshInstance3D]=[]
## 透明印面以相同顺序对应各实体。
var _paper: Array[StandardMaterial3D]=[]
## 对应托板的侧边金属材质。
var _rims: Array[StandardMaterial3D]=[]
## 追光中心，单位为桌面设计像素。
var center := Vector2(960,553)
## 环境窗光到圆锥追光的混合量，范围 0 至 1。
var focus: float=0.0
## 随地图纸边轻微改变的暖光色。
var hue := Color("fff0d9")

## 图形模式中只在第一次需要这组冷材质时安排暖场。
static func needs_shader_warmup() -> bool:
	return not _shader_warmed and DisplayServer.get_name()!="headless"

## [param grain_color] 前一桌的原木纹，[param proof] 已在场的试炼纸背。
## 在前一桌入场时编译相同的灯光、投影和材质变体，仅绘制一次。
func warm_shaders(grain_color: Texture2D,proof: Texture2D) -> void:
	setup(grain_color)
	_warmup_only=true
	_view.size=Vector2i(320,180)
	_view.positional_shadow_atlas_size=512
	add_photo(proof,Color.WHITE)
	_prints[0].position.z=.22
	_lamp.position=_position(center,HEIGHT)
	_lamp.light_energy=.06
	_redraw()

## [param grain_color] 桌面原绘，使用同一 UV 的木纹法线。
func setup(grain_color: Texture2D) -> void:
	size=RiftRouteConfig.DESIGN
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	hide()
	_view=SubViewport.new()
	_view.own_world_3d=true
	_view.size=Vector2i(1066,600)
	_view.positional_shadow_atlas_size=1024
	_view.positional_shadow_atlas_quad_0=Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
	for quadrant: int in range(1,4): # 一盏灯独用一块阴影图。
		_view.set_positional_shadow_atlas_quadrant_subdiv(quadrant,Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_DISABLED)
	_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(_view)
	texture=_view.get_texture()
	_world=Node3D.new()
	_view.add_child(_world)
	var camera := Camera3D.new() # 从灯上方看木面，XY 与温室平面一一对应。
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=size.y*UNIT
	camera.position.z=15.0
	camera.far=25.0
	_world.add_child(camera)
	camera.make_current()
	var room := WorldEnvironment.new() # 预绘环境光保留于原绘的基础曝光。
	room.environment=Environment.new()
	room.environment.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
	room.environment.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	_world.add_child(room)
	_wood=_surface(grain_color,Color.WHITE,.58)
	_wood.normal_enabled=true
	_wood.normal_texture=load(GRAIN) as Texture2D
	_wood.normal_scale=.71
	var panel: MeshInstance3D=_quad(_world,size*UNIT,_wood) # 木面在 z=0 接收三维光和相纸阴影。
	panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lamp=SpotLight3D.new()
	_lamp.spot_angle=rad_to_deg(atan(RADIUS*UNIT/HEIGHT))
	_lamp.spot_range=15.0
	_lamp.spot_attenuation=.22
	_lamp.spot_angle_attenuation=1.14
	_lamp.light_specular=.48
	_lamp.shadow_enabled=true
	_lamp.shadow_bias=.045
	_lamp.shadow_normal_bias=.68
	_lamp.shadow_blur=1.45
	_world.add_child(_lamp)

## [param art] 实体相片的印刷层，[param ink] 相框侧壁的金属色。
func add_photo(art: Texture2D,ink: Color) -> void:
	var body := Node3D.new() # 正面、厚纸芯和窄铜边围绕同一个旋转枢轴。
	_world.add_child(body)
	_prints.append(body)
	var print_material: StandardMaterial3D=_surface(art,Color.WHITE,.76) # 哑面颜料保留原画细节。
	print_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_paper.append(print_material)
	_quad(body,Photo.PRINT_SIZE*UNIT,print_material).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var alloy: StandardMaterial3D=_surface(null,ink.darkened(.62),.34) # 仅窄侧边反出灯色。
	alloy.metallic=.32
	_rims.append(alloy)
	var extent := Vector3(Photo.PRINT_SIZE.x*UNIT,Photo.PRINT_SIZE.y*UNIT,.076) # 薄纸芯在落桌时也与木面留接触边。
	_backs.append(RiftPhysicalMesh.block(body,Vector3(0,0,-.053),extent,alloy))

## [param scale_factor] 真实窗体与画幅比例。实体上限 1440×810，文字和触区仍用原窗口精度。
func fit(scale_factor: float) -> void:
	var rows: int=clampi(roundi(120.0*scale_factor*.89),30,90) # 保留 16:9 投影并降低移动光源时的填充开销。
	_view.size=Vector2i(16,9)*rows

## [param photos] 当前相纸姿态，[param amount] 环境窗光到聚光的焦度，[param prewarm] 隐藏视口预备所有表面。
func render(photos: Array[Photo],amount: float,prewarm: bool=false) -> void:
	focus=amount
	var exposure: float=lerpf(1.0,ROOM,focus) # 灯外由各自材质的基础曝光决定。
	_wood.emission_energy_multiplier=exposure
	_lamp.position=_position(center,HEIGHT)
	_lamp.light_color=hue
	_lamp.light_energy=(.002 if prewarm else focus)*1.92
	for index: int in photos.size(): # 命中区、阴影投射件、相纸的真实面积共用坐标。
		var photo: Photo=photos[index] # 姿态控制器同时驱动纸和名签。
		var at: Vector2=photo.position+photo.pivot_offset # 设计坐标等于正交相机的平面投影。
		var body: Node3D=_prints[index] # 侧边随拿起和放下而显露。
		var depth: float=.093+.126*photo.lift # 悬停只移灯，拿起实物时影子才离开纸边。
		body.position=_position(at,depth)
		body.rotation.z=-photo.rotation
		body.scale=Vector3(photo.scale.x,photo.scale.y,1)
		var alpha: float=1.0 if prewarm else photo.modulate.a # 出场纸片保留视觉原有的渐隐。
		body.visible=alpha>.002
		_backs[index].visible=alpha>.79
		_paper[index].albedo_color.a=alpha
		_paper[index].emission_energy_multiplier=exposure
		_rims[index].emission_energy_multiplier=exposure
	_redraw()

## 标记当前视口仅重画一次，多个同帧调用共用同一个回收信号。
func _redraw() -> void:
	_view.render_target_update_mode=SubViewport.UPDATE_ONCE
	if not RenderingServer.frame_post_draw.is_connected(_park):
		RenderingServer.frame_post_draw.connect(_park,CONNECT_ONE_SHOT)

## 在真实帧提交后交回视口，静态灯光保留最后一幅图，暖场视口直接撤下。
func _park() -> void:
	_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	_shader_warmed=true
	if _warmup_only: queue_free()

## [param at] 铭签等二维界面的设计坐标。文字亮度跟随灯区，输入层不参与投影。
func ink_at(at: Vector2) -> Color:
	var gain: float=lerpf(1.0,INK_FLOOR,focus*(1.0-_reach(at))) # 只调整各标签的墨色。
	return Color(gain,gain,gain)

## [param at] 照片或标记在平面上的位置。
func _reach(at: Vector2) -> float:
	return 1.0-smoothstep(RADIUS*.53,RADIUS,at.distance_to(center))

## [param at] 设计画布坐标，[param depth] 离桌高度，以世界单位计。
func _position(at: Vector2,depth: float) -> Vector3:
	var centered: Vector2=(at-size*.5)*UNIT # 相机中心对应画幅中心。
	return Vector3(centered.x,-centered.y,depth)

## [param map] 漫反射图，[param shade] 本色，[param roughness] 微表面粗糙度。
func _surface(map: Texture2D,shade: Color,roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new() # 环境底色与真实漫反射、镜面反射叠加。
	material.albedo_color=shade
	material.albedo_texture=map
	material.roughness=roughness
	material.emission_enabled=true
	material.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
	material.emission=shade
	material.emission_texture=map
	return material

## [param parent] 世界挂点，[param extent] 世界尺寸，[param material] 有光照的正面。
func _quad(parent: Node3D,extent: Vector2,material: Material) -> MeshInstance3D:
	var mesh := QuadMesh.new() # UV 延续原图方向，相机从 +Z 看正面。
	mesh.size=extent
	return RiftPhysicalMesh.mount(parent,mesh,Vector3.ZERO,[material])
