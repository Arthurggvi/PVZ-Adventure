## 单场固定出场调度。只使用原生僵尸登记与计数，不接管 AI 或创造第二份存活列表。
extends RefCounted
class_name RiftEncounterDirector

## 固定出场顺序的独立快照。
var _queue: Array[Dictionary] = []
## 下一条尚未成功提交的记录序号。
var _cursor: int = 0
## 已预置的计划序号和原生本体弱引用，供解冻、备战查看及跳过重复出场共用。
var _placed: Dictionary[int, WeakRef] = {}
## 单场实际待命组；退出后弱引用随导演释放。
var _standby: RiftEnemyStandby
## 自开战起的有效游戏秒。
var _elapsed: float = 0.0
## 非法出场即中止，不跳过配置错误。
var failed: bool = false
## 当前词条目录，仅在遭遇创建时解析。
var _affixes: RiftEnemyAffixCatalog
## 本场词条执行器；不创建独立敌人行为树。
var _effects: RiftCombatEffects
## 复用现有冒险 Boss 遭遇节点及其死亡/演出/分身观察。
var _boss_controller: AdventureBossEncounter
## 本场独立 Boss 配置。
var _boss: BossEncounterDefinition
## 援军许可对象随本场调度器存活；Callable不单独持有对象生命周期。
var _aid_admission: RiftBossAidAdmission
## 可选根击破统计；旧单场不安装监听。
var statistics: RiftBattleStatistics
## 是否已发出正式登场请求及确认击败。
var _boss_started: bool = false
var _boss_defeated: bool = false
## 撤退或未击败离场不能作为胜利；按 Boss 失败结束。
var boss_escaped: bool = false

## [param encounter] 已完成棋盘预检的固定遭遇；[param affixes] 词条目录、[param effects] 本场执行器、[param host] 原生遭遇节点宿主。
func _init(encounter: RiftEncounterDefinition, affixes: RiftEnemyAffixCatalog, effects: RiftCombatEffects, host: Node = null,track_statistics: bool=false) -> void:
	if track_statistics:
		statistics=RiftBattleStatistics.new(encounter)
	_queue.assign(encounter.enemies.duplicate(true))
	_affixes = affixes
	_effects = effects
	_boss = encounter.boss
	if _boss != null:
		if _boss.boss_type==CharacterRegistry.ZombieBossType.ZB007SkyDuke and encounter.boss_aid_reference>0:
			_aid_admission=RiftBossAidAdmission.new(effects.program.build.catalog.enemy_threat,encounter.trials,encounter.boss_aid_reference*2)
			_boss.skill_summon_admission=_aid_admission.allows
		if host == null:
			failed = true
			return
		_boss_controller = AdventureBossEncounter.new()
		_boss_controller.encounter_exited.connect(_on_boss_exit)
		host.add_child(_boss_controller)
## [param game] 已完成正式场地预检；只预置零秒且可直接原位行动的普通根。
func prepare_opening(game: MainGameManager) -> bool:
	_standby = RiftEnemyStandby.new()
	for index: int in _queue.size():
		var entry: Dictionary = _queue[index] # 其余计时记录和原生特殊登场保持原队列。
		if float(entry.time) > 0.0:
			break
		if int(entry.species) not in RiftEnemyStandby.WALK_INS:
			continue
		var plan: Dictionary = RiftEnemySpawnPlan.project(game, entry, _affixes) # 只生成这一个真实角色的出生方案。
		var actor: Zombie000Base = null # 仅在出生方案有效时创建待命本体。
		if not plan.is_empty():
			actor = _standby.place(game, entry, plan, _bind_root.bind(plan, index))
		if not is_instance_valid(actor):
			failed = true
			push_error("Rift standby placement rejected at index %d" % index)
			return false
		_placed[index] = weakref(actor)
	return true

## 返回 [param index] 对应的待命本体弱引用，未预置的批次返回 null。
func prepared_reference(index: int) -> WeakRef:
	return _placed.get(index)

## 仅在原生阵容和开战事务成功后同步解除待命。
func activate_opening() -> void:
	if _standby != null:
		_standby.activate(_effects, _placed.values())
		_standby = null

## 未提交的出场记录数。
func pending_count() -> int:
	return _queue.size() - _cursor - _placed.size() + int(_boss != null and not _boss_started)

## [param game] 当前正式战场；[param delta] 有效物理秒，树暂停时不调用。
func advance(game: MainGameManager, delta: float) -> void:
	if failed or boss_escaped:
		return
	if _boss != null and not _boss_started:
		_boss_started = true
		# 无自然波次的乱流不需要遭遇节点再接管暂停，但保留原生 Boss 召唤及演出。
		if not _boss_controller.begin(_boss, game.zombie_manager.zombie_wave_manager, game.zombie_manager, AdventureZombieTierCatalog.tier_ids(), false):
			failed = true
			push_error("Rift boss encounter rejected")
			return
	_elapsed += delta
	while _cursor < _queue.size():
		if _placed.erase(_cursor):
			_cursor += 1
			continue
		var entry: Dictionary = _queue[_cursor] # 同秒按资源数组顺序发出。
		if float(entry.time) > _elapsed:
			break
		var lane: int = int(entry.lane) # 已冻结的攻防行。
		var plan: Dictionary = RiftEnemySpawnPlan.project(game,entry,_affixes) # 与备战完全相同的实际落点投影。
		if plan.is_empty():
			failed=true
			return
		var point: Vector2=plan.point # 原生创建入口所需真实出生脚点。
		# 由原生管理器创建并登记的实体。
		var actor: Zombie000Base = game.zombie_manager.create_skill_zombie(int(entry.species) as CharacterRegistry.ZombieType,
			lane, point.x, StringName(entry.get("tier", "base")), null, _bind_root.bind(plan,_cursor),plan.initial_parameters,int(entry.species)==39 and bool(entry.get("fixed_lane",false)))
		if not is_instance_valid(actor):
			failed = true
			push_error("Rift encounter spawn rejected at index %d" % _cursor)
			return
		_cursor += 1

## [param game] 的待出场及实际敌人均清空后才可胜利。
func can_win(game: MainGameManager) -> bool:
	return not failed and not boss_escaped and (_boss == null or _boss_defeated) and pending_count() == 0 and game.zombie_manager.curr_zombie_num == 0 and not game.zombie_manager.has_pending_boss_defeat_presentation()

## [param id]、[param reason] 为原生遭遇退出通知；死亡演出及分组由现有节点确认。
func _on_boss_exit(id: StringName, reason: int) -> void:
	if _boss == null or id != _boss.encounter_id:
		return
	_boss_defeated = reason == StageEventDefinition.BossExitReason.DEFEATED
	boss_escaped = not _boss_defeated

## [param zombie] 树外预排根，[param plan] 原词条方案，[param index] 唯一计划序号。
func _bind_root(zombie: Zombie000Base,plan: Dictionary,index: int) -> void:
	_effects.bind_enemy(zombie,plan)
	if statistics!=null and _boss==null:
		statistics.observe(zombie,index)
