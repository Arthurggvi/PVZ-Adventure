extends CanvasLayer
## 不日城共享新闻直播。
## 主战场先画，随后本层只复制一次屏幕，再绘制所有电视；HUD 必须位于更高层。
## 本组件接收世界坐标，默认 layer = 4，可由关卡按实际 HUD 层级调整。
## 低特效模式保留静态广告；广告已烘焙进街区图时不绘制覆盖层，也不复制屏幕。

## 着色器在启用直播且屏幕实际进入视野时才加载。
const BROADCAST_SHADER_PATH: String = "res://shaders/adventure/midnight_city/broadcast.gdshader"
## 限制屏幕池大小，防止错误索引导致无限创建节点；本关通常使用两块。
const MAX_SCREEN_COUNT: int = 4
## 电视内部设计尺寸，外部世界矩形通过缩放映射至此尺寸。
const PANEL_SIZE: Vector2 = Vector2(512.0, 288.0)

## 拍摄世界矩形；调用方应传入棋盘实际范围，包含植物、僵尸和弹道。
var _capture_rect: Rect2 = Rect2(230.0, 280.0, 720.0, 360.0)
## 是否处于新闻直播阶段；false 时显示城市商业广告。
var _live: bool = false
## FX OFF 状态；true 时彻底释放直播材质和着色器引用。
var _reduced: bool = false
## 静态广告与边框是否已烘焙进街区图；默认 false 保留独立电视的旧广告回退。
var _baked_advertisement: bool = false
## 必须位于所有电视之前的唯一屏幕复制节点。
var _backbuffer: BackBufferCopy
## 可重复使用的电视节点池，避免街区经过时创建与销毁节点。
var _screens: Array[BroadcastPanel] = []
## 所有电视共用同一着色器资源。
var _shared_shader: Shader
## 所有电视共用同一材质和同一次战场拷贝。
var _shared_material: ShaderMaterial
## 防止着色器加载失败时每帧重复报告错误。
var _shader_failed: bool = false
## 由世界矩形转换得到的有效屏幕 UV。
var _capture_uv: Vector4 = Vector4.ZERO
## 实际裁切后的拍摄像素尺寸，供共享材质保持战场原有宽高比。
var _capture_pixel_size: Vector2 = Vector2.ZERO
## 当拍摄矩形完全离开视口时，停止直播并露出静态广告，避免采样旧数据。
var _capture_valid: bool = false


## 建立默认绘制层与世界跟随方式；调用方可在入树前覆盖 layer。
func _init() -> void:
	layer = 4
	follow_viewport_enabled = true
	follow_viewport_scale = 1.0


## 创建共享复制节点，并初始化拍摄区域。
func _ready() -> void:
	_ensure_backbuffer()
	_refresh_capture_uv()
	_refresh_pipeline()


## 每帧仅更新坐标与可见性，不读取 CPU 截图。
## [param _delta]：引擎帧间隔；电视扫描动画由 GPU 的 TIME 驱动。
func _process(_delta: float) -> void:
	_refresh_capture_uv()
	_refresh_pipeline()


## 一次更新全部屏幕的世界矩形，数组外的旧屏幕会隐藏并保留供复用。
## [param world_rects]：屏幕内容区域的世界矩形，推荐最多两项；空数组关闭所有屏幕。
func set_screen_rects(world_rects: Array[Rect2]) -> void:
	# 只接受有限的屏幕数量，避免不受控地增加渲染节点。
	var active_count: int = mini(world_rects.size(), MAX_SCREEN_COUNT)
	# 活动索引沿用固定节点池，与屏幕当前是否实际绘制分离。
	for screen_index: int in range(active_count):
		configure_screen(screen_index, world_rects[screen_index], true)
	# 超出本次街区数量的节点保留复用，但不再参与视野与复制判断。
	for screen_index: int in range(active_count, _screens.size()):
		_screens[screen_index].is_active = false
		_screens[screen_index].visible = false
	_refresh_pipeline()


## 更新指定屏幕，适合街区池逐栋建筑传入挂载位置。
## [param screen_index]：稳定的池索引，范围 0 至 MAX_SCREEN_COUNT - 1。
## [param world_rect]：屏幕内容区的世界坐标矩形；不包含建筑外框。
## [param is_visible]：该建筑是否处于活动街区；false 时节点保留但不参与直播。
func configure_screen(screen_index: int, world_rect: Rect2, is_visible: bool = true) -> void:
	if screen_index < 0 or screen_index >= MAX_SCREEN_COUNT:
		return
	_ensure_backbuffer()
	while _screens.size() <= screen_index:
		# 每块屏幕只包含一个 ColorRect 与程序绘制包装，无独立 Viewport。
		var new_panel: BroadcastPanel = BroadcastPanel.new()
		new_panel.name = "CityScreen%d" % _screens.size()
		new_panel.visible = false
		add_child(new_panel)
		_screens.append(new_panel)
	# 入参按世界坐标使用；本 CanvasLayer 跟随主视口，相机运动会自动作用。
	var panel: BroadcastPanel = _screens[screen_index]
	panel.position = world_rect.position
	panel.scale = Vector2(maxf(world_rect.size.x, 0.001), maxf(world_rect.size.y, 0.001)) / PANEL_SIZE
	panel.world_rect = world_rect
	panel.is_active = is_visible and world_rect.size.x > 0.0 and world_rect.size.y > 0.0
	_refresh_pipeline()


## 指定直播镜头拍摄范围，不复制战斗逻辑、不改变场上实体。
## [param world_rect]：主战场中的世界坐标矩形，建议排除顶端卡槽与侧面 HUD。
func set_capture_rect(world_rect: Rect2) -> void:
	_capture_rect = world_rect.abs()
	_refresh_capture_uv()
	_refresh_pipeline()


## 切换商业广告与现场新闻；多块电视同步切换。
## [param enabled]：true 为实时战场，false 为静态商业广告。
func set_live(enabled: bool) -> void:
	if _live == enabled:
		return
	_live = enabled
	_refresh_pipeline()


## 指定静态广告由街区底图提供；所有非直播状态都会完全隐藏电视覆盖层。
## [param enabled]：true 保留底图原生广告与边框，false 恢复组件自带的静态广告。
func set_baked_advertisement(enabled: bool) -> void:
	if _baked_advertisement == enabled:
		return
	_baked_advertisement = enabled
	_refresh_pipeline()


## 设置 FX OFF；关闭后不会残留 screen_texture 材质或隐式屏幕复制。
## [param enabled]：true 保留组件广告或已烘焙的底图广告，false 恢复正常直播能力。
func set_reduced(enabled: bool) -> void:
	if _reduced == enabled:
		return
	_reduced = enabled
	if _reduced:
		for panel: BroadcastPanel in _screens:
			panel.set_program(false, null)
		_shared_material = null
		_shared_shader = null
	_refresh_pipeline()


## 保证共享复制节点先于所有电视绘制。
func _ensure_backbuffer() -> void:
	if is_instance_valid(_backbuffer):
		return
	_backbuffer = BackBufferCopy.new()
	_backbuffer.name = "StageBackBuffer"
	_backbuffer.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	# 同层中先拷贝战场，后画电视，避免电视递归捕捉自身。
	_backbuffer.z_index = -100
	add_child(_backbuffer)
	move_child(_backbuffer, 0)


## 使用主视口的 canvas transform 将世界拍摄矩形换算为屏幕 UV。
func _refresh_capture_uv() -> void:
	_capture_valid = false
	_capture_pixel_size = Vector2.ZERO
	if not is_inside_tree():
		return
	# 可见矩形使用当前视口的逻辑渲染尺寸，与 SCREEN_UV 保持一致。
	var viewport: Viewport = get_viewport()
	# 当前逻辑视口的宽高，用于把像素矩形归一化。
	var viewport_size: Vector2 = viewport.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	# Transform2D × Rect2 会求变换后的轴对齐边界，同时支持相机缩放。
	var transformed_rect: Rect2 = viewport.get_canvas_transform() * _capture_rect
	# 只采样本帧实际存在的屏幕区域，避免读取视口外旧数据。
	var clipped_rect: Rect2 = transformed_rect.intersection(Rect2(Vector2.ZERO, viewport_size))
	if clipped_rect.size.x <= 1.0 or clipped_rect.size.y <= 1.0:
		return
	_capture_pixel_size = clipped_rect.size
	_capture_uv = Vector4(
		clipped_rect.position.x / viewport_size.x,
		clipped_rect.position.y / viewport_size.y,
		clipped_rect.size.x / viewport_size.x,
		clipped_rect.size.y / viewport_size.y
	)
	_capture_valid = true
	if is_instance_valid(_shared_material):
		_shared_material.set_shader_parameter("capture_uv", _capture_uv)
		_shared_material.set_shader_parameter("capture_pixel_size", _capture_pixel_size)


## 按活动世界矩形判断是否需要直播；不读取覆盖层 visible，避免隐藏广告后无法恢复直播。
## 返回是否至少有一块有效屏幕进入视口；全部离屏时完全停止屏幕复制。
func _has_visible_screen() -> bool:
	if not is_inside_tree() or not visible:
		return false
	# 本层的最终变换与屏幕节点的实际绘制方式相同。
	var final_transform: Transform2D = get_final_transform()
	# 视口边界用于剔除屏外广告牌。
	var viewport_rect: Rect2 = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	# 活动矩形来自当前街区，即使静态广告覆盖层隐藏，也必须继续参与几何判断。
	for panel: BroadcastPanel in _screens:
		if panel.is_active and panel.world_rect.has_area() and viewport_rect.intersects(final_transform * panel.world_rect):
			return true
	return false


## 只在需要直播时建立唯一共享材质，加载失败时保留广告。
func _ensure_material() -> bool:
	if is_instance_valid(_shared_material):
		return true
	if _reduced or _shader_failed:
		return false
	_shared_shader = load(BROADCAST_SHADER_PATH) as Shader
	if _shared_shader == null:
		_shader_failed = true
		push_warning("不日城新闻着色器未加载，电视已回退静态广告。")
		return false
	_shared_material = ShaderMaterial.new()
	_shared_material.shader = _shared_shader
	_shared_material.set_shader_parameter("capture_uv", _capture_uv)
	_shared_material.set_shader_parameter("capture_pixel_size", _capture_pixel_size)
	_shared_material.set_shader_parameter("panel_design_size", PANEL_SIZE)
	return true


## 同步直播、材质与 BackBufferCopy；任何关闭状态都不会触发隐式复制。
func _refresh_pipeline() -> void:
	if not is_instance_valid(_backbuffer):
		return
	# 实际进入视口、拍摄范围有效且特效开启时才允许读取屏幕。
	var use_live: bool = _live and not _reduced and _capture_valid and _has_visible_screen()
	if use_live:
		use_live = _ensure_material()
	_backbuffer.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if use_live else BackBufferCopy.COPY_MODE_DISABLED
	# 统一设置池中每个覆盖层，烘焙广告模式的所有回退路径均保持底图完整露出。
	for panel: BroadcastPanel in _screens:
		# 非活动街区不绑定直播材质，也不参与绘制。
		var panel_live: bool = use_live and panel.is_active
		panel.visible = panel.is_active and (panel_live or not _baked_advertisement)
		panel.set_program(panel_live, _shared_material if panel_live else null)


class BroadcastPanel:
	extends Node2D
	## 单块电视的纯绘制包装；材质与拍摄结果由外层统一提供。

	## 电视固定设计尺寸，世界矩形的缩放由父组件处理。
	const DESIGN_SIZE: Vector2 = Vector2(512.0, 288.0)
	## 三套独立排版，资源只在本关加载。
	const ADVERTISEMENT = preload("res://scripts/adventure/midnight_city/city_advertisements.gd")
	## 仅屏幕内容使用独立雕塑广告，楼体仍来自真实模型。
	const GALLERY_ART = preload("res://assets/adventure/midnight_city/v3/ads/gallery_after_hours.webp")
	## 原始世界矩形用于判断是否离屏。
	var world_rect: Rect2 = Rect2()
	## 本节点是否对应当前街区的有效屏幕；独立于广告或直播覆盖层的 visible 状态。
	var is_active: bool = false
	## 承载屏幕材质的唯一矩形，不阻挡输入。
	var _picture: ColorRect
	## 是否正在绘制真实新闻画面。
	var _is_live: bool = false
	## 包装文字字体，沿用项目默认主题及其中文字体回退。
	var _font: Font


	## 建立显示平面；放在父绘制后方，以保证新闻文字覆盖在直播上。
	func _init() -> void:
		_picture = ColorRect.new()
		_picture.name = "LivePicture"
		_picture.size = DESIGN_SIZE
		_picture.color = Color.WHITE
		_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_picture.show_behind_parent = true
		_picture.visible = false
		add_child(_picture)


	## 入树后取得实际主题字体，使中文台标沿用现有工程配置。
	func _ready() -> void:
		_font = _picture.get_theme_default_font()
		queue_redraw()


	## 更新节目模式；状态不变时不重新提交静态绘制指令。
	## [param live_picture]：true 显示战场，false 显示静态广告。
	## [param shared_material]：外层唯一共享的直播材质；广告模式传 null。
	func set_program(live_picture: bool, shared_material: ShaderMaterial) -> void:
		# 模式和材质均未改变时无需重绘，位置移动由 CanvasItem 自身处理。
		if _is_live == live_picture and _picture.material == shared_material:
			return
		_is_live = live_picture
		_picture.material = shared_material if live_picture else null
		_picture.visible = live_picture
		queue_redraw()


	## 绘制无外部素材的广告，或为真实直播叠加新闻标识。
	func _draw() -> void:
		# 字体尚未由主题提供时使用引擎默认字体，不延迟屏幕背景显示。
		var draw_font: Font = _font if _font != null else ThemeDB.fallback_font
		if not _is_live:
			_draw_advertisement(draw_font)
		else:
			# 包装按屏幕高度等比绘制，补偿外层矩形的横向缩放，避免字形和 LIVE 圆点变宽。
			var packaging_width: float = DESIGN_SIZE.y * world_rect.size.x / maxf(world_rect.size.y, 0.001)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(DESIGN_SIZE.x / maxf(packaging_width, 0.001), 1.0))
			# 窄灰黑条带与暗红小台标保留新闻识别，不覆盖底图自带的 LED 边框。
			draw_rect(Rect2(0.0, 260.0, packaging_width, 28.0), Color(0.04, 0.045, 0.05, 0.80))
			draw_rect(Rect2(12.0, 12.0, 67.0, 23.0), Color(0.38, 0.12, 0.14, 0.94))
			draw_circle(Vector2(23.0, 23.5), 3.0, Color(0.84, 0.83, 0.81))
			draw_string(draw_font, Vector2(33.0, 29.0), "LIVE", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(0.88, 0.87, 0.85))
			draw_string(draw_font, Vector2(14.0, 280.0), "不日城新闻", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 17, Color(0.79, 0.80, 0.82))
			draw_string(draw_font, Vector2(packaging_width - 164.0, 279.0), "MIDNIGHT PURSUIT", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(0.67, 0.69, 0.72))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


	## 绘制 FX OFF 同样可见的静态城市广告；不使用着色器或动态纹理。
	## [param draw_font]：项目默认字体，包含中文台标的字形回退。
	func _draw_advertisement(draw_font: Font) -> void:
		var design: int = 0 if world_rect.size.x > 260.0 else 1 # 广告身份由实体内屏规格决定，入屏次序不会改变内容。
		if design == 0:
			draw_texture_rect(GALLERY_ART,Rect2(Vector2.ZERO,DESIGN_SIZE),false,Color(0.85,0.85,0.90))
		else:
			ADVERTISEMENT.draw_advertisement(self,Rect2(Vector2.ZERO,DESIGN_SIZE),design,draw_font)
