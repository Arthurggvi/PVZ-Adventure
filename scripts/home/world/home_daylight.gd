## 用正式海滨日周期驱动家园舞台的自然光。百货舞台固定为进入时的光照。
extends Node

## [param sample] 是已经用于室内照明的主菜单日周期样本。
signal light_sample_changed(sample: Dictionary)

## 与正式海滨主菜单共用的本地时间采样器。
const MenuClock := preload("res://scripts/ui/start_menu/coastal/menu_clock.gd")
## 线性亮度的 RGB 权重，分离照明强度与颜色。
const LUMINANCE := Vector3(.2126, .7152, .0722)
## 室内材质旁的暗松石背景基础色。
const BACKGROUND_BASE := Color(.060, .092, .102)

## 供制作验收核对和菜单一致的原始采样。
var clock := MenuClock.new()
## 百货试铺沿用首帧，局部视口由原有手势调度控制。
var _snapshot := false
## 系统送出暂停后停止时间采样，恢复时重新校时。
var _application_paused := false
## 上一次活动推进的单调微秒，与游戏倍速无关。
var _last_tick_usec := 0

## 舞台原有方向光，维持原有阴影功能、遮挡和相机裁切。
@onready var _sun: DirectionalLight3D = $"../Sun"
## 原有反向天光，用较软的天空颜色补偿背光面。
@onready var _bounce: DirectionalLight3D = $"../SkyBounce"
## 舞台本地环境资源，独立于其他家园或百货预览实例。
@onready var _environment: Environment = ($"../WorldEnvironment" as WorldEnvironment).environment

## 在首个渲染帧前提交当地时态。配置缺失时保留舞台的存储灯光。
func _ready() -> void:
	set_process(false)
	_snapshot = get_viewport() is SubViewport
	var settings := MenuClock.read_coastal_config() # 日周期仍由菜单的资源加载入口读取。
	if settings.is_empty():
		return
	clock.configure(settings, clock.source)
	_apply_light(clock.values)
	_sync_processing()

## [param reader] 返回小数当地小时。入树前可指定首帧，空 Callable 恢复系统时间来源。
func set_hour_source(reader: Callable) -> void:
	clock.source = reader
	if is_node_ready():
		_resync(true)

## 入树后立刻应用制作时刻 [param hour]。手动模式随舞台释放。
func set_preview_hour(hour: float) -> void:
	if clock.config.is_empty():
		return
	clock.set_manual_hour(hour)
	_apply_light(clock.values)
	_sync_processing()

## 重新使用当地小时来源，正式舞台平滑过渡，静帧舞台立即取样。
func use_local_time() -> void:
	if clock.config.is_empty():
		return
	var previous := clock.values # 静帧恢复当地时刻时可直接刷新当前快照。
	clock.use_local(_snapshot)
	if not is_same(previous, clock.values):
		_apply_light(clock.values)
	_sync_processing()

## [param _delta] 为游戏帧间隔。时间变化使用真实秒，并只提交不同的采样。
func _process(_delta: float) -> void:
	var now_usec := Time.get_ticks_usec() # 单调微秒用于时钟既有轮询与平滑过渡。
	var previous := clock.values # 稳定阶段持续复用同一份采样。
	var next := clock.advance(float(now_usec - _last_tick_usec) / 1_000_000.0) # 真实经过的秒数。
	_last_tick_usec = now_usec
	if not is_same(previous, next):
		_apply_light(next)

## [param what] 为系统暂停、恢复或重新聚焦通知。静帧预览保持装配时的光照。
func _notification(what: int) -> void:
	if not is_node_ready() or _snapshot:
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_application_paused = true
			_sync_processing()
		NOTIFICATION_APPLICATION_RESUMED:
			_application_paused = false
			_resync(true)
		NOTIFICATION_APPLICATION_FOCUS_IN:
			if not _application_paused:
				_resync(false)

## [param immediate] 决定首帧/恢复时立即刷新，或在重新聚焦时平滑对齐。
func _resync(immediate: bool) -> void:
	if clock.config.is_empty():
		return
	var previous := clock.values # 相同的采样保留已提交的资源状态。
	clock.resync(immediate)
	if not is_same(previous, clock.values):
		_apply_light(clock.values)
	_sync_processing()

## 只在家园实际使用当地时钟时推进。静帧舞台和手动时间均停止处理。
func _sync_processing() -> void:
	_last_tick_usec = Time.get_ticks_usec()
	set_process(not _snapshot and not _application_paused and not clock.manual and not clock.config.is_empty())

## 将 [param sample] 的光向、天空和直射/环境光谱映射到现有三维舞台。
func _apply_light(sample: Dictionary) -> void:
	var toward_sun: Vector3 = sample.light_direction # 海滨材质中的向光向量，对应方向光的本地 +Z。
	var key: Vector3 = sample.key_rgb # 直射光的线性颜色。
	var ambient: Vector3 = sample.ambient_rgb # 散射光的线性颜色。
	var sky_top: Vector3 = sample.sky_top # 天顶主色。
	var horizon: Vector3 = sample.sky_horizon # 近地面的天空反光。
	var diffuse_level := smoothstep(.073, .67, ambient.dot(LUMINANCE)) # 环境照度在全夜与晴昼间的适配比例。
	var key_level := smoothstep(.18, .57, key.dot(LUMINANCE)) # 保留日落低角度直射的强度。

	_sun.basis = Basis.looking_at(-toward_sun)
	_sun.light_color = _light_color(key, lerpf(.72, .56, diffuse_level))
	_sun.light_energy = lerpf(.13, .54, key_level) * lerpf(.80, 1.0, diffuse_level)
	_sun.shadow_opacity = lerpf(.30, .57, lerpf(diffuse_level, key_level, .55))

	var toward_bounce := Vector3(-toward_sun.x * .66, .74, -toward_sun.z * .66) # 窗外反侧天空略偏天顶的补光。
	_bounce.basis = Basis.looking_at(-toward_bounce)
	_bounce.light_color = _light_color(horizon.lerp(sky_top, .57), .62)
	_bounce.light_energy = lerpf(.095, .19, diffuse_level)

	_environment.ambient_light_color = _light_color(ambient, .55)
	_environment.ambient_light_energy = lerpf(.40, .66, diffuse_level)
	var sky := sky_top.lerp(horizon, .38) # 镜头可见的外缘使用压暗的天色。
	_environment.background_color = BACKGROUND_BASE.lerp(Color(sky.x, sky.y, sky.z).linear_to_srgb(), .24)
	light_sample_changed.emit(sample)

## 提取 [param spectrum] 的色相；[param tint_weight] 控制向中性光靠拢的程度。
static func _light_color(spectrum: Vector3, tint_weight: float) -> Color:
	var peak := maxf(.001, maxf(spectrum.x, maxf(spectrum.y, spectrum.z))) # 亮度交给各灯具能量。
	var hue := Color(spectrum.x / peak, spectrum.y / peak, spectrum.z / peak).linear_to_srgb() # 检视器使用的光色。
	return Color.WHITE.lerp(hue, tint_weight)
