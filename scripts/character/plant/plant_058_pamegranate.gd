## 机枪石榴普通攻击：原版六颗散射轨迹，真实物理命中，不用区域伤害冒充散射。
extends Plant000Base

## 一轮六颗各自消耗一次的原始离手事件与挂点。
const Profile = preload("res://scripts/character/plant/pamegranate_volley_profile.gd")
## 实际弹药使用原生投射物。
const Param = Bullet000NormBase.E_InitParasAttr
## 无转职时直接使用原生场景。
const SEED_ROUND: PackedScene = preload("res://scenes/bullet/pamegranate_seed_round.tscn")
## 正式弹药快照及派生结算。
const SeedShot = preload("res://scripts/bullet/pamegranate_shot_context.gd")
## 与命中结算共用元素编号。
const Ammo = SeedShot.Ammo
## 冷焰弹药按灼烧、冻结交替。
const COLDFIRE: Array[int] = [Ammo.BURN, Ammo.FREEZE]
## 生化弹药按感电、中毒交替。
const BIO: Array[int] = [Ammo.SHOCK, Ammo.POISON]
## 四重灾变保留二转弹药的双倍权重和原有轮换顺序。
const COLDFIRE_MIX: Array[int] = [Ammo.BURN, Ammo.FREEZE, Ammo.BURN, Ammo.FREEZE, Ammo.SHOCK, Ammo.POISON]
## 生化路线的四重灾变顺序。
const BIO_MIX: Array[int] = [Ammo.SHOCK, Ammo.POISON, Ammo.SHOCK, Ammo.POISON, Ammo.BURN, Ammo.FREEZE]
## 弹幕压制每次追加相对上一枚的间隔，单位为战斗秒。
const BARRAGE_GAP: float = 0.12
## 原版 Wwise 普攻事件。
const ATTACK_SOUND: AudioStream = preload("res://assets/adventure/plants/pamegranate/audio/attack.ogg")
## 目标范围与原生攻击资格共享。
const Query = preload("res://scripts/battle/plant_target_query.gd")
## 完整普攻周期（基础战斗秒）。
const ATTACK_PERIOD: float = 2.0
## 空场复查间隔（基础战斗秒）。
const RETRY_TIME: float = 0.12
## 两个前方地块的最外边缘，以实际棋盘列距换算。
const REACH_COLUMNS: float = 2.5
## 原生普通地面受击状态。
const TARGET_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm

## 原版分层表现，与生成的真实离手挂点共用坐标。
@onready var _visual: Node2D = $Body/BodyCorrect/PamegranateVisual
## 单一手动时钟推进的动画播放器。
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
## 攻击与视觉共享单一时钟，源动画时间为 30 FPS。
var _elapsed: float = 0.0
## 下一次起手的剩余基础秒数。
var _cooldown: float = 0.0
## 是否有正在执行的攻击事务。
var _attacking: bool = false
## 下一枚实际离手种子的身份。
var _next_seed: int = 0
## 一轮只冻结一次来源，已发种子可独立于母株存在。
var _shot: RepeaterShotContext
## 当前攻击所属棋盘。
var _board: BoardRuntime
## 轮次改变时重置军火库与轮换序号。
var _round: int = -1
## 冒险阶段改变时清除未离手弹药。
var _phase: StagePhaseDefinition
## 同一地块的局部格距缓存；移动至其他格时重新解析。
var _pitch: Vector2 = Vector2.ONE
## 与缓存格距对应的地块。
var _pitch_cell: PlantCell

## 冻结的转职配方；不从活卡读取。
var _promotion: Dictionary = {}
## 首枚离手时锁定的只读配方，在途与派生种子共用。
var _volley_rules: Dictionary = {}
## 本轮的固定元素顺序，空数组表示普通弹。
var _ammo_cycle: Array[int] = []
## 只由真实击杀推进的军火库容量。
var _arsenal: int = 0
## 弹药序列跨普攻连续推进。
var _ammo_serial: int = 0
## 本轮冻结的额外主弹数量。
var _extra_seeds: int = 0

## [param event] 为目录已验证的出战词条。
func configure_pamegranate_promotion(event: Dictionary) -> void:
	_promotion[String(event.kind)] = true

## 首枚离手时确定本轮弹量与弹种；轮中击杀从下一轮起增加主弹。
func _freeze_volley() -> void:
	_volley_rules = _promotion.duplicate()
	_volley_rules.make_read_only()
	_extra_seeds = (4 if _volley_rules.has("pamegranate_capacity") else 0) + _arsenal
	var mixed: bool = _volley_rules.has("pamegranate_disaster") # 二转路线决定混装顺序。
	if _volley_rules.has("pamegranate_coldfire"):
		_ammo_cycle = COLDFIRE_MIX if mixed else COLDFIRE
	elif _volley_rules.has("pamegranate_bio"):
		_ammo_cycle = BIO_MIX if mixed else BIO
	else:
		_ammo_cycle = []

## [param casualty] 为当前来源实际击杀的目标。
func credit_pamegranate_kill(casualty: Character000Base) -> void:
	if _promotion.has("pamegranate_arsenal") and is_instance_valid(casualty):
		_arsenal = mini(24, _arsenal + 1)

## 仅正式出战实例执行攻击；展示实例使用原版待机。
func _ready() -> void:
	super()
	_animation.play(&"idle")
	var battle: bool = character_init_type == E_CharacterInitType.IsNorm # 仅战斗实例接管时钟。
	set_physics_process(battle)
	if battle:
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

## [param delta] 为物理步秒数，攻速、冻停、眩晕与相位权限影响同一个源动作。
func _physics_process(delta: float) -> void:
	var game: MainGameManager = _active_game() # 失去出手资格时冻结动作。
	if game == null:
		return
	var phase: StagePhaseDefinition = AdventureSession.get_active_phase(game.game_para) # 同棋盘内仍可能换阶段。
	if game.board != _board or game.curr_game_round != _round or phase != _phase:
		if game.board != _board or game.curr_game_round != _round:
			_arsenal = 0
			_ammo_serial = 0
		_board = game.board
		_round = game.curr_game_round
		_phase = phase
		_reset_attack()
	var speed_product: float = speed_factor_product() # 角色通用速度也作用于待机。
	var step: float = delta * speed_product * character_skill_attack_rate # 攻击与冷却共用的推进量。
	if step <= 0.0 or not is_finite(step):
		return
	_cooldown = maxf(0.0, _cooldown - step)
	_animation.speed_scale = 1.0 # 手动时钟已经合成速度。
	if _attacking:
		var duration: float = _animation.get_animation(&"attack").length # 原片时长映射到普攻周期。
		_elapsed = minf(duration, _elapsed + step * duration / ATTACK_PERIOD)
		_animation.seek(_elapsed, true)
		while _next_seed < Profile.RAYS.size() and _elapsed >= float(Profile.FIRST_FRAME + _next_seed * Profile.FRAME_GAP) / Profile.SOURCE_FPS:
			var seed_index: int = _next_seed # 同步回调前先消费当前离手事件。
			_next_seed += 1
			if seed_index == 0:
				_shot = RepeaterShotContext.from_plant(self)
				if _shot != null:
					_freeze_volley()
					SoundManager.play_world_sfx(ATTACK_SOUND, self, _visual.to_global(Profile.MOUTHS[0]), -10.0, 1.0, &"pamegranate_attack")
			if _shot != null and _shot.source_plant() == self and _active_game() == game:
				_emit_seed(game, seed_index)
		if _elapsed >= duration:
			_attacking = false
			_shot = null
			_animation.play(&"idle")
		return
	_animation.advance(delta * speed_product)
	if _cooldown > 0.0:
		return
	if _pitch_cell != plant_cell:
		_pitch_cell = plant_cell
		_pitch = game.board.local_pitch(plant_cell)
	if not _has_target(game):
		_cooldown = RETRY_TIME
		return
	_attacking = true
	_next_seed = 0
	_elapsed = 0.0
	_shot = null
	_cooldown = ATTACK_PERIOD
	_animation.play(&"attack")
	_animation.seek(0.0, true)

## 清除未发出的上一阶段事务；不销毁已独立离手的弹体。
func _reset_attack() -> void:
	_attacking = false
	_elapsed = 0.0
	_cooldown = 0.0
	_next_seed = 0
	_shot = null
	_pitch_cell = null
	_animation.play(&"idle")

## 核对真实战局、占格、受控状态及相位权限。
func _active_game() -> MainGameManager:
	if is_death or is_queued_for_deletion() or is_sleeping or is_cold_frozen() or is_activity_blocked() \
			or get_tree().paused or not phase_allows_attack() or not is_instance_valid(plant_cell):
		return null
	var game: MainGameManager = Global.main_game # 核对真实战斗归属。
	if not is_instance_valid(game) or game.is_queued_for_deletion() or not game.is_ancestor_of(self) \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or game.board == null or plant_cell.board != game.board or not is_instance_valid(game.zombie_manager) \
			or not game.zombie_manager.is_lane_open(lane):
		return null
	return game

## 使用实际视觉节点世界朝向，兼容反向棋盘。
func _facing() -> float:
	return -1.0 if _visual.global_transform.x.x < 0.0 else 1.0

## 在 [param game] 查询扇形内的候选；相邻行只允许较远目标触发，命中仍由弹体碰撞决定。
func _has_target(game: MainGameManager) -> bool:
	if is_instance_valid(battle_phase_policy) and battle_phase_policy.allows_unbound_actor_charge(self):
		return true
	if not phase_allows_aim() or not BattlePhasePolicy.execution_open(game):
		return false
	var facing: float = _facing() # 世界坐标的前向符号。
	var origin: Vector2 = plant_cell.get_global_rect().get_center() # 射程从格心算起。
	var reach: float = _pitch.x * REACH_COLUMNS # 世界像素射程。
	for row: int in range(maxi(0, lane - 1), mini(game.zombie_manager.all_zombie_rows.size(), lane + 2)): # 本行与相邻行。
		for target: Character000Base in game.plant_target_query.lane_targets(game, row, origin.x, facing, TARGET_STATES, reach): # 可承伤候选。
			var rect: Rect2 = Query.bounds(target) # 真实受击范围。
			var far_edge: float = rect.end.x if facing > 0.0 else rect.position.x # 前向最远边界。
			var forward: float = (far_edge - origin.x) * facing # 到边界的有向距离。
			if forward >= (_pitch.x * 0.75 if row != lane else 0.0):
				return true
	return false

## 在 [param game] 按 [param seed_index] 读取原版方向和嘴唇挂点，以真实列距约束前向射程。
func _emit_seed(game: MainGameManager, seed_index: int) -> void:
	var layer: Node2D = game.bullets # 原生弹体所在坐标系。
	if not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return
	var facing: float = _facing() # 镜像棋盘沿反向发射。
	var origin: Vector2 = _visual.to_global(Profile.MOUTHS[seed_index]) # 与对应离手帧一致。
	var raw: Vector2 = Profile.RAYS[seed_index] # 原片弹道。
	var pitch: Vector2 = _shot.cell_pitch # 一轮固定物理尺度；换格时世界挂点仍实时计算。
	var forward := Vector2(raw.x * facing, raw.y * pitch.y / maxf(1.0, pitch.x)).normalized() # 适配非正方形格距。
	var cell_center: Vector2 = plant_cell.get_global_rect().get_center() # 当前格心世界坐标。
	var remaining_x: float = pitch.x * REACH_COLUMNS - (origin.x - cell_center.x) * facing # 扣除挂点偏移。
	if remaining_x <= 0.0:
		return
	var start: Vector2 = layer.to_local(origin) # 弹层局部起点。
	# 普通、转职及相位缓存共用原生初始化协议。
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {
		Param.IsActivateLane: false, # 斜向飞行可命中真实相邻行受击框。
		Param.BulletLane: _shot.lane,
		Param.Position: start,
		Param.Direction: (layer.to_local(origin + forward) - start).normalized(),
		Param.CanAttackZombieState: TARGET_STATES,
		Param.DamageMultiplier: _shot.damage_multiplier,
		Param.AttackContext: _shot.attack_context,
		Param.AttackSource: _shot,
		Param.NativeMaxDistance: remaining_x / absf(forward.x),
	}
	if not _volley_rules.is_empty():
		_emit_promoted(params, seed_index)
		return
	if not BattlePhasePolicy.execution_open(game):
		if is_instance_valid(battle_phase_policy):
			battle_phase_policy.store_native_projectile(SEED_ROUND, params, PhaseAttackPayload.Aim.FIXED, INF)
		return
	var projectile := SEED_ROUND.instantiate() as BulletLinear000Base # 普通弹沿用原生结算。
	projectile.init_bullet(params)
	ProjectileRuntime.attach(layer, projectile)

## 暂停相位时保留机械状态和对应原版姿态。
func phase_holds_animation() -> bool:
	return _attacking and not phase_allows_attack()

## [param params] 是原始离手参数，[param seed_index] 是挂点序号；整轮额外弹均摊到原挂点。
func _emit_promoted(params: Dictionary, seed_index: int) -> void:
	var count: float = float(Profile.RAYS.size()) # 按原片实际离手事件数分配。
	var extra: int = floori((seed_index + 1) * _extra_seeds / count) - floori(seed_index * _extra_seeds / count) # 本挂点分得的额外主弹。
	for i: int in range(extra + 1): # 原种子与军火库/扩容主弹。
		var payload: Dictionary = params.duplicate() # 每枚主弹有独立方向。
		var delay: float = 0.025 * i # 追加弹相对自己的主弹计时。
		if i > 0:
			payload[Param.Direction] = (params[Param.Direction] as Vector2).rotated(deg_to_rad(float((i - 1) % 3 - 1) * 6.0 + 3.0))
		_launch_ammo(payload, 1.0, delay)
		if _volley_rules.has("pamegranate_barrage"):
			_launch_ammo(payload, 0.4, delay + BARRAGE_GAP)
			_launch_ammo(payload, 0.4, delay + 2.0 * BARRAGE_GAP)

## [param params] 为原生发射参数；[param factor] 为伤害比例；[param delay] 为战斗秒。
func _launch_ammo(params: Dictionary, factor: float, delay: float) -> void:
	var ammo: int = Ammo.NORMAL # 未达二转时为普通弹。
	if not _ammo_cycle.is_empty():
		ammo = _ammo_cycle[_ammo_serial % _ammo_cycle.size()]
		_ammo_serial += 1
	SeedShot.launch(_shot, params, _volley_rules, ammo, factor, delay, false)
