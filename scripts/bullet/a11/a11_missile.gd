## 横向飞行的 A11 实弹。植物碰撞、伤害和 V2 演出共用实际起爆时刻。
extends Node2D

## 飞行外观只控制弹体和排焰的绘制。
const Flight := preload("res://scripts/bullet/a11/a11_missile_flight.gd")
## V2 视觉在真实弹体回收后继续播放。
const BlastVisual := preload("res://scripts/bullet/a11/a11_explosion_v2.gd")
## 共用的三格占位和爆炸伤害入口。
const PlantBlast := preload("res://scripts/bullet/a11/a11_plant_blast.gd")
## 航线预警与真实起爆范围的共用记号。
const LaneFeedback := preload("res://scripts/bullet/a11/a11_lane_feedback.gd")
## A11 专用单声道冲击，合成爆炸与金属爆炸均为 CC0 1.0。
## [url=https://opengameart.org/content/synthesized-explosion]Iwan Gabovitch[/url]，
## [url=https://opengameart.org/content/mechanical-explosion]Spring Spring[/url]。
const IMPACT_SOUND: AudioStream = preload("res://assets/adventure/projectiles/a11/explosion.ogg")
## 植物的真实受击层（ProjectSettings 2D 物理层 9）。
const PLANT_HURTBOX_MASK := 1 << 8
## 点火时的速度，单位为世界像素每战斗秒。
const IGNITION_SPEED := 145.0
## 水平速度逐渐逼近的上限，单位为世界像素每战斗秒。
const SPEED_LIMIT := 400.0
## 水平加速度从零起步，在该战斗秒数达到峰值，再逐渐减弱。
const ACCELERATION_PEAK_SECONDS := 0.40
## 导弹外观由素材像素转换成战场像素的比例，弹身约 132 世界像素长。
const ART_SCALE := 0.220
## 沿锥尖逐层后退的横截采样，单位为世界像素。
const NOSE_BANDS: Array[float] = [0.0, -3.0, 3.0, -6.0, 6.0]
## 鼻锥离开中轴 1 像素约向后退 3.2 像素。
const NOSE_TAPER := 3.2
## 点火后为预警保留的短暂衔接。
const WARN_FADE := 0.19
## 允许越过边缘平台的距离，供正在平移的平台保留可命中空间。
const EDGE_MARGIN := 160.0
## 从空盘或极远距离发出的弹体也会在此战斗秒数内回收。
const MAX_FLIGHT_SECONDS := 10.0

## 发射时的战场、棋盘、轮次和冒险阶段共同构成出战身份。
var _game: MainGameManager
## 发射时的棋盘，重开后旧弹不会命中新布局。
var _board: BoardRuntime
## 同场继续时用于区分旧弹的轮次编号。
var _round: int
## 允许为空的正式冒险阶段。
var _phase: StagePhaseDefinition
## 发射者用于原生爆炸伤害归因，弹体可独立于发射者存在。
var _launcher: Character000Base
## 发射时冻结的数值伤害，发射者退场后仍有效。
var _damage: int=PlantBlast.DAMAGE
## 行号由发射入口提供，与画面弹身摆动分离。
var _lane: int
## 从世界 X 轴解释的朝向，向左为 -1，向右为 1。
var _direction: int
## 棋盘边缘外的回收横坐标，单位为世界像素。
var _exit_x: float
## 已飞行的战斗秒数。
var _age: float = 0.0
## 来自同一次命令的点火延迟和时钟，单位为战斗秒。
var _launch_delay: float
var _sequence_age := 0.0
## 发令时该行的世界区间，保持预警轴线与鼻尖一致。
var _lane_span: Rect2
## 关卡兼容画质开关，仅作用于美术和音频。
var _reduced: bool
## 可选关卡风场及引擎声接收器。
var _wind_source: Node
## 真实碰撞扫掠参数在整段飞行中复用。
var _ray := PhysicsRayQueryParameters2D.new()
## 弹体外观，起爆时读取带微动的最终变换。
var _flight: Flight


## 入树前由 [param game] 初始化。[param origin] 为世界弹体中心，[param lane] 为零起始攻击行。
## [param toward_right] 为真时向右飞。[param launcher] 负责来源归因，[param reduced] 仅控制表现。
## [param launch_delay] 给该弹独立的预警和点火时间，零延迟为原直接发射。
func configure(game: MainGameManager, lane: int, origin: Vector2, toward_right: bool,
		launcher: Character000Base, reduced: bool, launch_delay: float = 0.0) -> void:
	_game = game
	_board = game.board
	_round = game.curr_game_round
	_phase = AdventureSession.get_active_phase(game.game_para)
	_launcher = launcher
	_damage=(launcher as ZB000Base).skill_int("missile_damage",PlantBlast.DAMAGE) if launcher is ZB000Base else PlantBlast.DAMAGE
	_lane = lane
	_direction = 1 if toward_right else -1
	_wind_source = game.world_wind
	_reduced = reduced
	_launch_delay = maxf(0.0, launch_delay)
	_lane_span = BoardQueries.bounds(_board.row_cells(lane))
	_exit_x = _lane_span.end.x + EDGE_MARGIN if toward_right else _lane_span.position.x - EDGE_MARGIN
	position = game.bullets.to_local(origin)


## 只有经战场配置的弹体才建立表现和碰撞。
func _ready() -> void:
	if _game == null:
		queue_free()
		return
	_ray.collision_mask = PLANT_HURTBOX_MASK
	_ray.collide_with_bodies = false
	_ray.collide_with_areas = true
	_ray.hit_from_inside = true
	_flight = Flight.new()
	_flight.rotation = 0.0 if _direction > 0 else PI
	_flight.scale = Vector2.ONE * ART_SCALE
	_flight.visible = _launch_delay <= 0.0
	add_child(_flight)
	_flight.update_pose(0.0, _wind_at(global_position), _reduced)


## 沿固定攻击行推进 [param delta] 战斗秒，使用整段位移扫掠植物受击框。
func _physics_process(delta: float) -> void:
	if not _battle_is_active() or not _game.zombie_manager.is_lane_open(_lane) or _age >= MAX_FLIGHT_SECONDS:
		queue_free()
		return
	var waiting: bool = _sequence_age < _launch_delay # 只有点火后才产生实体飞行及碰撞。
	_sequence_age += delta
	if _launch_delay > 0.0 and _sequence_age - delta <= _launch_delay + WARN_FADE:
		queue_redraw()
	if _sequence_age < _launch_delay:
		return
	if waiting:
		_flight.show()
		delta = _sequence_age - _launch_delay
		if delta <= 0.0:
			return
	var next_age: float = _age + delta # 当前物理帧的终点战斗秒。
	var distance: float = _distance_at(next_age) - _distance_at(_age) # 积分保持分帧快慢一致。
	var step := Vector2(_direction * distance, 0.0) # 推进力只沿水平方向改变位移。
	if _sweep_nose(step, delta):
		return
	_age = next_age
	global_position += step
	if (global_position.x - _exit_x) * _direction > 0.0:
		queue_free()
		return
	var throttle: float = _throttle_at(_age) # 飞行外观和引擎声跟随实际速度曲线。
	_flight.update_pose(_age, _wind_at(global_position), _reduced, throttle)
	if is_instance_valid(_wind_source):
		var nozzle: Vector2 = _flight.art_pose() * Vector2(-291.0, 0.0) # 空间引擎声从真实喷口发出。
		_wind_source.update_projectile_audio(get_instance_id(), nozzle, 0.0, throttle)


## 在鼻尖的实际高度显示待发弹道和出膛光，导弹通过后自动隐去。
func _draw() -> void:
	if _launch_delay <= 0.0 or not _lane_span.has_area() or _sequence_age > _launch_delay + WARN_FADE:
		return
	var start_x: float = _lane_span.end.x if _direction < 0 else _lane_span.position.x # 起始端靠实际甲板边。
	var finish_x: float = _lane_span.position.x if _direction < 0 else _lane_span.end.x # 高亮只指向发射的那条路。
	var y: float = global_position.y # 相同的轴线用于实际扫掠。
	LaneFeedback.draw_approach(self, to_local(Vector2(start_x, y)), to_local(Vector2(finish_x, y)),
		_sequence_age, _launch_delay, WARN_FADE)


## 返回从点火到 [param seconds] 的累计世界像素，使用持续加速曲线的解析积分。
static func _distance_at(seconds: float) -> float:
	var u: float = seconds / ACCELERATION_PEAK_SECONDS # 以加速度峰值时刻为标尺，无截断的时间坐标。
	var lag: float = ACCELERATION_PEAK_SECONDS * (2.0 - (2.0 + u) * exp(-u)) # 相对于立即加至极速而少走的等效秒数。
	return IGNITION_SPEED * seconds + (SPEED_LIMIT - IGNITION_SPEED) * (seconds - lag)


## 返回 [param seconds] 时已达到的速度增量比例。斜率先升后降，整段飞行持续提高水平速度。
static func _throttle_at(seconds: float) -> float:
	var u: float = seconds / ACCELERATION_PEAK_SECONDS # 与位移积分共用一条速度曲线。
	return 1.0 - (1.0 + u) * exp(-u)


## 检查 [param step] 内的鼻尖轨迹。[param delta] 用于按首次接触进度采样本帧姿态。
## 返回 true 时已在最近的合格植株起爆，或已被公共环境阻挡协议吸收。
func _sweep_nose(step: Vector2, delta: float) -> bool:
	var tip: float = Flight.Geometry.NOSE.x * ART_SCALE # 和画出来的锥尖使用同一锚点。
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state # 每个截面都选本路最近的有效受击框。
	var first_cell: PlantCell # 整个锥面最先接触的种植格。
	var first_point: Vector2 # 起爆声、压波和火光使用物理触点。
	var first_distance := INF # 以飞行位移衡量，反向发射也能比较。
	for height: float in NOSE_BANDS: # 细锥尖沿真实外轮廓提供有限厚度，不跨到别的攻击行。
		_ray.from = global_position + Vector2((tip - absf(height) * NOSE_TAPER) * _direction, height)
		_ray.to = _ray.from + step.limit_length(first_distance)
		var barrier: Vector2 = AttackPath.first_contact(_game, _ray.from, _ray.to, _lane, AttackInteraction.ALL)
		if barrier.is_finite():
			var barrier_distance: float = absf(barrier.x - _ray.from.x)
			if barrier_distance <= first_distance:
				first_distance = barrier_distance
				first_cell = null
				first_point = barrier
			_ray.to = barrier # 只允许障碍之前的实际植株碰撞。
			if is_zero_approx(barrier_distance):
				break
		var impact: Dictionary = _first_contact(space) # 同一截面内跳过无效受击框。
		if impact.is_empty():
			continue
		var point: Vector2 = impact["point"] # 触碰从前一帧的位置开始测量。
		var distance: float = absf(point.x - _ray.from.x) # 截面横向飞行的一帧距离。
		if distance < first_distance:
			first_distance = distance
			first_cell = impact["cell"]
			first_point = point
			if is_zero_approx(first_distance):
				break
	if not is_finite(first_distance):
		return false
	var progress: float = clampf(first_distance / maxf(absf(step.x), 0.001), 0.0, 1.0) # 命中当帧只推进到首次接触。
	_age += delta * progress
	global_position += step * progress
	if first_cell == null:
		set_physics_process(false)
		_board.notify_projectile_obstacle_contact(first_point, AttackInteraction.ALL)
		queue_free()
	else:
		_detonate(first_cell, first_point)
	return true


## 从 [param space] 查有效植物，忽略其它行、临时隐匿植物和无效受击区。
func _first_contact(space: PhysicsDirectSpaceState2D) -> Dictionary:
	var skipped: Array[RID] = [] # 同段忽略不可攻击的区域，下一帧仍读取其最新状态。
	_ray.exclude = skipped
	var contact: Dictionary = space.intersect_ray(_ray) # 当前最近的相交受击区。
	while not contact.is_empty():
		var area := contact.collider as Area2D # 碰撞掩码排除地块及僵尸。
		var plant := area.owner as Plant000Base if is_instance_valid(area) else null # 原生受击区的场景拥有者即真实植株。
		var point: Vector2 = contact.position # 鼻尖首次接触的世界位置。
		var cell: PlantCell = PlantBlast.impact_cell(_board, plant, _lane, point.x) # 接触点对应的实际占位。
		if cell != null:
			return {"cell": cell, "point": point}
		skipped.append(contact.rid)
		_ray.exclude = skipped
		contact = space.intersect_ray(_ray)
	return {}


## 在 [param cell] 一次性结算爆炸。[param contact] 是鼻尖实际触点，决定压波和声像。
func _detonate(cell: PlantCell, contact: Vector2) -> void:
	set_physics_process(false)
	var wind: Vector2 = _wind_at(contact) # 把实际爆心的局部阵风交给脱离弹体的烟尘。
	_flight.update_pose(_age, wind, _reduced, _throttle_at(_age))
	var pose: Transform2D = _flight.art_pose() # 保存微动后的视觉原点，不影响三格判定。
	var launcher: Character000Base = _launcher if is_instance_valid(_launcher) else null # 发射者退场后本次爆炸继续结算。
	var affected: PlantBlast.Footprint = PlantBlast.resolve(_board,cell,_direction,get_instance_id(),launcher,_damage) # 反馈按扣血前的实际格采样。
	if _battle_is_active():
		_flight.detach_wake(_game.bullets)
		BlastVisual.play(_game.bullets, pose, wind, get_instance_id(), _reduced, contact, affected)
		if is_instance_valid(_wind_source):
			_wind_source.stop_projectile_audio(get_instance_id())
			_wind_source.cue_a11_impact(IMPACT_SOUND, contact)
		else:
			SoundManager.play_world_sfx(IMPACT_SOUND, self, contact, -5.5, 1.0, &"a11_impact", true, 2)
	queue_free()


## 返回 [param point] 的环境横风；没有关卡风场时烟尘只按爆炸速度散开。
func _wind_at(point: Vector2) -> Vector2:
	return _wind_source.wind_for_visual(point) if is_instance_valid(_wind_source) else Vector2.ZERO


## 由现有战局身份检查阻断退出战斗、切阶段或重开后的旧弹。
func _battle_is_active() -> bool:
	return AdventureZombieTierAbility.battle_context_active(_game, _round, _phase) and _game.board == _board


## 自然飞出、爆炸和战场退出都归还原生引擎声部。
func _exit_tree() -> void:
	if is_instance_valid(_wind_source):
		_wind_source.stop_projectile_audio(get_instance_id())
