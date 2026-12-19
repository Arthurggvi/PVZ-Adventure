## 战斗机的三连发机枪和击毁伤害，均通过棋盘的有效格子筛选目标。
extends AttackComponentBase
class_name AttackComponentZombieFighter

## 机枪使用正式战场弹体，锁定命中与反射共用唯一伤害入口。
const FactionRules = preload("res://scripts/battle/combat_relations.gd")
const Targets = preload("res://scripts/battle/combat_target_query.gd")
const ROUND_SCENE: PackedScene = preload("res://scenes/bullet/fighter_round.tscn")
## 真实枪击短音源，自由授权素材裁切，不再将小喷菇声音当成机枪。
const SHOT_SOUND: AudioStream = preload("res://assets/adventure/zombies/fighter/audio/gunshot.ogg")
## 每颗子弹固定造成的基础伤害。
const SHOT_DAMAGE: int = 10
## 向机头前方搜索的最大距离，以飞机附近的实际格宽换算。
const FIRE_REACH_CELLS: float = 12.0
## 窄格和缺格棋盘也保留的前向范围，单位为世界像素。
const MIN_FIRE_REACH: float = 800.0
## 允许扫射的相邻攻防行数，上下各取一行。
const FIRE_LANE_RADIUS: int = 1
## 相对植株脚点的落弹偏移，索敌排序和枪弹共用。
const IMPACT_OFFSET := Vector2(0.0, -34.0)
## 机枪三连发，发内和组间间隔均以战斗秒计算。
const BURST_SHOTS: int = 3
const SHOT_GAP: float = 0.10
const BURST_COOLDOWN: float = 0.86
## 机身被击毁后一次性爆炸伤害。
const CRASH_DAMAGE: int = 400

## 所属战斗机；只读取标准生命、方向与战斗行动倍率。
var _fighter: Zombie000Base
## 枪口帧由表现层负责，行为层只通知一次事件。
var _visual: FighterPresentation
## 距离下次点射的行动秒数。
var _shot_wait: float = 0.25
## 本组三连发尚未发射的颗数。
var _shots_remaining: int = 0

## 非战斗展示不运行武器的物理时钟。
func _ready() -> void:
	super()
	set_physics_process(false)

## [param fighter] 是正式的僵尸战斗实例，[param visual] 是同一实例的美术控制器。
func activate(fighter: Zombie000Base, visual: FighterPresentation) -> void:
	_fighter = fighter
	_visual = visual
	set_physics_process(true)

## [param delta] 为战斗物理秒；冷却读取行动倍率，低帧率至多点射一颗。
func _physics_process(delta: float) -> void:
	if not is_enabling or not is_instance_valid(_fighter) or _fighter.is_death \
			or _fighter.is_queued_for_deletion() or _fighter.is_action_suspended():
		return
	var seconds: float = delta * _fighter.action_rate() # 减速、眩晕与时间能力统一调制。
	_shot_wait -= seconds
	if _shot_wait > 0.0:
		return
	var target: Character000Base = _find_target() # 只在允许开火时搜索当前三行。
	if target == null:
		_shots_remaining = 0
		_shot_wait = 0.18
		return
	_fire(target)
	if _shots_remaining == 0:
		_shots_remaining = BURST_SHOTS - 1
	else:
		_shots_remaining -= 1
	_shot_wait = SHOT_GAP if _shots_remaining > 0 else BURST_COOLDOWN

## 在当前行和相邻行中搜索机头前方，返回离真实枪口最近的可攻击植物。
func _find_target() -> Character000Base:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(_fighter) or game.board == null:
		return null
	var flight_lane: int = _fighter.lane
	if flight_lane < 0 or flight_lane >= game.board.extent.x:
		return null
	var origin: Vector2 = _fighter.global_position
	var forward: float = -float(_fighter.direction_x_root)
	var reach: float = maxf(game.board.cell_width_at(origin, flight_lane) * FIRE_REACH_CELLS, MIN_FIRE_REACH)
	var muzzle: Vector2 = _visual.muzzle_world_position()
	var nearest_distance: float = INF
	var chosen: Character000Base
	for row: int in range(maxi(0, flight_lane - FIRE_LANE_RADIUS), mini(game.board.extent.x, flight_lane + FIRE_LANE_RADIUS + 1)):
		for target: Character000Base in Targets.in_row(game, row, _fighter.combat_faction(), _fighter.get_instance_id(), true, 15, 9):
			var dx: float = (target.global_position.x - origin.x) * forward
			if dx < 0.0 or dx > reach:
				continue
			var distance: float = muzzle.distance_squared_to(target.global_position + IMPACT_OFFSET)
			if distance < nearest_distance:
				nearest_distance = distance
				chosen = target
	return chosen

## [param target] 接收本次锁定目标；弹丸飞行后才命中，死亡或离场时不补发伤害。
func _fire(target: Character000Base) -> void:
	if not FactionRules.can_target(_fighter, target):
		return
	_visual.fire() # 先播放独立枪焰与机体后坐，不因弹丸轨迹被隐藏。
	var muzzle: Vector2 = _visual.muzzle_world_position() # 声源和弹丸共用本次真实枪口。
	SoundManager.play_world_sfx(SHOT_SOUND, self, muzzle,
		-10.0, randf_range(0.97, 1.04), &"fighter_gun", false)
	var game: MainGameManager = Global.main_game
	var destination: Vector2 = target.global_position + IMPACT_OFFSET
	var travel_seconds: float = clampf(muzzle.distance_to(destination) / 1030.0, 0.09, 0.42)
	var bullet = ROUND_SCENE.instantiate()
	if not bullet.configure(game, _fighter, target, muzzle, destination, travel_seconds, SHOT_DAMAGE):
		bullet.free()
		return
	ProjectileRuntime.attach(game.bullets, bullet)


## 击毁时立即伤害同行植物。爆炸特效额度和次爆时序不参与结算。
func apply_crash_damage() -> void:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(_fighter) or not is_instance_valid(game) \
			or not game.is_ancestor_of(_fighter) or game.board == null:
		return
	var radius: float = maxf(game.board.cell_width_at(_fighter.global_position, _fighter.lane) * 1.25, 85.0)
	var areas: Array[Area2D] = []
	for target: Character000Base in Targets.in_row(game, _fighter.lane, _fighter.combat_faction(), _fighter.get_instance_id(), true, 15, 11, true):
		if absf(target.global_position.x - _fighter.global_position.x) <= radius:
			areas.append(target.hurt_box_component.hurt_box_real)
	CombatExplosion.resolve_targets(areas, _fighter.get_instance_id(), _fighter.lane, 0, _fighter.is_hypno, CRASH_DAMAGE)

## 角色死亡和强制吹离均停止机枪计时。
func finish_life() -> void:
	set_physics_process(false)

## 机枪由物理时钟启动，跳过原生近战启动信号。
func attack_start() -> void:
	pass

## 机枪独立结束连发，跳过原生近战结束信号。
func attack_end() -> void:
	pass

## [param _speed_product] 位移由原生移动组件处理，攻击时钟自行读取 action_rate。
func owner_update_speed(_speed_product: float) -> void:
	pass

func apply_owner_faction() -> void:
	_shots_remaining = 0
	_shot_wait = maxf(_shot_wait, SHOT_GAP)
	super()
