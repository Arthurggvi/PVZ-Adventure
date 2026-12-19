## 启明星的转阵营反馈；地平线跟随实际被转化者，星体沿其上方升起。
extends Node2D

## 伊芙战场特效共用的星芒与光丝。
const Ink = preload("res://scripts/adventure/skills/eve_starlight_draw.gd")
## 独立转阵营光痕的秒数；不控制魅惑时长。
const LIFETIME: float = 0.62
## 日间可见的靛蓝曙光外晕。
const TWILIGHT := Color("303771")
## 贴近地平线的紫罗兰色，负责从靛蓝过渡到金色。
const LAVENDER := Color("a5a2f1")
## 日出前的浅金与暖白，覆盖在独立的冷空气层上。
const GOLD := Color("ffcb80")
## 发光中心使用淡象牙色。
const IVORY := Color("fff5d9")

## 原始战场、阶段及轮次；任一退出便立即隐藏。
var _battle: RepeaterShotContext
## 原生回执中实际承伤者的实例 ID，特效不延长僵尸的生命周期。
var _victim_id: int
## 开始转阵营后的可暂停战斗时间，单位秒。
var _age: float = 0.0

## 从 [param battle] 的成功魅惑分支接收 [param victim_id]，用于定位描绘。
func _init(battle: RepeaterShotContext, victim_id: int) -> void:
	_battle = battle
	_victim_id = victim_id

## 表现使用世界坐标定位，随所属战场停帧与退场。
func _ready() -> void:
	process_mode = PROCESS_MODE_PAUSABLE
	top_level = true
	z_as_relative = false
	z_index = 4004
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	_follow()

## 菜单暂停时保留当前帧；阶段结束或战败时立即回收。返回是否已离开此次战斗。
func _retire_if_inactive() -> bool:
	if _battle.is_active():
		return false
	hide()
	queue_free()
	return true

## 读取实际友军的受击中心。不存在或不属本场时返回 false 并释放。
func _follow() -> bool:
	var victim: Zombie000Base = instance_from_id(_victim_id) as Zombie000Base # 以回执身份追踪，不捕获后来同格的敌人。
	if not is_instance_valid(victim) or victim.is_death or victim.is_queued_for_deletion() \
			or not victim.is_hypno or not victim.is_inside_tree() or not _battle.game.is_ancestor_of(victim):
		hide()
		queue_free()
		return false
	global_position = victim.global_position - Vector2(0.0, 36.0)
	if is_instance_valid(victim.hurt_box_component) and is_instance_valid(victim.hurt_box_component.hurt_box_real):
		global_position = ElectricPeaFlightQuery.target_position(victim)
	return true

## [param delta] 推进可暂停战斗时间；光痕自然散去后回收节点。
func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
	elif not _retire_if_inactive() and _follow():
		queue_redraw()

## 将 [param center] 上的薄日出弧加入 [param art]；[param span] 是水平半宽，
## [param intensity] 让亮度由中央向天际两端自然退去。
func _horizon(art: Ink, center: Vector2, span: float, intensity: float) -> void:
	var prior: Vector2 = center + Vector2(-span, 7.0) # 略高的弧心位于星升起的正下方。
	var previous: float = 0.0 # 地平线最远端保持透明。
	for index: int in range(1, 13): # 薄弧的十二个截面给弯曲留足采样。
		var side: float = float(index) / 6.0 - 1.0 # 从左端穿过真实承伤者上方，再向右端退去。
		var strength: float = pow(1.0 - absf(side), 0.72) * intensity # 中央曙光最强。
		var point: Vector2 = center + Vector2(span * side, side * side * 7.0) # 微弧的低处贴近空气晕层。
		art.stroke(prior, point, 5.0 + 11.0 * previous, 5.0 + 11.0 * strength,
			Color(TWILIGHT, previous * 0.94), Color(TWILIGHT, strength * 0.94))
		art.stroke(prior, point, 1.7 + 5.4 * previous, 1.7 + 5.4 * strength,
			Color(GOLD, previous), Color(GOLD, strength))
		art.stroke(prior, point, 1.4 + 1.7 * previous, 1.4 + 1.7 * strength,
			Color(IVORY, previous * 0.97), Color(IVORY, strength * 0.97))
		prior = point
		previous = strength

## 先在真实承伤者上方点亮地平线，再升起清楚的暖白八芒星。
func _draw() -> void:
	var art := Ink.new() # 日出三层空气光和星芒共用一个小批次。
	var rise: float = smoothstep(0.025, 0.285, _age) # 曙星先越过细线，后停在上方。
	var fade: float = 1.0 - smoothstep(0.35, LIFETIME, _age) # 光线在转阵营动作交接完后一起退去。
	var flare: float = smoothstep(0.045, 0.20, _age) * fade # 白金星体升出地平线时达到峰值。
	var daylight: float = smoothstep(0.0, 0.07, _age) * fade # 空气先收到色泽。
	var horizon: Vector2 = Vector2(0.0, -18.0) # 始终以真实转换对象的受击中心为基准。
	var crown: Vector2 = horizon + Vector2(lerpf(-6.0, 2.0, rise), lerpf(5.0, -51.0, rise)) # 星沿很短的斜弧上升。
	var halo: Vector2 = horizon.lerp(crown, 0.72) # 靛晕在升起之后分层留于星体下方。
	art.light(halo, Vector2(74.0 + 6.0 * rise, 49.0 + 4.0 * rise), Color(TWILIGHT, daylight * 0.95))
	art.light(horizon + Vector2(0.0, -4.0), Vector2(79.0, 26.0), Color(LAVENDER, daylight * 0.72))
	art.light(horizon, Vector2(52.0, 13.0), Color(GOLD, daylight * 0.66))
	art.stroke(horizon + Vector2(0.0, 2.0), crown, 15.0, 6.0, Color(LAVENDER, daylight * rise * 0.34),
		Color(GOLD, flare * 0.71))
	_horizon(art, horizon, 56.0 + 16.0 * rise, daylight)
	for side: float in [-1.0, 1.0]: # 两点小星分别从曙色的两侧抬起。
		var spark: Vector2 = horizon + Vector2(side * (25.0 + 23.0 * rise), -4.0 - rise * (13.0 + side * 7.0)) # 两边轨道略错开。
		var energy: float = flare * (0.64 + 0.19 * side) # 主星始终高于陪衬光点。
		art.stroke(spark + Vector2(side * 12.0, 5.0), spark, 0.8, 2.6, Color(GOLD, 0.0), Color(GOLD, energy))
		art.star(spark, Vector2(5.5, 8.5), Vector2.RIGHT, GOLD, energy, 0.0, IVORY)
	art.light(crown, Vector2(44.0, 39.0), Color(GOLD, flare * 0.94))
	art.star(crown, Vector2(29.0, 38.0) * (0.67 + 0.33 * rise), Vector2.RIGHT, GOLD, flare, 0.52, IVORY)
	art.submit(self)
