extends RefCounted
## 海滨日周期的显示时钟。当地时间决定菜单和家园的光照，动作时间由宿主独立推进。
## 菜单及家园共用的日周期资源。
const COASTAL_CONFIG_PATH := "res://assets/adventure/main_menu/coastal/config/daily_cycle.json"
## 唯一环形插值器。
const Cycle=preload("res://scripts/ui/start_menu/coastal/daily_cycle.gd")
## 可编辑日周期配置，不含玩家状态。
var config: Dictionary
## 可注入的当地小时来源，生产默认读系统当地时间。
var source: Callable
## 是否由制作/验收手动指定时刻。
var manual := false
## 当前显示对应的真实或手动小时。
var current_hour := 0.0
## 当前输出及跨时钟跳变的起点。
var values: Dictionary={}
var _from: Dictionary={}
var _target: Dictionary={}
## 自上次采样/过渡启动的累计秒数。
var _sample_age := 0.0
var _blend_age := 0.0
## 最近一次轮询是否发现系统时钟相对单调计时发生跳变。
var jumped := false

## 读取正式海滨时态配置。资源无法解析时返回空字典。
static func read_coastal_config() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(COASTAL_CONFIG_PATH)) # 随包提供的 JSON。
	return parsed if parsed is Dictionary else {}

## [param settings] 定义日周期；[param reader] 可替换当地时间来源，启动立即给正确状态。
func configure(settings: Dictionary, reader: Callable=Callable()) -> void:
	config=settings
	source=reader
	resync(true)

## 返回本机当地小时，不请求网络、位置或时区服务。
static func local_hour() -> float:
	var now := Time.get_time_dict_from_system(false) # false指系统当地时间，不是UTC。
	return float(now.hour)+float(now.minute)/60.0+float(now.second)/3600.0

## [param immediate] 用于初次进入或显式预览；普通系统时钟变化平滑改参数而非快放时段。
func resync(immediate: bool=false) -> void:
	if manual:
		return
	current_hour=fposmod(float(source.call()) if source.is_valid() else local_hour(),24.0)
	_from = values
	_target = Cycle.sample(config, current_hour)
	_blend_age = 0.0
	_sample_age = 0.0
	if values == _target:
		_blend_age = float(config.resync_seconds)
	elif immediate or values.is_empty():
		values = _target
		_from = values
		_blend_age = float(config.resync_seconds)

## [param delta] 只推进显示过渡；不回写系统时间，也不修改动作相位。
func advance(delta: float) -> Dictionary:
	jumped = false
	if manual:
		return values
	_sample_age += delta
	if _sample_age >= float(config.poll_seconds):
		var prior := current_hour # 短周期内的前一次当地小时，允许跨越午夜。
		var elapsed := _sample_age # 以单调时间区分正常流逝与向前/向后调钟。
		resync(false)
		var wall_seconds := (fposmod(current_hour - prior + 12.0, 24.0) - 12.0) * 3600.0 # 当地时间差。
		jumped = absf(wall_seconds - elapsed) > 2.0
		return values
	var duration := float(config.resync_seconds) # 秒，稳定后保留相同输出对象。
	if _blend_age >= duration:
		return values
	_blend_age = minf(_blend_age + delta, duration)
	if _blend_age >= duration:
		values = _target
	else:
		var blend := _blend_age / maxf(duration, .001) # 与港口动画独立的平滑时态。
		values = Cycle.blend(_from, _target, blend * blend * (3.0 - 2.0 * blend))
	return values

## [param hour] 指定制作时刻；关闭手动模式调用use_local，不改变实际电脑时间。
func set_manual_hour(hour: float) -> void:
	manual=true
	current_hour=fposmod(hour,24.0)
	values=Cycle.sample(config,current_hour)

## 恢复当地时钟来源。[param immediate] 为真时立刻同步静帧，默认平滑接回。
func use_local(immediate: bool = false) -> void:
	manual=false
	resync(immediate)
