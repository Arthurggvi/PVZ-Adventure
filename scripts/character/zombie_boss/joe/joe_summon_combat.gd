## 召唤使用正式分阶巨人，准备跨帧完成，天空约束只持续到各自真实落地事件。
extends Node2D

## 仅主线噩梦的狂暴技能可召唤四阶巨人。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")
## 完整原生战斗场景，不使用展示替身或落地后的第二次生成。
const SCENE: String = "res://scenes/character/zombie/zombie_024_gargantuar.tscn"
## 等阶目录的第三档，属性、特性和美术统一交给原生出生修饰器。
const TIER: StringName = &"elite"
var _tier:StringName=TIER
var _formation_token: int = 0
var _policy: BattleModePolicy
## 注册表中的正式巨人物种。
const TYPE: CharacterRegistry.ZombieType = CharacterRegistry.ZombieType.Z024Gargantuar
## 每名巨人的天空期与落地恢复约束。
const Actor = preload("res://scripts/character/zombie_boss/joe/joe_summon_actor.gd")
## 视觉、动作事件和正式落地共用的时刻来源。
const Timing = preload("res://scripts/character/zombie_boss/joe/joe_action_timing.gd")
## 当前所属战场，只在本次准备与演出存活期间持有。
var _game: MainGameManager
## 原演出共享字典；落点直接读取，不再独立计算位置。
var _context: Dictionary = {}
## 资源批次交付的场景，动作结束后解除此处引用。
var _scene: PackedScene
## 每名正式角色的独立入场约束，未触地取消时由其注销原生实例。
var _actors: Array[Actor] = []
## 合法脚点映射出的实际攻防行，不要求稀疏棋盘连续编号。
var _lanes: PackedInt32Array = PackedInt32Array()
## 同一自然帧最多执行一次完整原生出生调用。
var _prepared_frame: int = -1
## 一旦原生出生失败，当前整招准备失败，不能演出空落点。
var _failed: bool = false
## 原生创建成本与实际落地数量，不伪造战斗状态。
var metrics: Dictionary = {"expected": 0, "prepared": 0, "landed": 0, "max_create_ms": 0.0}

## 返回 [param tier] 对应的场景和外观资源。四阶仅对主线熔炉 [param game] 开放。
static func resource_paths(tier: StringName = TIER, game: MainGameManager = null) -> PackedStringArray:
	if not _tier_allowed(tier, game):
		return PackedStringArray()
	var paths: PackedStringArray = PackedStringArray([SCENE]) # 保留原场景依赖和精确等阶替换图。
	paths.append_array(AdventureZombieTierArtCatalog.resource_paths(int(TYPE), tier))
	return paths

## [param game] 为本场战斗，[param ctx] 共享实际落点，[param prepared_scene] 来自已完成的资源批次。
## [param tier] 必须与施法者 [param source] 的阶段匹配。转场编队 [param mandatory] 沿用原有预留名额。
func configure(game: MainGameManager, ctx: Dictionary, prepared_scene: PackedScene, tier: StringName = TIER, mandatory: bool = false, source: ZB000Base = null) -> bool:
	stop()
	if tier != tier_for(game, source) or not _tier_allowed(tier, game):
		return false
	_tier = tier
	if not is_instance_valid(game) or not is_instance_valid(game.zombie_manager) or prepared_scene == null:
		return false
	var points: PackedVector2Array = ctx.get("summon_points", PackedVector2Array()) # 全部实际可用道路的唯一落点。
	var manager: ZombieManager = game.zombie_manager # 不自行登记、计数或绕过出生门禁。
	if points.is_empty() or not prepared_scene.can_instantiate() or manager.available_zombie_slots(points.size()) < points.size():
		return false
	for point: Vector2 in points: # 只映射原落点所在的实际战斗行，横纵坐标保持原值。
		var lane: int = manager.get_boss_lane_at_y(point.y) # 包括缺行棋盘的真实行号。
		if not point.is_finite() or not manager.can_spawn_zombie_in_lane(TYPE, lane):
			_lanes.clear()
			return false
		_lanes.append(lane)
	_policy = game.game_para.battle_policy
	if _policy != null:
		_formation_token = _policy.reserve_enemy_formation(TYPE, _tier, points.size(), mandatory)
		if _formation_token < 0:
			_lanes.clear()
			_policy = null
			_formation_token = 0
			return false
	_game = game; _context = ctx; _scene = prepared_scene
	metrics = {"expected": points.size(), "prepared": 0, "landed": 0, "max_create_ms": 0.0}
	return true

## [param budget_usec]为上层预算；一次原生instantiate/ready不可抢占，每帧最多构造一名完整角色。
func prepare_next(budget_usec: int = 4000) -> int:
	if _failed or _scene == null or not is_instance_valid(_game) or not _game.zombie_manager.is_game_running():
		return ResourceLoader.THREAD_LOAD_FAILED
	if is_prepared():
		return ResourceLoader.THREAD_LOAD_LOADED
	if _actors.size() >= _lanes.size():
		return _fail_preparation()
	if budget_usec <= 0 or not is_inside_tree() or _prepared_frame == Engine.get_process_frames():
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	_prepared_frame = Engine.get_process_frames()
	var index: int = _actors.size() # 下一名角色对应同序光柱和落地事件。
	var manager: ZombieManager = _game.zombie_manager # 场景内唯一出战登记器。
	var lane: int = _lanes[index] # 准备期间仍须再次验证行未脱落。
	if not manager.can_spawn_zombie_in_lane(TYPE, lane):
		return _fail_preparation()
	var points: PackedVector2Array = _context.get("summon_points", PackedVector2Array()) # 同一字典可能因场地重排由上层重新准备。
	if points.size() != _lanes.size():
		return _fail_preparation()
	var state: Actor = Actor.new() # 原生出生前即持有取消清理资格。
	var parameters: Dictionary = {Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
		Zombie000Base.E_ZInitAttr.Lane: lane, Zombie000Base.E_ZInitAttr.CurrWave: -1,
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false} # 技能援军不混入自然波次刷新。
	var started: int = Time.get_ticks_usec() # 单次不可抢占原生构造的真实开销。
	var actor: Zombie000Base = manager.create_norm_zombie(TYPE, manager.all_zombie_rows[lane], parameters,
		points[index], _prepare_actor.bind(state), AdventureZombieTierBinding.new(_tier), _scene) # 批次已温热scene与精确等阶资源。
	metrics.max_create_ms = maxf(float(metrics.max_create_ms), float(Time.get_ticks_usec() - started) / 1000.0)
	if actor == null or not state.freeze_ready(index):
		state.release()
		return _fail_preparation()
	_actors.append(state)
	metrics.prepared = _actors.size()
	sample(0.0)
	return ResourceLoader.THREAD_LOAD_LOADED if is_prepared() else ResourceLoader.THREAD_LOAD_IN_PROGRESS

## 完整真实演员全部已就绪才允许动作时钟开始；准备期间失效者不会以空特效冒充成功。
func is_prepared() -> bool:
	if _failed or _lanes.is_empty() or _actors.size() != _lanes.size():
		return false
	for state: Actor in _actors: # 全体原生实例必须仍有效。
		if not is_instance_valid(state.actor) or state.actor.is_death or state.actor.is_queued_for_deletion():
			return false
	return true

## [param t]来自唯一表现时钟；同序落点和落地时刻同时供光柱与真角色使用。
func sample(t: float) -> void:
	var points: PackedVector2Array = _context.get("summon_points", PackedVector2Array()) # 不缓存另一套错列坐标。
	var bounds: Rect2 = _context.get("bounds", Rect2()) # 天空起点随真实可视范围。
	for index: int in mini(_actors.size(), points.size()): # 已落地角色只暂收膝部承重，不锁住其战斗位置。
		_actors[index].sample(t - Timing.summon_land_time(index), points[index], bounds.position.y)

## [param index]为零起始落地序号；只解冻同一个原生实例，绝不在命中帧读取资源或生成替身。
func land(index: int) -> void:
	var points: PackedVector2Array = _context.get("summon_points", PackedVector2Array()) # 与本帧FX完全相同。
	if index < 0 or index >= _actors.size() or index >= points.size():
		return
	var state: Actor = _actors[index] # 防止重复cue重复计数或恢复组件。
	if state.landed:
		return
	state.land(points[index])
	if state.landed:
		metrics.landed = int(metrics.landed) + 1
		print("JOE_NATIVE_SUMMON_LAND tier=",_tier," lane=",_lanes[index])

## [param _sources]和[param _disk]已由JoeEnvironment送入全场共享光；真实巨人沿用原生FurnaceActorLight。
func set_lighting(_sources: Array[Vector4], _disk: Texture2D) -> void:
	pass # 不覆盖原生冰冻、受击、金属和等阶材质，不为每个演员创建第二份材质。

## 任一完整演员失败即撤回本批尚未落地实例，保留失败结果供上层显式报告。
func _fail_preparation() -> int:
	stop()
	_failed = true
	return ResourceLoader.THREAD_LOAD_FAILED

## 准备取消回收天空演员；落地后只释放控制引用，正式角色继续由原Manager持有。
func stop() -> void:
	if _policy != null and _formation_token > 0:
		_policy.release_enemy_formation(_formation_token)
	_policy = null
	_formation_token = 0
	for state: Actor in _actors: # 只清本次入场约束，不删已经开始战斗的巨人。
		state.release()
	_actors.clear(); _lanes.clear()
	_game = null; _scene = null; _context = {}
	_prepared_frame = -1; _failed = false

## 父动作被直接删除时同样执行正式注销或交还，不遗留不可碰撞演员。
func _exit_tree() -> void:
	stop()

## [param tier] 在 [param game] 中是否有合法的召唤资源和出生资格。
static func _tier_allowed(tier: StringName, game: MainGameManager) -> bool:
	return tier in [&"base", &"veteran", TIER] or (tier == MainlineBalance.ENRAGED_GIANT_TIER and MainlineBalance.active(game))

## 按 [param game] 和 [param source] 的已生效阶段取等阶。接管演出不传施法者，仍使用三阶。
static func tier_for(game: MainGameManager, source: ZB000Base = null) -> StringName:
	if is_instance_valid(source) and bool(source.get("phase_two_authority")) and MainlineBalance.active(game):
		return MainlineBalance.ENRAGED_GIANT_TIER
	if is_instance_valid(game) and game.game_para != null and game.game_para.battle_policy != null:
		return game.game_para.battle_policy.boss_formation_tier(TIER)
	return TIER

## Mark only these reserved roots before native factory admission.
func _prepare_actor(actor: Zombie000Base, state: Actor) -> void:
	state.before_tree(actor)
	if _formation_token > 0:
		actor.set_meta(&"ladder_formation_token", _formation_token)
