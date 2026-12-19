## 废弃学校的整屏模拟信号；复用现有战场指针映射。
extends BattleEnvironmentLens

## 唯一的黑白信号及走片材质。
const SIGNAL_SHADER := preload("res://shaders/adventure/wonderland/abandoned_school_signal.gdshader")
## 第一条撕裂：中心、半宽、偏移 UV。
var _tear_a := Vector3.ZERO
## 第二条撕裂，和 shader 共用数值。
var _tear_b := Vector3.ZERO
## 缓存已提交参数，不重复向渲染服务器发送相同值。
var _uniform_cache: Dictionary[StringName, Variant] = {}

## 安装于游戏 HUD 上方、正式切场遮幕下方。
func _ready() -> void:
	super()
	name = "SchoolSignal"
	layer = 98
	_material.shader = SIGNAL_SHADER
	visible = true
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	set_process(false)
	set_process_input(false)

## [param active] 为本场是否需要后处理；稳定白日停用屏幕复制。
func set_signal_active(active: bool) -> void:
	visible = active
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if active else BackBufferCopy.COPY_MODE_DISABLED
	if not active:
		_tear_a = Vector3.ZERO
		_tear_b = Vector3.ZERO
		set_process(false)
		set_process_input(false)
		_last_logical_pointer = Vector2.INF

## [param clock] 为环境秒，[param energy] 为噪声增量，[param a]、[param b] 为撕裂条带。
## [param tracking] 为追踪带 Y 坐标，[param ghost] 为重影位移与混合量，[param loss] 为短暂丢失强度。
## [param color_recovery] 为 RGB 恢复比例，[param gate] 为走片黑带，[param exposure] 为曝光倍率，[param film_grain] 为胶片颗粒。
func apply_signal(clock: float, energy: float, a: Vector3, b: Vector3, tracking: float, ghost: Vector2, loss: float, color_recovery: float = 0.0, gate: Vector3 = Vector3(-2.0,0.0,0.0), exposure: float = 1.0, film_grain: float = 0.0) -> void:
	var was_displaced: bool = is_processing_input() # 结束撕裂时清理旧悬停位置。
	_tear_a = a
	_tear_b = b
	var displaced: bool = (absf(a.z)+absf(b.z)) > 0.000001 # 只有实际位置变化才转发指针。
	_set_signal_parameter("clock",clock)
	_set_signal_parameter("fault",energy)
	_set_signal_parameter("tear_a",a)
	_set_signal_parameter("tear_b",b)
	_set_signal_parameter("tracking_y",tracking)
	_set_signal_parameter("ghost",ghost)
	_set_signal_parameter("signal_loss",loss)
	_set_signal_parameter("color_recovery",color_recovery)
	_set_signal_parameter("film_gate",gate)
	_set_signal_parameter("exposure",exposure)
	_set_signal_parameter("film_grain",film_grain)
	if was_displaced and not displaced and get_window().has_focus():
		# 恢复原始命中，不遗留上一次撕裂的逻辑悬停。
		var physical: Vector2 = get_viewport().get_mouse_position() # 当前真实屏幕位置。
		if get_viewport().get_visible_rect().has_point(physical):
			var motion := InputEventMouseMotion.new() # 只更新鼠标悬停，不合成点击。
			motion.position = physical
			motion.global_position = physical
			motion.button_mask = Input.get_mouse_button_mask()
			_forward_event(motion)
	if was_displaced != displaced:
		set_process_input(displaced)
		set_process(displaced)
	if not displaced:
		_last_logical_pointer = Vector2.INF

## 仅在参数变化时更新原生材质。
func _set_signal_parameter(key: StringName, value: Variant) -> void:
	if _uniform_cache.has(key) and _uniform_cache[key] == value:
		return
	_uniform_cache[key] = value
	_material.set_shader_parameter(key, value)

## 将 [param point] 从显示坐标换回原始命中坐标，和着色器的条带计算一致。
func screen_to_source(point: Vector2) -> Vector2:
	var size: Vector2 = get_viewport().get_visible_rect().size # 逻辑视口大小。
	if size.x <= 0.0 or size.y <= 0.0 or not Rect2(Vector2.ZERO,size).has_point(point):
		return point
	var uv: Vector2 = point/size # 撕裂不改变纵向行。
	var shift: float = 0.0 # 条带重合时叠加横向位移。
	if absf(uv.y-_tear_a.x) <= _tear_a.y:
		shift += _tear_a.z
	if absf(uv.y-_tear_b.x) <= _tear_b.y:
		shift += _tear_b.z
	return Vector2(clampf(uv.x+shift,0.0,1.0),uv.y)*size
