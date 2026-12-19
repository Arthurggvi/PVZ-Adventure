## 不日城0.3：统一模型烘焙、多通道灯光与连续街区；保留原生战斗和棋盘坐标。
## 楼体身份、灯具和屏幕均挂在相同街区上；新闻节目时钟不会改变公路行程。
extends Node2D

## 本关独立资产目录，只在进入本关时加载。
const ART_ROOT: String = "res://assets/adventure/midnight_city/v3/"
## 多屏幕共用的单次背缓冲组件。
const BROADCAST_SCRIPT: String = "res://scripts/adventure/midnight_city/midnight_city_broadcast.gd"
## 各模型共用的基础色、相机法线和材质遮罩着色器。
const MODEL_SHADER: String = "res://shaders/adventure/midnight_city/architecture_material.gdshader"
## 独立道路材质，不包含建筑、地面镜像或静态灯光。
const ROAD_SHADER: String = "res://shaders/adventure/midnight_city/road_surface_v3.gdshader"
## 只采样发光通道的粗糙路面反射。
const REFLECTION_SHADER: String = "res://shaders/adventure/midnight_city/emission_reflection.gdshader"
## 局部Gaussian体积光，避免用叠加三角形形成硬斜切边。
const SEARCHLIGHT_SHADER: String = "res://shaders/adventure/midnight_city/soft_searchlight.gdshader"
## 现有规则棋盘保持位置和交互尺度。
const DECK: Rect2 = Rect2(230.0, 336.0, 720.0, 360.0)
## 车台地面中心；甲板在模型中离地1.9245米，投影上升80像素。
const PLATFORM_GROUND: Vector2 = Vector2(590.0, 596.0)
## 固定0.75相机下的可见世界宽。
const VIEW_WIDTH: float = 1421.333333
## 街道公共路沿；平台地面后缘416，完整留在公路内。
const CURB_Y: float = 390.0
## 临街层像素密度，相对48px/m的平台做长焦分层缩放。
const STREET_PPM: float = 18.0
## 同一建筑、屏幕、灯和倒影共享的横向运动系数。
const STREET_SPEED: float = STREET_PPM / 48.0
## 道路近端使用当前画面下沿；四边形额外延长的部分只用于屏外覆盖。
const ROAD_NEAR_Y: float = 800.0
## 同一地面单应在车台附近的投影比例。
const ROAD_NEAR_PROJECTION: float = 1.0
## 统一30度摄影机的地面纵深压缩率，供材质与原生回退共用。
const ROAD_GROUND_SCALE: float = 0.5
## 48世界像素每米下的三米车道宽度，不能按画面Y等分。
const ROAD_LANE_WIDTH: float = 144.0
## 六条车道仅绘制五条内部分隔线。
const ROAD_LANE_COUNT: int = 6
## 未投影地面中的虚线周期。
const ROAD_DASH_PERIOD: float = 240.0
## 同一周期中的虚线全长。
const ROAD_DASH_LENGTH: float = 92.0
## 未投影地面中的分隔线全宽。
const ROAD_LINE_WIDTH: float = 3.2
## 材质与FX OFF原生线段共用的低对比路标色。
const ROAD_LANE_COLOR: Color = Color(0.54, 0.59, 0.62, 0.50)
## 关闭自定义道路材质后的原生灰色填充。
const ROAD_FALLBACK_COLOR: Color = Color(0.075, 0.09, 0.105)
## 兼容模式只保留基础图；与原远景调色相乘，恢复时精确归还原值。
const MODEL_FALLBACK_TINT: Color = Color(0.55, 0.62, 0.73, 1.0)
## 探照灯冷白色，只用于局部照明。
const SEARCHLIGHT: Color = Color(0.83, 0.91, 1.0)
## 体积光末端的横向Gaussian标准差，独立于地面椭圆落光。
const SEARCHLIGHT_END_SIGMA: float = 38.0

## 公路前进速度，单位是车台所在平面上的世界像素每秒。
@export_range(80.0, 640.0, 1.0) var travel_speed: float = 420.0
## 单独控制局部灯强度，不把全屏色彩推至过饱和。
@export_range(0.2, 1.8, 0.05) var light_intensity: float = 1.05
## 仓外美术预览入口；正式场景保持false，所有战斗由原系统处理。
@export var art_preview_mode: bool = false

## 所有分通道资产的元数据，由真实模型自动生成。
var _assets: Dictionary = {}
## 已加载的纹理缓存，生命周期仅限当前场景。
var _textures: Dictionary = {}
## 固定数量的街区实例，屏外回卷不替换可见建筑身份。
var _instances: Array[Dictionary] = []
## 本场所有使用分通道模型的材质实例。
var _model_materials: Array[ShaderMaterial] = []
## 与材质一同登记的全部模型节点，FX OFF时逐个解绑自定义shader。
var _model_sprites: Array[Sprite2D] = []
## 兼容模式首次进入时保存的原材质，按节点实例编号索引。
var _fallback_materials: Dictionary = {}
## 兼容模式首次进入时保存的原调色，避免多次切换累计变暗。
var _fallback_modulates: Dictionary = {}
## 当前可见的内屏世界矩形，与楼体同速移动。
var _screens: Array[Rect2] = []
## 当前可见的真实灯位，供局部柔光和主体受光使用。
var _lights: Array[Dictionary] = []
## 节目时间只决定新闻与直升机的阶段。
var _showtime: float = 0.0
## 持续累计的公路行程，波次与Boss不会重设。
var _distance: float = 0.0
## 从行程取得的纯表现时间，用于旋翼和悬挂。
var _motion_time: float = 0.0
## 当前战斗根节点，预览工程里可为空。
var _battle: Variant
## 当前白爵士的弱引用，环境不延长其生命周期。
var _duke: WeakRef
## 真实角色弱引用，保持现有受伤和冻结着色组合。
var _actors: Array[WeakRef] = []
## 防止重复登记的实例编号。
var _actor_ids: Dictionary = {}
## 主体受光每0.1秒更新一次。
var _light_tick: float = 0.0
## 是否已绑定正式棋盘与波次事件。
var _bound: bool = false
## 全局关闭可选渲染设置，立刻回退基础材质和几何。
var _reduced: bool = false
## 正式第8波开始新闻追拍。
var _news_started: bool = false
## 仅供仓外导演定位节目，不能改公路行程。
var _preview_directed: bool = false
## 新闻组件保持单背缓冲而非每屏一个Viewport。
var _broadcast: Variant
## 道路矩形与独立材质。
var _road: Polygon2D
## 道路使用的实际ShaderMaterial。
var _road_material: ShaderMaterial
## 从模型发光层投出的所有反射节点。
var _reflections: Array[Sprite2D] = []
## 当前车台与Boss座驾，保持原生角色脚点。
var _platform: Sprite2D
## 白爵士车只在真实Boss存在时显示。
var _boss_car: Sprite2D
## 用于原生剧情追击的新闻直升机模型。
var _heli_sprite: Sprite2D
## 只覆盖灯头到落点的局部四边形，FX OFF时隐藏并解绑材质。
var _searchlight_volume: Polygon2D
## 体积光材质随本场释放；暂停时只更新开关，不推进光轴。
var _searchlight_material: ShaderMaterial
## 直升机连续追踪位置。
var _helicopter: Vector2 = Vector2(1660.0, 352.0)
## 探照灯照射目标，连续插值避免瞬移。
var _spot_target: Vector2 = Vector2(700.0, 510.0)
## 所有局部光共用一张柔光纹理。
var _glow: GradientTexture2D
## 只覆盖远景的空气层。
var _haze: GradientTexture2D
## 有界绘制代理列表，退出场景时解除反向引用。
var _passes: Array[CityPass] = []
## 主街所有资产的循环总长度。
var _street_period: float = 1.0
## 极近檐角和雨线的持有者；新闻机留在战斗实体之后。
var _foreground: CanvasLayer
## 模型共用已加载着色器，避免每栋楼重复加载。
var _shared_model_shader: Shader
## 反射共用着色器，材质只保存同一世界坐标与运动时间。
var _shared_reflection_shader: Shader

## 每个绘制代理只负责一种空间职责。
class CityPass extends Node2D:
	## 当前环境拥有者，退场时清空。
	var city: Variant
	## 0天空远雾、1路缘、2接触影、3新闻追光、4雨、5街区灯晕、6旋翼。
	var kind: int = 0
	## 请求拥有者绘制当前固定职责。
	func _draw() -> void:
		if not is_instance_valid(city):
			return
		match kind:
			0: city.draw_atmosphere(self)
			1: city.draw_curb(self)
			2: city.draw_contacts(self)
			3: city.draw_city_light(self)
			4: city.draw_foreground_detail(self)
			5: city.draw_street_light(self)
			6: city.draw_helicopter_rotor(self)

## 创建本关表现节点；不改变启动、存档、玩法或场景路由。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_to_group(&"midnight_city_environment")
	var manifest_script: Script = load(ART_ROOT + "asset_manifest.gd") as Script # 模型构建器导出的常量脚本。
	if manifest_script == null:
		push_error("不日城模型清单未能加载。")
		set_process(false)
		return
	var manifest_data: Dictionary = manifest_script.get_script_constant_map().get("DATA", {}) # 使用内建Script门面，不依赖正式工程的全局类缓存。
	_assets = manifest_data.get("assets", {})
	if _assets.is_empty():
		push_error("不日城模型清单没有可用资产。")
		set_process(false)
		return
	_shared_model_shader = load(MODEL_SHADER) as Shader
	_shared_reflection_shader = load(REFLECTION_SHADER) as Shader
	_build_gradients()
	_build_layers()
	if not art_preview_mode:
		_battle = get_parent().get_parent()
	var global_node: Variant = get_node_or_null("/root/Global") # 从现有全局门面读取可选渲染设置。
	if global_node != null and is_instance_valid(global_node.config_service):
		_reduced = global_node.config_service.optional_rendering_disabled
		global_node.config_service.optional_rendering_changed.connect(_on_rendering_changed)
	_on_rendering_changed(_reduced)
	_update_presentation(0.0)

## 创建通用径向软光和远景雾，不在基础贴图里烘焙光晕。
func _build_gradients() -> void:
	var ramp: Gradient = Gradient.new() # 中心亮度集中，边缘很快衰减。
	ramp.offsets = PackedFloat32Array([0.0, 0.10, 0.28, 0.62, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.75), Color(1,1,1,0.21), Color(1,1,1,0.025), Color(1,1,1,0)])
	_glow = GradientTexture2D.new()
	_glow.width = 128
	_glow.height = 128
	_glow.gradient = ramp
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	var haze_ramp: Gradient = Gradient.new() # 远城基底融入街区，近楼不覆盖同样浓度。
	haze_ramp.colors = PackedColorArray([Color(0.09,0.14,0.21,0), Color(0.09,0.14,0.21,0.65)])
	_haze = GradientTexture2D.new()
	_haze.width = 8
	_haze.height = 128
	_haze.gradient = haze_ramp
	_haze.fill_from = Vector2(0,0)
	_haze.fill_to = Vector2(0,1)

## [param owner]为层所有者，[param kind]为职责，[param depth]为本层排序。
func _add_pass(owner: Node, kind: int, depth: int) -> CityPass:
	var pass_node: CityPass = CityPass.new() # 固定数量的纯绘制代理。
	pass_node.city = self
	pass_node.kind = kind
	pass_node.z_index = depth
	owner.add_child(pass_node)
	_passes.append(pass_node)
	return pass_node

## [param asset_id]为模型编号，[param channel]为base/normal/mask/emission/lighting/fallback。
func _texture(asset_id: String, channel: String) -> Texture2D:
	var key: String = asset_id + "/" + channel # 场景局部缓存键。
	if not _textures.has(key):
		_textures[key] = load(ART_ROOT + key + ".png") as Texture2D
	return _textures[key] as Texture2D

## [param asset_id]为模型，[param ppm]为层的每米像素，[param owner]为父层，[param depth]为排序。
## 返回以模型地面原点为中心的Sprite；保留统一投影和等比缩放。
func _model(asset_id: String, ppm: float, owner: Node, depth: int) -> Sprite2D:
	var entry: Dictionary = _assets[asset_id] # 相同相机产生的尺寸与像素锚点。
	var sprite: Sprite2D = Sprite2D.new() # 每个循环实例复用同一组Texture资源。
	sprite.name = asset_id
	sprite.set_meta("asset_id", asset_id) # 兼容回退仍按相同模型身份选择贴图。
	sprite.texture = _texture(asset_id, "base")
	sprite.centered = false
	sprite.offset = -Vector2(entry["anchor_px"][0], entry["anchor_px"][1])
	sprite.scale = Vector2.ONE * ppm / float(entry["ppm"])
	sprite.z_index = depth
	var surface: ShaderMaterial = ShaderMaterial.new() # 每实例仅保存灯光参数。
	surface.shader = _shared_model_shader
	surface.set_shader_parameter("base_texture", sprite.texture)
	surface.set_shader_parameter("normal_texture", _texture(asset_id, "normal"))
	surface.set_shader_parameter("material_mask", _texture(asset_id, "mask"))
	var lighting_path: String = ART_ROOT + asset_id + "/lighting.png" # 新通道可选，未烘焙的资产使用shader默认黑。
	if ResourceLoader.exists(lighting_path):
		surface.set_shader_parameter("lighting_texture", _texture(asset_id, "lighting"))
	if asset_id in ["player_platform","tractor","boss_car","sedan","taxi","news_helicopter"]:
		surface.set_shader_parameter("emission_color_texture", _texture(asset_id, "emission"))
		surface.set_shader_parameter("use_emission_color_texture", true)
	if asset_id == "near_eave":
		surface.set_shader_parameter("shutter_world_pixels", 4.0)
	surface.set_shader_parameter("environment_tint", Color(0.47, 0.56, 0.68, 1.0))
	surface.set_shader_parameter("warm_emission_color",Color(1.0,0.80,0.59))
	surface.set_shader_parameter("cool_emission_color",Color(0.59,0.76,0.94))
	surface.set_shader_parameter("emission_strength",1.05)
	if asset_id == "landmark":
		surface.set_shader_parameter("cool_emission_color",Color(0.75,0.48,1.0))
		surface.set_shader_parameter("emission_strength",1.70)
	sprite.material = surface
	_model_materials.append(surface)
	_model_sprites.append(sprite)
	owner.add_child(sprite)
	return sprite

## [param asset_id]为模型，[param ppm]为每米像素；仅反射独立发光层，不读取基础贴图。
func _reflection(asset_id: String, ppm: float) -> Sprite2D:
	var entry: Dictionary = _assets[asset_id] # 对齐实体的原始地面pivot。
	var sprite: Sprite2D = Sprite2D.new() # 倒影保留与楼体完全相同的宽度和地面原点。
	sprite.texture = _texture(asset_id, "emission")
	sprite.centered = false
	sprite.offset = -Vector2(entry["anchor_px"][0], entry["anchor_px"][1])
	sprite.scale = Vector2(ppm / float(entry["ppm"]), -ppm / float(entry["ppm"]))
	sprite.z_index = -22
	var surface: ShaderMaterial = ShaderMaterial.new() # 扰动只影响倒影，不改变灯源所属街区。
	surface.shader = _shared_reflection_shader
	surface.set_shader_parameter("reflection_axis_y", CURB_Y)
	surface.set_shader_parameter("wetness_texture", load(ART_ROOT + "materials/wetness.png"))
	sprite.material = surface
	add_child(sprite)
	_reflections.append(sprite)
	return sprite

## 建立有限场景池；与原生角色共同使用同一主相机，不建立第二套战斗世界。
func _build_layers() -> void:
	_add_pass(self, 0, -40)
	# 两层远城的职责是尺度与空气透视，纹理密度和运动均低于临街主楼。
	for layer_index: int in range(2):
		for slot: int in range(5):
			var asset_id: String = "far_city_a" if posmod(slot + layer_index, 2) == 0 else "far_city_b" # 固定身份的远城组。
			var ppm: float = 4.2 if layer_index == 0 else 6.0 # 同层所有建筑使用统一密度。
			var sprite: Sprite2D = _model(asset_id, ppm, self, -36 + layer_index) # 远城组整体由模型烘焙。
			sprite.modulate = Color(0.53,0.64,0.78,0.62 if layer_index == 0 else 0.82)
			_instances.append({"sprite":sprite, "asset":asset_id, "origin":float(slot)*430.0,
				"period":2150.0, "speed":0.055 if layer_index == 0 else 0.11, "y":350.0,
				"ppm":ppm, "role":"far"})
	var tower: Sprite2D = _model("landmark", 6.3, self, -33) # 地标周期长，落在楼群间隙时才完整露出。
	tower.modulate = Color(0.66,0.73,0.86,0.90)
	_instances.append({"sprite":tower, "asset":"landmark", "origin":1110.0,
		"period":3900.0, "speed":0.15, "y":356.0, "ppm":6.3, "role":"landmark"})
	_road = Polygon2D.new()
	_road.name = "IndependentAsphaltRoad"
	_road.z_index = -28
	_road.polygon = PackedVector2Array([Vector2(-100,CURB_Y),Vector2(VIEW_WIDTH+100,CURB_Y),Vector2(VIEW_WIDTH+100,ROAD_NEAR_Y+100.0),Vector2(-100,ROAD_NEAR_Y+100.0)])
	_road.color = Color.WHITE
	_road_material = ShaderMaterial.new()
	_road_material.shader = load(ROAD_SHADER) as Shader
	_road_material.set_shader_parameter("road_origin", Vector2(0.0,CURB_Y))
	_road_material.set_shader_parameter("road_world_height", ROAD_NEAR_Y-CURB_Y)
	_road_material.set_shader_parameter("road_center_x", VIEW_WIDTH*0.5)
	_road_material.set_shader_parameter("wetness_texture", load(ART_ROOT + "materials/wetness.png"))
	_road_material.set_shader_parameter("asphalt_texture", load(ART_ROOT + "materials/asphalt.png"))
	_road_material.set_shader_parameter("far_projection", STREET_SPEED)
	_road_material.set_shader_parameter("near_projection", ROAD_NEAR_PROJECTION)
	_road_material.set_shader_parameter("ground_vertical_scale", ROAD_GROUND_SCALE)
	_road_material.set_shader_parameter("lane_width", ROAD_LANE_WIDTH)
	_road_material.set_shader_parameter("lane_count", ROAD_LANE_COUNT)
	_road_material.set_shader_parameter("lane_line_width", ROAD_LINE_WIDTH)
	_road_material.set_shader_parameter("dash_period", ROAD_DASH_PERIOD)
	_road_material.set_shader_parameter("dash_length", ROAD_DASH_LENGTH)
	_road_material.set_shader_parameter("lane_color", ROAD_LANE_COLOR)
	_road_material.set_shader_parameter("wetness_strength", 0.52)
	_road_material.set_shader_parameter("local_band_strength", 0.18)
	_road_material.set_shader_parameter("reflection_axis_y", CURB_Y)
	_road.material = _road_material
	add_child(_road)
	_add_pass(self, 1, -19)
	var sequence: Array[String] = ["glass", "hotel", "commercial", "hotel_annex", "glass_step", "commercial_arcade"] # 固定街区序列，不按帧随机抽楼。
	var cursor: float = -470.0 # 首帧酒店和屏幕位于可读区域。
	var start: int = _instances.size() # 此后记录的连续主街起始索引。
	for asset_id: String in sequence:
		var entry: Dictionary = _assets[asset_id] # 模型实体包围盒决定连续铺装距离。
		var width: float = (float(entry["world_bounds_m"][1][0])-float(entry["world_bounds_m"][0][0]))*STREET_PPM # 非透明画布宽度。
		var sprite: Sprite2D = _model(asset_id, STREET_PPM, self, -18) # 近侧主立面有完整法线与材质细节。
		var reflection: Sprite2D = _reflection(asset_id, STREET_PPM) # 它的position每帧直接复制楼体pivot。
		_instances.append({"sprite":sprite, "reflection":reflection, "asset":asset_id,
			"origin":cursor+width*0.5, "period":1.0, "speed":STREET_SPEED,
			"y":CURB_Y, "ppm":STREET_PPM, "role":"street"})
		cursor += width + 28.0 # 联排主楼共享紧凑沿街界面，避免大块黑缝将楼体割成孤立卡片。
	_street_period = cursor + 470.0
	for index: int in range(start, _instances.size()):
		_instances[index]["period"] = _street_period
	for slot: int in range(6):
		var lamp: Sprite2D = _model("streetlamp", STREET_PPM, self, -16) # 与同一临街平面绑定的灯杆。
		_instances.append({"sprite":lamp,"asset":"streetlamp","origin":float(slot)*_street_period/6.0+40.0,
			"period":_street_period,"speed":STREET_SPEED,"y":CURB_Y+5.0,"ppm":STREET_PPM,"role":"lamp"})
	_add_pass(self, 2, -8)
	for traffic_index: int in range(2):
		var car_id: String = "sedan" if traffic_index == 0 else "taxi" # 同向交通只占远侧路面。
		var car: Sprite2D = _model(car_id, 27.0, self, -6) # 等比车辆，不随路面纹理滑动。
		_instances.append({"sprite":car,"asset":car_id,"origin":float(traffic_index)*1700.0+1240.0,
			"period":3600.0,"speed":0.16+float(traffic_index)*0.045,"y":449.0,"ppm":27.0,"role":"traffic"})
	_platform = _model("player_platform", 48.0, self, 0)
	_platform.position = PLATFORM_GROUND
	var tractor: Sprite2D = _model("tractor", 48.0, self, 1) # 共享米制原点，真实铰接到车台左前侧。
	tractor.position = PLATFORM_GROUND
	_boss_car = _model("boss_car", 48.0, self, 2)
	_boss_car.visible = false
	var light_layer: CanvasLayer = CanvasLayer.new() # 主体上方局部追光，低于HUD。
	light_layer.name = "MidnightLocalLight"
	light_layer.layer = 2
	light_layer.follow_viewport_enabled = true
	add_child(light_layer)
	_searchlight_volume = Polygon2D.new()
	_searchlight_volume.name = "SoftNewsSearchlight"
	_searchlight_volume.z_index = -1
	_searchlight_volume.color = Color.WHITE
	_searchlight_volume.visible = false
	_searchlight_material = ShaderMaterial.new()
	_searchlight_material.shader = load(SEARCHLIGHT_SHADER) as Shader
	_searchlight_material.set_shader_parameter("light_color", SEARCHLIGHT)
	_searchlight_material.set_shader_parameter("target_sigma", SEARCHLIGHT_END_SIGMA)
	light_layer.add_child(_searchlight_volume)
	var additive: CanvasItemMaterial = CanvasItemMaterial.new() # 加法混合只用于软灯晕。
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_add_pass(self, 5, -14).material = additive # 街灯属于临街平面，必须被近处种植台和车辆遮住。
	_add_pass(light_layer, 3, 0).material = additive
	_foreground = CanvasLayer.new()
	_foreground.name = "MidnightRainAndNearEaves"
	_foreground.layer = 7
	_foreground.follow_viewport_enabled = true
	add_child(_foreground)
	_heli_sprite = _model("news_helicopter", 24.0, self, 3) # 右侧远车道上空，机身始终在原生僵尸和植物之后。
	_heli_sprite.visible = false
	_add_pass(self, 6, 4) # 主旋翼与机身同属背景实体层，不能压住第一排来敌。
	# 最近层只用从下沿擦过的檐角；主立面仍承担画面最多的建筑细节和照明。
	for slot: int in range(2):
		var eave: Sprite2D = _model("near_eave", 43.0, _foreground, 2) # 局部结构始终不进入种植点击区。
		_instances.append({"sprite":eave,"asset":"near_eave","origin":float(slot)*2500.0+1700.0,
			"period":5000.0,"speed":1.15,"y":867.0,"ppm":43.0,"role":"near"})
	_add_pass(_foreground, 4, 3)
	var broadcast_script: Script = load(BROADCAST_SCRIPT) as Script # 复用已验证的单背缓冲实现。
	_broadcast = broadcast_script.new()
	_broadcast.name = "MidnightBroadcast"
	add_child(_broadcast)
	_broadcast.set_baked_advertisement(false)
	_broadcast.set_capture_rect(DECK.grow(18.0))

## [param disabled]为FX OFF；解绑模型和道路材质，保留基础实体、静态广告和同投影车道。
## 再次开启时恢复原材质及原调色；暂停状态下也立即刷新灯光参数与绘制。
func _on_rendering_changed(disabled: bool) -> void:
	_reduced = disabled
	if is_instance_valid(_road):
		_road.material = null if disabled else _road_material
		_road.color = ROAD_FALLBACK_COLOR if disabled else Color.WHITE
	if disabled and is_instance_valid(_searchlight_volume):
		_searchlight_volume.visible = false
		_searchlight_volume.material = null
	for sprite: Sprite2D in _model_sprites: # 包括远城、街楼、所有车辆、直升机和近景模型。
		if not is_instance_valid(sprite):
			continue
		var identity: int = sprite.get_instance_id() # 保存当前实例的原材质和各层自有调色。
		if disabled:
			if not _fallback_materials.has(identity):
				_fallback_materials[identity] = sprite.material
				_fallback_modulates[identity] = sprite.modulate
			var original_tint: Color = _fallback_modulates[identity] # 重复收到关闭信号也不二次压暗。
			sprite.material = null
			sprite.texture = _texture(String(sprite.get_meta("asset_id")), "fallback")
			sprite.modulate = original_tint
		elif _fallback_materials.has(identity):
			sprite.texture = _texture(String(sprite.get_meta("asset_id")), "base")
			sprite.material = _fallback_materials[identity]
			sprite.modulate = _fallback_modulates[identity]
			_fallback_materials.erase(identity)
			_fallback_modulates.erase(identity)
	for sprite: Sprite2D in _reflections:
		sprite.visible = not disabled
	if is_instance_valid(_broadcast):
		_broadcast.set_reduced(disabled)
	if is_instance_valid(_road_material) and is_instance_valid(_heli_sprite):
		_update_light_parameters()
	for pass_node: CityPass in _passes:
		pass_node.queue_redraw()
	_update_actor_light()

## [param seconds]仅调整新闻节目定位，不重置行程或楼体身份。
func set_preview_time(seconds: float) -> void:
	_preview_directed = true
	_showtime = maxf(0.0,seconds)
	_update_presentation(0.0)

## [param distance]只允许在独立静帧或影片开拍前设置。
func set_preview_distance(distance: float) -> void:
	_distance = maxf(0.0,distance)
	_update_presentation(0.0)

## 返回节目时间，供既有仓外导演记录截图阶段。
func get_showtime() -> float:
	return _showtime

## 是否已通过自然波次或明确导演进入新闻节目。
func _news_active() -> bool:
	return _news_started or _preview_directed

## [param delta]去除战斗倍速后推进表现，暂停仍归现有场景树处理。
func _process(delta: float) -> void:
	var seconds: float = minf(delta / maxf(Engine.time_scale,0.001),0.1) # 恢复窗口时不跳过整条街。
	if _preview_directed or art_preview_mode or (is_instance_valid(_battle) and is_instance_valid(_battle.zombie_manager) and _battle.zombie_manager.is_game_running()):
		_showtime += seconds
	_distance += travel_speed * seconds
	if not _bound and not art_preview_mode:
		_bind_battle()
	_update_presentation(seconds)
	_light_tick += seconds
	if _light_tick >= 0.10:
		_light_tick = 0.0
		_update_actor_light()

## [param instance]为固定街区实例；返回相应模型点在世界中的位置。
func _attachment(instance: Dictionary, point: Array) -> Vector2:
	var scale_factor: float = float(instance["ppm"]) / float(_assets[instance["asset"]]["ppm"]) # 统一等比缩放。
	var anchor: Array = _assets[instance["asset"]]["anchor_px"] # 模型原点在烘焙图中的位置。
	return instance["sprite"].position + (Vector2(point[0],point[1])-Vector2(anchor[0],anchor[1]))*scale_factor

## [param seconds]用于平滑追光；所有城市节点仍只由同一实际行程定位。
func _update_presentation(seconds: float) -> void:
	_motion_time = _distance / maxf(travel_speed,1.0)
	_screens.clear()
	_lights.clear()
	for instance: Dictionary in _instances:
		var sprite: Sprite2D = instance["sprite"] # 已分配的固定Sprite，运动时不新建或换图。
		var entry: Dictionary = _assets[instance["asset"]] # 实际烘焙边界含全部透明余量。
		var left_extent: float = -float(entry["anchor_px"][0])*sprite.scale.x # 相对pivot的左侧边界。
		var right_extent: float = (float(entry["image_size"][0])-float(entry["anchor_px"][0]))*sprite.scale.x # 非对称建筑也不能按半宽猜测。
		var margin: float = right_extent+80.0 # 回卷后整栋留在左视野外80px。
		var x: float = fposmod(float(instance["origin"])+_distance*float(instance["speed"])+margin,float(instance["period"]))-margin
		sprite.position = Vector2(x,float(instance["y"]))
		var onscreen: bool = x+right_extent > -40.0 and x+left_extent < VIEW_WIDTH+40.0 # 只剔除实际完整离屏的模型。
		sprite.visible = onscreen
		if instance.has("reflection"):
			var reflection: Sprite2D = instance["reflection"] # 倒影绝不使用独立速度或相位。
			reflection.position = sprite.position
			reflection.visible = onscreen and not _reduced
			reflection.material.set_shader_parameter("travel_pixels",_distance)
			reflection.material.set_shader_parameter("flow_time",_motion_time)
		if not onscreen:
			continue
		if instance["role"] == "street":
			for screen: Dictionary in entry.get("screens",[]):
				var corners: Array = screen["corners_px"] # 同相机下正对镜头的内屏四角。
				var upper_left: Vector2 = _attachment(instance,corners[0])
				var lower_right: Vector2 = _attachment(instance,corners[2])
				_screens.append(Rect2(upper_left,lower_right-upper_left))
		if instance["role"] in ["street","lamp","near"]:
			for lamp: Dictionary in entry.get("lights",[]):
				var position_world: Vector2 = _attachment(instance,lamp["position_px"]) # 光位跟随实际灯具。
				var color_values: Array = lamp["color"] # 冷暖白光保持小范围。
				_lights.append({"position":position_world,"color":Color(color_values[0],color_values[1],color_values[2]),
					"radius":float(lamp.get("radius_m",3.0))*float(instance["ppm"]),
					"energy":maxf(0.0,float(lamp.get("energy",0.55)))*light_intensity,"role":instance["role"]})
	_broadcast.set_screen_rects(_screens)
	_broadcast.set_live(_news_active() and _showtime >= 38.0)
	_road_material.set_shader_parameter("travel_pixels",_distance)
	_road_material.set_shader_parameter("motion_time",_motion_time)
	var arrival: float = smoothstep(27.0,35.0,_showtime) # 剧情只决定飞行器是否追近。
	# 新闻机沿右侧车道上空追拍：完整旋翼位于电视内屏下方，机身留在棋盘右侧。
	# 固定航线避免按屏幕进出逐帧躲闪；建筑、新闻屏和飞行器都有稳定空间关系。
	var destination: Vector2 = Vector2(1660.0-arrival*470.0+sin(_motion_time*.23)*26.0,352.0+sin(_motion_time*.72)*7.0)
	_helicopter = destination if seconds <= 0 else _helicopter.lerp(destination,1.0-exp(-seconds*2.0))
	_heli_sprite.position = _helicopter
	_heli_sprite.visible = _news_active() and _showtime > 27.0
	var desired_spot: Vector2 = Vector2(650.0+sin(_motion_time*.42)*220.0,510.0+sin(_motion_time*.63)*65.0) # 默认跟拍真实车台。
	var boss: Variant = _duke.get_ref() if _duke != null else null # 不持有跨场Boss强引用。
	_boss_car.visible = is_instance_valid(boss)
	if is_instance_valid(boss):
		var attachment: Array = _assets["boss_car"].get("attachment_pixels",{}).get("standing_point",_assets["boss_car"]["anchor_px"]) # 真实车内站立点。
		var anchor: Array = _assets["boss_car"]["anchor_px"] # 换算为与Boss脚点一致的原点。
		_boss_car.position = boss.global_position-(Vector2(attachment[0],attachment[1])-Vector2(anchor[0],anchor[1]))*48.0/float(_assets["boss_car"]["ppm"])
		if fposmod(_showtime,12.0)<5.0:
			desired_spot = boss.global_position+Vector2(0,-30)
			_broadcast.set_capture_rect(Rect2(boss.global_position-Vector2(245,190),Vector2(490,300)))
		else:
			_broadcast.set_capture_rect(DECK.grow(18.0))
	else:
		_broadcast.set_capture_rect(DECK.grow(18.0))
	_spot_target = desired_spot if seconds <= 0 else _spot_target.lerp(desired_spot,1.0-exp(-seconds*3.0))
	_update_light_parameters()
	for pass_node: CityPass in _passes: # 灯位与行程更新后重绘已有代理，不创建新节点。
		pass_node.queue_redraw()

## 从屏内真实灯具选择最近主街光，并将相同锚点、光色和强度提交给模型与道路。
## 只更新材质参数，不推进节目、灯具位置或行程，暂停切换FX时不会让飞行器跳位。
func _update_light_parameters() -> void:
	var viewport_bounds: Rect2 = Rect2(Vector2.ZERO,Vector2(VIEW_WIDTH,ROAD_NEAR_Y)) # 只接受真正可见的灯具中心。
	var nearest_light: Dictionary = {} # 缺少可见主街灯时保持空值，绝不补造循环光源。
	var nearest_distance: float = INF # 选择距车台中心最近的主街灯具。
	for lamp: Dictionary in _lights: # 近景檐角不冒充主街照明。
		if lamp["role"] not in ["street","lamp"]:
			continue
		var point: Vector2 = lamp["position"] # 已由真实模型挂点计算的世界坐标。
		if not viewport_bounds.has_point(point):
			continue
		var distance_squared: float = point.distance_squared_to(DECK.get_center()) # 不使用屏幕缩放推断灯具距离。
		if distance_squared < nearest_distance:
			nearest_distance = distance_squared
			nearest_light = lamp
	var light_a_position: Vector2 = _helicopter_light_point() # A光从真实机腹发出，落点只用于确定覆盖半径。
	var light_a_radius: float = maxf(300.0,light_a_position.distance_to(_spot_target)+120.0) # 半定向追光的有限近似，不覆盖整幅城市。
	var light_a_energy: float = 0.92*light_intensity if _heli_sprite.visible and not _reduced else 0.0 # 飞行器未进场或FX OFF时道路也没有幽灵反光。
	var light_b_position: Vector2 = nearest_light.get("position",Vector2.ZERO) # 无灯具时位置不参与照明。
	var light_b_color: Color = nearest_light.get("color",Color.WHITE) # 直接沿用该灯具真实暖冷色。
	var light_b_radius: float = maxf(1.0,float(nearest_light.get("radius",1.0))) # 由模型米制半径换算，绝不使用独立运动相位。
	var light_b_energy: float = float(nearest_light.get("energy",0.0)) if not _reduced else 0.0 # 无可见灯时严格关闭B光。
	# 两类材质共用同一份点光数据；色彩、位置和开关不会互相脱节。
	for surface: ShaderMaterial in _model_materials:
		surface.set_shader_parameter("light_a_position",light_a_position)
		surface.set_shader_parameter("light_a_color",SEARCHLIGHT)
		surface.set_shader_parameter("light_a_radius",light_a_radius)
		surface.set_shader_parameter("light_a_depth",170.0)
		surface.set_shader_parameter("light_a_energy",light_a_energy)
		surface.set_shader_parameter("light_b_position",light_b_position)
		surface.set_shader_parameter("light_b_radius",light_b_radius)
		surface.set_shader_parameter("light_b_depth",maxf(12.0,light_b_radius*0.65))
		surface.set_shader_parameter("light_b_color",light_b_color)
		surface.set_shader_parameter("light_b_energy",light_b_energy)
	_road_material.set_shader_parameter("light_a_position",light_a_position)
	_road_material.set_shader_parameter("light_a_color",SEARCHLIGHT)
	_road_material.set_shader_parameter("light_a_energy",light_a_energy)
	_road_material.set_shader_parameter("light_b_position",light_b_position)
	_road_material.set_shader_parameter("light_b_color",light_b_color)
	_road_material.set_shader_parameter("light_b_energy",light_b_energy)
	_update_searchlight_volume(light_a_position)

## [param source]为真实机腹灯世界位置；只改变本地光轴矩形，不触碰模型或战斗实体。
## 体积束尾部在落点前逐渐消失，亮度中心由draw_city_light中的独立椭圆光斑接续。
func _update_searchlight_volume(source: Vector2) -> void:
	if not is_instance_valid(_searchlight_volume):
		return
	var axis: Vector2 = _spot_target-source # 真实灯头到当前追拍落点的连续光轴。
	var beam_length: float = axis.length() # 局部矩形以世界像素计量，不受镜头zoom改变。
	var active: bool = not _reduced and _heli_sprite.visible and beam_length > 1.0 # 暂停切换也立即应用完整开关。
	_searchlight_volume.visible = active
	_searchlight_volume.material = _searchlight_material if active else null
	if not active:
		return
	var half_width: float = SEARCHLIGHT_END_SIGMA*4.5 # 外框落在Gaussian几乎为零的位置，不形成硬轮廓。
	_searchlight_volume.position = source
	_searchlight_volume.rotation = axis.angle()-PI*0.5
	_searchlight_volume.polygon = PackedVector2Array([Vector2(-half_width,-12.0),Vector2(half_width,-12.0),
		Vector2(half_width,beam_length*1.10),Vector2(-half_width,beam_length*1.10)])
	_searchlight_material.set_shader_parameter("beam_length", beam_length)
	_searchlight_material.set_shader_parameter("intensity", light_intensity)

## [param canvas]绘制天空与低频雾，主立面有自己的独立明暗。
func draw_atmosphere(canvas: Node2D) -> void:
	canvas.draw_rect(Rect2(-500,-300,2500,1500),Color("101c2a"))
	canvas.draw_texture_rect(_haze,Rect2(-100,-80,VIEW_WIDTH+200,480),false)

## [param canvas]绘制共同路缘及随世界行程移动的人行道接缝。
func draw_curb(canvas: Node2D) -> void:
	canvas.draw_rect(Rect2(-100,CURB_Y-13,VIEW_WIDTH+200,13),Color("202a33"))
	canvas.draw_line(Vector2(-100,CURB_Y-12),Vector2(VIEW_WIDTH+100,CURB_Y-12),Color(.33,.38,.43,.45),1.8)
	canvas.draw_line(Vector2(-100,CURB_Y),Vector2(VIEW_WIDTH+100,CURB_Y),Color(.07,.10,.14),3.0)
	var phase: float = fposmod(_distance*STREET_SPEED,92.0) # 与临街楼同速的人行道缝。
	for slot: int in range(-2,18):
		var x: float = float(slot)*92.0+phase # 固定间隔的横向接缝。
		canvas.draw_line(Vector2(x,CURB_Y-12),Vector2(x,CURB_Y),Color(.07,.10,.13,.75),1.0)
	if _reduced:
		_draw_road_lane_fallback(canvas)

## [param canvas]在FX OFF时绘制同一单应地面的虚线，数量只与可见宽度有关。
## 反解road_surface_v3的ground.y，并以相同travel_pixels相位投影每段虚线。
func _draw_road_lane_fallback(canvas: Node2D) -> void:
	var road_height: float = ROAD_NEAR_Y-CURB_Y # 与正常材质的road_world_height完全相同。
	var ground_height: float = road_height/ROAD_GROUND_SCALE # 未投影地面纵深总长。
	var inverse_span: float = 1.0/STREET_SPEED-1.0/ROAD_NEAR_PROJECTION # 同一个单应逆深度分母。
	var scale_span: float = ROAD_NEAR_PROJECTION-STREET_SPEED # 正交回退时为零。
	var dash_phase: float = fposmod(_distance,ROAD_DASH_PERIOD) # 保持与shader的mod(ground.x,period)一致。
	for lane: int in range(1,ROAD_LANE_COUNT): # 仅绘制内部五条边界。
		var ground_ratio: float = float(lane)*ROAD_LANE_WIDTH/ground_height # 车道边界在真实地面中的比例。
		if ground_ratio > 1.0:
			continue
		var projection: float = STREET_SPEED # 相同比例时直接使用正交投影。
		var depth: float = ground_ratio # 正交情形的画面纵向参数。
		var vertical_scale: float = ROAD_GROUND_SCALE # 正交情形的地面线宽换算。
		if inverse_span > 0.00001 and scale_span > 0.00001:
			projection = 1.0/(1.0/STREET_SPEED-ground_ratio*inverse_span)
			depth = (projection-STREET_SPEED)/scale_span
			vertical_scale = road_height*projection*projection*inverse_span/(ground_height*scale_span)
		var world_y: float = CURB_Y+depth*road_height # 不按屏幕Y等分车道。
		var dash_step: float = ROAD_DASH_PERIOD*projection # 该深度的投影后周期。
		var dash_origin: float = VIEW_WIDTH*0.5+dash_phase*projection # 两种画质共用横向投影中心。
		var half_length: float = ROAD_DASH_LENGTH*0.5*projection # 对应shader对称周期中的亮段。
		var first_dash: int = floori((-100.0-half_length-dash_origin)/dash_step) # 左侧保留屏外余量。
		var last_dash: int = ceili((VIEW_WIDTH+100.0+half_length-dash_origin)/dash_step) # 右侧同样有界覆盖。
		var points: PackedVector2Array = PackedVector2Array() # 一条车道一次原生绘图API调用。
		for dash_index: int in range(first_dash,last_dash+1): # 不随累计行程扩展段数。
			var center_x: float = dash_origin+float(dash_index)*dash_step # 该虚线的世界中心。
			points.append(Vector2(center_x-half_length,world_y))
			points.append(Vector2(center_x+half_length,world_y))
		canvas.draw_multiline(points,ROAD_LANE_COLOR,ROAD_LINE_WIDTH*vertical_scale,true)

## [param canvas]为车体下方接触阴影，所有车体仍由真实模型Sprite绘制。
func draw_contacts(canvas: Node2D) -> void:
	canvas.draw_texture_rect(_glow,Rect2(180,700,830,115),false,Color(0,0,0,.83))
	canvas.draw_texture_rect(_glow,Rect2(-100,652,340,112),false,Color(0,0,0,.80))
	for instance: Dictionary in _instances:
		if instance["role"] == "traffic" and instance["sprite"].visible:
			canvas.draw_texture_rect(_glow,Rect2(instance["sprite"].position-Vector2(90,12),Vector2(180,38)),false,Color(0,0,0,.64))
	if _boss_car.visible:
		canvas.draw_texture_rect(_glow,Rect2(_boss_car.position-Vector2(150,10),Vector2(300,60)),false,Color(0,0,0,.70))

## 从真实模型米制挂点推导直升机搜索灯位置。
func _helicopter_light_point() -> Vector2:
	var entry: Dictionary = _assets["news_helicopter"] # 同相机下的机身挂点。
	var anchor: Array = entry["anchor_px"] # 源图地面原点。
	var point: Array = entry.get("attachment_pixels",{}).get("searchlight",anchor) # 模型底部灯具。
	return _helicopter+(Vector2(point[0],point[1])-Vector2(anchor[0],anchor[1]))*24.0/float(entry["ppm"])

## [param canvas]位于主街楼前、车辆与车台后，路灯和广告晕光遵守前后遮挡。
func draw_street_light(canvas: Node2D) -> void:
	if _reduced:
		return
	for lamp: Dictionary in _lights:
		var radius: float = float(lamp["radius"])*.66 # 集中灯芯周边的光晕，不把整栋楼染亮。
		var color: Color = lamp["color"] # 附着灯具的真实暖冷色。
		var position_world: Vector2 = lamp["position"] # 该帧与楼体同步的位置。
		canvas.draw_texture_rect(_glow,Rect2(position_world-Vector2.ONE*radius,Vector2.ONE*radius*2.0),false,Color(color,.22*light_intensity))
		canvas.draw_texture_rect(_glow,Rect2(position_world-Vector2(25,2),Vector2(50,4)),false,Color(color,.35*light_intensity))
	for screen: Rect2 in _screens:
		canvas.draw_texture_rect(_glow,screen.grow(22.0),false,Color(.54,.48,.73,.09))

## [param canvas]只画近处新闻灯芯和落光；街区灯晕在独立后层处理。
func draw_city_light(canvas: Node2D) -> void:
	if _reduced:
		return
	if _heli_sprite.visible:
		var head: Vector2 = _helicopter_light_point() # 从实际机腹灯具出发，避免灯束悬空。
		# 落光使用窄椭圆及小亮芯；体积束已在到达这里前柔化，不画实心圆锥截面。
		canvas.draw_texture_rect(_glow,Rect2(_spot_target-Vector2(96,38),Vector2(192,76)),false,Color(SEARCHLIGHT,.48*light_intensity))
		canvas.draw_texture_rect(_glow,Rect2(_spot_target-Vector2(48,16),Vector2(96,32)),false,Color(SEARCHLIGHT,.25*light_intensity))
		# 清晰机腹灯芯与有限横向眩光，避免整架机身被大光晕抹掉。
		canvas.draw_texture_rect(_glow,Rect2(head-Vector2(21,21),Vector2(42,42)),false,Color(SEARCHLIGHT,.88*light_intensity))
		canvas.draw_circle(head,2.8,Color(1.0,1.0,1.0,.95))
		canvas.draw_texture_rect(_glow,Rect2(head-Vector2(62,1.4),Vector2(124,2.8)),false,Color(SEARCHLIGHT,.28*light_intensity))

## [param canvas]和新闻机同处战斗实体之后；连续旋翼不会遮挡右侧第一排来敌。
func draw_helicopter_rotor(canvas: Node2D) -> void:
	if _heli_sprite.visible:
		var entry: Dictionary = _assets["news_helicopter"] # 真实旋翼轴挂点。
		var point: Array = entry.get("attachment_pixels",{}).get("main_rotor",entry["anchor_px"]) # 以机身相同坐标计算。
		var anchor: Array = entry["anchor_px"] # 该资产的地面原点。
		var center: Vector2 = _helicopter+(Vector2(point[0],point[1])-Vector2(anchor[0],anchor[1]))*24.0/float(entry["ppm"])
		var rotor: float = 111.0*sin(_motion_time*47.0) # 旋翼角连续取自行程。
		canvas.draw_line(center-Vector2(rotor,0),center+Vector2(rotor,0),Color(.65,.72,.81,.55),2.0,true)

## [param canvas]为最前层，只用少量雨线补充速度，不覆盖密集全屏闪光。
func draw_foreground_detail(canvas: Node2D) -> void:
	if _reduced:
		return
	for index: int in range(42):
		var x: float = fposmod(float(index)*173.3+_motion_time*180.0,VIEW_WIDTH+70.0)-35.0 # 固定种子和连续运动，不随机闪烁。
		var y: float = fposmod(float(index)*91.7+_motion_time*290.0,890.0)-45.0 # 少量近镜头雨丝。
		canvas.draw_line(Vector2(x,y),Vector2(x+9.0,y+20.0),Color(.58,.67,.78,.075),.8,true)

## 棋盘初始化后只绑定一次本场实体信号。
func _bind_battle() -> void:
	if not is_instance_valid(_battle) or _battle.board == null or not _battle.board.configured \
			or not is_instance_valid(_battle.zombie_manager) \
			or not is_instance_valid(_battle.zombie_manager.zombie_wave_manager):
		return
	_bound = true
	for cell: Variant in _battle.board.cells(): # 已有植物和新增植物共用受光入口。
		cell.signal_plant_create.connect(_bind_plants)
		_bind_plants(cell)
	_battle.zombie_manager.signal_zombie_created.connect(_bind_actor)
	_battle.zombie_manager.boss_member_registered.connect(_on_boss_registered)
	_battle.zombie_manager.zombie_wave_manager.adventure_wave_started.connect(_on_wave_started)
	for zombie: Variant in _battle.zombie_manager.all_zombies_1d: # 保留导演预置的原生实体。
		_bind_actor(zombie)
	for boss: Variant in _battle.zombie_manager.get_living_bosses(): # 接受已入场的真实 Boss。
		_on_boss_registered(boss)

## [param cell] 为正式地块，[param _plant_type] 为原种植信号参数。
func _bind_plants(cell: Variant, _plant_type: int = -1) -> void:
	for plant: Variant in cell.living_plants(true): # 也包括保护层与伴生植物。
		_bind_actor(plant)

## [param actor] 只登记弱引用，环境不接管实体生命周期。
func _bind_actor(actor: Variant) -> void:
	if not is_instance_valid(actor):
		return
	var identity: int = actor.get_instance_id() # 同一实体只登记一次。
	if not _actor_ids.has(identity):
		_actor_ids[identity] = true
		_actors.append(weakref(actor))

## [param boss] 是原生白爵士，节目跳段不触碰公路行程。
func _on_boss_registered(boss: Variant) -> void:
	if is_instance_valid(boss):
		_duke = weakref(boss)
		_bind_actor(boss)
		_news_started = true
		_showtime = maxf(_showtime, 62.0)

## [param wave_number] 是从 1 起始的正式波次。
func _on_wave_started(wave_number: int) -> void:
	if wave_number >= 8 and not _news_started:
		_news_started = true
		_showtime = 27.0


## 将本场受光通过公共门面提交，冰冻、受伤及技能颜色仍由主体自己处理。
func _update_actor_light() -> void:
	var live_actors: Array[WeakRef] = [] # 定期压缩离场对象。
	_actor_ids.clear()
	for handle: WeakRef in _actors: # 数量始终等于实际在场主体规模。
		var actor: Variant = handle.get_ref() # 已释放引用返回 null。
		if not is_instance_valid(actor) or not actor.is_inside_tree():
			continue
		live_actors.append(handle)
		_actor_ids[actor.get_instance_id()] = true
		if is_instance_valid(actor.body):
			actor.body.set_environment_color(_light_at(actor.global_position))
	_actors = live_actors

## [param point] 为主体脚点，夜间基调克制，探照灯附近允许更亮。
func _light_at(point: Vector2) -> Color:
	var warmth: float = sin((point.x - _distance * STREET_SPEED) * 0.0025) * 0.5 + 0.5 # 跟随临街照明的缓慢暖冷变化。
	var tone: Color = Color(0.69, 0.78, 0.88).lerp(Color(0.84, 0.80, 0.81), warmth * 0.42) # 保持可读，不全场蓝粉摇摆。
	if not _reduced and _news_active() and _showtime > 30.0:
		var spot: float = exp(-point.distance_squared_to(_spot_target) / 28000.0) * 0.43 # 最亮的移动光只落在追光附近。
		tone += Color(spot, spot, spot * 0.94, 0.0)
	return Color(minf(tone.r, 1.25), minf(tone.g, 1.25), minf(tone.b, 1.25), 1.0)


## 切场时归还主体环境色，并解除绘制代理对环境的反向引用。
func _exit_tree() -> void:
	for handle: WeakRef in _actors: # 不把本关夜间颜色遗留给下一场景。
		var actor: Variant = handle.get_ref() # 不访问已释放主体。
		if is_instance_valid(actor) and is_instance_valid(actor.body):
			actor.body.set_environment_color(Color.WHITE)
	for pass_node: CityPass in _passes: # 当前环境的所有绘制代理随场景一起销毁。
		if is_instance_valid(pass_node):
			pass_node.city = null
	_passes.clear()
	_actors.clear()
	_actor_ids.clear()
	_model_sprites.clear()
	_fallback_materials.clear()
	_fallback_modulates.clear()
