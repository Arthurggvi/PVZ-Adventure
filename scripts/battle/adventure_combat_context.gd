## 独立模式的原生冒险战斗数据，所有权在本局策略，不持有主线进度或奖励。
extends RefCounted
class_name AdventureCombatContext

## 模式冻结的本局阶段。
var phase: StagePhaseDefinition
## 所属档案对象；切档后所有战斗能力失效。
var _state: AdventureState
## 入场冻结的人物技能等级。
var _skills: CharacterSkillLoadout
## 选卡确认时冻结的装备效果。
var _effects: PlayerEffects
## 选卡确认时冻结的卡实例顺序。
var _loadout: Array[Dictionary] = []
## 当前战斗能力是否已正式激活。
var active: bool = false

## [param source] 为模式阶段，[param state] 为当前正式档案。
func _init(source: StagePhaseDefinition, state: AdventureState) -> void:
	phase = source
	_state = state
	if state != null:
		_skills = CharacterSkillLoadout.capture(state.equipment, state.character_skills)

## 本局是否仍属于真实已加载档案。
func is_current() -> bool:
	return _state != null and Global.global_game_state != null \
		and Global.global_game_state.adventure_state == _state and Global.save_service.is_current_profile_loaded()

## [param selection] 为统一选卡校验的候选快照，[param cards] 是同一组原生卡槽实例。
func install_selection(selection: Dictionary, cards: Array[Card]) -> bool:
	if not is_current() or not _loadout.is_empty() or selection.is_empty():
		return false
	var snapshots: Array[Dictionary] = selection.snapshots # 已由权威库存按 UID 校验。
	var profiles: Array[PlantSpawnProfile] = selection.profiles # 对应原生种植配方。
	if snapshots.size() != cards.size() or profiles.size() != cards.size():
		return false
	_loadout = snapshots
	_effects = PlayerEffects.resolve(_state.equipment)
	for index: int in range(cards.size()):
		cards[index].plant_spawn_profile = profiles[index]
	return true

## 本局是否已经冻结合法卡组。
func has_selection() -> bool:
	return not _loadout.is_empty()

## [param slot] 与 [param reference] 对应原生预选卡槽。
func prechosen(slot: int, reference: ResourceCardReference) -> Dictionary:
	return AdventureBattleAdapter.binding_at(_loadout, slot, reference) if is_current() else {}

## 返回入场人物快照，不暴露玩家存档可写对象。
func skills() -> CharacterSkillLoadout:
	return _skills if is_current() else null

## 返回装备效果副本，失效档案使用中性效果。
func effects() -> PlayerEffects:
	return _effects.copy() if is_current() and _effects != null else PlayerEffects.new()
