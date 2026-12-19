## 家园独占的三维画质租约。桌面沿用原画质；移动端根据物理画幅和持续帧耗选择档位。
extends Node

## 档位的目标三维像素数：优先保留光照和材质，最后才降低采样尺寸。
const PIXEL_BUDGETS := [1000000.0, 720000.0, 480000.0]
## 原生双线性采样的最低比例，避免高分屏过度模糊。
const MIN_SCALE := .5
## 每个观测窗口的真实秒数，单次加载尖峰不参与降档。
const SAMPLE_SECONDS := 2.0
## 连续两个超预算窗口才降档；同一次家园会话不自动升档，避免反复重建缓冲。
const SLOW_WINDOWS := 2
## 窗口中超过目标帧预算的比例阈值。
const SLOW_RATIO := .40

## 借用的视口仅在本场景生命周期内改动，二维界面及相机投影仍使用原视口。
var _view: Viewport
## 进入前的抗锯齿、缩放模式与比例；离开时一并归还。
var _old_msaa: Viewport.MSAA
var _old_mode: Viewport.Scaling3DMode
var _old_scale: float
## 调用方判断正式场景、加载交接是否允许采样。
var _can_sample: Callable
## 实际启用移动策略的标记，PC 不注册每帧回调。
var _mobile := false
## 当前档位下标，零为质量优先。
var _tier := 0
## 上次单调时间、窗口累计秒数和实际帧数。
var _last_usec := 0
var _seconds := 0.0
var _frames := 0
var _slow_frames := 0
## 连续超预算窗口数。
var _slow_windows := 0
## ?????????????????????? GPU ???
var _paused := false
var _focused := true

## [param view] 为实际家园视口，[param can_sample] 为安全采样条件。
## [param mobile] 由入口按平台选择，也允许隔离性能验证显式启用。
func acquire(view: Viewport, can_sample: Callable, mobile: bool) -> void:
	if _view != null:
		return
	_view = view
	_can_sample = can_sample
	_mobile = mobile
	_old_msaa = view.msaa_3d
	_old_mode = view.scaling_3d_mode
	_old_scale = view.scaling_3d_scale
	if _mobile:
		_view.size_changed.connect(_apply_tier)
		_apply_tier()
	else:
		_view.msaa_3d = Viewport.MSAA_2X
	set_process(_mobile)

## [param pixels] 为实际画幅像素总数，[param tier] 为预算档位。不会超采样。
static func scale_for_pixels(pixels: float, tier: int) -> float:
	return clampf(sqrt(PIXEL_BUDGETS[clampi(tier, 0, PIXEL_BUDGETS.size() - 1)] / maxf(pixels, 1.0)), MIN_SCALE, 1.0)

## 按实际窗口像素数计算三维缓冲比例，不使用逻辑 UI 尺寸。黑边不影响保守上限。
func _apply_tier() -> void:
	if not is_instance_valid(_view):
		return
	var dimensions := _view.get_texture().get_size() # 非 Window 视口也可用于隔离验证。
	if _view is Window:
		dimensions = Vector2((_view as Window).size)
	var scale := scale_for_pixels(dimensions.x * dimensions.y, _tier) # 缩放只作用于三维缓冲。
	if _view.scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR:
		_view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	if not is_equal_approx(_view.scaling_3d_scale, scale):
		_view.scaling_3d_scale = scale
	var msaa := Viewport.MSAA_2X if _tier == 0 else Viewport.MSAA_DISABLED # 优先移除多重采样，而非关闭实体阴影。
	if _view.msaa_3d != msaa:
		_view.msaa_3d = msaa

## [param _delta] 不用于计算帧间隔：游戏倍速与物理补步不应影响画质策略。
func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec() # 单调时钟，不依赖设备日历。
	var elapsed := float(now - _last_usec) / 1000000.0 if _last_usec != 0 else 0.0 # 实际帧间隔秒。
	_last_usec = now
	if _paused or not _focused or not _can_sample.is_valid() or not _can_sample.call() or elapsed <= 0.0 or elapsed > 1.5:
		_reset_window(true)
		return
	var target := minf(float(Engine.max_fps), 60.0) if Engine.max_fps > 0 else 60.0 # 尊重已有帧率上限。
	_seconds += elapsed
	_frames += 1
	if elapsed > 1.32 / target:
		_slow_frames += 1
	if _seconds < SAMPLE_SECONDS:
		return
	if float(_slow_frames) / float(maxi(_frames, 1)) >= SLOW_RATIO and _seconds / float(_frames) > 1.15 / target:
		_slow_windows += 1
	else:
		_slow_windows = 0
	_reset_window(false)
	if _slow_windows >= SLOW_WINDOWS:
		_tier = mini(_tier + 1, PIXEL_BUDGETS.size() - 1)
		_apply_tier()
		_reset_window(true)
		if _tier == PIXEL_BUDGETS.size() - 1:
			set_process(false) # 最低档不再测帧，只响应尺寸变动。

## [param clear_streak] 为真时也丢弃此前的慢窗口，避免将切场或后台暂停累计为性能压力。
func _reset_window(clear_streak: bool) -> void:
	_seconds = 0.0
	_frames = 0
	_slow_frames = 0
	if clear_streak:
		_slow_windows = 0

## [param what] 为系统暂停、恢复通知，丢弃非活动间隔。
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_paused = true
		NOTIFICATION_APPLICATION_RESUMED:
			_paused = false
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_focused = true
		_:
			return
	_last_usec = 0
	_reset_window(true)

## 归还本场景借用的设置。不改变项目全局渲染器、帧率、阴影或存档。
func _exit_tree() -> void:
	if not is_instance_valid(_view):
		return
	if _mobile:
		_view.size_changed.disconnect(_apply_tier)
		_view.scaling_3d_mode = _old_mode
		_view.scaling_3d_scale = _old_scale
	_view.msaa_3d = _old_msaa
	_view = null
