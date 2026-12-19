## 每场仅一份熔炉援军预算；任一登记的兄弟存活时持续出怪，不改全场上限或自然波次。
extends Node

## 主线熔炉数值表；非主线保持原生技能。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")
## 四种原生场景与共享外观在第一次出怪前完成异步/分帧准备。
const Assets = preload("res://scripts/character/zombie_boss/shared/furnace_boss_support_assets.gd")
## 本控制器在场预算，不是全场僵尸数量上限。
const ALIVE_BUDGET: int = 24
## 本控制器最多同时保留两辆敌方投篮车。
const CATAPULT_BUDGET: int = 2
## 每五秒最多四只，批内分散到不同自然帧。
const WAVE_INTERVAL: float = 5.0
## 每批尝试上限，容量不足时不积压到以后补发。
const WAVE_SIZE: int = 4
## 批内两次出生的游戏秒间隔，不在同一帧创建四只。
const SPAWN_SPACING: float = 0.2
## 所属原生管理器，所有创建和计数只走它的公开入口。
var _manager: ZombieManager
## 共享预算资格只保存弱引用，不能延长Boss生命周期。
var _owners: Dictionary[int, WeakRef] = {}
## 自己实际生成且仍为敌方的活体；死亡、魅惑和离树都释放预算。
var _summons: Dictionary[int, WeakRef] = {}
## 投篮车作为独立子预算记录身份。
var _catapults: Dictionary[int, bool] = {}
## 单场资源，不建立全局缓存。
var _assets: Assets = Assets.new()
## 单个暂停友好的计时器，兼顾波间与批内间隔。
var _timer: Timer
## 出怪随机序列与其他玩法相互独立。
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## 下一次优先使用的真实攻击行。
var _next_lane: int = 0
## 本批剩余尝试次数；场上容量改变时不会补发积压。
var _remaining: int = 0
## 本批实际计划数，用于从两批首只之间的间隔扣除批内出怪耗时。
var _wave_size: int = 0
## 资源准备期间才启用逐帧回调。
var _preparing: bool = false
## 本次资源失败只输出一次，不改用同步加载。
var _failed: bool = false
## 成功创建总数和主线程开销均为真实测量。
var _spawn_count: int = 0
## 所有尝试的原生出生调用CPU总毫秒，包括拒绝创建的调用。
var _spawn_total_ms: float = 0.0
## 单次原生出生调用CPU峰值毫秒。
var _spawn_max_ms: float = 0.0

## [param manager] 必须是当前场景已有的ZombieManager，不修改其全局敌人数限制。
func configure(manager: ZombieManager) -> void:
	_manager = manager; _rng.randomize(); set_process(false)
	_timer = Timer.new(); _timer.one_shot = true
	add_child(_timer); _timer.timeout.connect(_tick)

## [param boss] 已完成原生登记；重复接入不重置下一批时间。
func track(boss: ZB000Base) -> void:
	var policy: BattleModePolicy = _manager.game_para.battle_policy
	if policy != null and policy.owns_continuous_boss_support():
		return # The independent encounter owns its only ambient aid stream.
	var identity: int = boss.get_instance_id() # 同场两兄弟共享同一来源集合。
	if _owners.has(identity) or boss.is_death: return
	_owners[identity] = weakref(boss)
	boss.signal_character_death.connect(untrack.bind(identity))
	boss.tree_exiting.connect(untrack.bind(identity))
	if _assets.is_ready():
		if _timer.is_stopped(): _timer.start(_interval())
	elif not _preparing and not _failed:
		_assets = Assets.new(); _preparing = true
		var warm:Node=_manager.main_game.get_node_or_null("FurnaceDirector/BossRootWarm")
		var sources:Array[Resource]=[]
		if is_instance_valid(warm):sources=warm.take_support_sources()
		var begin_error:Error=_assets.begin()
		sources.clear()
		if begin_error!=OK:_fail_preparation()
		else:set_process(true)

## [param identity] 只移除对应Boss；最后一名离场立即撤销尚未生成的批次。
func untrack(identity: int) -> void:
	_owners.erase(identity)
	if not _owners.is_empty(): return
	_timer.stop(); _remaining = 0
	if _preparing:
		_assets.stop(); _preparing = false; set_process(false)

## [param _delta] 不推进技能或波次时钟，仅在准备期间逐帧接收资源和编译一套原生外观。
func _process(_delta: float) -> void:
	if not _preparing or _owners.is_empty(): return
	var status: int = _assets.advance(_manager) # 一帧最多一项树外预热。
	if status == ResourceLoader.THREAD_LOAD_FAILED: _fail_preparation()
	elif status == ResourceLoader.THREAD_LOAD_LOADED:
		_preparing = false; set_process(false); _timer.start(_interval())

## 失败明确停止，不在高频帧循环反复读盘或刷日志。
func _fail_preparation() -> void:
	_failed = true; _preparing = false; set_process(false)
	push_error("熔炉援军资源准备失败；未同步回退或创建未准备实体。")

## 只有原生战斗运行且仍有存活来源时才消费一只出怪预算。
func _tick() -> void:
	if not is_instance_valid(_manager) or not _manager.is_game_running() or _owners.is_empty(): return
	if _remaining == 0:
		_wave_size = mini(_batch_size(), maxi(0, _alive_cap() - _summons.size()))
		_remaining = _manager.available_zombie_slots(_wave_size)
		_wave_size = _remaining
		if _remaining == 0: _timer.start(_interval()); return
	if _summons.size() < _alive_cap() and _manager.available_zombie_slots(1) > 0:
		_spawn_one()
	_remaining -= 1
	_timer.start(SPAWN_SPACING if _remaining > 0 else _interval() - SPAWN_SPACING * float(_wave_size - 1))

## 使用预先准备的场景与真实行；保留原生初始化、碰撞、计数、修改器和死亡流程。
func _spawn_one() -> void:
	var roll: int = _rng.randi_range(0, 99) # 普50、桶25、门20、车5，车预算满时回退普僵。
	var species: CharacterRegistry.ZombieType = Assets.TYPES[0 if roll < 50 else (1 if roll < 75 else (2 if roll < 95 else 3))]
	if species == CharacterRegistry.ZombieType.Z023Catapult and _catapults.size() >= _catapult_cap():
		species = CharacterRegistry.ZombieType.Z001Norm
	if not _admitted(species): return
	var lane: int = _select_lane(species) # 使用当前真实开放行，桥面失效时不造场外实体。
	var scene: PackedScene = _assets.scene_for(species) # 缺失时退出，禁止同步registry读取。
	if lane < 0 or scene == null: return
	var row: ZombieRow = _manager.all_zombie_rows[lane] # 对应行的原生出生标记。
	var position: Vector2 = row.zombie_create_position.global_position + Vector2(_rng.randf_range(-10.0, 10.0), 0.0) # 保持正常出怪标记及少量横向间距。
	# 身份在入树前锁定，独立援军不参与自然波次提前刷新。
	var parameters: Dictionary = {Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
		Zombie000Base.E_ZInitAttr.Lane: lane, Zombie000Base.E_ZInitAttr.CurrZombieRowType: row.zombie_row_type,
		Zombie000Base.E_ZInitAttr.CurrWave: -1, Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false}
	var started: int = Time.get_ticks_usec() # 原生实例化/初始化/入树实耗，不包含准备资源等待。
	var zombie: Zombie000Base = _manager.create_norm_zombie(species, row, parameters, position,
		Callable(), AdventureZombieTierBinding.new(Assets.TIER), scene)
	var duration: float = float(Time.get_ticks_usec() - started) / 1000.0 # 保留单只出生的不可抢占峰值。
	_spawn_total_ms += duration; _spawn_max_ms = maxf(_spawn_max_ms, duration)
	if not is_instance_valid(zombie): return
	_spawn_count += 1
	var identity: int = zombie.get_instance_id() # 仅成功登记的活体占用控制器预算。
	if zombie.is_death or zombie.is_hypno or zombie.is_queued_for_deletion(): return
	_summons[identity] = weakref(zombie)
	if species == CharacterRegistry.ZombieType.Z023Catapult: _catapults[identity] = true
	zombie.signal_character_death.connect(_remove_summon.bind(identity))
	zombie.signal_character_be_hypno.connect(_remove_summon.bind(identity))
	zombie.tree_exiting.connect(_remove_summon.bind(identity))

## [param species] 按真实地形选行；只查目录元数据，不请求场景资源。
func _select_lane(species: CharacterRegistry.ZombieType) -> int:
	var terrain: CharacterRegistry.ZombieRowType = Global.character_registry.ZombieInfo[species][CharacterRegistry.ZombieInfoAttribute.ZombieRowType] # 权威物种地形资格。
	for offset: int in _manager.all_zombie_rows.size(): # 每次只遍历有限攻击行。
		var lane: int = (_next_lane + offset) % _manager.all_zombie_rows.size() # 连续四只轮流分行。
		if _manager.is_lane_open(lane) and ZombieRow.supports_spawn(terrain, _manager.all_zombie_rows[lane].zombie_row_type):
			_next_lane = lane + 1; return lane
	return -1

## [param species] 仍遵守正式遭遇的援军许可；任何存活来源许可即可消费共享预算。
func _admitted(species: CharacterRegistry.ZombieType) -> bool:
	for reference: WeakRef in _owners.values(): # 两名兄弟即两个来源，不重复生成两批。
		var boss: ZB000Base = reference.get_ref() as ZB000Base # 已释放或死亡的来源无资格。
		if is_instance_valid(boss) and not boss.is_death and not boss.is_queued_for_deletion() and boss.admits_skill_summon(_manager, species, Assets.TIER):
			return true
	return false

## [param identity] 死亡、魅惑和离树可重复通知，重复撤销不影响其它实例。
func _remove_summon(identity: int) -> void:
	_summons.erase(identity); _catapults.erase(identity)

## 当前主线援军间隔，非主线保留原始节奏。
func _interval() -> float:
	if MainlineBalance.active(_manager.main_game):
		return MainlineBalance.SUPPORT_INTERVAL / AdventureCombatAccess.spawn_rate_for(_manager.game_para)
	return WAVE_INTERVAL

## 只调整原有批量参数；双 Boss 共用同一援军控制器。
func _batch_size() -> int:
	if MainlineBalance.active(_manager.main_game):
		return MainlineBalance.PAIR_SUPPORT_COUNT if _owners.size() > 1 else MainlineBalance.SOLO_SUPPORT_COUNT
	return WAVE_SIZE

## 返回现行共享援军存活上限。
func _alive_cap() -> int:
	return MainlineBalance.SUPPORT_CAP if MainlineBalance.active(_manager.main_game) else ALIVE_BUDGET

## 返回现行共享援军投篮车上限。
func _catapult_cap() -> int:
	return MainlineBalance.CATAPULT_CAP if MainlineBalance.active(_manager.main_game) else CATAPULT_BUDGET

## 报告真实援军数量与当前模式的数值预算。
func report() -> Dictionary:
	return {"budget_scope": "this_support_controller_only", "tier": Assets.TIER, "alive_budget": _alive_cap(), "catapult_budget": _catapult_cap(),
		"owners": _owners.size(), "alive": _summons.size(), "catapults": _catapults.size(), "spawned": _spawn_count,
		"prepare_wall_ms": _assets.prepare_wall_ms, "prepare_max_main_ms": _assets.max_prepare_slice_ms,
		"prepare_slices": _assets.preparation_slices, "spawn_total_main_ms": _spawn_total_ms, "spawn_max_main_ms": _spawn_max_ms, "resource_failed": _failed}

## 活体已属于Manager，不在此处强制杀死；仅取消未出生预算、批次和弱引用。
func _exit_tree() -> void:
	if is_instance_valid(_timer): _timer.stop()
	_assets.stop(); _owners.clear(); _summons.clear(); _catapults.clear(); _manager = null
