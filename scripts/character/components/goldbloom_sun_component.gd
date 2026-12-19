## 阳光蓓蕾的三次有限产出。沿用阳光生产者的识别、咖啡产值和生产事件；
## 不进入普通周期计时器，不接受重复生产技能来额外生成一次性产光。
extends CreateSunComponent

## 已提交的花朵数量（0～3），在任何外部生产回调前先消耗。
var next_pulse: int = 0
## 基础产出为75、75、50点；限制拾取物尺寸而不改实际拾取价值。
const PICKUP_SCALE_LIMIT: float = 1.4

## 该组件的唯一时钟是植物源动画。兼容父类查询时保留停用的计时器。
func _ready() -> void:
	create_sun_timer.stop()

## [param reason] 为组件启用原因；不启动周期性生产。
func enable_component(reason: E_IsEnableFactor) -> void:
	is_enable_factors[reason] = true
	is_enabling = is_enable_factors.values().all(func(value: bool) -> bool: return value)

## 生产频率由同一源时间轴计算，不再调整闲置计时器。
func refresh_skill_production_speed() -> void:
	pass

## 额外重复生产技能不重置已经承诺的三次消费事务。
func produce_for_skill() -> bool:
	return false

## 防止旧的普通生产入口启动第二条时钟。
func create_sun() -> void:
	pass

## 普通组件的定时或亡语生产不能绕开有限花期事务。
func _produce_sun() -> int:
	return 0

## [param index] 为原版花朵序号，[param origin] 与 [param landing] 均为真实世界坐标。
## 一次性凭据在同步事件之前提交；只报告实际生成/入账的价值。
func emit_bloom_pulse(index: int, origin: Vector2, landing: Vector2) -> bool:
	if index != next_pulse or index >= 3 or not is_enabling or not _can_spawn_sun(false):
		return false
	next_pulse += 1
	var base_value: float = float(sun_value) * (2.0 / 3.0 if index == 2 else 1.0) # 前两朵75点，第三朵50点；统一继承产值调整。
	var value: int = maxi(0, roundi(base_value * (1.0 + coffee_solar_bonus))) # 冻结本次有效产值。
	var actual: int = 0 # 只记录真实掉落或独立模式接收的价值。
	if production_sink.is_valid():
		actual = clampi(int(production_sink.call(value)), 0, value)
	else:
		var sun: Sun = BattleSunDrop.spawn_falling(Global.main_game, origin, landing, value, 0.62) # 原生收集、寿命和自动拾取。
		if is_instance_valid(sun):
			sun.scale = Vector2.ONE * minf(PICKUP_SCALE_LIMIT, float(value) / 25.0)
			actual = sun.sun_value
	if actual > 0:
		production_created.emit(actual)
	return true
