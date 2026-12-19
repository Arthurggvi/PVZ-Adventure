## 不夜城摄影渲染。近端战斗相机和经过校准的城市摄影机共享同一米制世界；
## 实际镜面反射、独立辐射度缓冲、离线方向性照明与有限动态灯源。
## 原生棋盘、战斗实体、新闻导演均由既有演出控制器管理。
extends Node2D

const ART := "res://assets/adventure/midnight_city/world3d/"
const SHADERS := "res://shaders/adventure/midnight_city/"
const Layout = preload("res://scripts/adventure/midnight_city/cinematic_layout.gd")
const SurfaceLayout = preload("res://scripts/adventure/midnight_city/surface_lighting_layout.gd")
const MetroTraffic = preload("res://scripts/adventure/midnight_city/city_metro_traffic.gd")
# Each screen is authored in model-local metres, with separate signal roles.
const MEDIA := {
	"metro_premium_media":[["metro_premium_media_curve",2.42,"gallery",true],["metro_premium_media_strip",3.8947368,"signal",false],["metro_premium_media_top",2.90,"lux",false]],
	"metro_premium_arcade":[["metro_premium_arcade_panel",2.625,"transit",true]],
	"metro_media_orbit":[["metro_screen_orbit",1.90,"gallery",true],["metro_screen_orbit_side",.468,"orbit",false]],
	"metro_media_stack":[["metro_screen_stack",2.40,"gallery",true],["metro_screen_stack_upper",1.576,"signal",false],["metro_screen_stack_crown",1.5625,"lux",false]],
	"metro_deco":[["metro_screen_civic",3.03,"signal",true]],
	"metro_station":[["metro_screen_station",2.39,"transit",true],["metro_screen_station_sign",2.79,"transit",false]],
}
const CROSSINGS := Layout.CROSSINGS
## 跨线桥断面、行车标高和遮挡切面由同一个离线网格编译器生成。
const ForegroundRoad := preload("res://scripts/adventure/midnight_city/foreground_road_layout.gd")
## 近景交通节点共享真实模型、轨道中心线和独立城市时钟。
const PrecinctLayout := preload("res://scripts/adventure/midnight_city/foreground_precinct_layout.gd")
var _precinct_transit := preload("res://scripts/adventure/midnight_city/city_foreground_transit.gd").new()
var _precinct_body_far: ShaderMaterial
var _precinct_body_near: ShaderMaterial
var _precinct_glass_far: ShaderMaterial
var _precinct_glass_near: ShaderMaterial
var _precinct_head_far: ShaderMaterial
var _precinct_head_near: ShaderMaterial
var _precinct_static_glass: ShaderMaterial
var _precinct_structure_material: ShaderMaterial
## Isolated, authored PBR benchmark. Only two physical world sites use it.
const BenchmarkLayout := preload("res://scripts/adventure/midnight_city/benchmark_layout.gd")
var _benchmark_material: ShaderMaterial
var _benchmark_assets: Dictionary={}
## Used by the native A/B audit to select either authored render path.
var _benchmark_pairs: Array[Dictionary]=[]
var _precinct_field: Texture2D
var _overhead_records: Array[Dictionary]=[]
const RAMPS := Layout.RAMPS
const DeckGeometry := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
const VIEW := DeckGeometry.VIEW
# Compatibility framing rectangle; all physical footprint decisions use DeckGeometry.
const DECK := Rect2(150.0,334.0,838.0,362.0)
var _deck_bounds:=DeckGeometry.bounds()
## 路缘在 711×400 镜面第 221 行。雨纹与粗糙扩散最多偏移 9 行，
## 再加 5 行雾散射及双线性过滤边界。保留 250 行，原有像素密度和水平视角不变。
const MIRROR_SIZE := Vector2i(711, 250)
const PIXELS := Vector2i(1422,800)
const MAIN_HIGH := Vector2i(2133,1200)
const CITY_HIGH := Vector2i(2844,880)
const CITY_MOBILE := Vector2i(1422,440)
const CITY_REDUCED := Vector2i(1066,330)
const CITY_HEIGHT := 440.0
const LENS_SEAM := 358.3677454
const CITY_FOCAL := Layout.BASE_FOCAL
const ROAD_EDGE_Z := -63.2
const CAMERA_HEIGHT := DeckGeometry.CAMERA_HEIGHT
const CAMERA_PITCH := DeckGeometry.CAMERA_PITCH
const FOCAL := DeckGeometry.FOCAL
const CITY_CAMERA_PITCH := Layout.BASE_TILT
const DECK_HEIGHT := DeckGeometry.HEIGHT
## Cinematic expressway chase: 420 route units/s = 40m/s (144km/h).
## Exposure time is fixed in seconds rather than tied to output frame rate.
const ROUTE_PIXELS_PER_M := 10.5
const CLOSE_SHUTTER_SECONDS := 1.0/26.0
const ArtDirection := preload("res://scripts/adventure/midnight_city/city_art_direction.gd")
var _art: Dictionary=ArtDirection.sample(0.0)
const CITY_SHUTTER_SECONDS := 0.016
const CITY_EXPOSURE_MASK := 64
const CITY_MASK := 2
const LOCAL_MASK := 1
const ROAD_MASK := 4
const FOREGROUND_MASK := 8
const SHUTTER_MASKS := [16,32]
## 只进入实景或只进入镜面的静态街景。跨两台镜头的物件仍用 [constant CITY_MASK]。
const DIRECT_CITY_MASK := 256
## 与快门、路面及地下车道分层，原有几何和材质不变。
const REFLECTED_CITY_MASK := 512
## 主镜头与画质切换共用的几何层，镜面始终不包含路面以下的专用车层。
const MAIN_GEOMETRY := LOCAL_MASK | ROAD_MASK | CITY_MASK | MetroTraffic.BELOW_ROAD_MASK | DIRECT_CITY_MASK
const PALETTE := [Color("#ffab61"),Color("#56e7ac"),Color("#ff7657"),Color("#719eff")]
const SOURCE_PALETTE := [Color("#ffb371"),Color("#a3e58c"),Color("#ff9a6a"),Color("#8bb9ff")]
const MESH_IDS := ["cine_rail_span","cine_rail_support","cine_highway_deck","cine_roadside_service","train",
	"street_fixture","street_edge","convoy_player","convoy_raider","convoy_bridge","convoy_alarm","sedan","boss_car","metro_motorbike"]

var _tracks: Array[Dictionary] = []
var _road_lamps: Array[Dictionary] = []
var _road_fixture_cells: Array[int] = []
const CommercialLayout := preload("res://scripts/adventure/midnight_city/commercial_layout.gd")
const UrbanFabric := preload("res://scripts/adventure/midnight_city/urban_fabric_layout.gd")
## 下沉城区由离线布局生成，地表、桥梁和车流共享同一份几何坐标。
const VerticalLayout := preload("res://scripts/adventure/midnight_city/vertical_city_layout.gd")
## 深层车辆仅通过按站点分组的实例批次更新。
var _vertical_traffic := preload("res://scripts/adventure/midnight_city/city_vertical_traffic.gd").new()
## 深层结构材质，使用实景投影与分层照明。
var _vertical_material: ShaderMaterial
## 独立霓虹消费区的物理结构、灯具和闭合空中航线。
const NeonLayout := preload("res://scripts/adventure/midnight_city/neon_district_layout.gd")
## 仅更新本周期附近的飞行器，不修改其他交通系统。
var _neon_air := preload("res://scripts/adventure/midnight_city/city_neon_air.gd").new()
## 霓虹区的全息人像使用独立材质与动作相位。
var _neon_holo_material: ShaderMaterial
var _urban_material: ShaderMaterial
var _urban_ground: ShaderMaterial
var _urban_batch_count: int=0
var _commercial := preload("res://scripts/adventure/midnight_city/city_commercial_media.gd").new()
var _commercial_material: ShaderMaterial
var _holo_material: ShaderMaterial
var _life := preload("res://scripts/adventure/midnight_city/city_life_presentation.gd").new()
var _life_ped: ShaderMaterial
var _life_glass: ShaderMaterial
var _life_tread: ShaderMaterial
var _life_train: ShaderMaterial
var _city_clock: float=0.0
var _living_facades: Array[ShaderMaterial]=[]
var _occluders: Array[Dictionary] = []
## 遮挡楼体随地块平移。保留登记顺序，避免距离相同的两栋楼交换遮挡槽位。
class BlockRow:
	## 仅沿 X 轴平移的地块。
	var part: Node3D
	## 原始遮挡记录在 [member _occluders] 中的起始下标。
	var first: int
	## 每个静态楼体在地块内的中心横坐标。只用于初筛。
	var local_x := PackedFloat32Array()

## 本场的周期地块，前景选点仍能查询所有原始遮挡盒。
var _block_rows: Array[BlockRow] = []
var _screens: Array[MeshInstance3D] = []
var _metro := MetroTraffic.new()
## 每个周期地块的静态楼群及横向可见区间。地块平移不会改变本地边界。
var _static_strips: Array[Dictionary] = []
var _live_media: Array[ShaderMaterial] = []
var _media_textures: Dictionary = {}
var _panel_materials: Dictionary = {}
var _transport_materials: Dictionary = {}
var _overpass_x: float = 100000.0
var _overpass_half: float = 4.55
var _shutter_views: Array[SubViewport] = []
## 一个前景构件在物理快门前后两个曝光时点的绘制对象。
class ShutterPair:
	## 当前真实构件，允许列车运动和网格替换。
	var source: MeshInstance3D
	## 顺序与 [constant SHUTTER_MASKS] 相同的两个曝光副本。
	var samples: Array[MeshInstance3D]
	## 两个副本只由快门同步显示或隐藏，初始都是可见。
	var shown := true
	## 上次取局部范围时实际使用的网格。
	var mesh: Mesh
	## 未经世界变换的网格范围，网格替换时一并更新。
	var local_bounds: AABB

## 本场所有物理快门副本，共享源网格和材质。
var _shutter_geometry: Array[ShutterPair] = []
var _trains: Array[MeshInstance3D] = []
var _meshes: Dictionary = {}
var _materials: Array[ShaderMaterial] = []
## 道路、轨道、列车和街灯按地区复用的交通材质。
var _architecture: Array[ShaderMaterial] = []
## 楼面独占探针、表面烘焙和新闻溢光。每栋楼只复制模板，不复制纹理。
var _facade_template: ShaderMaterial
var _news_materials: Array[ShaderMaterial] = []
var _main: SubViewport
var _city: SubViewport
var _reflection: SubViewport
var _foreground: SubViewport
var _bloom: SubViewport
var _bloom_wide: SubViewport
var _city_exposure: ShaderMaterial
## 城市沿线的街景、独立轨道和灯色，不参与战斗投影与车体装配。
const CityDrift := preload("res://scripts/adventure/midnight_city/city_drift.gd")
## 仅本场使用的街景实例。
var _drift := CityDrift.new()
var _main_scene: Node3D
var _near_scene: Node3D
var _camera: Camera3D
var _city_camera: Camera3D
var _reflection_camera: Camera3D
var _foreground_camera: Camera3D
var _road_material: ShaderMaterial
## 车轮水雾的脚本，实例由当前场景接管。
const RainWake := preload("res://scripts/adventure/midnight_city/city_rain_wake.gd")
## 车轮水雾，挂接前才创建，进场中断时没有游离节点。
var _rain_wake: RainWake
## 甲板雨滴的脚本，实例由当前场景接管。
const RainContacts := preload("res://scripts/adventure/midnight_city/city_rain_contacts.gd")
## 甲板雨滴，挂接前才创建，进场中断时没有游离节点。
var _rain_contacts: RainContacts
var _weather_rain: float=-1.0
var _weather_wet: float=-1.0
var _vehicle_material: ShaderMaterial
## 同一辆跨线桥汽车的两个互补绘制通道，共享一个权威运动姿态。
var _cross_far_material: ShaderMaterial
var _cross_near_material: ShaderMaterial
var _boss_material: ShaderMaterial
var _truck_material: ShaderMaterial
## 接驳车的轮轴相位独立于街道普通车流。
var _raider_material: ShaderMaterial
## 控制舱红灯只在真实失守时间轴中供电。
var _alarm_material: ShaderMaterial
## 失守时的玩家电源比例，环境反射不随之消失。
var _convoy_power: float=1.0
## 失守时间轴；负数表示正常行驶。
var _convoy_failure: float=-1.0
## 需要警告的四路控制端编号。
var _convoy_failure_lane: int=0
## 本帧控制舱警报亮度。
var _convoy_alarm_gain: float=0.0
## 后方追击车的接近完成度。
var _boarding_approach: float=0.0
## 伸缩桥的展开完成度。
var _boarding_extension: float=0.0
var _screen_material: ShaderMaterial
var _film_material: ShaderMaterial
var _bloom_material: ShaderMaterial
var _volume: Texture2D
var _volume_direction: Texture2D
var _irradiance: Texture2D
var _reflection_probes: Texture2D
var _reflection_distance: Texture2D
var _surface_light: Texture2D
var _indexed_models: Dictionary = {}
var _road_field: Texture2D
var _road_field_image: Image
## 角色光照逐项计算，复用五个方向的临时样本，不跨帧保留角色。
var _face_values: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
## 静态道路辐射场的解码缓存；只在角色真正采样时填充。
var _road_field_decoded: PackedVector3Array
## 每个高度和位置的五个方向是否齐备。只查询同一组第一个方向的下标。
var _road_field_valid: PackedByteArray
## 道路光场每行 texel 数，资源生命周期内固定。
var _road_field_width: int = 0
var _city_focal_now: float = CITY_FOCAL
var _city_tilt_now: float = CITY_CAMERA_PITCH
var _previous_news: Texture2D
var _news_blend: float = 1.0
var _near_material: ShaderMaterial
## Lightweight near-lens scatter chain: all four passes are 2-D.
var _near_optical_views: Array[SubViewport]=[]
var _ad: Texture2D
var _current_news: Texture2D
var _road: MeshInstance3D
var _truck: MeshInstance3D
## 右侧追击运输车，接驳后提供屏幕外连续地板。
var _raider: MeshInstance3D
## 在后甲板面内伸缩的桥，始终保持原生四行脚点高度。
var _boarding_bridge: MeshInstance3D
## 与整车同坐标的控制舱红灯模型。
var _convoy_alarm: MeshInstance3D
## 仅在失守时挂接的定量车轮接地火花。
const ConvoySparks := preload("res://scripts/adventure/midnight_city/city_convoy_sparks.gd")
## 车队火花，挂接前才创建，进场中断时没有游离节点。
var _convoy_sparks: ConvoySparks
var _traffic: MeshInstance3D
var _near_lane: Array[MeshInstance3D] = []
var _curb_bikes: Array[MeshInstance3D] = []
var _bike_material: ShaderMaterial
var _boss: MeshInstance3D
var _main_sprite: Sprite2D
var _near_sprite: Sprite2D
var _travel: float = 0.0
var _speed: float = 420.0
var _reduced: bool = false
var _ready_world: bool = false
## 只有正式场景转场会先挂入树，再在原转场幕下分帧建场。
var build_on_ready := true
## 暂存第一块全息招牌，镜头启用后才触发首帧绘制回调。
var _pending_hologram: GeometryInstance3D
## 全息投影基座的世界位置与实际光强，与本关的路灯共用总预算。
var convoy_beacon:=Vector4.ZERO
var _active_lamps: Array[Dictionary] = []

## 角色采光和场景灯表按相同顺序读取同一组灯。方向只随灯具改变，毋须在每个脚点重新规格化。
class ActorLamp:
	## 路面世界位置，以米计。
	var source: Vector3
	## 已解码的线性色值，不预乘衰减以保留原顺序。
	var hue: Vector3
	## 原生照度倍率。
	var energy: float
	## 正的衰减半径，以米计。
	var radius: float
	## 使用场景灯表的类型，零为点光、1 为追光、2 为路灯，3 以上为有方位的发光面。
	var kind: float
	## 照射轴或发光面法向，点光源不读取。
	var axis: Vector3

## 与本帧光源一一对应。数组仅在出现更多灯具时增加槽位。
var _actor_lamps: Array[ActorLamp] = []
var _search_target := Vector2(-3000,-3000)
var _search_source := Vector2.ZERO
var _search_power: float = 0.0
var _rotor_point := Vector2(-3000,-3000)
var _rotor_power: float = 0.0
var _rotor_angle: float = 0.0
## 一张浮点数据纹理向所有材质发布同一帧动态光源和遮挡数据。
## 无需每帧遍历上百个楼体的材质逐一提交 uniform。
var _light_image: Image
var _light_texture: ImageTexture
var _bridge_nodes: Array[Node3D] = []
var _spot_world := Vector3.ZERO

## 仅列入首屏必用、首次解码开销较大的贴图和程序。复用 SceneTransition 批次，
## 由既有平台策略选择原生素材线程或逐帧读入，实例化时沿用同一个资源引用。
static func initial_material_paths() -> PackedStringArray:
	var paths := PackedStringArray() # 不引入第二份材质实例或跨关缓存。
	for file: String in [ # 立面纹理、内景和路面细节。
		"cine_facade_albedo.webp", "cine_facade_normal.webp", "cine_facade_mask.png",
		"cine_facade_bounce.webp", "cine_facade_room.webp", "metro_room_vignettes.png",
		"micro_surface.webp", "cine_metal.webp", "cine_asphalt.webp", "cine_deck_soil.webp",
	]:
		paths.append(ART + file)
	for channel: String in ["base", "normal", "arm"]: # 有独立地标图集的资源集才准备这三张大图。
		var atlas := ART + "benchmark_pbr_" + channel + ".png" # 每张图作为独立的分帧读取单元。
		if ResourceLoader.exists(atlas):
			paths.append(atlas)
	for surface: String in ["architecture", "road", "vehicle", "screen", "sky"]: # 城市主材质。
		paths.append(SHADERS + "world3d_" + surface + ".gdshader")
	paths.append_array(PackedStringArray(CityDrift.FIRST_VIEW))
	return paths


## 仅存活到建场结束。只在装配边界检查耗时，进场期间不占用战斗的帧预算。
class AssemblyBudget:
	## 只唤醒当前场景还在持有的装配任务。退出后自动断开与场景树的连接。
	signal frame_available
	## 留出转场绘制时间，单个引擎调用不可抢占。
	const SLICE_USEC := 12_000
	## 正式进场的根节点，独立演出预览不需要等待。
	var host: Node
	## 下次检查是否跨帧的单调时间。首段主动让出场景实例化帧。
	var deadline := 0
	## 首次绘制只认渲染完成信号。后台或最小化时，场景树可能继续运行而未提交画面。
	var _draw_pending := false

	## [param battle] 是转场已接管的战斗根节点。空值仅用于同步直入。
	func _init(battle: Node) -> void:
		host = battle

	## 由场景树单次调用，不把协程直接挂到长寿命的全局信号上。
	func _resume() -> void:
		frame_available.emit()

	## 完成通知只放行下一次装配，不在渲染回调里修改相机、图层或视口。
	func _drawn() -> void:
		_draw_pending = false

	## 预算用尽时让出一帧。[param next_frame] 要求本次首绘实际完成后才继续。
	## 无法绘制时仍逐帧响应场景退出。中断返回 false，不再提交后续视口。
	func proceed(next_frame := false) -> bool:
		if host == null or (not next_frame and Time.get_ticks_usec() < deadline):
			return true
		if next_frame:
			_draw_pending = true
			RenderingServer.frame_post_draw.connect(_drawn, CONNECT_ONE_SHOT)
		while true:
			host.get_tree().process_frame.connect(_resume, CONNECT_ONE_SHOT)
			await frame_available
			if not is_instance_valid(host) or not host.is_inside_tree() or host.is_queued_for_deletion():
				if _draw_pending and RenderingServer.frame_post_draw.is_connected(_drawn):
					RenderingServer.frame_post_draw.disconnect(_drawn)
				return false
			if not _draw_pending:
				break
		deadline = Time.get_ticks_usec() + SLICE_USEC
		return true


## 独立预览和非转场调用需要在入树后立即使用场景。
func _ready() -> void:
	if build_on_ready:
		build_environment()

## [param battle] 为正式进场的战斗根节点，空值表示直接预览，同步完成。进场中断时返回 false。
func build_environment(battle: Node = null) -> bool:
	var budget := AssemblyBudget.new(battle) # 只约束当前一次建场。
	if not await budget.proceed():
		return false
	_light_image=Image.create(10,13,false,Image.FORMAT_RGBAF)
	_light_image.fill(Color(0,0,0,0))
	_light_texture=ImageTexture.create_from_image(_light_image)
	_volume=load(ART+"cine_volume.png") as Texture2D
	if not await budget.proceed():
		return false
	_volume_direction=load(ART+"metro_volume_direction.png") as Texture2D
	assert(_volume_direction!=null)
	_irradiance=load(ART+"cine_irradiance.png") as Texture2D
	if not await budget.proceed():
		return false
	_reflection_probes=load(ART+"metro_facade_reflection.png") as Texture2D
	_reflection_distance=load(ART+"metro_reflection_distance.png") as Texture2D
	if not await budget.proceed():
		return false
	_surface_light=load(ART+"metro_surface_light.png") as Texture2D
	assert(_surface_light!=null and _reflection_distance!=null)
	assert(SurfaceLayout.OFFSETS.size()==Layout.BUILDINGS.size())
	for i: int in range(Layout.BUILDINGS.size()):
		if int(SurfaceLayout.OFFSETS[i])>=0:
			_indexed_models[Layout.BUILDINGS[i]["id"]]=true
	if not await budget.proceed():
		return false
	_precinct_field=load(ART+"metro_precinct_irradiance.png") as Texture2D
	assert(_precinct_field!=null and _precinct_field.get_height()==510)
	_road_field=load(ART+"metro_road_irradiance.png") as Texture2D
	assert(_road_field!=null)
	_road_field_image=_road_field.get_image()
	assert(_road_field_image.get_height()==80)
	_road_field_width=_road_field_image.get_width()
	# 固定容量、惰性填充：不在加载帧同步解码整个辐射场。
	_road_field_decoded.resize(_road_field_width*_road_field_image.get_height())
	_road_field_valid.resize(_road_field_decoded.size())
	_road_field_valid.fill(0)
	assert(_volume!=null and _irradiance!=null and _reflection_probes!=null)
	if not await budget.proceed():
		return false
	_commercial.configure()
	if not await budget.proceed():
		return false
	if not await _build_materials(budget):
		return false
	for id: String in _mesh_keys(): # 只收集模型名，不持有整批 GLB 场景。
		if _meshes.has(id):
			continue
		_meshes[id] = _load_mesh(id)
		if not await budget.proceed():
			return false
	_life.configure(self,_meshes,_life_ped,_life_glass,_life_tread,_life_train)
	_precinct_transit.configure()
	if not await budget.proceed():
		return false
	if not await _build_viewports(budget):
		return false
	if not await budget.proceed():
		return false
	if not await _build_city(budget):
		return false
	if not await budget.proceed():
		return false
	_build_road()
	if not await budget.proceed():
		return false
	_build_vehicles()
	if not await budget.proceed():
		return false
	_build_rain_wake()
	if not await budget.proceed():
		return false
	_build_foreground()
	if not await budget.proceed():
		return false
	if not await _prepare_projection_bounds(_main_scene, {}, budget):
		return false
	if not await budget.proceed():
		return false
	_drift.install(_main_scene, _light_texture, _city_exposure, _road_material, _meshes)
	if not await budget.proceed():
		return false
	_prepare_shutter_geometry()
	if not await budget.proceed():
		return false
	_main.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_foreground.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_ready_world=true
	set_travel(_travel)
	_update_lights()
	set_reduced(_reduced)
	if battle != null and not _reduced:
		return await _activate_lenses(budget)
	_prepare_hologram()
	return true

## 只在第一次能绘制全息广告的镜头上准备真实材质。
func _prepare_hologram() -> void:
	if _pending_hologram != null:
		RenderingServer.frame_pre_draw.connect(_prime_city_media.bind(_pending_hologram), CONNECT_ONE_SHOT)
		_pending_hologram = null

## [param node] 的渲染边界和 [param planes] 的相交测试仅用于进场分批，不参与正常剔除。
func _in_initial_view(node: GeometryInstance3D, planes: Array[Plane]) -> bool:
	var box := node.custom_aabb # 优先沿用已扩展的弯道、投影和移动边界。
	if not box.has_surface():
		box = node.get_aabb()
	box = node.global_transform * box.grow(node.extra_cull_margin)
	var center := box.get_center() # 世界空间包围盒中心。
	var extent := box.size * 0.5 # 世界轴上的半长。
	for plane: Plane in planes: # 整个包围盒在任意一个平面外就跳过。
		if plane.distance_to(center) > plane.normal.abs().dot(extent):
			return false
	return true


## 在幕下用现有 [param view] 分帧绘制 [param camera] 首屏可见的几种材质。
## [param submitted] 在本次建场内跨镜头去重。[param budget] 让出主线程时仍可中止进场，退场返回 false。
func _first_draws(view: SubViewport, camera: Camera3D, submitted: Dictionary, budget: AssemblyBudget) -> bool:
	const FIRST_LAYER := 1 << 19 # 仅在自有世界建场期间临时使用第 20 层。
	var mask := camera.cull_mask # 在最终出画前恢复镜头原层位。
	var planes := camera.get_frustum() # 采用正式视锥，筛掉不会进入首屏的边界。
	var seen := submitted.duplicate() # 末组交由完整帧绘制，不提前标记为其他镜头已见。
	var samples: Array[GeometryInstance3D] = [] # 同一程序只保留一个候选。
	for part: GeometryInstance3D in _main_scene.find_children("*", "GeometryInstance3D", true, false): # 当前镜头可能看到的几何。
		if not (part.layers & mask) or not part.is_visible_in_tree():
			continue
		var material := part.material_override as ShaderMaterial # 仅处理关卡自行指定的着色器。
		if material == null or material.shader == null or seen.has(material.shader):
			continue
		if _in_initial_view(part, planes):
			samples.append(part)
			seen[material.shader] = true
	# 最后一个程序随完整镜头绘制，其余程序每帧最多引入一个，避免首次编译叠在同一帧。
	if samples.size() <= 1:
		return true
	camera.cull_mask = FIRST_LAYER
	for i: int in range(samples.size() - 1): # 只使用原镜头内的几何，不再构造临时副本。
		var source := samples[i] # 当前材质在原镜头中的代表几何。
		submitted[(source.material_override as ShaderMaterial).shader] = true
		var prior := source.layers # 原始层位在完整画面恢复前不会对外可见。
		source.layers = prior | FIRST_LAYER
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		var active := await budget.proceed(true) # 若目标场景离开，立即中止后续绘制。
		if is_instance_valid(source):
			source.layers = prior
		if not active:
			if is_instance_valid(camera):
				camera.cull_mask = mask
			return false
	camera.cull_mask = mask
	return true


## [param budget] 在正式交接时分开近景、倒影、主画面和辉光的首次绘制。揭幕前恢复全部视口。
## 中断返回 false，临时节点与渲染资源由退出的场景一并释放。
func _activate_lenses(budget: AssemblyBudget) -> bool:
	var views: Array[SubViewport] = [] # 只暂缓本次实际启用的渲染目标，保留投影参考镜头的关闭状态。
	for node: Node in get_children(): # 共享城市空间的各个视口。
		if node is SubViewport and node.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
			views.append(node)
			node.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var submitted := {} # 本轮已分批绘制的材质，不跨场景持有。
	if not await _first_draws(_foreground, _foreground_camera, submitted, budget):
		return false
	_foreground.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not await budget.proceed(true):
		return false
	if not await _first_draws(_reflection, _reflection_camera, submitted, budget):
		return false
	_prepare_hologram()
	_reflection.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not await budget.proceed(true):
		return false
	_main.render_target_update_mode = SubViewport.UPDATE_ONCE
	_bloom.render_target_update_mode = SubViewport.UPDATE_ONCE
	_bloom_wide.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not await budget.proceed(true):
		return false
	for view: SubViewport in views: # 正式出画前已全部恢复常态。
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	return true

## 沿原布局顺序枚举，多个片区引用相同模型时只提取一次网格。
func _mesh_keys() -> PackedStringArray:
	var keys := PackedStringArray() # 短期清单，建场完成即丢弃。
	for e: Dictionary in BenchmarkLayout.ASSETS: # 按现有来源登记地标。
		var key:=String(e["source"])+":"+str(int(e["p"][0])) # 来源和横坐标共同区分替换项。
		_benchmark_assets[key]=String(e["mesh"])
		keys.append(e["mesh"])
	for id: String in CommercialLayout.BATCHES+CommercialLayout.NEAR_BATCHES: # 商业街远近景。
		keys.append(id)
	for id: String in UrbanFabric.BATCHES+VerticalLayout.BATCHES+NeonLayout.BATCHES+[VerticalLayout.GROUND,VerticalLayout.CAR]: # 街区合批和垂直交通。
		keys.append(id)
	for flight: Dictionary in NeonLayout.AIR: # 航线对应的载具。
		var id: String=flight["mesh"] # 载具网格名。
		keys.append(id)
	for holo: Dictionary in CommercialLayout.HOLOGRAMS: # 全息广告使用的网格。
		keys.append(holo["mesh"])
	for id: String in ["living_pedestrian","living_escalator","living_escalator_tread","living_city_bus","living_city_taxi","living_city_delivery",
		"living_skywalk_0","living_skywalk_1","living_skywalk_2","living_skyglass_0","living_skyglass_1","living_skyglass_2"]: # 沿街人群、车辆和步行桥的网格。
		keys.append(id)
	keys.append(PrecinctLayout.TRAIN_BODY)
	keys.append(PrecinctLayout.TRAIN_GLASS)
	keys.append(PrecinctLayout.TRAIN_BOGIE)
	keys.append(PrecinctLayout.TRAIN_JOINT)
	for id: String in MESH_IDS: # 城市共用网格。
		keys.append(id)
	for collection: Array in [Layout.BUILDINGS,Layout.INFRA]: # 楼体与基础设施两套布局。
		for entry: Dictionary in collection: # 各段重复引用同一个原型。
			var id: String=entry["id"] # 布局中的网格名。
			keys.append(id)
	for key: String in MEDIA: # 按媒体频道读取灯箱。
		for panel: Array in MEDIA[key]: # 同一频道下的显示面。
			var id: String=panel[0] # 显示面几何名。
			keys.append(id)
	return keys

func _load_mesh(id: String) -> Mesh:
	var packed := load(ART+id+".glb") as PackedScene
	assert(packed!=null,"Missing city mesh: "+id)
	var node := packed.instantiate()
	var result := _extract_mesh(node)
	node.free()
	assert(result!=null,"No mesh: "+id)
	return result

func _extract_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D:
		return (node as MeshInstance3D).mesh
	for child: Node in node.get_children():
		var found := _extract_mesh(child)
		if found!=null:
			return found
	return null

## 使用 [param file] 指定的材质程序。[param relight] 启用本局灯表，
## [param program] 可指定同源的交通程序。返回仅由本场城市持有的材质。
func _material(file: String, relight: bool = true, program: Shader = null) -> ShaderMaterial:
	var result := ShaderMaterial.new() # 各表面各自持有参数，重复引用同一份纹理。
	result.shader = program if program != null else load(SHADERS + file + ".gdshader") as Shader
	if relight:
		result.set_shader_parameter("scene_light_data",_light_texture)
		result.set_shader_parameter("city_volume",_volume)
		result.set_shader_parameter("volume_direction",_volume_direction)
		result.set_shader_parameter("city_period",Layout.PERIOD)
		result.set_shader_parameter("road_irradiance",_road_field)
		if file != "world3d_architecture" or program != null:
			result.set_shader_parameter("precinct_irradiance",_precinct_field)
		if file == "world3d_architecture" and program == null:
			result.set_shader_parameter("baked_irradiance",_irradiance)
		_materials.append(result)
	return result

func _vec3(values: Array) -> Vector3:
	return Vector3(float(values[0]),float(values[1]),float(values[2]))

func _vec4(values: Array) -> Vector4:
	return Vector4(float(values[0]),float(values[1]),float(values[2]),0.0)

## 按原顺序构造并绑定材质。[param budget] 在纹理组之间检查耗时，退场时返回 false。
func _build_materials(budget: AssemblyBudget) -> bool:
	_benchmark_material=_material("world3d_benchmark_pbr")
	for k: String in ["base","normal","arm"]:
		var tex:=load(ART+"benchmark_pbr_"+k+".png") as Texture2D
		assert(tex!=null and tex.get_width()==2048)
		_benchmark_material.set_shader_parameter("pbr_"+k,tex)
	var local:=load(ART+"benchmark_local_light.png") as Texture2D
	assert(local!=null and local.get_width()*local.get_height()>=BenchmarkLayout.RECORDS)
	_benchmark_material.set_shader_parameter("local_light",local)
	var direction:=load(ART+"benchmark_local_direction.png") as Texture2D
	assert(direction!=null and direction.get_size()==local.get_size())
	_benchmark_material.set_shader_parameter("local_direction",direction)
	_benchmark_material.set_shader_parameter("precinct_enabled",true)
	_benchmark_material.set_shader_parameter("media_reflection_enabled",true)
	_commercial.bind(_benchmark_material)
	if not await budget.proceed():
		return false
	var albedo := load(ART+"cine_facade_albedo.webp") as Texture2D
	var normal := load(ART+"cine_facade_normal.webp") as Texture2D
	var mask := load(ART+"cine_facade_mask.png") as Texture2D
	var bounce := load(ART+"cine_facade_bounce.webp") as Texture2D
	var room := load(ART+"cine_facade_room.webp") as Texture2D
	var micro := load(ART+"micro_surface.webp") as Texture2D
	var metal := load(ART+"cine_metal.webp") as Texture2D
	var room_vignettes := load(ART+"metro_room_vignettes.png") as Texture2D
	var urban_light := load(ART+"metro_urban_light.png") as Texture2D
	assert(urban_light!=null,"Urban street irradiance must be baked")
	if not await budget.proceed():
		return false
	_urban_material=_material("world3d_urban_fabric")
	_urban_material.set_shader_parameter("urban_light",urban_light)
	_urban_material.set_shader_parameter("micro_surface",micro)
	_urban_ground=_urban_material.duplicate() as ShaderMaterial
	_urban_ground.set_shader_parameter("ground_plane",true)
	_materials.append(_urban_ground)
	_vertical_material=_material("world3d_vertical_city")
	_vertical_material.set_shader_parameter("micro_surface",micro)
	_ad=load("res://assets/adventure/midnight_city/cinema/gallery_after_hours.webp") as Texture2D
	if not await budget.proceed():
		return false
	_facade_template = _material("world3d_architecture")
	_facade_template.set_shader_parameter("reflection_probes", _reflection_probes)
	_facade_template.set_shader_parameter("reflection_distance", _reflection_distance)
	_facade_template.set_shader_parameter("surface_light", _surface_light)
	_facade_template.set_shader_parameter("news_content", _ad)
	_facade_template.set_shader_parameter("previous_news", _ad)
	# 全路网从同一份源码派生一个交通程序。按网格用途区分，所有画质和机型采用同样的材质。
	if not await budget.proceed():
		return false
	var transport := Shader.new() # 整个路网共享，随最后一份场内材质释放。
	transport.code = "#define CITY_TRANSPORT\n" + _facade_template.shader.code
	for i: int in range(PALETTE.size()): # 只有交通构件按色板直接复用，楼体另有独立参数。
		var material := _material("world3d_architecture", true, transport) # 此程序不读取楼体专属纹理。
		var tone: Color = PALETTE[i] # 当前街区的光色。
		material.set_shader_parameter("vehicle_surface",metal)
		material.set_shader_parameter("district_hue", Vector3(tone.r, tone.g, tone.b))
		material.set_shader_parameter("district_seed", float(i)*0.713)
		_architecture.append(material)
	for material: ShaderMaterial in _architecture + [_facade_template]: # 两种程序用同一组墙面、内景及细节图。
		material.set_shader_parameter("facade_albedo", albedo)
		material.set_shader_parameter("facade_normal", normal)
		material.set_shader_parameter("facade_mask", mask)
		material.set_shader_parameter("facade_bounce", bounce)
		material.set_shader_parameter("facade_room", room)
		material.set_shader_parameter("micro_surface", micro)
		material.set_shader_parameter("room_vignettes", room_vignettes)
	if not await budget.proceed():
		return false
	_road_material=_material("world3d_road")
	_road_material.set_shader_parameter("asphalt_surface",load(ART+"cine_asphalt.webp"))
	if not await budget.proceed():
		return false
	_vehicle_material=_material("world3d_vehicle")
	_boss_material=_material("world3d_vehicle")
	_truck_material=_material("world3d_vehicle")
	var loam := load(ART+"cine_deck_soil.webp") as Texture2D
	for material: ShaderMaterial in [_vehicle_material,_boss_material,_truck_material]:
		material.set_shader_parameter("vehicle_surface",metal)
		material.set_shader_parameter("loam",loam)
		material.set_shader_parameter("grid_half",DeckGeometry.GRID_HALF)
		material.set_shader_parameter("grid_count",Vector2(DeckGeometry.COLUMNS,DeckGeometry.ROWS))
	_truck_material.set_shader_parameter("soil_half",DeckGeometry.MODEL_SOIL_HALF)
	_truck_material.set_shader_parameter("player_truck",true)
	_truck_material.set_shader_parameter("media_reflection_enabled",true)
	_commercial.bind(_truck_material)
	_raider_material=_vehicle_material.duplicate() as ShaderMaterial
	_alarm_material=_vehicle_material.duplicate() as ShaderMaterial
	_materials.append(_raider_material)
	_materials.append(_alarm_material)
	_cross_far_material=_vehicle_material.duplicate() as ShaderMaterial
	_cross_near_material=_vehicle_material.duplicate() as ShaderMaterial
	_cross_far_material.set_shader_parameter("crossing_half",1)
	_cross_near_material.set_shader_parameter("crossing_half",2)
	for cross_material: ShaderMaterial in [_cross_far_material,_cross_near_material]:
		cross_material.set_shader_parameter("crossing_split_z",ForegroundRoad.SPLIT_Z)
		_materials.append(cross_material)
	if not await budget.proceed():
		return false
	_commercial_material=_material("world3d_commercial")
	_commercial.bind(_commercial_material)
	_holo_material=_material("world3d_hologram")
	_holo_material.render_priority=10
	_holo_material.set_shader_parameter("portrait_open",load(ART+"hologram_velvet_open.png"))
	_holo_material.set_shader_parameter("portrait_closed",load(ART+"hologram_velvet_closed.png"))
	_neon_holo_material=_holo_material.duplicate() as ShaderMaterial
	_neon_holo_material.set_shader_parameter("portrait_open",load(ART+"hologram_neon_open.png"))
	_neon_holo_material.set_shader_parameter("portrait_closed",load(ART+"hologram_neon_closed.png"))
	_neon_holo_material.set_shader_parameter("neon_projection",true)
	_neon_holo_material.set_shader_parameter("phase_offset",2.1)
	_materials.append(_neon_holo_material)
	if not await budget.proceed():
		return false
	_life_ped=_material("world3d_pedestrian")
	_life_glass=_material("world3d_transit_glass")
	_life_glass.render_priority=2
	_precinct_body_far=_architecture[3].duplicate() as ShaderMaterial
	_precinct_body_near=_architecture[3].duplicate() as ShaderMaterial
	_precinct_glass_far=_life_glass.duplicate() as ShaderMaterial
	_precinct_glass_near=_life_glass.duplicate() as ShaderMaterial
	_precinct_body_far.set_shader_parameter("transport_kind",5)
	_precinct_body_near.set_shader_parameter("transport_kind",5)
	_precinct_body_far.set_shader_parameter("precinct_train",true)
	_precinct_body_near.set_shader_parameter("precinct_train",true)
	_precinct_body_far.set_shader_parameter("industrial_coherent",true)
	_precinct_body_near.set_shader_parameter("industrial_coherent",true)
	_precinct_body_far.set_shader_parameter("precinct_half",1)
	_precinct_body_near.set_shader_parameter("precinct_half",2)
	_precinct_glass_far.set_shader_parameter("precinct_half",1)
	_precinct_glass_near.set_shader_parameter("precinct_half",2)
	for mat: ShaderMaterial in [_precinct_body_far,_precinct_body_near,_precinct_glass_far,_precinct_glass_near]:
		mat.set_shader_parameter("precinct_enabled",true)
	_precinct_head_far=_precinct_body_far.duplicate() as ShaderMaterial
	_precinct_head_near=_precinct_body_near.duplicate() as ShaderMaterial
	_precinct_head_far.set_shader_parameter("train_leading",true)
	_precinct_head_near.set_shader_parameter("train_leading",true)
	_precinct_static_glass=_life_glass.duplicate() as ShaderMaterial
	_precinct_static_glass.set_shader_parameter("precinct_enabled",true)
	_precinct_structure_material=_architecture[0].duplicate() as ShaderMaterial
	_precinct_structure_material.set_shader_parameter("precinct_enabled",true)
	_precinct_structure_material.set_shader_parameter("industrial_coherent",true)
	_precinct_structure_material.set_shader_parameter("transport_kind",8)
	for material: ShaderMaterial in [_precinct_body_far,_precinct_body_near,_precinct_head_far,_precinct_head_near,
		_precinct_glass_far,_precinct_glass_near,_precinct_static_glass,_precinct_structure_material]:
		material.set_shader_parameter("media_reflection_enabled",true)
		_commercial.bind(material)
	_materials.append(_precinct_structure_material)
	_materials.append_array([_precinct_body_far,_precinct_body_near,_precinct_glass_far,_precinct_glass_near,
		_precinct_head_far,_precinct_head_near,_precinct_static_glass])
	_life_tread=_material("world3d_escalator")
	_life_train=_architecture[3].duplicate() as ShaderMaterial
	_life_train.set_shader_parameter("train_interior",true)
	_materials.append(_life_train)
	if not await budget.proceed():
		return false
	_screen_material=_material("world3d_screen")
	_commercial.bind(_screen_material)
	_screen_material.set_shader_parameter("screen_content",_ad)
	_screen_material.set_shader_parameter("previous_news",_ad)
	_screen_material.set_shader_parameter("news_banner",load(ART+"metro_news_banner.webp"))
	_media_textures["gallery"]=_ad
	for key: String in ["orbit","signal","transit","lux","aurum","aurel","prism","nocturne","orbital"]:
		if not await budget.proceed():
			return false
		_media_textures[key]=load(ART+"metro_ad_"+key+".webp") as Texture2D
	return true

## 每个独立楼体的五个方向性照明探针在离线布局生成时已经求解；
## 所有同周期副本共享同一材质，不进行运行时重新烘焙。
func _baked_material(entry: Dictionary,index: int) -> ShaderMaterial:
	var theme: int=entry["theme"]
	var material := _facade_template.duplicate() as ShaderMaterial # 本楼的烘焙和直播数据。
	var tone: Color = PALETTE[theme] # 保持原有主题色和分楼随机种子。
	material.set_shader_parameter("district_hue", Vector3(tone.r, tone.g, tone.b))
	_materials.append(material)
	material.set_shader_parameter("baked_light_index",index)
	var offset: int=SurfaceLayout.OFFSETS[index]
	material.set_shader_parameter("surface_baked",offset>=0)
	material.set_shader_parameter("surface_offset",maxi(offset,0))
	material.set_shader_parameter("baked_scale",_vec3(entry["s"]))
	material.set_shader_parameter("indexed_semantics",_indexed_models.has(entry["id"]))
	material.set_shader_parameter("baked_bounds_min",_vec3(entry["mesh_min"]))
	material.set_shader_parameter("baked_bounds_max",_vec3(entry["mesh_max"]))
	material.set_shader_parameter("district_seed",float(theme)*0.713+float(index)*0.173)
	var id: String=entry["id"]
	# 独立材质属性只由实际楼体所在区块决定。
	if String(entry.get("visual_district",""))=="neon":
		var hue:=NeonLayout.fixture_hue(float(entry["p"][0]))
		material.set_shader_parameter("neon_district",true)
		material.set_shader_parameter("neon_fixture_hue",Vector3(hue.r,hue.g,hue.b))
		material.set_shader_parameter("district_hue",Vector3(.34,.58,1.0))
	if String(entry["block"]).contains("_front_"):
		_living_facades.append(material)
	if id.begins_with("metro_far_") or id.begins_with("metro_skyline_"):
		material.set_shader_parameter("window_scale",1.10)
		material.set_shader_parameter("room_energy",0.28 if float(entry["p"][2])<-780.0 else 0.42)
	if id=="metro_oldquarter" or id=="metro_deco" or id=="metro_block_shops" or id=="metro_block_finance":
		material.set_shader_parameter("room_energy",0.66)
	if id=="metro_exchange" or id=="metro_block_offices":
		material.set_shader_parameter("room_energy",0.72)
	if id.begins_with("metro_premium_"):
		material.set_shader_parameter("room_energy",0.29 if String(entry["block"]).begins_with("hotel_2_") else (0.64 if id=="metro_premium_media" else 0.43))
	if id.begins_with("metro_mega_"):
		material.set_shader_parameter("room_energy",0.80 if id=="metro_mega_gold" else (0.63 if id=="metro_mega_gateway" else 0.90))
	if id=="metro_district_divider":
		material.set_shader_parameter("room_energy",0.13)
	if MEDIA.has(id):
		var panel: Array=MEDIA[id][0]
		var mesh: Mesh=_meshes[panel[0]]
		var bounds := mesh.get_aabb()
		material.set_shader_parameter("news_facade",true)
		var slot:=_commercial.legacy_slot(index,String(panel[0]))
		if slot>=0:
			_commercial.bind_facade(material,slot)
		material.set_shader_parameter("media_light_center",bounds.get_center())
		material.set_shader_parameter("media_light_extent",bounds.size*Vector3(.73,.80,1.0)+Vector3(1,1,3))
		var content_key: String=entry.get("ad",panel[2])
		if not _media_textures.has(content_key):
			content_key=panel[2]
		var content: Texture2D=_media_textures[content_key]
		material.set_meta("default_content",content)
		material.set_shader_parameter("news_content",content)
		material.set_shader_parameter("previous_news",content)
		if bool(entry.get("live",false)):
			_news_materials.append(material)
	return material

func _new_view(size: Vector2i,transparent: bool=false,own_world: bool=true) -> SubViewport:
	var view := SubViewport.new()
	view.size=size
	view.transparent_bg=transparent
	view.gui_disable_input=true
	view.own_world_3d=own_world
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED # 视口全部接好后由建场末尾及 set_reduced 一并开启。
	add_child(view)
	return view

func _new_camera(view: SubViewport,mirror: bool=false,layers_mask: int=LOCAL_MASK|ROAD_MASK) -> Camera3D:
	var camera := Camera3D.new()
	camera.position=Vector3(0,-CAMERA_HEIGHT if mirror else CAMERA_HEIGHT,0)
	camera.rotation_degrees=Vector3(CAMERA_PITCH if mirror else -CAMERA_PITCH,0,0)
	camera.fov=rad_to_deg(2.0*atan(VIEW.y*0.5/FOCAL))
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.near=0.40
	camera.far=3600.0
	camera.cull_mask=layers_mask
	view.add_child(camera)
	camera.make_current()
	return camera

func _new_city_camera(view: SubViewport) -> Camera3D:
	var camera := Camera3D.new()
	camera.position=_registered_city_origin()
	camera.rotation_degrees=Vector3(CITY_CAMERA_PITCH,0,0)
	camera.fov=rad_to_deg(2.0*atan(CITY_HEIGHT*0.5/CITY_FOCAL))
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.near=1.2
	camera.far=3600.0
	camera.cull_mask=0
	view.add_child(camera)
	camera.make_current()
	return camera

func _view_sprite(view: SubViewport,depth: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture=view.get_texture()
	sprite.centered=false
	sprite.scale=VIEW/Vector2(view.size)
	sprite.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.z_index=depth
	add_child(sprite)
	return sprite

## Linear-light optical passes, with explicit texture dependencies. The
## viewport sizes stay small on both desktop and mobile.
func _near_optical_pass(source: SubViewport, size: Vector2i, shader_name: String, pass_name: String) -> Dictionary:
	var view:=_new_view(size,false,false)
	view.name=pass_name
	view.disable_3d=true
	var sprite:=Sprite2D.new()
	sprite.centered=false
	sprite.texture=source.get_texture()
	sprite.scale=Vector2(size)/Vector2(source.size)
	var material:=_material(shader_name,false)
	sprite.material=material
	view.add_child(sprite)
	_near_optical_views.append(view)
	return {"view":view,"material":material}

func _build_near_optics() -> void:
	var extract:=_near_optical_pass(_foreground,Vector2i(356,200),"world3d_near_highlights","NearSourceRadiance")
	var extract_mat: ShaderMaterial=extract["material"]
	extract_mat.set_shader_parameter("shutter_center",_foreground.get_texture())
	extract_mat.set_shader_parameter("shutter_before",_shutter_views[0].get_texture())
	extract_mat.set_shader_parameter("shutter_after",_shutter_views[1].get_texture())
	var horizontal:=_near_optical_pass(extract["view"],Vector2i(356,200),"world3d_near_gaussian","NearSoftFocusH")
	var hmat: ShaderMaterial=horizontal["material"]
	hmat.set_shader_parameter("axis",Vector2(1,0))
	hmat.set_shader_parameter("radius",1.65)
	var vertical:=_near_optical_pass(horizontal["view"],Vector2i(356,200),"world3d_near_gaussian","NearSoftFocusV")
	var vmat: ShaderMaterial=vertical["material"]
	vmat.set_shader_parameter("axis",Vector2(0,1))
	vmat.set_shader_parameter("radius",1.35)
	var broad:=_near_optical_pass(vertical["view"],Vector2i(178,100),"world3d_near_glare","NearVeilingGlare")
	_near_material.set_shader_parameter("near_soft", (vertical["view"] as SubViewport).get_texture())
	_near_material.set_shader_parameter("near_wide", (broad["view"] as SubViewport).get_texture())

## 用 [param budget] 隔开各组渲染目标的申请。全部连好前不启用更新，退场时返回 false。
func _build_viewports(budget: AssemblyBudget) -> bool:
	# 近端透明缓冲只绘制公路和车辆。城市摄影机不是第二套城市，
	# 而是同一个世界内的另一台镜头，路缘几何天然遮住两者交界。
	_main=_new_view(PIXELS if OS.has_feature("mobile") else MAIN_HIGH,false)
	_main.name="UnifiedCinematicRadiance"
	_main.msaa_3d=Viewport.MSAA_2X
	_main_scene=Node3D.new()
	_main_scene.name="CinematicCitySpace"
	_main.add_child(_main_scene)
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode=Environment.BG_CLEAR_COLOR
	world_environment.environment=environment
	_main_scene.add_child(world_environment)
	_camera=_new_camera(_main,false,MAIN_GEOMETRY | CITY_EXPOSURE_MASK)
	_camera.far=9000.0
	_city=_new_view(CITY_MOBILE if OS.has_feature("mobile") else CITY_HIGH,false,false)
	_city.name="CityLensReference"
	_city.render_target_update_mode=SubViewport.UPDATE_DISABLED
	_city.world_3d=_main.find_world_3d()
	_city.msaa_3d=Viewport.MSAA_2X
	_city_camera=_new_city_camera(_city)
	if not await budget.proceed():
		return false
	_reflection=_new_view(MIRROR_SIZE,true,false)
	_reflection.name="UnifiedHybridReflection"
	_reflection.world_3d=_main.find_world_3d()
	_reflection_camera=_new_camera(_reflection,true,LOCAL_MASK|FOREGROUND_MASK|CITY_MASK|CITY_EXPOSURE_MASK|REFLECTED_CITY_MASK)
	# 保持原来的镜面焦距、水平范围和像素中心，沿原视锥上边缘切出道路能读取的行。
	var mirror_step := _reflection_camera.near * VIEW.x / (FOCAL * MIRROR_SIZE.x) # 近平面每镜面像素对应的米数。
	var shift := (VIEW.y * MIRROR_SIZE.x / VIEW.x - MIRROR_SIZE.y) * 0.5 # 裁去无用下沿后光心的像素偏移。
	_reflection_camera.set_frustum(MIRROR_SIZE.y * mirror_step, Vector2(0.0, shift * mirror_step), _reflection_camera.near, 9000.0)
	_road_material.set_shader_parameter("reflection_image",_reflection.get_texture())
	# All reflected geometry shares the same projected depth and screen
	# coordinates. The road shader flips the mirror vertically once.
	# A single depth-reconstructed post-process for the city and its mirrored
	# projection. The board camera and near three-sample shutter stay separate.
	_city_exposure=ShaderMaterial.new()
	_city_exposure.shader=load(SHADERS+"world3d_city_exposure.gdshader") as Shader
	_city_exposure.render_priority=-120 # Resolve opaque motion before real transparent city media.
	var exposure_quad := MeshInstance3D.new()
	var exposure_mesh := QuadMesh.new()
	exposure_mesh.size=Vector2(2,2)
	exposure_quad.mesh=exposure_mesh
	exposure_quad.material_override=_city_exposure
	exposure_quad.layers=CITY_EXPOSURE_MASK
	exposure_quad.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	exposure_quad.extra_cull_margin=10000.0
	exposure_quad.name="CityDepthExposure"
	_main_scene.add_child(exposure_quad)
	if not await budget.proceed():
		return false
	_bloom=_new_view(Vector2i(266,150),false,false)
	_bloom.name="LinearOpticalHighlights"
	_bloom.disable_3d=true
	var blur := Sprite2D.new()
	blur.texture=_main.get_texture()
	blur.centered=false
	blur.scale=Vector2(_bloom.size)/Vector2(_main.size)
	blur.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	_bloom_material=_material("world3d_bloom",false)
	blur.material=_bloom_material
	_bloom.add_child(blur)
	_bloom_wide=_new_view(Vector2i(133,75),false,false)
	_bloom_wide.name="BroadOpticalScattering"
	_bloom_wide.disable_3d=true
	var wide := Sprite2D.new()
	wide.texture=_bloom.get_texture()
	wide.centered=false
	wide.scale=Vector2(_bloom_wide.size)/Vector2(_bloom.size)
	wide.material=_material("world3d_bloom_wide",false)
	_bloom_wide.add_child(wide)
	_main_sprite=_view_sprite(_main,-20)
	_film_material=_material("world3d_film",false)
	_configure_lens(_film_material)
	_configure_lens(_bloom_material)
	_film_material.set_shader_parameter("bloom_image",_bloom.get_texture())
	_film_material.set_shader_parameter("bloom_wide",_bloom_wide.get_texture())
	_main_sprite.material=_film_material
	# 极近景独立快门采样，只覆盖画面最下端，不污染游戏棋盘。
	if not await budget.proceed():
		return false
	_foreground=_new_view(PIXELS,true,false)
	_foreground.name="PhysicalForeground"
	_near_scene=Node3D.new()
	_foreground.world_3d=_main.find_world_3d()
	_main_scene.add_child(_near_scene)
	_foreground_camera=_new_camera(_foreground,false,FOREGROUND_MASK)
	_foreground.msaa_3d=Viewport.MSAA_2X
	# Two actual sub-exposures render the same geometry at earlier/later
	# positions in the shutter interval. They do not affect city/deck/HUD.
	if not await budget.proceed():
		return false
	for mask: int in SHUTTER_MASKS:
		var sample := _new_view(Vector2i(711,400),true,false)
		sample.name="PhysicalShutter%d"%mask
		sample.world_3d=_main.find_world_3d()
		sample.msaa_3d=Viewport.MSAA_2X
		_new_camera(sample,false,mask)
		_shutter_views.append(sample)
	_near_sprite=_view_sprite(_foreground,10)
	_near_material=_material("world3d_foreground",false)
	_near_sprite.material=_near_material
	_near_material.set_shader_parameter("shutter_center",_foreground.get_texture())
	_near_material.set_shader_parameter("shutter_before",_shutter_views[0].get_texture())
	_near_material.set_shader_parameter("shutter_after",_shutter_views[1].get_texture())
	_build_near_optics()
	# True near occluders can briefly pass across the battle, but never across
	# the input/UI layers (cards=8, raised cards=10, HUD=50).
	if not await budget.proceed():
		return false
	var occlusion_canvas := CanvasLayer.new()
	occlusion_canvas.name="MidnightNearOcclusion"
	occlusion_canvas.layer=3
	occlusion_canvas.follow_viewport_enabled=true
	add_child(occlusion_canvas)
	var back := BackBufferCopy.new()
	back.name="MidnightForegroundUnderlay"
	back.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT
	back.z_index=9
	occlusion_canvas.add_child(back)
	_near_sprite.reparent(occlusion_canvas,false)
	return true

## A rectilinear secondary lens with an analytically registered physical
## curb line. The entire X line on the curb has the same screen X and Y
## in both views; no nonlinear warping of architecture or screens.
func _registered_city_origin(focal: float = CITY_FOCAL, tilt_degrees: float = CITY_CAMERA_PITCH) -> Vector3:
	var pitch := deg_to_rad(CAMERA_PITCH)
	var main_depth := CAMERA_HEIGHT*sin(pitch)-ROAD_EDGE_Z*cos(pitch)
	var city_depth := main_depth*focal/FOCAL
	var up := (CITY_HEIGHT*0.5-LENS_SEAM)*city_depth/focal
	var tilt := deg_to_rad(tilt_degrees)
	return Vector3(0.0,-city_depth*sin(tilt)-up*cos(tilt),ROAD_EDGE_Z+city_depth*cos(tilt)-up*sin(tilt))

func quiet_route_weight(route: float) -> float:
	return float(ArtDirection.sample(route)["quiet"])

func _apply_cinematic_lens(route: float) -> void:
	var focal: float=CITY_FOCAL
	var tilt: float=CITY_CAMERA_PITCH
	for beat: Dictionary in Layout.CINEMATIC_BEATS:
		var distance := absf(fposmod(float(beat["x"])+route+Layout.PERIOD*.5,Layout.PERIOD)-Layout.PERIOD*.5)
		var weight := 1.0-smoothstep(12.0,float(beat["width"]),distance)
		focal=lerpf(focal,float(beat["focal"]),weight)
		tilt=lerpf(tilt,float(beat["tilt"]),weight)
	# The actual landmark lens is still the anchor. Final shot profiles
	# shape the intervening shots without changing the deck registration.
	focal=lerpf(focal,float(_art["focal"]),.82)
	tilt=lerpf(tilt,float(_art["tilt"]),.88)
	tilt = _drift.tilt_for(route, tilt)
	if absf(focal-_city_focal_now)<.005 and absf(tilt-_city_tilt_now)<.0001:
		return
	_city_focal_now=focal
	_city_tilt_now=tilt
	var origin := _registered_city_origin(focal,tilt)
	_city_camera.position=origin
	_city_camera.rotation_degrees=Vector3(tilt,0,0)
	_city_camera.fov=rad_to_deg(2.0*atan(CITY_HEIGHT*.5/focal))

func _configure_lens(material: ShaderMaterial) -> void:
	pass # Main radiance now uses one projection-aware depth buffer.

func _spawn(id: String,parent: Node3D,pos: Vector3,s: Vector3,material: ShaderMaterial,layers_mask: int=CITY_MASK) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name=id
	node.mesh=_meshes[id] as Mesh
	node.material_override=material
	node.position=pos
	node.scale=s
	node.layers=layers_mask
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	if _pending_hologram == null and material != null and material.render_priority > 0 and material.shader != null:
		if material.shader.resource_path == SHADERS + "world3d_hologram.gdshader":
			_pending_hologram = node
	return node


## 在城市首帧让 [param figure] 的真实材质进入渲染队列，仍由原镜头裁剪几何。
## 等到绘制前才扩大 CPU 边界，避免影响建场时的快门副本。退出时不持有独立资源。
func _prime_city_media(figure: GeometryInstance3D) -> void:
	if not is_instance_valid(figure) or not figure.is_inside_tree():
		return
	RenderingServer.frame_post_draw.connect(_restore_media_margin.bind(figure, figure.extra_cull_margin), CONNECT_ONE_SHOT)
	figure.extra_cull_margin = _camera.far


## 首帧结束后将 [param figure] 的额外余量恢复为原值 [param margin]，单位为米。
func _restore_media_margin(figure: GeometryInstance3D, margin: float) -> void:
	if is_instance_valid(figure):
		figure.extra_cull_margin = margin

func _plane(parent: Node3D,size: Vector2,pos: Vector3,material: ShaderMaterial,layers_mask: int) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size=size
	var node := MeshInstance3D.new()
	node.mesh=mesh
	node.position=pos
	node.material_override=material
	node.layers=layers_mask
	parent.add_child(node)
	return node

func _quad(parent: Node3D,size: Vector2,pos: Vector3,material: ShaderMaterial,layers_mask: int) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size=size
	var node := MeshInstance3D.new()
	node.mesh=mesh
	node.position=pos
	node.material_override=material
	node.layers=layers_mask
	parent.add_child(node)
	return node

func _track(parent: Node3D,period: float,center: float=0.0) -> Array[Node3D]:
	var copies: Array[Node3D]=[]
	for i: int in range(3):
		var part := Node3D.new()
		parent.add_child(part)
		copies.append(part)
	_tracks.append({"nodes":copies,"period":period,"center":center})
	return copies

func _add_lamp(list: Array[Dictionary],owner: Node3D,pos: Vector3,color: Color,radius: float,energy: float,haze: float,shadow: bool) -> void:
	list.append({"owner":owner,"offset":pos,"color":color,"radius":radius,
		"energy":energy,"haze":haze,"shadow":shadow,"dynamic":false})

## 登记 [param node] 在本地街区的中心。它的旋转与缩放在建场后固定。
func _block(node: MeshInstance3D) -> void:
	var bounds := node.mesh.get_aabb() # 真实楼体的网格范围。
	var part := node.get_parent() as Node3D # 同一个地块的楼体连续创建。
	if _block_rows.is_empty() or _block_rows[-1].part != part:
		var row := BlockRow.new() # 保持周期副本之间的原始顺序。
		row.part = part
		row.first = _occluders.size()
		_block_rows.append(row)
	_block_rows[-1].local_x.append((node.transform * bounds.get_center()).x)
	_occluders.append({"node":node,"center":bounds.get_center(),"half":bounds.size*0.5})

func _screen_on(parent: MeshInstance3D,id: String,entry: Dictionary,owner: int) -> void:
	for panel: Array in MEDIA[id]:
		var panel_id: String=panel[0]
		var content_key: String=entry.get("ad",panel[2]) if bool(panel[3]) else panel[2]
		if not _media_textures.has(content_key):
			content_key=panel[2]
		var live: bool=bool(panel[3]) and bool(entry.get("live",false))
		var slot:=_commercial.legacy_slot(owner,panel_id)
		var material_key: String=panel_id+"|"+str(owner)+("|live" if live else "|ad")
		var material: ShaderMaterial
		if _panel_materials.has(material_key):
			material=_panel_materials[material_key]
		else:
			material=_screen_material.duplicate() as ShaderMaterial
			_commercial.bind(material)
			var content: Texture2D=_media_textures[content_key]
			material.set_shader_parameter("screen_content",content)
			material.set_shader_parameter("previous_news",content)
			material.set_shader_parameter("panel_aspect",float(panel[1]))
			material.set_shader_parameter("commercial_slot",slot)
			material.set_shader_parameter("live_feed",false)
			material.set_shader_parameter("panel_luminance",1.30 if live else (1.32 if bool(panel[3]) else .78))
			material.set_meta("default_content",content)
			_panel_materials[material_key]=material
			_materials.append(material)
			if live:
				_live_media.append(material)
		var surface := _spawn(panel_id,parent,Vector3.ZERO,Vector3.ONE,material,CITY_MASK)
		if live:
			_screens.append(surface)

func _transport_material(id: String) -> ShaderMaterial:
	if id.begins_with("metro_precinct_"):
		return _precinct_structure_material
	if _transport_materials.has(id):
		return _transport_materials[id]
	# Real lower streets, their paint, stone edges and lamp housings all
	# receive the same metric low-altitude field as the adjacent city fabric.
	if id=="metro_lower_avenue" or id=="metro_landmark_avenue":
		var road_surface:=_urban_material.duplicate() as ShaderMaterial
		road_surface.set_shader_parameter("avenue_lamp_offset",8.14 if id=="metro_landmark_avenue" else 5.513)
		_materials.append(road_surface)
		_transport_materials[id]=road_surface
		return road_surface
	if id=="metro_landmark_plaza" or id.begins_with("metro_collector_"):
		_transport_materials[id]=_urban_material
		return _urban_material
	var material := _architecture[0].duplicate() as ShaderMaterial
	_materials.append(material)
	var kind := 0
	if id=="metro_lower_avenue":kind=1
	elif id=="metro_landmark_avenue":kind=6
	elif id.begins_with("metro_collector_"):kind=7
	elif id=="metro_parallel_span":kind=2
	elif id=="metro_ramp":kind=3
	elif id.begins_with("metro_cross_"):kind=4
	elif id.begins_with("metro_near_") or id=="metro_sensor" or id=="cine_roadside_service":kind=5
	if kind==4 or kind==5:
		material.set_shader_parameter("industrial_coherent",true)
		material.set_shader_parameter("media_reflection_enabled",true)
		_commercial.bind(material)
	material.set_shader_parameter("transport_kind",kind)
	_transport_materials[id]=material
	return material

func _add_network_car(part: Node3D,path: PackedVector3Array,offset: float,rate: float,kind: int=0,scale_value: float=1.0,vehicle_id: String="sedan") -> void:
	var node := _spawn(vehicle_id,part,path[0],Vector3.ONE*scale_value,_cross_far_material if kind==2 else _vehicle_material,CITY_MASK)
	node.set_meta("vehicle_kind",vehicle_id)
	var near_node: MeshInstance3D=null
	if kind==2:
		near_node=_spawn(vehicle_id,part,path[0],Vector3.ONE*scale_value,_cross_near_material,FOREGROUND_MASK)
		near_node.set_meta("vehicle_kind",vehicle_id)
		near_node.hide()
	_metro.add_vehicle(node,path,offset,rate,kind,near_node)

# Immutable repeated infrastructure is grouped in spatial chunks. Foreground
# geometry remains independent for true shutter samples and collision-free
# dynamic lighting. Each batch preserves local mesh coordinates and materials.
func _batch_static(parent: Node3D,id: String,positions: Array[Vector3],material: ShaderMaterial) -> void:
	for first: int in range(0,positions.size(),12):
		var count := mini(12,positions.size()-first)
		var instances := MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.mesh=_meshes[id]
		instances.instance_count=count
		for i: int in range(count):
			instances.set_instance_transform(i,Transform3D(Basis.IDENTITY,positions[first+i]))
		var batch := MultiMeshInstance3D.new()
		batch.name=id+"_batch"
		batch.multimesh=instances
		batch.material_override=material
		batch.layers=CITY_MASK
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(batch)

func _build_network(part: Node3D) -> void:
	var parallel: Array[Vector3]=[]
	for entry: Dictionary in Layout.INFRA:
		var id: String=entry["id"]
		# 下沉站点的旧平面大道由真实架空道路整体取代。
		if id=="metro_landmark_avenue" and VerticalLayout.UPPER.has(str(int(entry["p"][0]))):
			continue
		if id=="metro_parallel_span":
			parallel.append(_vec3(entry["p"]))
		elif id.begins_with("metro_skywalk_"):
			var suffix:=id.get_slice("_",2)
			_spawn("living_skywalk_"+suffix,part,_vec3(entry["p"]),_vec3(entry["s"]),_transport_material(id),CITY_MASK)
			_spawn("living_skyglass_"+suffix,part,_vec3(entry["p"]),_vec3(entry["s"]),_life_glass,CITY_MASK)
		else:
			var material:=_precinct_static_glass if bool(entry.get("glass",false)) else _transport_material(id)
			var key:=id+":"+str(int(entry["p"][0]))
			if _benchmark_assets.has(key):
				var benchmark_id: String=_benchmark_assets[key]
				var node:=_spawn(benchmark_id,part,_vec3(entry["p"]),_vec3(entry["s"]),_benchmark_material,int(entry["mask"]))
				_benchmark_pairs.append({"node":node,"original_mesh":_meshes[id],"original_material":material,"mesh":_meshes[benchmark_id]})
			else:
				_spawn(id,part,_vec3(entry["p"]),_vec3(entry["s"]),material,int(entry["mask"]))
	_batch_static(part,"metro_parallel_span",parallel,_transport_material("metro_parallel_span"))
	# Ground-level boulevards, each with a two-lane closed circulation path.
	for x: float in Layout.ROAD_CORRIDORS:
		# 跨线引桥接管原大道前半段；下层车辆只在真实未占用的道路循环。
		var start_z:=ForegroundRoad.FAR_Z-25.0 if x in CROSSINGS else -85.0
		var line := PackedVector3Array([Vector3(x,Layout.CITY_Y+.06,start_z),Vector3(x,Layout.CITY_Y+.06,-729)])
		var loop := MetroTraffic.loop_lanes(line,2.4)
		for i: int in range(4):
			var vehicle_id: String=["living_city_taxi","sedan","living_city_delivery","sedan"][i]
			_add_network_car(part,loop,float(i)*320.0+absf(x)*.7,.54,0,.92,vehicle_id)
	# Landmark avenues and cross collectors form the same connected ground net.
	for x: float in Layout.VISTAS:
		var line := PackedVector3Array([Vector3(x,Layout.CITY_Y+.06,-85),Vector3(x,Layout.CITY_Y+.06,-589)])
		# 所有新上层道路复用其离线网格中心线；旧城区保持原路径。
		var key:=str(int(x))
		var count:=3
		if VerticalLayout.UPPER.has(key):
			line.clear()
			for point: Array in VerticalLayout.UPPER[key]:
				if float(point[2])<=-84.0 and float(point[2])>=-590.0:
					line.append(_vec3(point)+Vector3.UP*.035)
			count=5
		var loop := MetroTraffic.loop_lanes(line,3.25 if count==5 else 3.3)
		for i: int in range(count):
			var vehicle_id: String=["living_city_bus","living_city_taxi","sedan"][i%3]
			_add_network_car(part,loop,float(i)*(1060.0/float(count) if count==5 else 320.0)+absf(x)*.7,.48,0,.87,vehicle_id)
	for z: float in Layout.COLLECTORS:
		for direction: float in [-1.0,1.0]:
			var line := PackedVector3Array([Vector3(-Layout.PERIOD*.5*direction,Layout.CITY_Y+.06,z+direction*2.4),Vector3(Layout.PERIOD*.5*direction,Layout.CITY_Y+.06,z+direction*2.4)])
			for i: int in range(4):
				var vehicle_id: String=["living_city_delivery","living_city_taxi","sedan","living_city_bus"][i]
				_add_network_car(part,line,float(i)*Layout.PERIOD/4.0+absf(z)*.7,.47,1,.84,vehicle_id)
	# Adjacent raised roadway: two directions and periodic copies guarantee
	# physical continuity at the route seam.
	for direction: float in [-1.0,1.0]:
		var line := PackedVector3Array([Vector3(-Layout.PERIOD*0.5*direction,-4.94,-72+direction*1.6),Vector3(Layout.PERIOD*0.5*direction,-4.94,-72+direction*1.6)])
		for i: int in range(16):
			_add_network_car(part,line,float(i)*Layout.PERIOD/16.0+35*direction,.73,1,.89)
	# Ramps follow the exact points used by the geometry builder, extended
	# onto the connected avenue and parallel road before a turn.
	for x: float in RAMPS:
		var line := PackedVector3Array([Vector3(x,Layout.CITY_Y+.06,-178)])
		for i: int in range(31):
			var t := float(i)/30.0
			var angle := t*PI*.5
			line.append(Vector3(x+37*(1-cos(angle)),lerpf(Layout.CITY_Y,-5.0,t)+.06,-152+80*sin(angle)))
		line.append(Vector3(x+57,-4.94,-72))
		var loop := MetroTraffic.loop_lanes(line,1.35)
		_add_network_car(part,loop,absf(x)*.31,.33,0,.84)
		_add_network_car(part,loop,90+absf(x)*.31,.33,0,.84)
	# A separate stream crosses above the player's expressway and descends
	# through the actual city approach. Its short close passage is intentional.
	for x: float in CROSSINGS:
		var line := PackedVector3Array()
		for station: Array in ForegroundRoad.CENTERLINE:
			var z:=float(station[2])
			if z>ForegroundRoad.FAR_Z+3.0 and z<ForegroundRoad.END_Z-3.0:
				line.append(Vector3(x,float(station[1]),z))
		var loop := MetroTraffic.loop_lanes(line,ForegroundRoad.LANE)
		var length:=0.0
		for i: int in range(1,loop.size()):
			length+=loop[i-1].distance_to(loop[i])
		for i: int in range(4):
			_add_network_car(part,loop,length*(float(i)+.25)/4.0+absf(x)*.43,
				ForegroundRoad.CAR_RATE,2,ForegroundRoad.CAR_SCALE)

## 按布局生成真实街区。由 [param budget] 在建筑和道路组之间检查耗时，退场时返回 false。
func _build_city(budget: AssemblyBudget) -> bool:
	var sky_material := _material("world3d_sky") # 投影从共用灯表取镜头参数，天空仍独立着色。
	var sky := _quad(_main_scene, Vector2(2.0, 2.0), Vector3(0.0, 0.0, -1850.0), sky_material, CITY_MASK) # 主镜头与城市反射共用的裁剪空间天空。
	sky.name = "CinematicSkybox"
	sky.extra_cull_margin = _camera.far # 顶点由着色器覆盖整个视口，让 CPU 在两路镜头中始终保留此网格。
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 不再使用贯穿下沉城区的完整地面；分区地表与城市周期一同移动。
	# 同一实际地面高程、同一周期中的四个手工组织的街区。
	# 静态探针与真实布局一起生成，绝不由屏幕 y 反推建筑地基。
	var building_materials: Array[ShaderMaterial]=[]
	for index: int in range(Layout.BUILDINGS.size()):
		if not await budget.proceed():
			return false
		building_materials.append(_baked_material(Layout.BUILDINGS[index],index))
	for part: Node3D in _track(_main_scene,Layout.PERIOD):
		if not await budget.proceed():
			return false
		_spawn(VerticalLayout.GROUND,part,Vector3.ZERO,Vector3.ONE,_urban_ground,CITY_MASK)
		for batch: String in VerticalLayout.BATCHES:
			_spawn(batch,part,Vector3.ZERO,Vector3.ONE,_vertical_material,CITY_MASK)
		_vertical_traffic.build(part,_meshes[VerticalLayout.CAR] as Mesh,_vertical_material)
		for index: int in range(Layout.BUILDINGS.size()):
			var entry: Dictionary=Layout.BUILDINGS[index]
			var id: String=entry["id"]
			var pos := _vec3(entry["p"])
			var tower := _spawn(id,part,pos,_vec3(entry["s"]),building_materials[index])
			if pos.z>-650.0:
				_block(tower)
			if MEDIA.has(id):
				_screen_on(tower,id,entry,index)
		for batch: String in CommercialLayout.BATCHES:
			_spawn(batch,part,Vector3.ZERO,Vector3.ONE,_commercial_material,CITY_MASK)
		for batch: String in CommercialLayout.NEAR_BATCHES:
			_spawn(batch,part,Vector3.ZERO,Vector3.ONE,_commercial_material,FOREGROUND_MASK)
		for batch: String in NeonLayout.BATCHES:
			_spawn(batch,part,Vector3.ZERO,Vector3.ONE,_vertical_material,CITY_MASK)
		_neon_air.build(part,_meshes,_vertical_material)
		for holo: Dictionary in CommercialLayout.HOLOGRAMS:
			var hologram_material:=_neon_holo_material if String(holo.get("portrait","velvet"))=="neon" else _holo_material
			var dimensions: Array=holo["size"]
			hologram_material.set_shader_parameter("holo_size",Vector2(float(dimensions[0]),float(dimensions[1])))
			var figure:=_spawn(String(holo["mesh"]),part,_vec3(holo["p"]),Vector3.ONE,hologram_material,CITY_MASK)
			figure.extra_cull_margin=5.0
		if not await budget.proceed():
			return false
		_build_network(part)
		_precinct_transit.build(part,_meshes,[_precinct_head_far,_precinct_head_near],
			[_precinct_body_far,_precinct_body_near],[_precinct_glass_far,_precinct_glass_near])
		_life.build_population(part)
		_life.build_escalators(part,_architecture[3])
		for batch: String in UrbanFabric.BATCHES:
			_spawn(batch,part,Vector3.ZERO,Vector3.ONE,_urban_material,CITY_MASK)
			_urban_batch_count+=1
		_register_strip(part, building_materials)
	# The tracks and all support footings share the authored city period.
	for part: Node3D in _track(_main_scene,Layout.PERIOD):
		if not await budget.proceed():
			return false
		_bridge_nodes.append(part)
		var spans: Array[Vector3]=[]
		var supports: Array[Vector3]=[]
		for x: float in Layout.RAIL_SPANS:
			spans.append(Vector3(x,Layout.RAIL_Y,Layout.RAIL_Z))
		for x: float in Layout.RAIL_SUPPORTS:
			supports.append(Vector3(x,Layout.RAIL_Y,Layout.RAIL_Z))
		_batch_static(part,"cine_rail_span",spans,_architecture[3])
		_batch_static(part,"cine_rail_support",supports,_architecture[3])
		for i: int in range(3):
			var train := _spawn("train",part,Vector3(0,Layout.RAIL_Y+0.11,Layout.RAIL_Z),Vector3.ONE,_life_train)
			train.set_meta("rail_offset",float(i)*Layout.PERIOD/3.0)
			_trains.append(train)
	# 近端街灯和路缘属于近端相机，也参与真正的镜面反射。
	for part: Node3D in _track(_main_scene,96.0):
		if not await budget.proceed():
			return false
		for i: int in range(4):
			var x := -36.0+float(i)*24.0
			_spawn("cine_highway_deck",part,Vector3(x,0,-53.5),Vector3.ONE,_architecture[3],CITY_MASK|LOCAL_MASK)
			_spawn("street_edge",part,Vector3(x,-0.02,-63.1),Vector3(1,0.82,0.82),_architecture[3],LOCAL_MASK)
			# Each reusable fixture owns its material, but never allocates it in travel.
			var fixture := _architecture[3].duplicate() as ShaderMaterial
			fixture.set_shader_parameter("route_fixture",true)
			_materials.append(fixture)
			_spawn("street_fixture",part,Vector3(x+2.0,0.0,-63.35),Vector3(1,0.88,1),fixture,LOCAL_MASK)
			_add_lamp(_road_lamps,part,Vector3(x+2.55,3.79,-62.27),Color.WHITE,15.5,3.0,0.025,true)
			_road_lamps[-1]["fixture"]=fixture
			_road_fixture_cells.append(-2147483648)
	return true

# Real world coordinates, before the camera-relative track translation.
# Interpolate only across a district boundary (street junction), not over time.
func _sync_road_fixtures(route: float) -> void:
	for i: int in range(_road_lamps.size()):
		var lamp: Dictionary=_road_lamps[i]
		var world_x := _lamp_world(lamp).x-route
		var cell := roundi(world_x)
		if _road_fixture_cells[i]==cell:
			continue
		_road_fixture_cells[i]=cell
		var x := fposmod(float(cell)+Layout.PERIOD*.5,Layout.PERIOD)-Layout.PERIOD*.5
		var band := 0
		for boundary: float in Layout.ROAD_CORRIDORS:
			if x>=boundary:
				band+=1
		var profile: Dictionary=Layout.ROAD_LIGHTS[band]
		var hue := Color(String(profile["color"]))
		var energy: float=float(profile["energy"])
		for j: int in range(Layout.ROAD_CORRIDORS.size()):
			var boundary: float=Layout.ROAD_CORRIDORS[j]
			if absf(x-boundary)<24.0:
				var left: Dictionary=Layout.ROAD_LIGHTS[j]
				var right: Dictionary=Layout.ROAD_LIGHTS[j+1]
				var t := smoothstep(boundary-24.0,boundary+24.0,x)
				hue=Color(String(left["color"])).lerp(Color(String(right["color"])),t)
				energy=lerpf(float(left["energy"]),float(right["energy"]),t)
				break
		# 霓虹灯具只在实际街区内渐变；周期接缝处恢复原光色。
		var neon_weight:=NeonLayout.weight_x(x)
		if neon_weight>.001:
			hue=hue.lerp(NeonLayout.fixture_hue(x),neon_weight*.88)
			energy=lerpf(energy,2.55,neon_weight)
		lamp["color"]=hue
		lamp["energy"]=energy
		var material: ShaderMaterial=lamp["fixture"]
		material.set_shader_parameter("district_hue",Vector3(hue.r,hue.g,hue.b))
		material.set_shader_parameter("fixture_radiance",energy*1.6)

func _build_road() -> void:
	_road=_plane(_main_scene,Vector2(700.0,19.4),Vector3(0,0,-53.5),_road_material,ROAD_MASK)
	_road.name="WetExpresswayRadiance"

func _build_vehicles() -> void:
	# 在真实近端镜头内校准游戏台面四角。游戏网格仍是固定逻辑，
	# 但缝隙、泥土及浅浮雕全部在车辆表面材质中完成。
	_truck=_spawn("convoy_player",_main_scene,DeckGeometry.TRUCK_POSITION,
		DeckGeometry.TRUCK_SCALE,_truck_material,LOCAL_MASK)
	_raider=_spawn("convoy_raider",_main_scene,DeckGeometry.TRUCK_POSITION+Vector3(DeckGeometry.RAIDER_FRONT_X+24.0,0,0),Vector3.ONE,_raider_material,LOCAL_MASK)
	_boarding_bridge=_spawn("convoy_bridge",_main_scene,DeckGeometry.TRUCK_POSITION+Vector3(DeckGeometry.BOARDING_HINGE_X,DECK_HEIGHT,0),Vector3(0.001,1,1),_vehicle_material,LOCAL_MASK)
	_boarding_bridge.visible=false
	_convoy_alarm=_spawn("convoy_alarm",_main_scene,DeckGeometry.TRUCK_POSITION,Vector3.ONE,_alarm_material,LOCAL_MASK)
	_convoy_alarm.visible=false
	_convoy_sparks = ConvoySparks.new()
	_main_scene.add_child(_convoy_sparks)
	_convoy_sparks.position=DeckGeometry.TRUCK_POSITION
	_convoy_sparks.setup(_vehicle_material)
	_traffic=_spawn("sedan",_main_scene,Vector3(25,0,-61.2),Vector3.ONE,_vehicle_material,LOCAL_MASK)
	_boss=_spawn("boss_car",_main_scene,Vector3(25,0,-46.2),Vector3(1.26,1.26,1.26),_boss_material,LOCAL_MASK)
	_boss.visible=false
	# 收窄后的载体留出远侧普通车道；近侧专供轿车入场，避免两车穿模。
	for i: int in range(2):
		var car := _spawn("sedan",_main_scene,Vector3(24.0+i*43.0,0,-61.2),Vector3.ONE,_vehicle_material,LOCAL_MASK)
		car.name="AdjacentTraffic%d"%i
		_near_lane.append(car)
	# 两轮车改走近侧路缘，保持与远侧普通车道、Boss 车体的间距。
	_bike_material=_vehicle_material.duplicate() as ShaderMaterial
	_materials.append(_bike_material)
	for i: int in range(2):
		var bike := _spawn("metro_motorbike",_main_scene,Vector3(14.0+i*50.0,0,-44.1),Vector3.ONE,_bike_material,LOCAL_MASK)
		bike.name="CurbMobility%d"%i
		_curb_bikes.append(bike)

## Instances only of geometry visible to the foreground lens. Materials and
## meshes are shared; clones are excluded from all ordinary render passes.
## Conservative physical bounds for the vertex projection. They cover the
## original mirror geometry as well as the far-projected camera-space proxy.
func _projection_proxy(p: Vector3,focal: float,tilt_degrees: float) -> Vector3:
	var eye := _registered_city_origin(focal,tilt_degrees)
	var q := p-eye
	var t := deg_to_rad(tilt_degrees)
	var w := (q.y*sin(t)-q.z*cos(t))*FOCAL/focal
	# Match the exact homogeneous projection in the shader on both axes.
	var up := q.y*cos(t)+q.z*sin(t)+.45*w*400.0/FOCAL
	var a := deg_to_rad(CAMERA_PITCH)
	var far_point := Vector3(p.x,CAMERA_HEIGHT-w*sin(a)+up*cos(a),-w*cos(a)-up*sin(a))
	return p.lerp(far_point,smoothstep(63.2,100.0,-p.z))

## 收集 [param part] 中使用 [param facades] 的整座楼和原点对齐的静态街景。
## 移动交通、全息人物和单独快门仍由各自的可见性逻辑管理。
func _register_strip(part: Node3D, facades: Array[ShaderMaterial]) -> void:
	var blocks: Array[MeshInstance3D] = [] # 当前地块的固定网格，不包括独立运动的实例。
	var limits := PackedVector3Array() # 地块内 X 左右边界，到路缘的最大纵深。
	var profile := PackedVector4Array() # 垂直截面的最低、最高 Y 和最远、最近 Z，单位为米。
	for child: Node in part.get_children(): # 只看随地块刚性平移的一级节点。
		var block := child as MeshInstance3D # 人群和远景车阵属于 MultiMesh。
		if block == null or block.layers != CITY_MASK:
			continue
		var surface := block.material_override as ShaderMaterial # 批次使用世界坐标建模，原点为地块中心。
		if surface == null or surface.shader == null:
			continue
		if not facades.has(surface):
			if block.transform != Transform3D.IDENTITY or surface.shader.resource_path.get_file() not in [
					"world3d_urban_fabric.gdshader", "world3d_vertical_city.gdshader", "world3d_commercial.gdshader"]:
				continue
		var box := block.mesh.get_aabb() # 让外伸的发光屏随楼体一起判断。
		for panel: Node in block.get_children(): # 楼体的固定附属屏幕。
			if panel is MeshInstance3D:
				box = box.merge(panel.transform * panel.mesh.get_aabb())
		box = (block.transform * box).grow(1.0)
		var height := maxf(absf(box.position.y), absf(box.end.y)) # 镜面与实景共用高度上界。
		var depth := maxf(absf(box.position.z - ROAD_EDGE_Z), absf(box.end.z - ROAD_EDGE_Z)) # 含跨路缘物体。
		blocks.append(block)
		limits.append(Vector3(box.position.x, box.end.x, Vector2(height, depth).length()))
		profile.append(Vector4(box.position.y, box.end.y, box.position.z, box.end.z))
	_static_strips.append({"part": part, "blocks": blocks, "limits": limits, "profile": profile})


## [param up] 和 [param forward] 为城市镜头在 YZ 平面的向上及向前轴。
## [param pixels] 表示离光心的有符号高度。返回边界 Y = 斜率 × Z + 截距。
## 使用线性齐次裁切面。若镜头越过竖直极限，退回只做横向判断。
func _city_top(up: Vector2, forward: Vector2, pixels: float) -> Vector2:
	var plane := up - forward * (pixels / _city_focal_now) # 高度减去允许的深度分量。
	if plane.x <= 0.0001:
		return Vector2(0.0, INF)
	var slope := -plane.y / plane.x # 裁切线的纵深斜率。
	var eye := _city_camera.position # 与写入场景灯表的眼点一致。
	return Vector2(slope, eye.y - eye.z * slope)


## 两个镜头在路缘的投影相同。纵深增量不会超过到路缘的距离，取较宽视锥
## 即可覆盖俯仰、混合投影与倒影。只切换绘制，灯光筛选仍使用原始世界坐标。
func _update_strips() -> void:
	var curb := VIEW.x * 0.5 * Vector2(CAMERA_HEIGHT, ROAD_EDGE_Z).length() / FOCAL # 路缘可见半宽上界，米。
	var slope := VIEW.x * 0.5 / minf(_city_focal_now, FOCAL) # 当前视锥半角的正切。
	var angle := deg_to_rad(_city_tilt_now) # 与混合投影的远端物理镜头相同。
	var up := Vector2(cos(angle), sin(angle)) # 向上轴在 YZ 截面的分量。
	var forward := Vector2(up.y, -up.x) # 深度轴在同一平面内。
	var top := _city_top(up, forward, CITY_HEIGHT * 0.5) # 实景上沿。
	var rows := MIRROR_SIZE.y * VIEW.x / MIRROR_SIZE.x # 镜面保留行覆盖的逻辑像素高度。
	var reflected := _city_top(up, forward, CITY_HEIGHT * 0.5 + rows - VIEW.y) # 反射的 Y 取反，约束来自镜面下沿。
	for strip: Dictionary in _static_strips: # 三个周期副本分别取得本帧位移。
		var x: float = strip["part"].position.x # 地块横移，米。
		var blocks: Array[MeshInstance3D] = strip["blocks"] # 按登记顺序索引。
		var limits: PackedVector3Array = strip["limits"] # 各楼与固定广告的合并边界。
		var profile: PackedVector4Array = strip["profile"] # 包含外伸屏幕和一米余量。
		for i: int in range(blocks.size()): # 整体越出两侧才隐藏。
			var span := limits[i] # 左界、右界、最大纵深。
			var width := curb + span.z * slope # 当前地块中该网格的可见半宽上界。
			var draw := span.x + x <= width and span.y + x >= -width # 相切仍保留。
			var block := blocks[i] # 只改绘制资格，不挪动光源或遮挡盒。
			if draw:
				var section := profile[i] # 竖直截面，镜面只接收路面以上的片元。
				var direct := true # 混合区保留原有投影和逐像素裁切。
				var mirror := section.y >= 0.0 # 最低丢弃高度为 0.012 米，零点更保守。
				if section.w <= -100.0:
					# 只有整座楼都使用远端投影时，才沿深度取裁切高度的最大值。
					direct = section.x <= top.y + maxf(section.z * top.x, section.w * top.x)
					mirror = mirror and -section.y <= reflected.y + maxf(section.z * reflected.x, section.w * reflected.x)
				draw = direct or mirror
				var layers := CITY_MASK if direct and mirror else (DIRECT_CITY_MASK if direct else REFLECTED_CITY_MASK) # 可见镜头的并集。
				if draw and block.layers != layers:
					block.layers = layers
			if block.visible != draw:
				block.visible = draw


## 在本次建场的 [param parent] 子树中复用姿态和原始包围盒完全相同的投影。
## [param cache] 只贯穿这次遍历，既不持有节点，也不跨镜头配置或跨关卡保存。
## [param budget] 只在顶层分支间让帧，同一分支同步遍历。退场时返回 false。
func _prepare_projection_bounds(parent: Node, cache: Dictionary, budget: AssemblyBudget = null) -> bool:
	for child: Node in parent.get_children(): # 包括街区内的交通和高架实例。
		if budget != null and not await budget.proceed():
			return false
		if child is GeometryInstance3D:
			var g := child as GeometryInstance3D # 各实例仍独立设置边界及额外运动余量。
			if (g.layers&(CITY_MASK|FOREGROUND_MASK))!=0:
				var local_box: AABB # 动态人群使用预先统计的整条行程范围。
				if g is MeshInstance3D:
					local_box=(g as MeshInstance3D).mesh.get_aabb()
				elif g is MultiMeshInstance3D:
					local_box=g.get_meta("life_path_bounds",(g as MultiMeshInstance3D).multimesh.get_aabb())
				if local_box.size.length_squared()>0.0:
					var pose := g.global_transform # 同一世界姿态下角点变换和反变换相同。
					var key := [local_box, pose] # 精确比较，不合并相近的浮点位置。
					if not cache.has(key):
						cache[key] = _projected_bounds(local_box, pose)
					g.custom_aabb = cache[key]
					if g.has_meta("metro_route_velocity") or g.has_meta("physical_velocity_mps") or g.has_meta("vehicle_kind") or (g is MeshInstance3D and g.mesh==_meshes.get("sedan")):
						g.extra_cull_margin=340.0
		_prepare_projection_bounds(child, cache)
	return true


## 在 [param pose] 下计算 [param local_box] 所有角点的主镜头和倒影投影并集，返回局部包围盒。
func _projected_bounds(local_box: AABB, pose: Transform3D) -> AABB:
	var inverse := pose.affine_inverse() # 将投影代理还原到实例局部空间。
	var merged := local_box # 同时覆盖未投影的原始几何。
	for corner: int in range(8): # 原始包围盒的八个角。
		var point := pose * local_box.get_endpoint(corner) # 世界位置，以米为单位。
		for focal: float in Layout.FOCAL_BOUNDS: # 故事镜头的焦距端点。
			for tilt: float in Layout.TILT_BOUNDS: # 俯仰角边界，单位为度。
				merged = merged.expand(inverse * _projection_proxy(point, focal, tilt))
				var mirrored := point * Vector3(1, -1, 1) # 倒影的对称点。
				mirrored = _projection_proxy(mirrored, focal, tilt) * Vector3(1, -1, 1)
				merged = merged.expand(inverse * mirrored)
	return merged.grow(4.0)


func _prepare_shutter_geometry() -> void:
	_collect_shutter_geometry(_main_scene)
	# 跨线车辆的近端绘制副本已由同一遮挡层遍历登记。

func _collect_shutter_geometry(parent: Node) -> void:
	for child: Node in parent.get_children():
		if child is MeshInstance3D and ((child as MeshInstance3D).layers & FOREGROUND_MASK)!=0:
			_register_shutter(child as MeshInstance3D)
		_collect_shutter_geometry(child)

func _register_shutter(source: MeshInstance3D) -> void:
	if source.has_meta("shutter_registered"):
		return
	source.set_meta("shutter_registered",true)
	var copies: Array[MeshInstance3D]=[]
	for mask: int in SHUTTER_MASKS:
		var sample := MeshInstance3D.new()
		sample.name="ExposureInstance%d"%mask
		sample.mesh=source.mesh
		sample.material_override=source.material_override
		sample.layers=mask
		sample.custom_aabb=source.custom_aabb
		sample.extra_cull_margin=source.extra_cull_margin
		sample.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_main_scene.add_child(sample)
		sample.global_transform=source.global_transform
		copies.append(sample)
	# 快门注册对象使用固定网格；记录局部边界以避免每帧查询 Mesh。
	var pair := ShutterPair.new() # 与源构件一起释放，不跨战场持有资源。
	pair.source = source
	pair.samples = copies
	pair.mesh = source.mesh
	pair.local_bounds = source.mesh.get_aabb()
	_shutter_geometry.append(pair)


## 同步前后两个物理曝光时点。只在可见性切换时读写副本的显示状态。
func _update_shutter() -> void:
	# 3 evenly spaced exposure centres: -T/3,0,+T/3. World translation
	# yields the correct perspective speed for each depth (also for bridges).
	var speed_m := _speed/ROUTE_PIXELS_PER_M
	var exposure_time := CLOSE_SHUTTER_SECONDS*float(_art["shutter"])/3.0
	for entry: ShutterPair in _shutter_geometry: # 同一构件在两个曝光时点的姿态。
		var source := entry.source # 只从真实构件读取当前变换。
		# 先排除关闭或不可见的对象；避免隐藏列车也请求变换、包围盒和速度。
		var copies := entry.samples # 前后两次物理曝光副本。
		var visible_now := not _reduced and source.visible and (source.layers & FOREGROUND_MASK)!=0 # 原始可见性合同。
		var source_pose := Transform3D.IDENTITY # 同一源姿态只读取一次。
		if visible_now:
			source_pose=source.global_transform
			if entry.mesh!=source.mesh:
				# 原生网格替换时同步边界与两次曝光的几何。
				entry.mesh=source.mesh
				entry.local_bounds=source.mesh.get_aabb()
				for sample: MeshInstance3D in copies: # 替换源网格的曝光副本。
					sample.mesh=source.mesh
			var bounds: AABB=source_pose*entry.local_bounds # 与原版完全一致的世界包围盒。
			visible_now=absf(bounds.get_center().x)<150.0+bounds.size.x*.5
		if visible_now != entry.shown:
			entry.shown = visible_now
			for sample: MeshInstance3D in copies: # 两个节点同步切换，隐藏期间不再轮询。
				sample.visible = visible_now
		if not visible_now:
			continue
		var velocity:=Vector3.RIGHT*speed_m+(source.get_meta("physical_velocity_mps",
			(source.get_meta("metro_route_velocity",Vector3.ZERO) as Vector3)*speed_m) as Vector3) # 原有世界速度。
		var yaw_rate:=float(source.get_meta("physical_yaw_rate",0.0)) # 共享角速度。
		for i: int in range(2): # 前后两个曝光时点。
			var node: MeshInstance3D=copies[i] # 当前曝光副本。
			var pose := source_pose # 由同一时刻的物理姿态外推。
			var dt:=exposure_time*(-1.0 if i==0 else 1.0) # 曝光偏移秒数。
			pose.origin+=velocity*dt
			if absf(yaw_rate)>.0001:pose.basis=Basis(Vector3.UP,yaw_rate*dt)*pose.basis
			if node.material_override!=source.material_override:node.material_override=source.material_override
			node.global_transform=pose
	# Small reconstruction footprint fills the spacing between physical
	# sub-exposures; only the close layer is filtered.
	var reference := Vector3(0,8,-30)
	var projected := absf(screen_point(reference+Vector3(speed_m,0,0)).x-screen_point(reference).x)
	_near_material.set_shader_parameter("shutter_uv",clampf(projected*CLOSE_SHUTTER_SECONDS*float(_art["shutter"])/(13.0*VIEW.x),0.0,.021))


func _build_foreground() -> void:
	# A continuous supported maintenance ledge beyond the near carriageway.
	# Neither roof nor foundation penetrates the road or the planting platform.
	for part: Node3D in _track(_near_scene,96.0):
		for i: int in range(4):
			var x := -36.0+float(i)*24.0
			_spawn("cine_roadside_service",part,Vector3(x,0,-41.95),Vector3.ONE,_transport_material("cine_roadside_service"),FOREGROUND_MASK)

## Native benchmark A/B: the same transform, lens, light state and simulation.
func set_benchmark_material_enabled(enabled: bool) -> void:
	for e: Dictionary in _benchmark_pairs:
		var node: MeshInstance3D=e["node"]
		node.mesh=e["mesh"] if enabled else e["original_mesh"]
		node.material_override=_benchmark_material if enabled else e["original_material"]
	for pair: ShutterPair in _shutter_geometry: # 对照切换时立即同步两个副本。
		var source := pair.source # 当前地标的真实网格。
		for sample: MeshInstance3D in pair.samples: # 不改变可见性。
			if sample.mesh!=source.mesh:sample.mesh=source.mesh
			if sample.material_override!=source.material_override:sample.material_override=source.material_override

func screen_point(p: Vector3) -> Vector2:
	return _camera.unproject_position(p)*VIEW/Vector2(_main.size)

func _city_ray(screen: Vector2) -> Vector3:
	return _city_camera.project_ray_normal(screen*Vector2(_city.size)/Vector2(VIEW.x,CITY_HEIGHT))

func _city_screen_point(p: Vector3) -> Vector2:
	return screen_point(_projection_proxy(p,_city_focal_now,_city_tilt_now))

func world_on_plane(screen: Vector2,height: float) -> Vector3:
	var px := screen*Vector2(_main.size)/VIEW
	var origin := _camera.project_ray_origin(px)
	var ray := _camera.project_ray_normal(px)
	var t := (height-origin.y)/minf(ray.y,-0.001)
	return origin+ray*t

## 轮胎水雾使用实际载具网格的轮轴元数据，挂入现有物理道路渲染。
func _build_rain_wake() -> void:
	var material:=_material("world3d_rain_wake")
	material.set_shader_parameter("road_irradiance",_road_field)
	material.set_shader_parameter("city_period",Layout.PERIOD)
	_rain_wake = RainWake.new()
	_main_scene.add_child(_rain_wake)
	var vehicles: Array[MeshInstance3D]=[_truck,_raider,_traffic,_boss]
	vehicles.append_array(_near_lane)
	vehicles.append_array(_curb_bikes)
	_rain_wake.setup(vehicles,material,LOCAL_MASK)
	var contact_material:=_material("world3d_rain_contact")
	contact_material.set_shader_parameter("road_irradiance",_road_field)
	contact_material.set_shader_parameter("city_period",Layout.PERIOD)
	_rain_contacts = RainContacts.new()
	_main_scene.add_child(_rain_contacts)
	_rain_contacts.setup(_truck,_boarding_bridge,contact_material,LOCAL_MASK)

## [param rain] 是正在降落的雨；[param wetness] 是滞后的表面水膜，二者不可混用。
func set_city_weather(rain: float,wetness: float,clock: float) -> void:
	if not _ready_world:
		return
	var surfaces: Array[ShaderMaterial]=[_road_material,_truck_material,_vehicle_material,_boss_material,_raider_material,_bike_material,_cross_far_material,_cross_near_material]
	var changed:=absf(rain-_weather_rain)>.001 or absf(wetness-_weather_wet)>.001
	for material: ShaderMaterial in surfaces:
		if material==null:
			continue
		if changed:
			material.set_shader_parameter("rain_amount",rain)
			material.set_shader_parameter("surface_wetness",wetness)
		if rain>.002:
			material.set_shader_parameter("weather_clock",clock)
	if changed:
		_weather_rain=rain
		_weather_wet=wetness
	_rain_wake.advance(_speed,rain,wetness,clock,_reduced)
	_rain_contacts.advance(rain,clock,_reduced)

## 真实高架遮挡提供雨声的局部衰减，不新增独立街区时间轴。
func rain_cover() -> float:
	return 1.0-smoothstep(_overpass_half-.7,_overpass_half+1.5,absf(_truck.position.x-_overpass_x)) if is_instance_valid(_truck) else 0.0

func set_speed(speed: float) -> void:
	_speed=speed

func set_city_clock(seconds: float) -> void:
	_city_clock=seconds
	if _ready_world:
		_commercial.advance(seconds)
		_holo_material.set_shader_parameter("city_clock",seconds)
		_neon_holo_material.set_shader_parameter("city_clock",seconds)
		# 依赖周期副本位置的飞行器和列车只在 set_travel 更新；此处旧位置求解会被同帧覆盖。
		_life.advance(seconds)
		# Only authored lobby materials need the independent room clock;
		# all other windows remain the existing baked occupancy.
		for material: ShaderMaterial in _living_facades:
			material.set_shader_parameter("urban_life_clock",seconds)

func set_travel(distance: float) -> void:
	_travel=distance
	if not _ready_world:
		return
	var route := _travel/ROUTE_PIXELS_PER_M
	_art=ArtDirection.sample(route)
	_apply_cinematic_lens(route)
	_drift.advance(route, _current_news, _reduced)
	# Apply the same camera exposure to opaque environment and near
	# foreground; the actual combat UI is never graded.
	_film_material.set_shader_parameter("exposure",float(_art["exposure"]))
	_near_material.set_shader_parameter("exposure",float(_art["exposure"]))
	_film_material.set_shader_parameter("halation_gain",float(_art["halation"]))
	_near_material.set_shader_parameter("halation_gain",float(_art["halation"]))
	_city_exposure.set_shader_parameter("motion_metres",_speed/ROUTE_PIXELS_PER_M*CITY_SHUTTER_SECONDS*float(_art["shutter"]))
	for track: Dictionary in _tracks:
		var period: float=track["period"]
		var phase := fposmod(route+float(track["center"])+period*0.5,period)-period*0.5
		var parts: Array=track["nodes"]
		for i: int in range(parts.size()):
			var part: Node3D=parts[i]
			part.position.x=phase+float(i-1)*period
	_sync_road_fixtures(route)
	# 车道及表面纹理各自只使用连续实数相位；38000 米是各纹理频率与车道标线的共同重复周期。
	_road_material.set_shader_parameter("route_x",fposmod(route,38000.0))
	_road_material.set_shader_parameter("shutter_distance",0.5*CLOSE_SHUTTER_SECONDS*_speed/ROUTE_PIXELS_PER_M if not _reduced else 0.0)
	for train: MeshInstance3D in _trains:
		train.position.x=fposmod(-route*0.36+float(train.get_meta("rail_offset",0.0))+Layout.PERIOD*0.5,Layout.PERIOD)-Layout.PERIOD*0.5
	_update_strips()
	_metro.advance(route, _city_focal_now, ROAD_EDGE_Z)
	_vertical_traffic.advance(route)
	_neon_air.advance(_city_clock)
	_precinct_transit.advance(_city_clock)
	for i: int in range(_near_lane.size()):
		var car := _near_lane[i]
		car.position.x=fposmod(route*.38+24.0+float(i+1)*43.0+64.5,129.0)-64.5
	for i: int in range(_curb_bikes.size()):
		_curb_bikes[i].position.x=fposmod(route*.45+14.0+float(i)*50.0+50.0,100.0)-50.0
	_overpass_x=100000.0
	for index: int in range(CROSSINGS.size()):
		var x: float=CROSSINGS[index]
		var cross_x := fposmod(x+route+Layout.PERIOD*0.5,Layout.PERIOD)-Layout.PERIOD*0.5
		if absf(cross_x)<absf(_overpass_x):
			_overpass_x=cross_x
			_overpass_half=ForegroundRoad.HALF_WIDTH
	_traffic.position.x=fposmod(route*.38+24.0+64.5,129.0)-64.5
	# 每条轮胎的半径由模型导出器记录。仅轮胎旋转，不移动棋盘。
	_truck_material.set_shader_parameter("wheel_travel",route)
	# 只压缩驾驶室悬架；土面与所有原生实体保持同一个静止承载面。
	var brake_nod := -0.08*sin(clampf(_convoy_failure,0.0,1.0)*PI) if _convoy_failure>=0.0 else 0.0 # 失守时制动点头。
	_truck_material.set_shader_parameter("suspension_offset",0.024*sin(route*2.7)+0.008*sin(route*7.1)+brake_nod)
	_raider_material.set_shader_parameter("wheel_travel",route)
	_update_convoy()
	_vehicle_material.set_shader_parameter("wheel_travel",route*0.62)
	var cross_wheel_travel:=route*ForegroundRoad.CAR_RATE/ForegroundRoad.CAR_SCALE
	_cross_far_material.set_shader_parameter("wheel_travel",cross_wheel_travel)
	_cross_near_material.set_shader_parameter("wheel_travel",cross_wheel_travel)
	_bike_material.set_shader_parameter("wheel_travel",route*.55)
	_boss_material.set_shader_parameter("wheel_travel",route*0.92)
	_update_shutter()

## [param age] 为本次 Boss 入场的真实秒数；[param visible_now] 来自原生 Boss 生命周期。
## 轿车沿独立近侧路面驶近再驶出；Boss 本体在接桥上原生传送、换行和受击。
func set_boss_convoy(age: float,visible_now: bool) -> void:
	if not _ready_world:
		return
	_boss.visible=visible_now and age>=0.0 and age<13.0
	if _boss.visible:
		var approach := smoothstep(0.0,3.2,age) # 车从屏幕右侧追近。
		var departure := smoothstep(6.0,13.0,age) # 本体落稳后轿车向前离开。
		_boss.position=Vector3(lerpf(27.0,7.0,approach)-departure*34.0,0,-46.2)

## [param approach] 控制敌车相对接近；[param extension] 控制平面伸缩桥，均为 0..1。
func set_boarding(approach: float,extension: float) -> void:
	_boarding_approach=clampf(approach,0.0,1.0)
	_boarding_extension=clampf(extension,0.0,1.0)
	if not _ready_world:
		return
	_raider.position=DeckGeometry.TRUCK_POSITION+Vector3(DeckGeometry.RAIDER_FRONT_X+24.0*(1.0-_boarding_approach),0,0)
	_boarding_bridge.scale.x=maxf(_boarding_extension,0.001)
	_boarding_bridge.visible=_boarding_extension>0.005

## [param progress] 和 [param lane] 只驱动物理车体演出，胜负仍由 MainGameHome 接纳。
func set_convoy_failure(progress: float,lane: int) -> void:
	_convoy_failure=clampf(progress,0.0,1.0)
	_convoy_failure_lane=clampi(lane,0,DeckGeometry.ROWS-1)
	if _ready_world:
		_update_convoy()

## 更新警报灯与供电材质，并在车队失守时驱动轮组火花。
func _update_convoy() -> void:
	_convoy_power=1.0
	_convoy_alarm_gain=0.0
	if _convoy_failure>=0.0:
		_convoy_power=lerpf(1.0,0.08,smoothstep(0.12,0.65,_convoy_failure))
		_convoy_power*=0.72+0.28*absf(sin(_city_clock*31.0))
		_convoy_alarm_gain=(0.30+0.70*pow(maxf(sin(_city_clock*14.0),0.0),2.0))*smoothstep(0.0,0.08,_convoy_failure)
	_truck_material.set_shader_parameter("power_supply",_convoy_power)
	_convoy_alarm.visible=_convoy_failure>=0.0
	_alarm_material.set_shader_parameter("emission_gain",_convoy_alarm_gain)
	_convoy_sparks.advance(_convoy_failure,_city_clock)

func set_overflight(ground: Vector2,strength: float,angle: float,spot: Vector2,light: float,head: Vector2) -> void:
	_rotor_point=ground
	_rotor_power=strength
	_rotor_angle=angle
	_search_target=spot
	_search_source=head
	_search_power=light

func _lamp_world(entry: Dictionary) -> Vector3:
	var owner: Node3D=entry["owner"]
	return owner.global_position+(entry["offset"] as Vector3)

## 距离权重与预算边缘连续衰减。离开候选集合前能量已经趋近零，
## 避免此前 Top3 按屏幕中心硬切产生的照明/雾气闪变。
func _closest(entries: Array[Dictionary],limit: int,fog: bool=false) -> Array[Dictionary]:
	var candidates: Array[Dictionary]=[]
	for entry: Dictionary in entries:
		var p := _lamp_world(entry)
		var r: float=entry["radius"]
		var distance := absf(p.x)/maxf(r,0.1)
		var max_dist := 4.2 if fog else 2.6
		if distance>=max_dist:
			continue
		var fade := 1.0-smoothstep(max_dist-1.25,max_dist,distance)
		var rank := distance+(absf(p.y-55.0)/1800.0 if fog else 0.0)
		candidates.append({"entry":entry,"pos":p,"rank":rank,"fade":fade})
	candidates.sort_custom(func(a: Dictionary,b: Dictionary)->bool:return float(a["rank"])<float(b["rank"]))
	var chosen: Array[Dictionary]=[]
	var cutoff: float=float(candidates[limit]["rank"]) if candidates.size()>limit else INF
	for i: int in range(mini(limit,candidates.size())):
		var item: Dictionary=candidates[i]
		var e: Dictionary=(item["entry"] as Dictionary).duplicate()
		var fade: float=item["fade"]
		if cutoff!=INF:
			fade*=smoothstep(0.0,0.58,cutoff-float(item["rank"]))
		e["pos"]=item["pos"]
		e["energy"]=float(e["energy"])*fade
		e["haze"]=float(e["haze"])*fade
		chosen.append(e)
	return chosen

func _moving_lamp(p: Vector3,color: Color,r: float,energy: float,shadow: bool) -> Dictionary:
	return {"pos":p,"color":color,"radius":r,"energy":energy,"haze":0.0,"shadow":shadow,"dynamic":true}

## Conservative sky cover from actual railway/bridge spans and moving cars.
## The same packed descriptors drive the GPU and actor sample.
func _refresh_overhead() -> void:
	_overhead_records.clear()
	if _reduced:return
	var route:=_travel/ROUTE_PIXELS_PER_M
	for e: Array in PrecinctLayout.OVERHEAD:
		var x:=fposmod(float(e[0])+route+Layout.PERIOD*.5,Layout.PERIOD)-Layout.PERIOD*.5
		if absf(x)>70.+float(e[4]):continue
		_overhead_records.append({"p":Vector2(x,float(e[1])),"axis":Vector2(float(e[2]),float(e[3])),
			"half":Vector2(float(e[4]),float(e[5])),"bottom":float(e[6]),"strength":float(e[7])})
	for e: Dictionary in _precinct_transit.overhead():
		var pos: Vector2=e["p"]
		if absf(pos.x)<60. and pos.y>-78. and pos.y<-35.:
			_overhead_records.append(e)
	_overhead_records.sort_custom(func(a: Dictionary,b: Dictionary)->bool:return absf((a["p"] as Vector2).x)<absf((b["p"] as Vector2).x))
	if _overhead_records.size()>10:_overhead_records.resize(10)

func _precinct_transmission(p: Vector3) -> float:
	if _reduced or p.y>9. or p.z<-70. or p.z>-40.:return 1.0
	var value:=1.0
	for e: Dictionary in _overhead_records:
		var bottom: float=e["bottom"]
		if p.y>=bottom:continue
		var d:=Vector2(p.x,p.z)-(e["p"] as Vector2)
		var axis: Vector2=e["axis"]
		var q:=Vector2(absf(d.dot(axis)),absf(d.dot(Vector2(-axis.y,axis.x))))
		var half: Vector2=e["half"]
		var blur:=.55+clampf((bottom-p.y)*.045,0.,.85)
		var c: float=(1.-smoothstep(half.x-blur,half.x+blur,q.x))*(1.-smoothstep(half.y-blur,half.y+blur,q.y))
		value*=1.-float(e["strength"])*c
	return maxf(value,.46)

## [param source] 是半径 [param radius] 米的光源位置，[param nearby] 前 [param count] 项是与着色器同序的楼体。
## 0 表示无须判影，1 保持逐像素求交，2 表示近路面整个空间都在明处，其他点仍求交。
func _shadow_mode(source: Vector3, radius: float, nearby: Array[Dictionary], count: int) -> float:
	const CENTER := Vector3(0, 4, -52) # 近景光照接收区中心，单位为米。
	const EXTENT := Vector3(32, 16, 21) # 与 city_surface_ex 的近景判定严格对应。
	var reach := maxf(radius, 0.1) * 1.8 + 1.0 # 光源衰减至零的最远距离，另留一米容差。
	var mode := 0.0 # 若整片光域中没有遮挡盒，所有受光面都可直接跳过。
	for i: int in range(count): # 最多八个世界轴对齐包围盒。
		var center: Vector3 = nearby[i]["c"] # 楼体中心。
		var half_size: Vector3 = nearby[i]["h"] # 楼体在三个轴上的半尺寸。
		var gap := (center - source).abs() - half_size # 灯距盒体的有向间隙。
		if gap[gap.max_axis_index()] < 0.0 or gap.max(Vector3.ZERO).length_squared() > reach * reach:
			# 光源完全在盒内时原始求交也跳过此楼，边界保留逐像素判断。
			continue
		mode = 2.0
		var front := center.z + half_size.z + 1.0 # 将法线偏移和浮点误差包在一米容差内。
		var back := CENTER.z - EXTENT.z - 1.0 # 最近道路区域的最远 Z。
		if front < minf(source.z, back):
			continue
		# 从灯向接收区射线在参数 u 处张开的半宽为 u 乘接收区半尺寸。
		# 由楼体最前沿和接收区最后沿约束 u 的上限，改测中心线与外扩盒，绝不缩小候选范围。
		var limit := clampf((front - source.z) / (back - source.z), 0.0, 1.0) if source.z < back else 1.0 # 最远可能交点。
		var padded := half_size + EXTENT * limit + Vector3.ONE # 含整个接收区的张角。
		var bounds := AABB(center - padded, padded * 2.0) # 中心线能触及则保留原始求交。
		if bounds.has_point(source) or bounds.intersects_segment(source, CENTER) != null:
			return 1.0
	return mode


func _update_lights() -> void:
	if not _ready_world:
		return
	_active_lamps=_closest(_road_lamps,3)
	for lamp: Dictionary in _active_lamps:
		lamp["fixture_cone"]=true
	# 两辆交通工具的灯光随真实车体变换。常驻货车的灯具不会跟随街区。
	_active_lamps.append(_moving_lamp(_truck.position+Vector3(-13.315,1.73,4.32),Color("#ffe4bd"),9.0,1.60*_convoy_power,false))
	_active_lamps.append(_moving_lamp(_traffic.position+Vector3(-2.30,.65,0),Color("#fff0cf"),7.0,1.45,false))
	_active_lamps.append(_moving_lamp(_traffic.position+Vector3(2.35,.62,0),Color("#ff3018"),5.2,.54,false))
	# 保留道路反光使用的普通车头/尾灯槽位，再追加故障警报。
	if _convoy_failure>=0.0:
		_active_lamps.append(_moving_lamp(_truck.position+Vector3(-10.303,2.685,DeckGeometry.lane_local_z(_convoy_failure_lane)),Color("#ff3018"),4.5,1.7*_convoy_alarm_gain,false))
	if _boss.visible:
		_active_lamps.append(_moving_lamp(_boss.position+Vector3(-2.7,.85,0),Color("#dceaff"),8.0,1.6,false))
	if _search_power>0.015 and not _reduced:
		var height := DECK_HEIGHT if DeckGeometry.supports_actor(_search_target) else 0.0
		var target := _surface_at(_search_target,height)
		_spot_world=target
		# Resolve the same actual head that is drawn by the beam projection.
		var head := world_on_plane(_search_source,20.0)
		var reach := clampf(head.distance_to(target)*1.12,19.0,125.0)
		var search := _moving_lamp(head,Color("#d9efff"),reach,_search_power*4.0,true)
		search["spot"]=true
		_active_lamps.append(search)
	if convoy_beacon.w>.002 and not _reduced and _active_lamps.size()<10:
		var source:=Vector3(convoy_beacon.x,convoy_beacon.y,convoy_beacon.z) # 投影光栅经水汽散射的等效点。
		_active_lamps.append(_moving_lamp(source,Color("#57e6ff"),16.4,convoy_beacon.w*2.37,false))
	# The same campaign timeline powers screen, facade, air, road and actors.
	# Keep the fixed ten-light GPU budget including all native moving lights.
	var cabin: Dictionary=_precinct_transit.nearest_light() if not _reduced else {}
	var cabin_valid:=not cabin.is_empty() and float(cabin["fade"])>.01
	var commercial_first:=_active_lamps.size()
	var free_slots:=maxi(0,10-commercial_first-int(cabin_valid))
	var commercial_lights:=_commercial.nearby_lights(_travel/ROUTE_PIXELS_PER_M,_current_news!=null,
		mini(3,free_slots))
	_active_lamps.append_array(commercial_lights)
	if cabin_valid and _active_lamps.size()<10:
		var cabin_lamp:=_moving_lamp(cabin["pos"],Color("#d5e8ff"),26.0,1.15*float(cabin["fade"]),false)
		# A lit side window emits toward the road, not back onto its own roof.
		cabin_lamp["directional_emitter"]=true
		cabin_lamp["normal"]=cabin["normal"]
		_active_lamps.append(cabin_lamp)
	_refresh_overhead()
	if _active_lamps.size()<10 and not _near_lane.is_empty():
		var nearest: MeshInstance3D=_near_lane[0]
		for car: MeshInstance3D in _near_lane:
			if absf(car.position.x)<absf(nearest.position.x):
				nearest=car
		if absf(nearest.position.x)<24.0:
			_active_lamps.append(_moving_lamp(nearest.position+Vector3(-2.30,.65,0),Color("#fff2d4"),7.0,.92,false))
	var traffic_lights := _metro.nearby_lights()
	var relevant: Array[Dictionary]=[]
	for row: BlockRow in _block_rows: # 先在地块内筛选，避免触发远端楼体的世界变换与缩放分解。
		var x := row.part.global_position.x # 地块本帧的绝对横移。
		var centers := row.local_x # 按原登记顺序查询。
		for i: int in range(centers.size()): # 局部中心与逐级全局变换产生的浮点误差远小于一米。
			if absf(centers[i] + x) > 361.0:
				continue
			var entry := _occluders[row.first + i] # 保留原始局部中心和半尺寸。
			var node: MeshInstance3D = entry["node"] # 排名与射线仍用精确姿态。
			var c := node.global_transform * (entry["center"] as Vector3) # 实际遮挡中心。
			if absf(c.x) > 360.0:
				continue
			var half := (entry["half"] as Vector3) * node.scale # 缩放后的半尺寸。
			relevant.append({"c":c, "h":half, "rank":absf(c.x) + absf(c.z) * 0.26})
	relevant.sort_custom(func(a: Dictionary,b: Dictionary)->bool:return float(a["rank"])<float(b["rank"]))
	var blockers := mini(8,relevant.size())
	_light_image.fill(Color(0,0,0,0))
	var lamp_back := 0.0 # 主灯在 Z 方向的最远边界，外扩一米防止浮点舍入截光。
	while _actor_lamps.size() < _active_lamps.size():
		_actor_lamps.append(ActorLamp.new())
	for i: int in range(_active_lamps.size()): # 场景灯表和角色采光的同一行。
		var entry: Dictionary=_active_lamps[i]
		var p: Vector3=entry["pos"]
		var tone: Color=(entry["color"] as Color).srgb_to_linear()
		var lamp := _actor_lamps[i] # 此处冻结与采样点无关的参数。
		lamp.source = p
		lamp.hue = Vector3(tone.r, tone.g, tone.b)
		lamp.energy = entry["energy"]
		lamp.radius = maxf(entry["radius"], 0.1)
		var radius: float = entry["radius"] # 光源半径，衰减在 1.8 倍半径处归零。
		lamp_back = minf(lamp_back, p.z - 1.8 * maxf(radius, 0.1) - 1.0)
		_light_image.set_pixel(i,0,Color(p.x,p.y,p.z,radius))
		_light_image.set_pixel(i,1,Color(tone.r,tone.g,tone.b,float(entry["energy"])))
		var lamp_type:=1.0 if bool(entry.get("spot",false)) else (2.0 if bool(entry.get("fixture_cone",false)) else 0.0)
		if bool(entry.get("commercial",false)) or bool(entry.get("directional_emitter",false)):
			var n: Vector3=entry.get("normal",Vector3.FORWARD*-1.0)
			lamp_type=3.0+fposmod(atan2(n.x,n.z),TAU)
		lamp.kind = lamp_type
		if lamp_type == 1.0:
			lamp.axis = (_spot_world - p).normalized()
		elif lamp_type == 2.0:
			lamp.axis = Vector3(0, -.57, .82).normalized()
		elif lamp_type >= 3.0:
			lamp.axis = entry.get("normal", Vector3.BACK)
		var shadow := _shadow_mode(p, radius, relevant, blockers) if bool(entry["shadow"]) else 0.0 # 与同帧灯表一起发布。
		_light_image.set_pixel(i,2,Color(float(entry["haze"]),shadow,
			1.0 if bool(entry["dynamic"]) else 0.0,lamp_type))
	for i: int in range(traffic_lights.size()):
		var p: Vector3=traffic_lights[i]["pos"]
		_light_image.set_pixel(i,3,Color(p.x,p.y,p.z,9.0))
		_light_image.set_pixel(i,4,Color(.98,.73,.43,1.65))
	var blocker_front := -10000.0 # 入选遮挡盒的最近 Z，和当前帧的灯表一起提交。
	for i: int in range(blockers):
		var c: Vector3=relevant[i]["c"]
		var h: Vector3=relevant[i]["h"]
		blocker_front = maxf(blocker_front, c.z + h.z + 1.0)
		_light_image.set_pixel(i,5,Color(c.x,c.y,c.z,0.0))
		_light_image.set_pixel(i,6,Color(h.x,h.y,h.z,0.0))
	_light_image.set_pixel(0,7,Color(float(_active_lamps.size()),float(traffic_lights.size()),float(blockers),lamp_back))
	var rotor := world_on_plane(_rotor_point,0.0) if _rotor_power>0.0 else Vector3.ZERO
	_light_image.set_pixel(1,7,Color(rotor.x,rotor.z,_rotor_power,_rotor_angle))
	_light_image.set_pixel(2,7,Color(_spot_world.x,_spot_world.y,_spot_world.z,blocker_front))
	_light_image.set_pixel(3,7,Color(fposmod(_travel/ROUTE_PIXELS_PER_M,Layout.PERIOD),0,0,0))
	_light_image.set_pixel(4,7,Color(_overpass_x,_overpass_half,0.66,0))
	_light_image.set_pixel(5,7,Color(_speed/ROUTE_PIXELS_PER_M*CITY_SHUTTER_SECONDS*float(_art["shutter"]) if not _reduced else 0.0,0,0,0))
	var eye := _registered_city_origin(_city_focal_now,_city_tilt_now)
	_light_image.set_pixel(6,7,Color(eye.y,eye.z,_city_focal_now,deg_to_rad(_city_tilt_now)))
	_light_image.set_pixel(7,7,Color(float(commercial_first),float(commercial_lights.size()),0,0))
	_light_image.set_pixel(8,7,Color(float(_art["air"]),float(_art["quiet"]),float(_art["halation"]),1.0))
	var mirrors:=_commercial.nearby_reflections(_travel/ROUTE_PIXELS_PER_M)
	_light_image.set_pixel(9,7,Color(float(_overhead_records.size()),float(mirrors.size()),0,0))
	for i: int in range(mirrors.size()):
		var e: Dictionary=mirrors[i]
		var p: Vector3=e["p"]
		var n: Vector3=e["n"]
		var size: Vector2=e["size"]
		var rgb: Vector3=e["rgb"]
		_light_image.set_pixel(i,10,Color(p.x,p.y,p.z,float(e["id"])))
		_light_image.set_pixel(i,11,Color(n.x,n.z,size.x,size.y))
		_light_image.set_pixel(i,12,Color(rgb.x,rgb.y,rgb.z,1.0 if bool(e["exact"]) else 0.0))
	for j: int in range(_overhead_records.size()):
		var e: Dictionary=_overhead_records[j]
		var p: Vector2=e["p"]
		var t: Vector2=e["axis"]
		var h: Vector2=e["half"]
		_light_image.set_pixel(j,8,Color(p.x,p.y,t.x,t.y))
		_light_image.set_pixel(j,9,Color(h.x,h.y,float(e["bottom"]),float(e["strength"])))
	_light_texture.update(_light_image)
	var contact := PackedVector4Array([Vector4(_truck.position.x-1.38,_truck.position.z,11.98,5.52),
		Vector4(_traffic.position.x,_traffic.position.z,2.8,1.4),
		Vector4(_boss.position.x,_boss.position.z,4.27 if _boss.visible else 0.0,1.74),
		Vector4(_raider.position.x+4.05,_raider.position.z,4.16,5.35)])
	for car: MeshInstance3D in _near_lane:
		contact.append(Vector4(car.position.x,car.position.z,2.65,1.28))
	for bike: MeshInstance3D in _curb_bikes:
		contact.append(Vector4(bike.position.x,bike.position.z,1.11,.35))
	_road_material.set_shader_parameter("vehicle_contact",contact)

func transport_sound_activity() -> Dictionary:
	var car_x:=0.0
	var car_near:=0.0
	var car_radial:=0.0
	var speed_m:=_speed/ROUTE_PIXELS_PER_M
	var candidates: Array[MeshInstance3D]=_near_lane.duplicate()
	if is_instance_valid(_traffic):
		candidates.append(_traffic)
	for car: MeshInstance3D in candidates:
		if not is_instance_valid(car):
			continue
		var p:=car.global_position
		var d:=Vector2(p.x+2.0,p.z+55.0).length()
		var near:=exp(-pow(d/24.0,2.0))
		if near>car_near:
			car_near=near
			car_x=p.x+2.0
			car_radial=Vector2(p.x+2.0,p.z+55.0).normalized().dot(Vector2(speed_m*.38,0.0))
	var rail_x:=0.0
	var rail_near:=0.0
	var rail_radial:=0.0
	for train: MeshInstance3D in _trains:
		if not is_instance_valid(train):
			continue
		var x:=train.global_position.x
		var near:=exp(-pow(x/156.0,2.0))
		if near>rail_near:
			rail_near=near
			rail_x=x
			var displacement:=train.global_position-Vector3(-2.0,2.0,-55.0)
			rail_radial=displacement.normalized().dot(Vector3(speed_m*.64,0.0,0.0))
	return {"car_x":car_x,"car_near":car_near,"car_radial":car_radial,
		"rail_x":rail_x,"rail_near":rail_near,"rail_radial":rail_radial}

func commercial_sound_activity() -> Dictionary:
	var route:=_travel/ROUTE_PIXELS_PER_M
	var activity:=_commercial.sound_activity(route)
	activity["quiet"]=float(_art["quiet"])
	activity["transit_gain"]=float(_art["transit"])
	return activity

func commercial_diagnostics() -> Dictionary:
	var result:=_commercial.diagnostics()
	result["life"]=_life.diagnostics()
	result["art_direction"]=_art.duplicate()
	result["urban_fabric"]={"mesh_batches":UrbanFabric.BATCHES.size(),"instances":_urban_batch_count,"assets":UrbanFabric.COUNTS}
	result["vertical_city"]=_vertical_traffic.diagnostics()
	result["neon_district"]={"structures":NeonLayout.COUNTS,"aircraft":_neon_air.diagnostics()}
	result["foreground_precincts"]=_precinct_transit.diagnostics()
	result["precinct_lighting"]={"overhead":_overhead_records.size(),"field_height":_precinct_field.get_height(),"dynamic_lamps":_active_lamps.size()}
	return result

func advance_lighting() -> void:
	_update_lights()

## Public stage-local optical context; no mutation of combat materials.
func road_field_texture() -> Texture2D:
	return _road_field

func light_data_texture() -> Texture2D:
	return _light_texture

## 返回 [param x] 列和 [param y] 行在首个入射面中的地址。五个方向总是同时参与插值，
## 首次访问时一次读齐。同一高度相邻两面相隔八行，[param width] 与原图列数相同。
func _field_group(x: int, y: int, width: int) -> int:
	var first := y * width + x # y 在 0 至 7 或 40 至 47 范围内。
	if _road_field_valid[first] == 0:
		for face: int in range(5): # 右、左、前、后、上五面保持独立的非线性解码。
			var row := y + face * 8 # 当前入射面在原图中的行。
			var c := _road_field_image.get_pixel(x, row) # 压缩辐射度。
			var q := Vector3(c.r*c.r, c.g*c.g, c.b*c.b) * (16.0/17.25) # 保持原始解码精度。
			_road_field_decoded[row * width + x] = Vector3(1.25*q.x/maxf(.0001,1.0-q.x),
				1.25*q.y/maxf(.0001,1.0-q.y), 1.25*q.z/maxf(.0001,1.0-q.z))
		_road_field_valid[first] = 1
	return first


## [param a] 和 [param b] 为周期两侧的列，[param width] 是采样列数，[param row] 是当前高度的首行。
## 对 [param iz] 的邻域按 [param fx]、[param fz] 双线性插值。下层直接写入五面样本，
## 上层按 [param fy] 混合，始终保持横向、纵向、高度的求值次序。
func _sample_faces(a: int, b: int, width: int, row: int, iz: int, fx: float, fz: float, fy: float) -> void:
	var next := row + mini(iz + 1, 7) # 行末钳制在本方向内。
	var lo_a := _field_group(a, row + iz, width) # 左下邻点。
	var lo_b := _field_group(b, row + iz, width) # 右下邻点。
	var hi_a := _field_group(a, next, width) # 左上邻点。
	var hi_b := _field_group(b, next, width) # 右上邻点。
	var data := _road_field_decoded # 所需的四组均已填完，不在持有期间写入。
	for face: int in range(5): # 同一高度的各个入射方向。
		var offset := width * 8 * face # 当前方向的起点。
		var low := data[lo_a + offset].lerp(data[lo_b + offset], fx) # 此行的横向插值。
		var high := data[hi_a + offset].lerp(data[hi_b + offset], fx) # 下一行的横向插值。
		var value := low.lerp(high, fz) # 该面在本层的实际值。
		_face_values[face] = value if row == 0 else _face_values[face].lerp(value, fy)


## 为世界坐标 [param p] 共用五个入射方向的采样地址。保留各面独立解码、插值和原相加次序。
func _actor_irradiance(p: Vector3) -> Vector3:
	var width := _road_field_width # 周期内的采样列数。
	var x := fposmod(p.x-_travel/ROUTE_PIXELS_PER_M+Layout.PERIOD*.5,Layout.PERIOD)/Layout.PERIOD*float(width)-.5 # 带中心偏移的列。
	var z := clampf((p.z+67.0)/27.0,0,1)*7.0 # 车道深度对应 8 行。
	var ix := floori(x) # 原始列允许越过周期端点。
	var iz := floori(z) # 低侧深度行。
	var a := posmod(ix,width) # 周期左列。
	var b := posmod(ix+1,width) # 周期右列。
	var fx := x-float(ix) # 列间权重。
	var fz := z-float(iz) # 行间权重。
	var fy := clampf((p.y-1.0)/5.0,0,1) # 两个离地高度间权重。
	_sample_faces(a, b, width, 0, iz, fx, fz, 0.0)
	if fy != 0.0:
		_sample_faces(a, b, width, 40, iz, fx, fz, fy)
	var values := _face_values # 五面分别插值后再加权，不预先混色。
	return values[3]*.28 + values[2]*.24 + values[4]*.24 + (values[1]+values[0])*.12


## [param screen] 是当前战斗的逻辑脚点。返回色调、地面投影和阴影不透明度。
func actor_light_sample(screen: Vector2) -> Dictionary:
	if _camera==null or _road_field_image==null:
		return {"tone":Color.WHITE,"cast":Vector2.ZERO,"opacity":0.0}
	var on_deck := DeckGeometry.supports_actor(screen)
	var h := DECK_HEIGHT if on_deck else 0.0
	var floor_point := world_on_plane(screen,h)
	var p := floor_point+Vector3(0,.9,0)
	var city := _actor_irradiance(p) # 五面光场在不同高度的加权结果。
	city=city/(1.0+maxf(city.x,maxf(city.y,city.z))*.24)*1.32
	# Reproduce the actual local illumination without allowing ordinary
	# painted sprite albedo to become emissive.
	var e := Vector3(.085,.105,.155)+city*.48
	if on_deck:
		# Soft illumination bounced from the real inward-facing work lights.
		e+=Vector3(.065,.053,.035)*_convoy_power
	var weighted := Vector3.ZERO
	var direct_weight := 0.0
	var luma_axis := Vector3(.2126,.7152,.0722)
	for i: int in range(_active_lamps.size()): # 保持 GPU 同帧主灯的顺序，不采样上一帧多出的槽位。
		var lamp := _actor_lamps[i] # 本帧灯位和光谱。
		var delta := lamp.source - p # 采样点至灯心的向量。
		var d := delta.length() # 米。
		var ratio := d / lamp.radius # 以灯域半径归一化的距离。
		if ratio >= 1.8:
			continue
		var fall := (1.0-smoothstep(.52,1.8,ratio))/(.28+ratio*ratio) # 与场景的非线性衰减一致。
		if lamp.kind > 0.0:
			var angle := (-delta/maxf(d,.001)).dot(lamp.axis) # 光轴与入射方向的夹角余弦。
			if lamp.kind == 1.0:
				fall *= smoothstep(.93, .989, angle)
			elif lamp.kind == 2.0:
				fall *= smoothstep(.39, .86, angle)
			else:
				fall *= pow(maxf(angle, 0.0), .65)
		var energy := lamp.energy * fall # 保留原来的入射光门槛。
		if energy < .002:
			continue
		var direction := delta.normalized() # 用于投影方向的实际单位矢量。
		var incoming := lamp.hue * energy # 入射光谱。
		e+=incoming*(.095+.035*maxf(direction.y,0.0))
		var weight := incoming.dot(luma_axis)*maxf(direction.y,.06)
		weighted+=direction*weight
		direct_weight+=weight
	if not _reduced:
		var q := (screen-_rotor_point)/Vector2(120,62)
		e*=1.0-.18*_rotor_power*exp(-q.length_squared())
	var bridge := 1.0-smoothstep(_overpass_half-.7,_overpass_half+1.5,absf(p.x-_overpass_x))
	var transmission := _precinct_transmission(p) # 同一位置的遮挡透过率共享给受光与投影。
	e*=(1.0-bridge*.57)*transmission
	var gain := Vector3(pow(maxf(.055,e.x),.43),pow(maxf(.055,e.y),.43),pow(maxf(.055,e.z),.43))*1.13
	var tone := Color(clampf(gain.x,.38,1.18),clampf(gain.y,.38,1.18),clampf(gain.z,.38,1.18),1.0)
	# Cast a short penumbra on the actual platform plane from the combined
	# direct sources. This is a contact-volume approximation, not a duplicate
	# sprite or an arbitrary screen-space light blob.
	var cast := Vector2.ZERO
	var opacity := 0.0
	if on_deck and not _reduced and direct_weight>.025 and weighted.length_squared()>.0001:
		var key := weighted.normalized()
		var world_delta := Vector3(-key.x,0,-key.z)*clampf(1.25/maxf(key.y,.22),.65,4.8)
		cast=screen_point(floor_point+world_delta)-screen_point(floor_point)
		if cast.length()>112.0:
			cast=cast.normalized()*112.0
		opacity=clampf(direct_weight*.24,.035,.31)*(1.0-bridge*.8)*transmission
	return {"tone":tone,"cast":cast,"opacity":opacity}

func actor_tone(screen: Vector2) -> Color:
	return actor_light_sample(screen)["tone"]

func get_hero_screens() -> Array[Rect2]:
	var result: Array[Rect2]=[]
	if not _ready_world:
		return result
	_drift.append_screens(result, _city_screen_point)
	for panel: MeshInstance3D in _screens:
		var aabb := panel.mesh.get_aabb()
		var center := panel.global_transform*aabb.get_center()
		if _city_camera.is_position_behind(center) or (_city_camera.global_position-center).dot(panel.global_transform.basis.z.normalized())<=0:
			continue
		var bounds := Rect2(_city_screen_point(center),Vector2.ZERO)
		for corner: int in range(8):
			bounds=bounds.expand(_city_screen_point(panel.global_transform*aabb.get_endpoint(corner)))
		var visible := bounds.intersection(Rect2(0,120,VIEW.x,216))
		if visible.size.x>=32.0 and visible.size.y>=25.0:
			result.append(visible)
	return result

func set_news_frame(frame: Texture2D,previous: Texture2D=null,blend: float=1.0) -> void:
	if frame!=_current_news or previous!=_previous_news:
		_current_news=frame
		_previous_news=previous
		for material: ShaderMaterial in _live_media:
			var content: Texture2D=material.get_meta("default_content") if frame==null else frame
			var old: Texture2D=content if previous==null or frame==null else previous
			material.set_shader_parameter("screen_content",content)
			material.set_shader_parameter("previous_news",old)
			material.set_shader_parameter("live_feed",frame!=null)
		for material: ShaderMaterial in _news_materials:
			var content: Texture2D=material.get_meta("default_content") if frame==null else frame
			var old: Texture2D=content if previous==null or frame==null else previous
			material.set_shader_parameter("news_content",content)
			material.set_shader_parameter("previous_news",old)
			material.set_shader_parameter("facade_live",frame!=null)
	_news_blend=clampf(blend,0.0,1.0)
	for material: ShaderMaterial in _live_media:
		material.set_shader_parameter("news_blend",_news_blend)
	for material: ShaderMaterial in _news_materials:
		material.set_shader_parameter("news_blend",_news_blend)

func set_reduced(reduced: bool) -> void:
	_reduced=reduced
	if not _ready_world:
		return
	_commercial.set_reduced(reduced)
	_life.set_reduced(reduced)
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter("reduced_quality",reduced)
	_reflection.render_target_update_mode=SubViewport.UPDATE_DISABLED if reduced else SubViewport.UPDATE_ALWAYS
	_bloom.render_target_update_mode=SubViewport.UPDATE_DISABLED if reduced else SubViewport.UPDATE_ALWAYS
	_bloom_wide.render_target_update_mode=SubViewport.UPDATE_DISABLED if reduced else SubViewport.UPDATE_ALWAYS
	_city_exposure.set_shader_parameter("motion_enabled",not reduced)
	_camera.cull_mask = MAIN_GEOMETRY if reduced else MAIN_GEOMETRY | CITY_EXPOSURE_MASK
	_road_material.set_shader_parameter("reflection_enabled",not reduced)
	_film_material.set_shader_parameter("optical_enabled",not reduced)
	_near_material.set_shader_parameter("motion_enabled",not reduced)
	_near_material.set_shader_parameter("near_optics_enabled",not reduced)
	for view: SubViewport in _near_optical_views:
		view.render_target_update_mode=SubViewport.UPDATE_DISABLED if reduced else SubViewport.UPDATE_ALWAYS
	for sample: SubViewport in _shutter_views:
		sample.render_target_update_mode=SubViewport.UPDATE_DISABLED if reduced else SubViewport.UPDATE_ALWAYS
	_update_shutter()
	_main.msaa_3d=Viewport.MSAA_DISABLED if reduced else Viewport.MSAA_2X
	_city.msaa_3d=Viewport.MSAA_DISABLED if reduced else Viewport.MSAA_2X
	_city.size=CITY_MOBILE
	_main.size=PIXELS if reduced or OS.has_feature("mobile") else MAIN_HIGH
	_main_sprite.scale=VIEW/Vector2(_main.size)
	# Bloom samples the same main radiance target after resolution changes.
	_bloom.get_child(0).scale=Vector2(_bloom.size)/Vector2(_main.size)
	_configure_lens(_film_material)
	_configure_lens(_bloom_material)
	_foreground.msaa_3d=Viewport.MSAA_DISABLED if reduced else Viewport.MSAA_2X
	if reduced:
		set_news_frame(null)
	_update_lights()

func get_travel() -> float:
	return _travel

func _surface_at(screen: Vector2,height: float) -> Vector3:
	var fallback := world_on_plane(screen,height)
	if _deck_bounds.grow(30).has_point(screen) or screen.y>=LENS_SEAM:
		return fallback
	var origin := _city_camera.global_position
	var direction := _city_ray(screen)
	var closest := INF
	var result := fallback
	for entry: Dictionary in _occluders:
		var node: MeshInstance3D=entry["node"]
		var c: Vector3=node.global_transform*(entry["center"] as Vector3)
		var h: Vector3=(entry["half"] as Vector3)*node.scale
		var hit: Variant=AABB(c-h,h*2.0).intersects_ray(origin,direction)
		if hit is Vector3:
			var d := origin.distance_squared_to(hit)
			if d<closest:
				closest=d
				result=hit
	return result

func get_bridge_rect() -> Rect2:
	# 同一真实轨道高程和城市镜头，供新闻探照灯遮挡近似。
	var a := _city_screen_point(Vector3(-600.0,Layout.RAIL_Y+0.4,Layout.RAIL_Z+2.3))
	var b := _city_screen_point(Vector3(600.0,Layout.RAIL_Y-2.4,Layout.RAIL_Z+2.3))
	return Rect2(a,Vector2.ZERO).expand(b)

func _exit_tree() -> void:
	_precinct_transit.release()
	_overhead_records.clear()
