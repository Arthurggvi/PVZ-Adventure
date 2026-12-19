## 海滨场景宿主。通过同一个依赖图合成受光、交互、风和港口，UI 保持独立。
extends Node

## 首张完整合成帧已经提交绘制。
signal first_composited

## 单一贴图加载与缓存入口。
var assets := preload("res://scripts/ui/start_menu/coastal/asset_store.gd").new()
## 唯一依赖图和各项绘制所有者。
var _render := preload("res://scripts/ui/start_menu/coastal/scene_render_graph.gd").new()
## 共用的阶段编号及失效原因。
const Schedule := preload("res://scripts/ui/start_menu/coastal/render_schedule.gd")
## 制作工具可持续绑定的全幅视口。正式菜单若只需读一帧，使用 [method capture_image]。
var output_view: SubViewport:
	get: return _render.full_output_view()
## 供制作回放查询的局部灯光实际参数。
var light_material: ShaderMaterial
## 供制作回放查询的水面与船体相位。
var harbor_material: ShaderMaterial
## 仅由制作预览显示的独立 UI。
var ui_layer: Node2D
## 旧 0～1 调参接口的参考和采样设置。
var profile: Dictionary
## 旧时态输入的同一采样器。
var _sampler := preload("res://scripts/ui/start_menu/coastal/time_profile.gd").new()
## 原有港口参数，供制作预览热调。
var motion: Dictionary
## 旧预览可查询的 0～1 时态。
var time_progress := 0.0
## 调参门面仍可查询当前风配置。
var wind_controller := _render.wind
## 调参门面仍可查询当前高亮算法及状态。
var entry_highlight := _render.entry
## 既有调参 API，无对宿主的反向持有。
var effects := preload("res://scripts/ui/start_menu/coastal/effect_controls.gd").new()
## 配置不存在的制作目录使用中性默认。
var _effect_profile_path := ""
## 最近写入的水面受光权重。
var _water_gain := NAN
## 动作提交的秒数及船体周期进度。
var _seconds := NAN
## 单独保留原预览接口提交的非归一化相位。
var _phase := NAN
## 首次换绑完成后才能调度，防止入树帧来不及处理 CanvasItem 重绘。
var _routes_ready := false

## [param path] 为逻辑普通贴图路径；始终通过宿主缓存返回。
func texture_file(path: String) -> Texture2D:
	return assets.texture(path)

## [param path] 为浮点技术场，[param size] 为母图尺寸。
func float_texture(path: String, size: Vector2i) -> Texture2D:
	return assets.floating(path, size)

## [param folder] 是美术数据根；[param include_preview_ui] 控制制作工具可用的 UI 占位。
## [param display] 是正式菜单在母图坐标下的显示矩形。未传时保留全幅离屏制作链路。
## [param staggered] 仅在正式切场持有来源帧时分帧构造，同一依赖图仍只装配一次。
func configure(folder: String, include_preview_ui: bool = true, display: TextureRect = null, staggered: bool = false) -> void:
	set_process(false) # 分帧构造期间不访问尚未登记的路由。
	assets.configure(folder)
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("config/pipeline.json"))) # 原画坐标。
	var size := Vector2i(manifest.canvas[0], manifest.canvas[1]) # 完整受光背景和输出使用相同尺寸。
	profile = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("config/time_profile.json")))
	motion = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("config/motion.json")))
	await _render.configure(self, folder, size, display if not include_preview_ui else null, staggered)
	if include_preview_ui and display != null:
		display.texture = _render.output.get_texture()
	light_material = _render.lighting.window_material
	harbor_material = _render.harbor.material
	ui_layer = Node2D.new()
	_render.output.add_child(ui_layer)
	if include_preview_ui:
		for filename: String in ["layer_profile_proposed.png", "layer_console_proposed.png", "layer_toolbar_expanded.png"]: # 制作目录专用。
			var rect := TextureRect.new() # UI 不使用场景材质。
			rect.texture = texture_file(folder.path_join("ui/" + filename))
			rect.size = Vector2(size)
			ui_layer.add_child(rect)
	ui_layer.hide()
	ui_layer.visibility_changed.connect(_render.schedule.invalidate.bind(Schedule.Layer.HARBOR, Schedule.Cause.SWITCH))
	apply_motion()
	effects.configure(entry_highlight, light_material, harbor_material, motion)
	_effect_profile_path = folder.path_join("config/effect_profile.json")
	if FileAccess.file_exists(_effect_profile_path):
		var result: Dictionary = effects.reload_file(_effect_profile_path) # 验证所有分项后才替换。
		assert(result.ok, str(result.get("error", "Invalid effect profile")))
	effects.changed.connect(_render.schedule.invalidate_all.bind(Schedule.Cause.EFFECTS))
	set_time(0.0)
	if DisplayServer.get_name() != "headless":
		process_mode = Node.PROCESS_MODE_ALWAYS
		RenderingServer.frame_pre_draw.connect(_prepare_draw)
		RenderingServer.frame_post_draw.connect(_complete_draw)
	set_process(true)

## 将原港口参数写入现有材质；超过制作包络的配置拒绝。
func apply_motion() -> void:
	assert(is_finite(float(motion.loop_seconds)) and float(motion.loop_seconds) > 0.0)
	assert(absf(motion.boat.heave_px) <= motion.limits.max_heave_px)
	assert(absf(motion.boat.roll_degrees) <= motion.limits.max_roll_degrees)
	assert(absf(motion.boat.sway_px) <= motion.limits.max_sway_px)
	assert(absf(motion.water.displacement_px) <= motion.limits.max_water_displacement_px)
	effects.water.default_period = float(motion.loop_seconds)
	effects.water.default_phase = float(motion.boat.phase_offset)
	_render.harbor.apply_motion(motion)
	set_motion_enabled(motion.enabled)

## [param progress] 为旧调参时态 0～1，与动作时间无关。
func set_time(progress: float) -> void:
	time_progress = clampf(progress, 0.0, 1.0)
	apply_uniforms(_sampler.sample(profile, time_progress), lerpf(1.0, float(motion.water.night_gain), time_progress))

## [param values] 和 [param water_gain] 通过验证才提交；不重复写相同参数。
func apply_uniforms(values: Dictionary, water_gain: float) -> bool:
	if not is_finite(water_gain):
		push_error("Invalid water gain")
		return false
	var change: int = _render.lighting.apply_uniforms(values) # -1 表示完整验证未通过。
	if change < 0:
		return false
	if change > 0:
		invalidate_time()
	if _water_gain != water_gain:
		_water_gain = water_gain
		harbor_material.set_shader_parameter("water_time_gain", water_gain)
		_render.schedule.invalidate(Schedule.Layer.HARBOR, Schedule.Cause.TIME)
	return true

## [param cause] 指明日周期、手动预览或时钟跳变的显式失效。
func invalidate_time(cause: int = Schedule.Cause.TIME) -> void:
	_render.schedule.invalidate(Schedule.Layer.RELIGHT, cause)

## [param enabled] 控制原有港口动画，停用后仍可绘制静态港口引导。
func set_motion_enabled(enabled: bool) -> void:
	_render.harbor.set_motion_enabled(enabled)
	_render.schedule.invalidate(Schedule.Layer.HARBOR, Schedule.Cause.SWITCH)

## [param seconds] 显式动作秒数；所有效果维持各自原周期。
func set_elapsed(seconds: float) -> void:
	_update_motion(seconds, fposmod(seconds / float(motion.loop_seconds), 1.0))

## [param phase] 为旧制作工具提供的可重复船体相位。
func set_phase(phase: float) -> void:
	_update_motion(phase * float(motion.loop_seconds), phase)

## [param seconds] 驱动独立的水、风与灯光；[param phase] 驱动船体及接触纹。
func _update_motion(seconds: float, phase: float) -> void:
	if _seconds == seconds and _phase == phase:
		return
	_seconds = seconds
	_phase = phase
	_render.harbor.set_phase(phase)
	effects.set_elapsed(seconds)
	wind_controller.set_elapsed(seconds)
	if wind_controller.active:
		_render.invalidate_wind(Schedule.Cause.MOTION)
	if _render.harbor.motion_enabled:
		_render.schedule.invalidate(Schedule.Layer.HARBOR, Schedule.Cause.MOTION)

## [param enabled] 切换陆地风与旗帜，不改变水、船或灯光相位。
func set_wind_enabled(enabled: bool) -> void:
	wind_controller.set_enabled(enabled)
	_render.invalidate_wind(Schedule.Cause.SWITCH)
	_render.schedule.invalidate(Schedule.Layer.HARBOR, Schedule.Cause.SWITCH)

## [param id] 指定入口，[param mode] 为可用状态，[param pressed] 是短按反馈。
func set_entry_hover(id: String, mode: String, pressed: bool = false) -> void:
	entry_highlight.set_target(id, mode, pressed)

## [param id] 为主入口，[param strength] 为牌匾同步的内缘提示权重。
func set_entry_guide(id: String, strength: float) -> void:
	if id == "harbor" and strength != _render.harbor.guide_strength:
		_render.harbor.set_guide(strength)
		_render.schedule.invalidate(Schedule.Layer.HARBOR, Schedule.Cause.GUIDE)

## [param delta] 独立推进高亮渐变。
func advance_entry_hover(delta: float) -> void:
	entry_highlight.advance(delta)

## 从当前数据根重载；失败时仍使用上一次已验证的效果。
func reload_effects() -> Dictionary:
	return effects.reload_file(_effect_profile_path)

## [param enabled] 控制所有城镇视口；恢复时同一帧重取实际依赖。
func set_rendering_active(enabled: bool) -> void:
	if enabled == _render.schedule.active:
		return
	_render.schedule.set_active(enabled)
	if enabled:
		_render.schedule.invalidate_all(Schedule.Cause.RESUME)

## 返回各级实时提交和完成世代。
func render_state() -> Dictionary:
	return _render.schedule.snapshot()

## 返回原画尺寸的已合成图像。仅制作录制和验收显式调用时读取 GPU。
func capture_image() -> Image:
	return _render.capture_image()

## 在 CanvasItem 处理延迟重绘前换绑定；frame_pre_draw 只调度既有绘制命令。
func _process(_delta: float) -> void:
	_render.update_routes()
	_routes_ready = true

## 使用本帧最终灯组倍率与失效原因，安排受光范围及下游依赖绘制。
func _prepare_draw() -> void:
	if _routes_ready:
		_render.prepare_draw(effects.lights.energy)

## 第一张完成图才允许揭幕，无需 GPU 同步或纹理读回。
func _complete_draw() -> void:
	var had_output: bool = _render.schedule.has_output() # 只触发一次首帧门限。
	_render.schedule.complete()
	if not had_output and _render.schedule.has_output():
		first_composited.emit()

## 释放渲染信号和调参引用，所有视口、材质和贴图随场景退出回收。
func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_prepare_draw):
		RenderingServer.frame_pre_draw.disconnect(_prepare_draw)
		RenderingServer.frame_post_draw.disconnect(_complete_draw)
