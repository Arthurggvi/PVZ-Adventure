## 每日试炼的切镜。真实场景分别完成接触、回弹和镜头运动，共用原有的资源与首帧屏障。
extends Control

## 主城告示栏。
const TOWN := &"town"
## 当日悬赏大厅。
const HALL := &"hall"
## 原生战场及选卡。
const FIELD := &"field"
## 战场内已提交的结报。
const REPORT := &"report"
## 交给统一切场器按需创建的表现。
const SCRIPT_PATH := "res://scripts/daily_trial/ui/daily_trial_travel.gd"
## 只在主城与大厅之间装配告示栏的近景取景。
const INSPECTION := "res://scripts/daily_trial/ui/daily_trial_notice_inspection.gd"
## 大厅首屏与已引用的战斗支路分别准备，避免冷开合并为一次脚本图解析。
const HALL_COMPONENTS := [
	"res://scripts/daily_trial/ui/daily_trial_poster.gd",
	"res://scripts/daily_trial/ui/daily_trial_tactics.gd",
	"res://scripts/daily_trial/ui/daily_trial_board.gd",
	"res://scripts/daily_trial/content/daily_trial_encounter_plan.gd",
	"res://scripts/daily_trial/ui/daily_trial_warning.gd",
	"res://scripts/daily_trial/ui/daily_trial_result_dialog.gd",
	"res://scripts/daily_trial/battle/daily_trial_battle_runtime.gd",
]
## 告示栏取景用的高清印版，随正式入口已有批次准备。
const NOTICE_PIN := preload("res://scripts/daily_trial/ui/daily_trial_notice_pin.gd")
## 镜头经过印刷插画进入阅读位置的真实秒数。
const OPEN_SECONDS := 1.05
## 从阅读位置移回城镇的真实秒数。
const CLOSE_SECONDS := 0.93
## 阅读机位稳定后，标题、按钮和城镇路牌各自显露的真实秒数。
const FOREGROUND_SECONDS := 0.115
## 海报取景时长，单位为真实秒。
const LOOK_SECONDS := 0.20
## 截至切镜帧的取景速度，单位为每真实秒经过的视口宽度。
const LOOK_SPEED := 0.12
## 结报沿底沿合起需要的真实秒数。资源预备与动作并行。
const REPORT_FOLD_SECONDS := 0.21
## 仅在窗口无法提供有效画幅时保护空首帧。
const BACKING := Color("201b18")

## 开始操作的实际来源身份。
var _origin: StringName
## 目标场景身份。
var _target: StringName
## 只有来往告示栏和大厅才有读报镜头。
var _matched := false
## 兼容画质在同一个目标首帧直接切镜，跳过额外的局部运动。
var _reduced := false
## 资源预热完成前仍显示的真实来源。
var _source: Node
## 真实来源上进行的压钉或取景。
var _source_motion: Tween
## 钉头到支承面的行程。切镜后用同一值恢复。
var _pressure := 0.0
## 已向右取景的视口宽比例，用于加载失败时收回焦点。
var _look := 0.0
## 目标画面就绪后，实际承接卸力动作的场景。
var _landing: Node
## 局部回正起点，避免失败时动作先跳到终点。
var _release_from := 0.0
## 告示栏透视与当前插画，完成后随本次路由释放。
var _inspection: Control
## 已接纳新场景并开始读报镜头。
var _reading := false
## 回主城时保留的原海报。打开时直接由已绘制的新场景提供。
var _hall_picture: Dictionary

## 跨场景衔接的最近一次实际加载进度。
var _progress := 0.0
## 是否已达到原有的慢加载提示阈值。
var _show_hint := false
## 已安排采样，等待实际渲染帧。
var _copy_requested := false
## 冻结帧已能接替来源，允许统一切场器提交。
var _source_ready := false
## 来自真实来源的 GPU 存图，离开对应机位后即释放。
var _buffer: SubViewport
## 只存在于采样帧，用原始画幅复制已经画完的视口。
var _copy: TextureRect
## 源画面按原位置保持到切镜。缩放时保留画幅比。
var _hold: TextureRect
## 小型进度线所处的独立图层，不采样进冻结帧。
var _indicator: Control

## [param origin] 和 [param target] 只描述去向。原有切场器仍管理场景及资源。
static func between(origin: StringName, target: StringName) -> Dictionary:
	var paths := PackedStringArray() # 仅两端都有印刷画面的路线准备近景脚本。
	if (origin == TOWN and target == HALL) or (origin == HALL and target == TOWN):
		if not Global.config_service.optional_rendering_disabled:
			paths.append(INSPECTION)
		if target == HALL:
			paths.append_array(PackedStringArray(HALL_COMPONENTS))
	return {"script": load(SCRIPT_PATH), "origin": origin, "target": target, "prepare_first": paths}

## 只有实际使用近景的路线才申请高清印版。
static func notice_resources() -> PackedStringArray:
	return PackedStringArray() if Global.config_service.optional_rendering_disabled else PackedStringArray([NOTICE_PIN.CLOSE_PRINT])

## [param details] 为界面身份。[param host] 是开始操作的当前真实场景。
func configure(details: Dictionary, host: Node) -> void:
	_origin = details.origin
	_target = details.target
	_matched = (_origin == TOWN and _target == HALL) or (_origin == HALL and _target == TOWN)
	_reduced = Global.config_service.optional_rendering_disabled
	_source = host
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_indicator = Control.new()
	_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_indicator.z_index = 2
	add_child(_indicator)
	_indicator.draw.connect(_draw_loading)
	resized.connect(_indicator.queue_redraw)
	if _matched and not _reduced:
		if _origin == HALL:
			_hall_picture = host.notice_picture()
		_source_motion = _motion()
		_source_motion.tween_method(_press_notice, 0.0, 1.0, 0.19) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

## [param enabled] 由原先的延迟门槛决定。只在真实等待时画底部细线。
func set_loading_hint(enabled: bool) -> void:
	_show_hint = enabled
	_indicator.queue_redraw()

## [param value] 是共享批次公布的进度，跨场景不回退。
func set_loading_progress(value: float) -> void:
	_progress = maxf(_progress, value)
	if _show_hint:
		_indicator.queue_redraw()

## 仅在依赖和来源动作已就绪时索取完整原帧。返回真表示来源可以离场。
func stage_source() -> bool:
	if not _reduced and _origin == HALL and _target == FIELD and _source_motion == null:
		_source_motion = _motion()
		_source_motion.tween_method(_track_poster, 0.0, 1.0, LOOK_SECONDS)
	if _source_motion != null and _source_motion.is_running():
		return false
	if not _copy_requested:
		_copy_requested = true
		if _matched and not _reduced:
			var inspection_script := ResourceLoader.get_cached_ref(INSPECTION) as Script # 共用批次在切场前保留资源。
			if inspection_script != null:
				_inspection = inspection_script.new()
				add_child(_inspection)
				_inspection.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				if _origin == TOWN:
					_inspection.capture_town(_source)
		_indicator.queue_redraw()
		# 先呈现一个无临时进度线的原画面，再从已提交的上一帧拷贝。
		RenderingServer.frame_post_draw.connect(_copy_source, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	return _source_ready

## 临时运动与原来的加载计时共用真实时间，暂停中的结报也能路由。
func _motion() -> Tween:
	return create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)

## [param pressure] 写到真正的纸角和来源机位上。
func _press_notice(pressure: float) -> void:
	_pressure = pressure
	_source.set_daily_trial_pressure(pressure)
	_source.set_daily_trial_foreground(1.0 - smoothstep(0.10, 0.94, pressure))

## [param progress] 经过二次曲线后给出位移，末帧速度与战场首段一致。
func _track_poster(progress: float) -> void:
	_look = LOOK_SPEED * LOOK_SECONDS * 0.5 * progress * progress
	_source.set_daily_trial_preview(_look)

## 把已经渲染完的一帧交给同尺寸 GPU 表面，下一次绘制后停用。
func _copy_source() -> void:
	var viewport := get_viewport() # 来源仍在正常渲染，选卡和主城无须另行实例化。
	var logical := viewport.get_visible_rect().size # 保留窗口自带的等比留边。
	var window := viewport as Window # 物理尺寸不含 ViewportTexture 报告中的额外 DPI 采样倍数。
	var raster := Vector2i(viewport.get_texture().get_size()) # 嵌套视口直接沿用自身输出。
	if window != null and logical.x > 0.0 and logical.y > 0.0:
		var ratio := minf(window.size.x / logical.x, window.size.y / logical.y) # 只复制窗口实际绘出的画幅。
		raster = Vector2i((logical * ratio).floor())
	if raster.x < 2 or raster.y < 2:
		_source_ready = true
		queue_redraw()
		return
	_buffer = SubViewport.new()
	_buffer.name = "FrozenFrame"
	_buffer.size = raster
	_buffer.disable_3d = true
	_buffer.gui_disable_input = true
	_buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_buffer)
	_copy = TextureRect.new()
	_copy.texture = viewport.get_texture()
	_copy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_copy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_buffer.add_child(_copy)
	_copy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_buffer.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(_retain_source, CONNECT_ONE_SHOT | CONNECT_DEFERRED)

## 结束拷贝，只按原构图显示这一帧，罩住目标未就绪的内部帧。
func _retain_source() -> void:
	_buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_copy.texture = null
	_copy.queue_free()
	_copy = null
	_hold = TextureRect.new()
	_hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold.texture = _buffer.get_texture()
	_hold.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hold.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_hold)
	_hold.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_source_ready = true

## 由统一切场器接收画面时恢复视口坐标。
func adopt() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## [param host] 已画完首帧。[param failed] 时该宿主仍为来源，恢复已走过的真实行程。
## 返回读报镜头或失败恢复的秒数，其他路线仍在此处一次交接。
func begin_reveal(host: Node, failed: bool) -> float:
	_show_hint = false
	_indicator.hide()
	if failed and _source_motion != null and _source_motion.is_running():
		_source_motion.kill()
	_landing = host
	if failed and _matched and not _reduced:
		_landing.set_daily_trial_foreground(1.0)
	if _matched and not _reduced and not failed:
		_landing.set_daily_trial_pressure(1.0)
		_pressure = 1.0
		var opening := _origin == TOWN # 正反镜头使用同一组地标。
		if opening:
			_hall_picture = host.notice_picture()
		if is_instance_valid(_hold) and is_instance_valid(_inspection):
			if _hall_picture.get("art") is Texture2D:
				_begin_notice_reading(opening)
				RiftUiFeedback.attach(host)
				RiftUiFeedback.cue(host, "page")
				return (OPEN_SECONDS if opening else CLOSE_SECONDS) + FOREGROUND_SECONDS
	if not failed and _target == FIELD:
		var camera: MainGameCamera = host.get("camera_2d") as MainGameCamera # 选卡镜头继续海报的取景速度。
		if camera != null and _look > 0.0:
			camera.set_preview_entry_velocity(LOOK_SPEED)
	_drop_hold()
	if not failed and (_matched or _target == FIELD):
		RiftUiFeedback.attach(host)
		RiftUiFeedback.cue(host, "deploy" if _target == FIELD else "page")
	_release_from = _pressure if _matched else _look
	return 0.24 if _release_from > 0.0 and (failed or _matched) else 0.0

## [param opening] 决定来源帧用在哪一端。近景只读取显式传入的纹理。
func _begin_notice_reading(opening: bool) -> void:
	_reading = true
	_landing.set_daily_trial_foreground(0.0)
	if not opening:
		_inspection.capture_town(_landing)
		# 取景已持有城镇成品。复用航海图使用的隐藏调度，暂时无需再画水面和风区。
		_landing.set_navigation_background_covered(true)
	_inspection.seek(0.0 if opening else 1.0, 1.0)
	_inspection.join(opening, _hold.texture, _hall_picture)
	_hold.hide()

## 取景投影已定义加减速。其他路线仍使用统一的三次缓动。
func reveal_transition_type() -> Tween.TransitionType:
	return Tween.TRANS_LINEAR if _reading else Tween.TRANS_CUBIC

## [param progress] 从 0 到 1 推进取景；失败时还原已有的纸角按压。
func animate(progress: float) -> void:
	if _reading:
		_animate_notice_reading(progress)
		return
	var remaining := _release_from * (1.0 - progress) # 先释放此前实际走过的位移。
	if _matched:
		_landing.set_daily_trial_pressure(remaining - _release_from * 0.13 * sin(PI * smoothstep(0.70, 1.0, progress)))
	else:
		_landing.set_daily_trial_preview(remaining)

## [param progress] 在原机位退场，留下少量时间接入独立的原生界面。
func _animate_notice_reading(progress: float) -> void:
	var opening := _origin == TOWN # 正反镜头使用相同的场景地标。
	var seconds := OPEN_SECONDS if opening else CLOSE_SECONDS # 摄影机和排版分别计时。
	var elapsed := progress * (seconds + FOREGROUND_SECONDS) # 实际经过的秒数。
	if elapsed >= seconds:
		if is_instance_valid(_inspection):
			if not opening:
				_landing.set_navigation_background_covered(false)
			_landing.set_daily_trial_pressure(0.0)
			_drop_hold()
		_landing.set_daily_trial_foreground(smoothstep(0.0, FOREGROUND_SECONDS, elapsed - seconds))
		return
	var movement := elapsed / seconds # 用于保持镜头正反方向的对应关系。
	var position_on_paper := movement if opening else 1.0 - movement # 城镇为零，大厅为一。
	var town_pressure := 1.0 if opening else smoothstep(0.0, 0.30, position_on_paper) # 城镇末帧对齐实际机位。
	_inspection.seek(position_on_paper, town_pressure)
	if is_instance_valid(_hold) and ((opening and position_on_paper >= 0.055) or (not opening and position_on_paper < 0.84)):
		_inspection.release_source()
		_release_source_frame()
	if not opening:
		_landing.set_daily_trial_pressure(town_pressure)
		if position_on_paper <= 0.07:
			_landing.set_navigation_background_covered(false)
	elif movement >= 0.64:
		_landing.set_daily_trial_pressure(1.0 - smoothstep(0.64, 0.96, movement))

## 释放来源缓冲，保障余下行程只持有当前需要的纹理。
func _release_source_frame() -> void:
	_source_ready = false
	if is_instance_valid(_hold):
		_hold.hide()
		_hold.texture = null
		_hold.queue_free()
		_hold = null
	if is_instance_valid(_buffer):
		_buffer.queue_free()
		_buffer = null

## 普通切镜也在这里交还画面。临时母图随近景一起释放。
func _drop_hold() -> void:
	hide()
	if is_instance_valid(_inspection):
		_inspection.queue_free()
		_inspection = null
	_release_source_frame()

## 仅在窗口不能提供原帧时填补第一帧。
func _draw() -> void:
	if _source_ready and _hold == null:
		draw_rect(Rect2(Vector2.ZERO, size), BACKING)

## 慢加载沿用同一条进度线。拷贝帧前暂时收起，以免固化到原画面上。
func _draw_loading() -> void:
	if not _show_hint or (_copy_requested and not _source_ready) or _progress >= 1.0:
		return
	var span := minf(130.0, size.x * 0.21) # 提示只占底部少量空间。
	var track := Rect2(size.x * 0.5 - span * 0.5, size.y - 21.0, span, 3.0) # 进度以屏幕中心为基线。
	_indicator.draw_rect(track.grow(1.0), Color(0.09, 0.07, 0.05, 0.78))
	_indicator.draw_rect(Rect2(track.position, Vector2(span * _progress, track.size.y)), Color("debb78"))
