## 阶段独占墓碑生成器。等待批次保留实际出生波次，清场前必须完成或取消。
extends Node
class_name AdventureGravestoneDirector

## [param wave_number] 为一起始自然波次；批次生成完毕（包括无合法墓碑）时通知清波。
signal wave_summons_finished(wave_number: int)

var rules: GravestoneWaveRules
var manager: TombStoneManager
var waves: ZombieWaveManager
var _generation := 0
var _rng := RandomNumberGenerator.new()
## 尚未完成的旗帜批次；只持有波次身份，不额外维护僵尸实例。
var _pending_waves: Dictionary[int, bool] = {}

func configure(config: GravestoneWaveRules, grave_manager: TombStoneManager,
		wave_manager: ZombieWaveManager) -> void:
	clear()
	rules = config
	manager = grave_manager
	waves = wave_manager
	_rng.randomize()

func clear() -> void:
	_generation += 1
	_pending_waves.clear()
	rules = null

## [param wave_number] 为一起始自然波；负值查询当前全部等待批次。
func has_pending(wave_number: int = -1) -> bool:
	return not _pending_waves.is_empty() if wave_number < 0 else _pending_waves.has(wave_number)

func on_wave_started(wave_number: int, is_flag: bool) -> void:
	if not _is_current(_generation) or _pending_waves.has(wave_number):
		return
	var instructions: Dictionary = rules.plan(wave_number, is_flag, _rng)
	var summon: bool = bool(instructions["summon"])
	if summon:
		_pending_waves[wave_number] = true # 先登记再生成墓碑，防止同步清场穿过等待窗口。
	manager.create_pvz2_tombstone(int(instructions["count"]))
	if summon:
		_summon_after_emergence(_generation, wave_number)

## 等待原配置的出土延迟；不读取延迟结束时可能已经推进的 curr_wave。
func _summon_after_emergence(generation: int, wave_number: int) -> void:
	var completed: bool = await waves.wait_for_natural_spawn(rules.flag_zombie_delay_seconds)
	if not _is_current(generation):
		return
	if not completed:
		_pending_waves.erase(wave_number) # 旧自然刷新被取消，不发清波奖励。
		return
	var graves: Array[TombStone] = manager.plant_cell_manager.tombstone_list.duplicate()
	var types: Array[CharacterRegistry.ZombieType] = waves.zombie_type_candidate_tombstone
	for stone: TombStone in graves:
		if not _is_current(generation):
			return
		if not is_instance_valid(stone) or stone.is_queued_for_deletion() or not stone is PvZ2AttackableTombstone or types.is_empty():
			continue
		var zombie_type: CharacterRegistry.ZombieType = types.pick_random()
		var modifier: ZombieSpawnModifier = null
		if not rules.flag_summon_tier.is_empty():
			modifier = AdventureZombieTierBinding.new(rules.flag_summon_tier)
		stone.spawn_from_grave(zombie_type, modifier, 1.0, Callable(), true, 1.0, true, wave_number - 1)
	_pending_waves.erase(wave_number)
	wave_summons_finished.emit(wave_number)

## 切阶段、战斗结束、节点释放均禁止旧等待恢复出怪。
func _is_current(generation: int) -> bool:
	return generation == _generation and rules != null and is_instance_valid(manager) \
		and is_instance_valid(waves) and is_instance_valid(waves.zombie_manager) and waves.zombie_manager.is_game_running()
