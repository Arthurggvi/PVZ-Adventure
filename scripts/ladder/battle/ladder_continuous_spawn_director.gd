## 无波次自然刷新调度：独立来源配额与全场容量并行，不积累欠刷批次。
extends RefCounted
class_name LadderContinuousSpawnDirector

## 当前战场的原生僵尸管理器。
var _zombies: ZombieManager
## 本场独立的候选池与压力参数。
var _definition: LadderContinuousSpawnDefinition
## 本局 RNG，不改动主线随机状态。
var _rng := RandomNumberGenerator.new()
## 只跟踪本调度器创建的敌人，不把 Boss 援军记入自然配额。
var _alive: Dictionary[int, WeakRef] = {}
## 下一次刷新应到达的有效秒数。
var _next: float = INF
## 是否继续接受自然刷新。
var _active: bool = false

## [param zombies] 为所属战场，[param definition] 为已校验自然池，[param seed_value] 为稳定楼层种子。
func _init(zombies: ZombieManager, definition: LadderContinuousSpawnDefinition, seed_value: int) -> void:
	_zombies = zombies
	_definition = definition
	_rng.seed = seed_value

## [param seconds] 为 Boss 登场的有效战斗时间；首批自然敌人等待一个刷新间隔。
func start(seconds: float) -> void:
	_active = true
	_next = seconds + _definition.interval_seconds

## 停刷，不强制杀死或清除任何现有实体。
func stop() -> void:
	_active = false
	_next = INF
	_alive.clear()

## [param seconds] 由统一战斗时钟提供；到点最多提交一批，跳过积压。
func advance(seconds: float) -> void:
	if not _active or seconds < _next or not is_instance_valid(_zombies) or not _zombies.is_game_running():
		return
	_next = seconds + _definition.interval_seconds
	_prune()
	var slots: int = _zombies.available_zombie_slots(mini(_definition.batch_count, maxi(0, _definition.live_cap - _alive.size())))
	var power: int = _definition.batch_power # 每次刷新独立战力预算。
	for _index: int in range(slots): # 实际生成失败也不积压到下一次刷新。
		var candidate: Dictionary = _definition.pick(_rng, power)
		if candidate.is_empty():
			break
		var species: CharacterRegistry.ZombieType = candidate.species # 原生物种编号。
		var tier: StringName = candidate.tier # 原生等阶 ID。
		var zombie: Zombie000Base = _zombies.zombie_wave_manager.zombie_wave_create_manager.spawn_stage_support(species, tier)
		if is_instance_valid(zombie):
			_alive[zombie.get_instance_id()] = weakref(zombie)
			power -= int(candidate.cost)

## 按批次清除已死亡、离场或被魅惑成员；不逐帧扫描全场。
func _prune() -> void:
	for id: int in _alive.keys():
		var zombie: Zombie000Base = _alive[id].get_ref() as Zombie000Base # 只查询已跟踪的自然实体。
		if not is_instance_valid(zombie) or zombie.is_death or zombie.is_queued_for_deletion() \
			or _zombies.all_zombies_be_hypno.has(zombie):
			_alive.erase(id)
