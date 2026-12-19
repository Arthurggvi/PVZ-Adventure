## 不日城机载新闻延时。各楼共用一条12帧/秒的真实录像，只向GPU提交当帧战场已有的画布。
extends "res://scripts/adventure/midnight_city/midnight_city_broadcast.gd"

## 五个轮转画面保证读写不同目标，相隔四次记录，约延迟三分之一秒。
const FRAME_COUNT: int = 5
## 共用的机载播出规格，五张RGBA8颜色画面共约1.1 MiB。
const FRAME_SIZE: Vector2i = Vector2i(320, 180)
## 两次实际摄影之间的秒数；卡顿只记录一幅当前画面，不补画过去的镜头。
const FRAME_INTERVAL: float = 1.0 / 12.0
## 只读已完成帧的灯箱材质，兼容渲染器无需屏幕读取或RenderingDevice。
const FILM_SHADER: Shader = preload("res://shaders/adventure/midnight_city/city_air_feed.gdshader")
## 画廊右墙尽头的水平投影与向上收远的高度，和静态机壳在同一世界坐标对缝。
const RETURN_EDGE: Vector2 = Vector2(36.0, -15.0)

## 专用小画幅；每个节点只持有渲染目标，不复制演员、摄影机或战斗脚本。
var _film: Array[SubViewport] = []
## 已挂载到小画幅上的源画布，用于回收；绝不接入新闻屏和HUD所在的层。
var _source_canvases: Array[RID] = []
## 下次写入的环形位置。
var _write_index: int = 0
## 本段连续可见直播已记录的画面数，进入视野时重新填充，避免残留上一条街的旧片。
var _available: int = 0
## 等待下次摄影的累计真实秒数。
var _accumulator: float = FRAME_INTERVAL
## 当前播出的已完成录像纹理；直播准备时继续显示原有广告。
var _on_air: ViewportTexture
## 与屏幕池一一对应的转角灯箱，楼体经过时只移动父节点。
var _returns: Array[FoldedFace] = []
## 所有侧墙复用同一张录像和同一个暗面材质，没有额外视口或采样批次。
var _return_material: ShaderMaterial


## 一块向街角纵深退去的LED侧面。正面包装文字留在原平面，侧面只延续新闻镜头边缘。
class FoldedFace extends Node2D:
	## 以单位矩形承载完整UV；外层仿射变换负责投影，不扭曲主屏的画面或字幕。
	var picture := ColorRect.new()
	## 最近的实体内屏尺寸；同一栋楼随行程移动时保持已有顶点变换。
	var _face_size: Vector2 = Vector2.ZERO

	## 建立不拦截操作的侧墙材质平面，默认随主屏的节目切换保持隐藏。
	func _init() -> void:
		picture.size = Vector2.ONE
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(picture)
		visible = false

	## [param world_size] 是正面实体在街区中的实际宽高；任意屏幕缩放都保持36×15世界像素的折线。
	func fit(world_size: Vector2) -> void:
		if world_size == _face_size or world_size.x <= 0.0 or world_size.y <= 0.0:
			return
		_face_size = world_size
		var local_edge: Vector2 = RETURN_EDGE * PANEL_SIZE / world_size # 转换至正面包装的本地像素，保留源几何的右上斜边。
		transform = Transform2D(local_edge, Vector2(0.0, PANEL_SIZE.y), Vector2(PANEL_SIZE.x, 0.0))


## [param screen_index] 对应可复用的画廊，[param world_rect] 和 [param is_visible] 沿用主正面挂点。
func configure_screen(screen_index: int, world_rect: Rect2, is_visible: bool = true) -> void:
	super.configure_screen(screen_index, world_rect, is_visible)
	if screen_index < 0 or screen_index >= _screens.size():
		return
	while _returns.size() <= screen_index:
		var fold := FoldedFace.new() # 只在首次遇到此槽时建立，本次直播中持续复用。
		fold.name = "CornerDisplay"
		_screens[_returns.size()].add_child(fold)
		_returns.append(fold)
	_returns[screen_index].fit(world_rect.size)


## [param delta] 是战斗时间步长。仅在特效开启、节目直播且楼屏可见时轮转一个拍摄目标。
func _process(delta: float) -> void:
	_refresh_capture_uv()
	if _live and not _reduced and _capture_valid and _has_visible_screen():
		_accumulator += minf(delta / maxf(Engine.time_scale, 0.001), 0.15)
		if _accumulator >= FRAME_INTERVAL:
			_accumulator = fmod(_accumulator, FRAME_INTERVAL)
			_record_frame()
	elif _available > 0:
		_clear_history()
	_refresh_pipeline()


## 独立取景使用战场世界坐标，不需主窗口UV或读取主屏像素。
func _refresh_capture_uv() -> void:
	_capture_valid = _capture_rect.has_area()


## 主墙离开画框后，倾斜侧面可能仍在街口可见；最后一段LED离屏才停止取景。
func _has_visible_screen() -> bool:
	if not is_inside_tree() or not visible:
		return false
	var transform_to_view: Transform2D = get_final_transform() # 转角在楼体坐标中建模后再经过主镜头。
	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size) # 主窗口的有效逻辑画面。
	for panel: BroadcastPanel in _screens: # 仅核对已经登记且有实际面积的楼屏。
		if panel.is_active and view.intersects(transform_to_view * panel.world_rect.grow_individual(0.0, -RETURN_EDGE.y, RETURN_EDGE.x, 0.0)):
			return true
	return false


## 只切换原广告牌的内容材质，沿用楼体挂点和新闻字版。主视口不用开启背缓冲拷贝。
func _refresh_pipeline() -> void:
	var use_film: bool = _live and not _reduced and _on_air != null and _has_visible_screen() # 多块进场屏共享完全相同的记录帧。
	for index: int in range(_screens.size()): # 固定楼屏池与原生广告排版归基类管理。
		var panel: BroadcastPanel = _screens[index] # 正面与墙角始终共享同一栋楼的显示状态。
		var panel_live: bool = panel.is_active and use_film # 只有有效楼屏加入此次播出。
		panel.visible = panel.is_active and (panel_live or not _baked_advertisement)
		panel.set_program(panel_live, _shared_material if panel_live else null)
		if index < _returns.size():
			var fold: FoldedFace = _returns[index] # 非直播时完全露出美术层已绘制的折面广告。
			fold.visible = panel_live
			fold.picture.material = _return_material if panel_live else null


## 延迟到第一块楼屏需要真实录像时建立环形缓冲，附加原画布不会生成任何战斗实体。
func _prepare_film() -> void:
	var host: Node2D = get_parent() as Node2D # 本关城市节点所在CanvasLayer含车台、建筑与湿路。
	var actors: RID = get_viewport().world_2d.canvas # 原生植物、僵尸、真实弹道及打击特效均在战场根画布。
	if host != null and host.get_canvas() != actors:
		_source_canvases.append(host.get_canvas())
	_source_canvases.append(actors)
	var light: CanvasLayer = host.get_node_or_null(^"MidnightLocalLight") as CanvasLayer if host != null else null # 仅附加机腹灯体积与落光，不接入电视本身。
	if light != null:
		_source_canvases.append(light.get_canvas())
	for slot: int in range(FRAME_COUNT): # 一次建立相同的独立小目标，整段直播不逐帧创建资源。
		var camera := SubViewport.new() # 仅借用已有RenderingServer画布；私有World2D内不放置演员。
		camera.name = "NewsFrame%d" % slot
		camera.size = FRAME_SIZE
		camera.disable_3d = true
		camera.gui_disable_input = true
		camera.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(camera)
		_film.append(camera)
		for index: int in range(_source_canvases.size()): # 真实场景的前后关系为背景、演员、局部光。
			var canvas: RID = _source_canvases[index] # 不更改源画布在主窗口中的堆叠顺序或变换。
			RenderingServer.viewport_attach_canvas(camera.get_viewport_rid(), canvas)
			RenderingServer.viewport_set_canvas_stacking(camera.get_viewport_rid(), canvas, index - _source_canvases.find(actors), 0)
	_shared_material = ShaderMaterial.new()
	_shared_material.shader = FILM_SHADER
	_shared_material.set_shader_parameter("panel_design_size", PANEL_SIZE)
	_return_material = ShaderMaterial.new()
	_return_material.shader = FILM_SHADER
	_return_material.set_shader_parameter("folded_face", true)


## 将当前取景曝光在唯一的写入位；播出四帧之前的独立纹理，避免采样尚在写入的画面。
func _record_frame() -> void:
	if _film.is_empty():
		_prepare_film()
	var camera: SubViewport = _film[_write_index] # 整个街区每个采样时刻只更新一个视口。
	var scale_factor: float = minf(FRAME_SIZE.x / _capture_rect.size.x, FRAME_SIZE.y / _capture_rect.size.y) # 不同取景框始终等比，宽高差留出环境。
	var offset: Vector2 = Vector2(FRAME_SIZE) * 0.5 - _capture_rect.get_center() * scale_factor # 将被跟拍动作置于本帧中心。
	camera.global_canvas_transform = Transform2D(Vector2(scale_factor, 0.0), Vector2(0.0, scale_factor), offset)
	camera.render_target_update_mode = SubViewport.UPDATE_ONCE
	_write_index = (_write_index + 1) % FRAME_COUNT
	_available = mini(_available + 1, FRAME_COUNT)
	if _available == FRAME_COUNT:
		_on_air = _film[_write_index].get_texture()
		_shared_material.set_shader_parameter("air_frame", _on_air)
		_return_material.set_shader_parameter("air_frame", _on_air)


## 丢弃上一段可见直播的帧身份；短暂离屏时复用空闲目标，不继续提交渲染。
func _clear_history() -> void:
	_available = 0
	_write_index = 0
	_accumulator = FRAME_INTERVAL
	_on_air = null
	if _shared_material != null:
		_shared_material.set_shader_parameter("air_frame", null)
	if _return_material != null:
		_return_material.set_shader_parameter("air_frame", null)


## [param enabled] 表示FX OFF；立即归还已分配GPU缓冲，暂停期间切换也不占用录像目标。
func set_reduced(enabled: bool) -> void:
	super.set_reduced(enabled)
	if enabled:
		_release_film()


## 关卡退出后解除借用画布；独立录像纹理与主场景的实体生命周期互不影响。
func _exit_tree() -> void:
	_release_film()


## 归还本场独有的GPU目标，保留父类的静态广告节点复用。
func _release_film() -> void:
	_clear_history()
	for camera: SubViewport in _film: # CanvasLayer从未改变归属，解绑的只是本机位的渲染关系。
		for canvas: RID in _source_canvases: # 与_prepare_film中成功附加的画布一一对应。
			RenderingServer.viewport_remove_canvas(camera.get_viewport_rid(), canvas)
		camera.queue_free()
	_film.clear()
	_source_canvases.clear()
	_shared_material = null
	_return_material = null
