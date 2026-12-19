## 场景内的分层环境合成器：背景折射、低分辨率雾场和选择性柔光。
extends Node
class_name BattleEnvironmentRenderer

## 低分辨率介质场，只计算一次供全屏背景采样。
const FIELD_SHADER = preload("res://shaders/environment/medium_field.gdshader")
## 位于实体之前的背景介质合成。
const MEDIUM_SHADER = preload("res://shaders/environment/background_medium.gdshader")
## 位于实体之后、卡栏之前的亮部合成。
const BLOOM_SHADER = preload("res://shaders/environment/selective_bloom.gdshader")
## 当前背景，用实际画布变换保护近景船体。
var _background: Sprite2D
## 可选的独立天幕，不假设关卡节点名。
var _sky: Sprite2D
## 介质数据视口，四分之一宽高。
var _field: SubViewport
## 三个通道共享的材质实例，均随战斗释放。
var _materials: Array[ShaderMaterial] = []
## 背景、战斗亮部两个明确排序的画布层。
var _layers: Array[CanvasLayer] = []
## 全屏复制与可见层共同启停，不依赖 CanvasLayer 隐藏的隐式行为。
var _copies: Array[BackBufferCopy] = []
var _active := false
var _field_dirty := true
## 普通暂停期间仅缓存值签名，不持有新的场景或资源引用。
var _suspended_signature: Array = []
## 已识别的场景照明材质，换图后更新绑定。
var _light_materials: Array[ShaderMaterial] = []
## 当前地面及天空的材质，固定两个槽位，替换后立即丢弃旧引用。
var _seen_materials: Array[Material] = [null, null]
## 可选的整屏透镜，挂在窗口末尾以先处理输入，仍由本场景同步回收。
var lens: BattleEnvironmentLens
## 延后安装根画布时所需的本场配置。
var _profile: BattleEnvironmentProfile

## [param profile] 提供渲染参数；[param background] 与 [param sky] 仍由原场景负责纹理和坐标。
func configure(profile: BattleEnvironmentProfile, background: Sprite2D, sky: Sprite2D) -> void:
	_profile = profile
	_background = background
	_sky = sky
	_field = SubViewport.new()
	_field.name = "MediumField"
	_field.disable_3d = true
	_field.transparent_bg = true
	_field.gui_disable_input = true
	_field.render_target_update_mode = SubViewport.UPDATE_DISABLED # 首次有效状态才运行介质场。
	add_child(_field)
	var field_material := ShaderMaterial.new() # 数据纹理专属材质，不读屏幕。
	field_material.shader = FIELD_SHADER
	_materials.append(field_material)
	var field_rect := ColorRect.new() # 一个低分辨率四边形覆盖整个雾场。
	field_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	field_rect.material = field_material
	_field.add_child(field_rect)
	_make_composite(-9, MEDIUM_SHADER, "BackgroundMedium")
	_make_composite(8, BLOOM_SHADER, "SelectiveBloom")
	_materials[1].set_shader_parameter("medium_field", _field.get_texture())
	_materials[1].set_shader_parameter("refraction_pixels", profile.refraction_pixels)
	_materials[1].set_shader_parameter("haze_strength", profile.haze_strength)
	_materials[1].set_shader_parameter("haze_color", profile.haze_color)
	_materials[1].set_shader_parameter("event_color", profile.event_color)
	_materials[2].set_shader_parameter("threshold", profile.bloom_threshold)
	_materials[2].set_shader_parameter("gains", profile.bloom_gains)
	_materials[2].set_shader_parameter("radii", profile.bloom_radii)
	_materials[2].set_shader_parameter("medium_field", _field.get_texture())
	_materials[2].set_shader_parameter("haze_color", profile.haze_color)
	_materials[2].set_shader_parameter("veil_strength", profile.veil_strength)
	_resize_field()
	get_viewport().size_changed.connect(_resize_field)
	if profile.screen_refraction_pixels > 0.0:
		_install_lens.call_deferred()

## 等正式场景入树完成后再追加透镜，避免重开时在父视口装配中修改根节点。
func _install_lens() -> void:
	if is_queued_for_deletion():
		return
	lens = BattleEnvironmentLens.new()
	lens.profile = _profile
	get_tree().root.add_child(lens)

## 在 [param layer_index] 建立显式读屏顺序；[param shader] 与 [param label] 指定本次合成的材质和名称。
func _make_composite(layer_index: int, shader: Shader, label: String) -> void:
	var canvas := CanvasLayer.new() # 非跟随画布，原版选卡镜头保持不变。
	canvas.name = label
	canvas.layer = layer_index
	add_child(canvas)
	_layers.append(canvas)
	var copy := BackBufferCopy.new() # 每次读屏都有自己的完整复制，避免读到其他效果的旧缓存。
	copy.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	_copies.append(copy)
	canvas.add_child(copy)
	canvas.hide()
	var material := ShaderMaterial.new() # 仅这个场景持有，阶段退出可完全释放。
	material.shader = shader
	_materials.append(material)
	var rect := ColorRect.new() # UI 输入穿透，实际命中区域不受视觉处理影响。
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = material
	canvas.add_child(rect)

## 跟随视口分辨率而非格子数量缩放开销，低分辨率纹理无需保留历史帧。
func _resize_field() -> void:
	_field.size = Vector2i(get_viewport().get_visible_rect().size / 4.0).max(Vector2i(1, 1))
	_field_dirty = true

## [param seconds] 为真实时钟；[param strength] 为阶段权重；[param event] 与 [param shape] 为共享事件状态。
## [param suspended] 冻结雾场计算，但保持最后一帧供暂停界面显示。
## [param afterglow] 是声画事件消退后平缓恢复的视觉适应量，不改变音频或场景亮度基准。
func apply_state(seconds: float, strength: float, event: Vector4, shape: Vector2, suspended: bool, afterglow: float = 0.0) -> void:
	var active: bool = strength > 0.0001 # 与实际复合层可见条件完全一致。
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size # 缩放会使冻结签名失效。
	var art_rect := Vector4.ZERO # 母图在当前视口的归一化范围。
	var has_board: bool = is_instance_valid(_background) and _background.texture != null # 缺少背景时不覆盖原材质坐标。
	if has_board:
		var rect: Rect2 = _background.get_global_transform_with_canvas() * _background.get_rect() # 实际原画矩形。
		art_rect = Vector4(rect.position.x / viewport_size.x, rect.position.y / viewport_size.y, rect.size.x / viewport_size.x, rect.size.y / viewport_size.y)
	var refresh_frozen: bool = false # 已冻结后实际输入变化，需要一次新的介质绘制。
	if suspended:
		var signature: Array = [seconds, strength, event, shape, afterglow, viewport_size, has_board, art_rect, _material_id(_background), _material_id(_sky), lens.get_instance_id() if is_instance_valid(lens) else 0] # 只记录值和身份，不持有额外引用。
		if signature == _suspended_signature and (not active or not _field_dirty):
			return
		refresh_frozen = not _suspended_signature.is_empty() and signature != _suspended_signature
		_suspended_signature = signature
	else:
		_suspended_signature.clear()
	if is_instance_valid(lens):
		lens.apply_state(seconds, strength, event.w)
	if active and not suspended:
		_cancel_frozen_field_draw()
		_field.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_field_dirty = false
	elif active and (_field_dirty or not _active or refresh_frozen):
		# 暂停时改变尺寸或首次激活，保留一帧有效数据后显式关闭。
		_field.render_target_update_mode = SubViewport.UPDATE_ONCE
		if not RenderingServer.frame_post_draw.is_connected(_finish_frozen_field_draw):
			RenderingServer.frame_post_draw.connect(_finish_frozen_field_draw, CONNECT_ONE_SHOT)
		_field_dirty = false
	elif not active or not RenderingServer.frame_post_draw.is_connected(_finish_frozen_field_draw):
		_cancel_frozen_field_draw()
		_field.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_active = active
	_materials[0].set_shader_parameter("clock_seconds", seconds)
	_materials[0].set_shader_parameter("current_event", event)
	_materials[0].set_shader_parameter("event_shape", shape)
	_materials[2].set_shader_parameter("clock_seconds", seconds)
	for index: int in range(2): # 两次全屏合成共用平滑的阶段渐变。
		_layers[index].visible = active
		_copies[index].copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if active else BackBufferCopy.COPY_MODE_DISABLED
		_materials[index + 1].set_shader_parameter("strength", strength)
		_materials[index + 1].set_shader_parameter("afterglow", afterglow)
	if has_board:
		for material: ShaderMaterial in _materials: # 保留原画空间和现有屏幕合成顺序。
			material.set_shader_parameter("board_rect", art_rect)
	_bind_lights()
	for material: ShaderMaterial in _light_materials: # 天幕和地面照明接收同一环境事件，不再各自持续高亮。
		material.set_shader_parameter("abyss_strength", strength)
		material.set_shader_parameter("ambient_energy", event.w)

## 一次冻结补绘完成后显式关闭视口；恢复前会撤销此回调。
func _finish_frozen_field_draw() -> void:
	if is_instance_valid(_field):
		_field.render_target_update_mode = SubViewport.UPDATE_DISABLED

## 避免旧的冻结请求关闭恢复中的介质场。
func _cancel_frozen_field_draw() -> void:
	if RenderingServer.frame_post_draw.is_connected(_finish_frozen_field_draw):
		RenderingServer.frame_post_draw.disconnect(_finish_frozen_field_draw)

## [param sprite] 的材质身份变化也是冻结状态失效条件。
func _material_id(sprite: Sprite2D) -> int:
	return sprite.material.get_instance_id() if is_instance_valid(sprite) and sprite.material != null else 0

## 只绑定主动声明环境接口的材质；普通关卡材质无须跟随此效果改造。
func _bind_lights() -> void:
	var ground_material: Material = _background.material if is_instance_valid(_background) else null # 当前画面实际地面。
	var sky_material: Material = _sky.material if is_instance_valid(_sky) else null # 当前画面实际天幕。
	if _seen_materials[0] == ground_material and _seen_materials[1] == sky_material:
		return
	for old: ShaderMaterial in _light_materials: # 只撤销已经交出控制权的旧材质。
		if old != ground_material and old != sky_material:
			old.set_shader_parameter("abyss_strength", 0.0)
			old.set_shader_parameter("ambient_energy", 0.0)
	_seen_materials[0] = ground_material
	_seen_materials[1] = sky_material
	_light_materials.clear()
	for candidate: Material in _seen_materials: # 两个精灵可能共享同一材质，只绑定一次。
		var material := candidate as ShaderMaterial # 非 Shader 材质保持原样。
		if material == null or material.shader == null or _light_materials.has(material):
			continue
		for uniform: Dictionary in material.shader.get_shader_uniform_list(): # 仅在换材质时查询一次。
			if uniform.name == "abyss_strength":
				_light_materials.append(material)
				break

## 环境结束后释放对原场景材质的控制，重开和 Boss 不继承参数。
func _exit_tree() -> void:
	_cancel_frozen_field_draw()
	if is_instance_valid(lens):
		lens.dispose()
		lens.queue_free()
	for material: ShaderMaterial in _light_materials: # 材质资源可能继续由原场景使用。
		material.set_shader_parameter("abyss_strength", 0.0)
		material.set_shader_parameter("ambient_energy", 0.0)
