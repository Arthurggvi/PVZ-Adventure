## 构建并切换城镇唯一的视口依赖图。透传时改绑定，节点、材质和贴图均继续复用。
extends RefCounted

## DAG 的级别与失效原因。
const Schedule := preload("res://scripts/ui/start_menu/coastal/render_schedule.gd")
## 不读取像素的母图绘制布局。
const Layout := preload("res://scripts/ui/start_menu/coastal/render_layout.gd")
## 将互不相交的风区和港口按原画像素打包，最终显示仍使用一张全幅四边形。
const Patches := preload("res://scripts/ui/start_menu/coastal/composite_patches.gd")
## 内置高亮旁路时仅保留引擎允许的最小目标。
const IDLE_ENTRY_SIZE := Vector2i(2, 2)
## 连续三个调度帧未使用才缩小，避免跨入口和快速移回时反复重建显存。
const ENTRY_RELEASE_FRAMES := 3
## 参考光照与局部调制材质。
var lighting := preload("res://scripts/ui/start_menu/coastal/scene_lighting.gd").new()
## 高亮表现与可选替换 shader。
var entry := preload("res://scripts/ui/start_menu/coastal/entry_highlight.gd").new()
## 共用阵风的陆地及船旗部件。
var wind := preload("res://scripts/ui/start_menu/coastal/wind_layer.gd").new()
## 港口的有序绘制项。
var harbor := preload("res://scripts/ui/start_menu/coastal/scene_harbor.gd").new()
## 记录各级提交及完成状态。
var schedule := Schedule.new()
## 最终显示，包括兼容制作预览的 UI 层。
var output: SubViewport
## 未证明可共享时的单独陆地风视口。
var _wind_view: SubViewport
## 没有建筑配置时直接省略。
var _entry_view: SubViewport
## 正式局部绘制下共用的受光底板。
var _backdrop: TextureRect
## 原画大小与缩放后的菜单窗口、局部图集的物理大小分别记录。
var _canvas_size: Vector2i
## 正式菜单直接显示合成结果。独立制作宿主可以只索取完整视口。
var _display: TextureRect
## 经验证的互斥采样域。索取独立全幅输出后释放这份布局。
var _patches: Patches
## 内置效果可直接显示上游，自定义效果沿用全幅底板的透明混合。
var _compact := false
## 切回内置效果时复用含滤波信息的同一材质。
var _patch_material: ShaderMaterial
## 各局部区域的原图底板，包括窗口缩放时双线性滤波所需的边缘。
var _patch_backgrounds: Array[Sprite2D] = []
## 最近提交给风及底板的输入。
var _land_input: Texture2D
## 已取用的入口视效版本。
var _entry_revision := -1
## 高亮结束后连续处于旁路的帧数，首次进入即恢复全尺寸。
var _entry_idle_frames := 0
## 最近一次绘制时实际影响画面的倍率，无窗光贡献时按中性值处理。
var _energy := Vector4.ONE

## [param host] 提供宿主工厂，[param folder] 是资源根，[param size] 是原画尺寸。
## [param display] 为正式菜单的全幅显示节点，制作工具可保持独立的全幅输出视口。
## [param staggered] 把不同渲染级的首次构造分帧，最后统一交给原调度器。
func configure(host: Node, folder: String, size: Vector2i, display: TextureRect = null, staggered: bool = false) -> void:
	_canvas_size = size
	_display = display
	var layout := Layout.new() # 使用随产物发布的离线边界。
	layout.configure(folder, size, host.motion,
		minf(harbor.BOAT_DRAW_RECT.position.x, harbor.DOCK_DRAW_RECT.position.x))
	output = Layout.make_view(size, host, "Harbor")
	var land_target := output # 正式版的风和港口区域互不影响。
	if not layout.share_wind_and_harbor and FileAccess.file_exists(folder.path_join("config/wind.json")):
		_wind_view = Layout.make_view(size, output, "LandWind")
		land_target = _wind_view
	var parent := land_target # 消费方为父，使 Compatibility 按上游优先绘制。
	if FileAccess.file_exists(folder.path_join("config/entries.json")):
		_entry_view = Layout.make_view(IDLE_ENTRY_SIZE, parent, "EntryHighlight")
		parent = _entry_view
	lighting.configure(host, parent, folder, size, layout.window_lights, host.profile.reference)
	var source := lighting.base_view.get_texture() # 全景与局部窗光都写入同一张目标。
	schedule.add(Schedule.Layer.RELIGHT, lighting.base_view)
	lighting.base_view.size_changed.connect(schedule.invalidate.bind(Schedule.Layer.RELIGHT, Schedule.Cause.INPUT))
	if staggered:
		await host.get_tree().process_frame
	if _entry_view != null:
		entry.configure(host, folder, _entry_view, source)
		schedule.add(Schedule.Layer.ENTRY, _entry_view)
	if _wind_view != null:
		schedule.add(Schedule.Layer.LAND_WIND, _wind_view)
	schedule.add(Schedule.Layer.HARBOR, output)
	if layout.harbor.size != Vector2(size) or (_wind_view != null and not layout.wind.is_empty()):
		_backdrop = Layout.artwork(land_target, source)
		if _wind_view != null and layout.harbor.size != Vector2(size):
			Layout.artwork(output, _wind_view.get_texture())
	wind.configure(host, folder, land_target, source, layout.wind)
	if staggered:
		await host.get_tree().process_frame
	harbor.configure(host, folder, output, _wind_view.get_texture() if _wind_view != null else source,
		layout.harbor, entry.masks.get("harbor"))
	if display == null:
		return
	display.texture = output.get_texture()
	if not layout.share_wind_and_harbor or wind.settings.is_empty():
		return
	var patches := Patches.new() # 在完整原画尺度下建立材质和几何后，仅平移最终绘制项。
	if not patches.configure(size, layout.wind, layout.harbor, harbor.BOAT_DRAW_RECT, harbor.DOCK_DRAW_RECT):
		return
	_patches = patches
	for index: int in patches.regions.size(): # 底板和其上的动效共用整数纹素平移。
		var region: Rect2i = patches.regions[index] # 包括一圈可用于跨边界采样的原画像素。
		var offset: Vector2i = patches.origins[index] - region.position # 区域内所有绘制项使用同一平移。
		var background := Layout.region(output, source, Rect2(region), null) # 空白和滤波边沿均来自同一上游。
		background.position += Vector2(offset)
		background.z_index = -1
		_patch_backgrounds.append(background)
	_patch_material = patches.make_display_material(display, output.get_texture())
	_set_compact(true)

## [param enabled] 让内置效果使用局部目标，或在自定义效果重新定义透明度时恢复原底板混合。
func _set_compact(enabled: bool) -> void:
	if _patches == null or _compact == enabled:
		return
	_compact = enabled
	for index: int in _patches.regions.size(): # 还原位置和移动目标使用同一份布局。
		var offset := _patches.origins[index] - _patches.regions[index].position if enabled else Vector2i.ZERO # 原画像素平移。
		if index < Patches.WIND_COUNT:
			wind.set_output_offset(index, offset)
		else:
			harbor.set_output_offset(offset)
		_patch_backgrounds[index].visible = enabled
	_backdrop.visible = not enabled
	output.size = _patches.size if enabled else _canvas_size
	_display.material = _patch_material if enabled else null
	_display.texture = _backdrop.texture if enabled else output.get_texture()
	schedule.invalidate(Schedule.Layer.HARBOR, Schedule.Cause.SWITCH)

## 外部显式索取可持续采样的全幅 GPU 视口时恢复原布局，依赖调度在下一次绘制填入结果。
func full_output_view() -> SubViewport:
	if _patches != null:
		_set_compact(false)
		for background: Sprite2D in _patch_backgrounds: # 完整底板接管所有区域。
			background.queue_free()
		_patch_backgrounds.clear()
		_patches = null
		_patch_material = null
	return output

## 按原画行列读取当前已完成的背景，只在显式截图时把局部原生像素拼回 CPU 图像。
func capture_image() -> Image:
	if not _compact:
		return output.get_texture().get_image()
	if _land_input == null or not schedule.has_output():
		return null
	var result := _land_input.get_image() # ViewportTexture 的读回是独立图像，保留实际光照和高亮。
	var atlas := output.get_texture().get_image() # 所有风、船、水和引导都已按原来次序在 GPU 合成。
	if result == null or atlas == null:
		return null
	for index: int in _patches.regions.size(): # 只覆盖有局部合成结果的原画像素。
		var bounds: Rect2i = _patches.regions[index] # 目标矩形仍在原画坐标系。
		result.blit_rect(atlas, Rect2i(_patches.origins[index], bounds.size), bounds.position)
	return result

## 在 CanvasItem 的延迟重绘前切换入口、风和港口的采样源。
func update_routes() -> void:
	if not schedule.active:
		return
	var current := Schedule.Layer.RELIGHT # 无高亮时后续级直接采样持久受光图。
	var source := lighting.base_view.get_texture() # 上游身份不再取决于窗光是否正在变化。
	if _entry_view != null:
		var highlighted: bool = entry.needs_view() # 未知替换效果即使零强度也保留完整视口。
		if _entry_revision != entry.revision:
			_entry_revision = entry.revision
			_set_compact(entry.uses_builtin_effect)
			schedule.invalidate(Schedule.Layer.ENTRY, Schedule.Cause.HIGHLIGHT)
		schedule.route(Schedule.Layer.ENTRY, current, highlighted)
		if highlighted:
			_entry_idle_frames = 0
			if _entry_view.size != _canvas_size:
				_entry_view.size = _canvas_size
			source = _entry_view.get_texture()
			current = Schedule.Layer.ENTRY
		elif _entry_view.size != IDLE_ENTRY_SIZE:
			_entry_idle_frames += 1
			if _entry_idle_frames >= ENTRY_RELEASE_FRAMES:
				_entry_view.size = IDLE_ENTRY_SIZE
	if _land_input != source:
		_land_input = source
		if _backdrop != null:
			_backdrop.texture = source
		if _compact:
			_display.texture = source
		for background: Sprite2D in _patch_backgrounds: # 激活入口的同一帧，背景与局部都使用同一高亮结果。
			background.texture = source
		wind.set_source(source)
		if _wind_view == null:
			harbor.set_source(source)
	if _wind_view != null:
		schedule.route(Schedule.Layer.LAND_WIND, current)
		current = Schedule.Layer.LAND_WIND
	schedule.route(Schedule.Layer.HARBOR, current)

## frame_pre_draw 按 [param energy] 和截至本帧的失效原因选择光照精灵，再提交整条依赖链。
func prepare_draw(energy: Vector4) -> void:
	if not schedule.active:
		return
	var local := lighting.needs_window_light(energy) # 正午等无光场的状态只允许原全景光栅。
	var effective := energy if local else Vector4.ONE # 忽略不改变实际输出的灯组运动。
	if _energy != effective:
		_energy = effective
		# 回到中性时必须用全景精灵覆盖最后一次局部绘制，消除旧灯光和局部 UV 的舍入差。
		schedule.invalidate(Schedule.Layer.RELIGHT, Schedule.Cause.MOTION if local else Schedule.Cause.SWITCH)
	var reasons := schedule.pending_reasons(Schedule.Layer.RELIGHT) # 首次、时态、配置及恢复都从完整底图重画。
	if reasons != 0:
		lighting.select_draw(local, reasons != Schedule.Cause.MOTION)
	schedule.prepare()

## [param cause] 为风场动作或启停的失效原因。
func invalidate_wind(cause: int) -> void:
	schedule.invalidate(Schedule.Layer.LAND_WIND if _wind_view != null else Schedule.Layer.HARBOR, cause)
