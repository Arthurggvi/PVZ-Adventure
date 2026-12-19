## 辣椒投手的原生投掷动作、逐行瞄准与独立御寒热源。
extends Plant000Base

## 原版最短攻击周期，单位为基础战斗秒。
const MIN_PERIOD: float = 2.85
## 原版最长攻击周期。
const MAX_PERIOD: float = 3.0
## 首次攻击前的基础冷却秒数。
const FIRST_DELAY: float = 1.0
## 30 FPS 攻击动画中辣椒离手的时间。
const RELEASE_TIME: float = 13.0 / 30.0
## 空场时再次索敌的间隔秒数。
const RETRY_TIME: float = 0.12
## 流星每轮离手只抽取一次，续投沿用相同概率。
const REPEAT_CHANCE: float = 0.3
## 热源独立于攻速，每6游戏秒消融一次普通冰壳。
const WARM_PERIOD: float = 6.0
## 单次温暖消融普通冰壳最大耐久的比例。
const MELT_FRACTION: float = 1.0 / 3.0
## 原版普通地面与离地目标；水下、钻地和拖拽状态仍遵循原生受击限制。
const TARGET_STATES: int = preload("res://scripts/adventure/research/pepperpult_area.gd").TARGET_STATES
## 原生抛射弹的初始化字段。
const Param = Bullet000NormBase.E_InitParasAttr
## 同轮所有辣椒共享的只读离手来源。
const Shot = preload("res://scripts/bullet/pepperpult_shot_context.gd")
## 入场时从研究目录冻结的技能位。
const Trait = Shot.Trait
## 每条开放行独立保存原目标身份与备用落点。
const Aim = preload("res://scripts/character/plant/lobber_aim.gd")
## 普攻和流星复用同一抛射弹。
const ROUND: PackedScene = preload("res://scenes/bullet/pepperpult_round.tscn")
## 每轮投掷只播放一次起手音。
const SOUND: AudioStream = preload("res://assets/adventure/plants/pepperpult/audio/attack.ogg")
## 解除寒冷时的火星动画。
const WARM_ART: PackedScene = preload("res://scenes/bullet/pepperpult_impact_visual.tscn")

## 原版甩篮与真实离手帧共享一个局部挂点。
@onready var _release: Marker2D = $Body/BodyCorrect/Release
## 由攻击时钟手动采样，连发也要完整经过离手帧。
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
## 到下一轮可索敌的剩余基础秒数。
var _cooldown: float = FIRST_DELAY
## 当前攻击动画经过的基础秒数。
var _elapsed: float = 0.0
## 是否正在播放投掷动作。
var _attacking: bool = false
## 当前动作是否已消费离手帧。
var _released: bool = false
## 出生时安装的词条，不在飞行期间查询卡牌。
var _traits: int = 0
## 当前投掷的瞄准快照，切换战局或完成发射后即释放。
var _aims: Array[Aim] = []
## 到下次温暖的战斗秒数。
var _warm_left: float = WARM_PERIOD
## 当前动作所属的棋盘。
var _board: BoardRuntime
## 当前战斗轮次，-1 表示尚未入场。
var _round: int = -1
## 同轮切换冒险阶段时丢弃未离手动作。
var _phase: StagePhaseDefinition

## 在入树前登记 [param trait_flag]，重复安装不会增加发射次数或状态层数。
func configure_pepperpult_promotion(trait_flag: int) -> void:
	_traits |= trait_flag

## 展示实例只播放源动画，不发弹、不消融冰壳。
func _ready() -> void:
	super()
	_animation.play(&"idle")
	var battle: bool = character_init_type == E_CharacterInitType.IsNorm # 仅正式部署实例接管动画时钟。
	set_physics_process(battle)
	if battle:
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

## 原版自身不接受寒冷，且不修改其他负面状态的资格。
func can_receive_cold() -> bool:
	return false

## [param delta] 推进真实战斗时间；温暖不受普通攻击倍率影响，攻速与动画只计算一次。
func _physics_process(delta: float) -> void:
	var game: MainGameManager = _active_game() # 当前可推进攻击的真实战场。
	if game == null:
		return
	var phase: StagePhaseDefinition = AdventureSession.get_active_phase(game.game_para) # 同一棋盘内也可能换阶段。
	if game.board != _board or game.curr_game_round != _round or phase != _phase:
		_board = game.board
		_round = game.curr_game_round
		_phase = phase
		_reset_cycle()
	_warm_left -= delta
	if _warm_left <= 0.0:
		_warm_left += WARM_PERIOD
		_warm_neighbors(game)
	var owner_speed: float = speed_factor_product() # 已包含白磷的出生攻速修饰。
	var step: float = delta * owner_speed * character_skill_attack_rate # 冷却与攻击动画共用一步。
	if not is_finite(step) or step <= 0.0:
		return
	_cooldown = maxf(0.0, _cooldown - step)
	_animation.speed_scale = 1.0
	if _attacking:
		_elapsed += step
		_animation.seek(minf(_elapsed, _animation.get_animation(&"attack").length), true)
		if not _released and _elapsed >= RELEASE_TIME:
			_released = true
			_fire(game)
			_aims.clear()
		if _elapsed >= _animation.get_animation(&"attack").length:
			_attacking = false
			_animation.play(&"idle")
		return
	_animation.advance(delta * owner_speed)
	if _cooldown > 0.0:
		return
	if not _prepare_aims(game):
		_cooldown = RETRY_TIME
		return
	_elapsed = 0.0
	_released = false
	_attacking = true
	_cooldown = randf_range(MIN_PERIOD, MAX_PERIOD)
	_animation.play(&"attack")
	_animation.seek(0.0, true)
	SoundManager.play_world_sfx(SOUND, self, _release.global_position, -15.0, 1.0, &"pepperpult_attack")

## 清除旧战局中的未离手动作和热源时钟。
func _reset_cycle() -> void:
	_cooldown = FIRST_DELAY
	_warm_left = WARM_PERIOD
	_attacking = false
	_released = false
	_aims.clear()
	_elapsed = 0.0
	_animation.play(&"idle")

## 核对当前战场、地块和状态，展示、死亡、停战、眩晕不执行。
func _active_game() -> MainGameManager:
	if is_death or is_queued_for_deletion() or is_sleeping or is_cold_frozen() or is_activity_blocked() \
			or get_tree().paused or not phase_allows_attack() or not is_instance_valid(plant_cell):
		return null
	var game: MainGameManager = Global.main_game # 真实部署所在的主战场。
	if not is_instance_valid(game) or game.is_queued_for_deletion() or not game.is_ancestor_of(self) \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or game.board == null or plant_cell.board != game.board or not is_instance_valid(game.zombie_manager) \
			or not game.zombie_manager.is_lane_open(lane):
		return null
	return game

## 在 [param game] 开放的射击行中逐行锁定。流星任一行有敌即可起手，储弹相位暂不绑定目标。
func _prepare_aims(game: MainGameManager) -> bool:
	_aims.clear()
	var blind: bool = is_instance_valid(battle_phase_policy) and battle_phase_policy.allows_unbound_actor_charge(self) # 相位恢复时再索敌。
	var anchor: Vector2 = global_position if blind else Vector2.INF # 优先以本行敌人为对齐基准。
	var radius: int = 1 if _traits & Trait.METEOR_SHOWER else 0 # 普通攻击只投本行。
	for offset: int in range(-radius, radius + 1): # 只访问紧邻的真实逻辑行。
		if not game.zombie_manager.is_lane_open(lane + offset):
			continue
		var target: Character000Base = null if blind else _choose_target(game, lane + offset) # 只锁定本行敌人。
		var aim := Aim.new(lane + offset, target) # 空行只补落点，不借用其他行的目标。
		if target != null and (offset == 0 or not anchor.is_finite()):
			anchor = aim.point
		_aims.append(aim)
	if not anchor.is_finite():
		_aims.clear()
		return false
	for aim: Aim in _aims: # 没有目标的行仍按相同横坐标投出一颗真实辣椒。
		if not aim.point.is_finite():
			var cell: PlantCell = game.board.nearest_cell(anchor, aim.row) # 地形决定该行落点的高度。
			var floor_y: float = cell.get_spawn_global_position().y if cell != null else game.zombie_manager.all_zombie_rows[aim.row].zombie_create_position.global_position.y # 无地块时回退行基线。
			aim.point = Vector2(anchor.x, floor_y - 40.0)
	return true

## [param game] 中 [param row] 行前方的首选目标；原生投手优先正常僵尸而非次要墓碑。
func _choose_target(game: MainGameManager, row: int) -> Character000Base:
	if not phase_allows_aim() or not BattlePhasePolicy.execution_open(game):
		return null
	var facing: float = -1.0 if _release.global_transform.x.x < 0.0 else 1.0 # 跟随棋盘朝向。
	var best: Character000Base # 最近的最高优先级角色。
	var best_rank: int = 99 # 数值越小越优先。
	var distance: float = INF # 已选目标的有向距离。
	for target: Character000Base in game.plant_target_query.lane_targets(game, row, global_position.x, facing, TARGET_STATES): # 当前行合法候选。
		var rank: int = 1 if target.is_in_group(&"lobber_secondary_targets") else 0 # 墓碑最后考虑。
		var next: float = (target.hurt_box_component.global_position.x - global_position.x) * facing # 候选的向前距离。
		if rank < best_rank or (rank == best_rank and next < distance):
			best = target
			best_rank = rank
			distance = next
	return best

## [param game] 的原生抛物线发射及学校相位储弹，共用同一个冻结来源。
func _fire(game: MainGameManager) -> void:
	var shot := Shot.new() # 同轮只冻结一次战场、伤害倍率和技能位。
	if RepeaterShotContext.from_plant(self, shot) == null or not is_instance_valid(game.bullets) or game.bullets.is_queued_for_deletion():
		return
	shot.traits = _traits
	var fired: bool = false # 只有实际发射或被接纳储存的整轮攻击才判定连发。
	for aim: Aim in _aims: # 投手共用离手帧，弹道各自追踪。
		if shot.is_active() and game.zombie_manager.is_lane_open(aim.row) and _launch(shot, aim):
			fired = true
	if fired and _traits & Trait.METEOR_SHOWER and randf() < REPEAT_CHANCE:
		_cooldown = 0.0 # 本轮动作收尾后重新起手，下一轮仍独立判定，不递归调用发射函数。

## 让 [param shot] 的单行计划 [param aim] 进入原生弹道或储弹队列，返回是否发射成功。
func _launch(shot: Shot, aim: Aim) -> bool:
	var game: MainGameManager = shot.game # 已核对轮次和阶段的唯一战场。
	var target := aim.track(TARGET_STATES) # 目标失效也按原行和原落点完成本投。
	var facing: float = -1.0 if _release.global_transform.x.x < 0.0 else 1.0 # 以离手时的挂点朝向为准。
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = { # 相位队列与实时发射使用相同参数。
		Param.BulletLane: aim.row,
		Param.Position: game.bullets.to_local(_release.global_position),
		Param.Direction: Vector2(facing, 0.0),
		Param.Enemy: target,
		Param.EnemyGloPos: aim.point,
		Param.CanAttackZombieState: TARGET_STATES,
		Param.DamageMultiplier: shot.damage_multiplier,
		Param.AttackContext: shot.attack_context,
		Param.AttackSource: shot,
	}
	if not BattlePhasePolicy.execution_open(game):
		return is_instance_valid(battle_phase_policy) and battle_phase_policy.store_native_projectile(ROUND, params, PhaseAttackPayload.Aim.LOB)
	var projectile := ROUND.instantiate() as Bullet000ParabolaBase # 普攻、邻行和连发共用原版飞行与拦截。
	projectile.init_bullet(params)
	ProjectileRuntime.attach(game.bullets, projectile)
	return true

## [param game] 的周围3×3真实邻格，层叠植株各自消融普通冰壳，不伤害植物本体。
func _warm_neighbors(game: MainGameManager) -> void:
	for row: int in range(-1, 2): # 御寒范围独立于热浪。
		for col: int in range(-1, 2): # 只查看本格及左右一格。
			var cell: PlantCell = game.board.cell_at(plant_cell.row_col + Vector2i(row,col)) # 缺格不提供温暖。
			if not is_instance_valid(cell):
				continue
			for plant: Plant000Base in cell.living_plants(true): # 包括承托和保护层的存活植物。
				if plant == self or not plant.has_stored_cold():
					continue
				var hp := plant.hp_component as HpComponentPlant # 冰壳与本体分开结算。
				var melted: bool = false # 只有实际消融时播放火星。
				if hp != null and hp.has_ice_shell():
					melted = hp.melt_ice_shell(MELT_FRACTION) > 0
				else:
					melted = plant.influence_speed_factors.get(E_Influence_Speed_Factor.IceDecelerateSpeed,1.0) < 1.0 \
						or plant.influence_speed_factors.get(E_Influence_Speed_Factor.IceFreezeSpeed,1.0) < 1.0
					plant.cancel_ice()
				if melted:
					_show_warmth(plant)

## [param plant] 真实消融或解除普通寒冷时播放短暂暖色火星。
func _show_warmth(plant: Plant000Base) -> void:
	if not is_instance_valid(plant.body):
		return
	var art := WARM_ART.instantiate() as Node2D # 本次消融的短效实例。
	art.name = &"PepperWarmth"
	plant.body.add_child(art)
	art.position = Vector2(0,-27)
	art.scale = Vector2.ONE * 0.65
	art.z_index = 3
	art.modulate = Color(1.0,0.93,0.72,0.62)
	var player: AnimationPlayer = art.get_node(^"AnimationPlayer") # 播完即回收，不占用下一次温暖周期。
	player.animation_finished.connect(art.queue_free.unbind(1),CONNECT_ONE_SHOT)
	player.play(&"impact")

## 阶段暂停时保留未发动作，禁止向别的棋盘补发。
func phase_holds_animation() -> bool:
	return _attacking and not phase_allows_attack()
