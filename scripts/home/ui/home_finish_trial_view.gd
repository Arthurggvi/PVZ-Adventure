## 百货试铺的只读三维客厅。材质交接用同机位的 GPU 留帧混合。
extends Control

## 房间完成真正的首帧后，窗口才能从货架淡入。
signal frame_ready

## 展台视口按逻辑画幅放大采样，保留墙角和木纹细节。
const PIXEL_SCALE := 1.5
## 以门和窗作为饰面展示的构图参照，单位为弧度。
const TRIAL_YAW := 2.58
## 新旧饰面的混合时长，单位为秒。
const BLEND_TIME := .27
## 操作结束后留几帧完成墙体裁切，再停止三维渲染。
const RENDER_TAIL := .42
## 初始开放房间在存档和模型中使用同一身份。
const ROOM := HomeStarterLayout.LIVING_ID

## 已保存的两个饰面身份，仅在装配时快照。
var _originals: Dictionary
## 最近一次装配完成的试铺组合，以及交接期间排队的选择。
var _displayed: Dictionary
var _requested: Dictionary
## 两类房间材质与商店样板沿用同一份目录。
var _palette := HomeFinishPalette.new()
## 正式客厅装配与镜头，属于试铺专属的三维世界。
var _world: HomeStarterWorld
var _rig: HomeCamera
## 只使用正式室内的手势仲裁，不给家具提交交互。
var _gestures: HomeInput
## 实际呈现三维房间的输入容器与隔离的渲染视口。
var _stage_host: SubViewportContainer
var _stage_view: SubViewport
## 用二维视口保留换材质前的颜色画面，无需复制房间或读回纹理。
var _capture: SubViewport
var _held: TextureRect
## 镜头和裁切动画停稳后冻结视口。
var _idle: Timer
## 等待留帧、准备新画面及淡出旧帧是一段不可重入的交接。
var _changing := false
## 交接前已有未结束的运镜或裁墙，连点时留待最后一轮试铺恢复。
var _resume_camera := false
var _mix: Tween
## 外层已揭幕时才让触摸和鼠标进入房间。
var _interactive := false
## 出场中冻结画面及资源准备，等待外层释放。
var _stopped := false
## 只在当前试铺确实装配了盆栽时释放其共享绘制资源。
var _has_crops := false

## 装配正式 [param packed_stage]。根据 [param originals]、[param records] 和 [param attic] 重现场景，
## 再把 [param selection]、[param crops] 与 [param dark_lamps] 用于局部视口的试铺画面。
func mount(packed_stage: PackedScene, originals: Dictionary, records: Array, attic: bool, selection: Dictionary,
		crops: Dictionary, dark_lamps: Dictionary = {}) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_originals = originals.duplicate()
	_displayed = selection.duplicate()
	_requested = _displayed
	_build_viewports()

	var stage := packed_stage.instantiate() as Node3D # 与正式家园共用房间、灯光和相机节点。
	_stage_view.add_child(stage)
	_world = stage.get_node("World")
	_rig = stage.get_node("CameraRig")
	if attic:
		_world.sync_unlocked(["attic"], true)
	_world.select_view(ROOM)
	_world.furnishings.set_lamp_states(dark_lamps, true)
	_world.furnishings.apply(records, [ROOM])
	for id: String in crops: # 作物只展示进入瞬间，沿用家园的土面和花冠。
		var pot := _world.furnishings.placed_piece(id) # 根节点随同一只盆进入场景。
		var visual := HomeCropVisual.attach_to(pot) if pot != null else null # 空盆与缺失模型不生成作物。
		if visual != null:
			var crop: Dictionary = crops[id] # 不带灌溉、成熟轮询或采收行为。
			visual.present(crop.plant, crop.quality, crop.stage, false)
			_has_crops = true
	_apply_finishes(_displayed)

	var ground := stage.get_node("InteriorBackdrop") as MeshInstance3D # 底色跟随该客厅的取景中心。
	var finish := (ground.mesh as PlaneMesh).material.duplicate() as ShaderMaterial # 独立于正式家园实例。
	finish.set_shader_parameter("focus_anchor", Vector2.ZERO)
	ground.material_override = finish
	var top := 4.07 if attic else 3.20 # 楼梯齐全时纳入构图上缘，单位为米。
	var center := Vector3.UP * ((top - .17) * .5 - .46) # 小画幅中给较近的楼板边缘留出空间。
	_rig.frame_room(center, HomeStarterLayout.LIVING_FOOTPRINT.size, top + .17, TRIAL_YAW)
	_rig.zoom(1.12)
	_rig.settle()
	_rig.set_process(false)
	_world.update_cutaway(_rig.destination_eye(), true)
	_rig.pose_changed.connect(_on_camera_pose)

	_gestures = HomeInput.new()
	_gestures.rig = _rig
	_gestures.camera_only = true
	_gestures.room_switching = true
	_stage_view.add_child(_gestures)
	_stage_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not _stopped:
		frame_ready.emit()

## [param enabled] 为外层试铺窗口的输入开放状态。
func set_interactive(enabled: bool) -> void:
	_interactive = enabled and not _stopped
	_sync_gestures()

## 提交最新的 [param selection]。快速连点时让正在显示的交接结束，再应用最后选中的组合。
func show_finishes(selection: Dictionary) -> void:
	if not _interactive:
		return
	_requested = selection.duplicate()
	if not _changing:
		_show_requested()

## 保持当前可见帧，终止后续交互和补间。
func stop() -> void:
	_stopped = true
	set_interactive(false)
	if is_instance_valid(_mix):
		_mix.kill()
	if _stage_view != null:
		_idle.stop()
		_capture.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_stage_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _rig != null:
		_rig.set_process(false)

## 窗口关闭后释放共享作物绘制缓存，仍在树里的实例自行持有其材质。
func _exit_tree() -> void:
	if _has_crops:
		HomeCropVisual.release_shared_art()

## 一台正式三维相机与一个仅用于换材质的二维颜色缓冲。
func _build_viewports() -> void:
	var pixels := Vector2i((size * PIXEL_SCALE).round()) # 两个缓冲同分辨率，换材质时不改变像素位置。
	_stage_host = SubViewportContainer.new()
	_stage_host.stretch = true
	_stage_host.size = Vector2(pixels)
	_stage_host.scale = size / Vector2(pixels)
	_stage_host.focus_mode = Control.FOCUS_NONE
	_stage_host.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_stage_host.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_stage_host)
	_stage_view = SubViewport.new()
	_stage_view.size = pixels
	_stage_view.own_world_3d = true
	_stage_view.msaa_3d = Viewport.MSAA_2X
	_stage_host.add_child(_stage_view)

	_capture = SubViewport.new()
	_capture.disable_3d = true
	_capture.gui_disable_input = true
	_capture.world_2d = World2D.new()
	_capture.size = pixels
	_capture.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_capture)
	_capture.add_child(_screen(_stage_view.get_texture(), Vector2(pixels)))
	_held = _screen(_capture.get_texture(), size)
	_held.hide()
	add_child(_held)

	_idle = Timer.new()
	_idle.one_shot = true
	_idle.timeout.connect(_freeze_render)
	add_child(_idle)

## 在 [param dimensions] 内一比一匹配 [param art] 的成像画幅，不处理输入。
static func _screen(art: Texture2D, dimensions: Vector2) -> TextureRect:
	var image := TextureRect.new() # 源场景和留帧的像素严格对齐。
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	image.texture = art
	image.size = dimensions
	return image

## 根据相机真实 [param eye] 更新正式的室内裁切，静止画面按需冻结。
func _on_camera_pose(eye: Vector3) -> void:
	if _stopped:
		return
	if _changing:
		_resume_camera = true
		return
	_world.update_cutaway(eye)
	_stage_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_idle.start(RENDER_TAIL)

## 房间裁切结束后保留最近一帧，不让后台视口持续渲染。
func _freeze_render() -> void:
	_stage_view.render_target_update_mode = SubViewport.UPDATE_DISABLED

## 暂停材质交接与退场期间的手势，期间点击样板仍可排队。
func _sync_gestures() -> void:
	if _gestures == null:
		return
	_gestures.room_switching = not _interactive or _changing
	if _gestures.room_switching:
		_gestures.cancel()

## 用 GPU 保留上一帧，再将真实墙面和地面换为最新选择，期间固定机位。
func _show_requested() -> void:
	var target := _requested # 本次交接锁定组合，新操作可替换待处理组合。
	if _resolve("wall", target) == _resolve("wall", _displayed) and _resolve("floor", target) == _resolve("floor", _displayed):
		_displayed = target
		return
	_changing = true
	_sync_gestures()
	_resume_camera = _resume_camera or _rig.is_processing() or not _idle.is_stopped()
	_rig.set_process(false)
	_idle.stop()
	_world.freeze_cutaway()
	_stage_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if _stopped:
		return
	_capture.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if _stopped:
		return
	_held.modulate.a = 1.0
	_held.show()
	_apply_finishes(target)
	_stage_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if _stopped:
		return
	_mix = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_mix.tween_property(_held, "modulate:a", 0.0, BLEND_TIME)
	_mix.tween_callback(_finish_mix.bind(target))

## 交接至 [param target] 后释放旧帧，继续处理最新的排队选择或恢复镜头。
func _finish_mix(target: Dictionary) -> void:
	_held.hide()
	_displayed = target
	_changing = false
	_show_requested()
	_sync_gestures()
	if not _changing:
		if _resume_camera:
			_rig.set_process(true)
		_resume_camera = false

## [param selection] 的空选项恢复 [param category] 在房间的原有饰面。
func _resolve(category: String, selection: Dictionary) -> String:
	var style: String = selection.get(category, "") # 空字符串只用于预览里的「当前」选项。
	return _originals.get(category, HomeDecorCatalog.DEFAULT_FINISH) if style.is_empty() else style

## 以 [param selection] 的组合更新正式模型的墙面与地板，保留玄关石砖。
func _apply_finishes(selection: Dictionary) -> void:
	_world.set_room_finishes(ROOM, _palette.material("floor", _resolve("floor", selection)),
			_palette.material("wall", _resolve("wall", selection)))
