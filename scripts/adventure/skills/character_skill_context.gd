## 施放瞬间的战局身份快照；效果不能通过陈旧引用操作下一轮或下一阶段。
extends RefCounted
class_name CharacterSkillContext

## 发出技能的完整战场，不持有全局玩家档案。
var game: MainGameManager
## 施放时的种植空间身份。
var board: BoardRuntime
## 当前战场轮次，避免旧效果泄漏到多轮重开。
var round_index: int
## 施放时的冒险阶段。
var phase: StagePhaseDefinition
## 结算的已学技能 ID，主动及被动都通过本场冻结快照核验。
var skill_id: StringName
## 入场快照中的技能等级，0 代表本场未装配。
var rank: int = 0
## 本次操作的入场快照身份；即使下场装备同一角色，也不可兑现旧效果。
var _loadout: CharacterSkillLoadout
## 借用主动的授权来源；普通主动为空，不修改真实装配。
var _borrow_authority: StringName = &""
## 玩家输入产生的技能遵守调试面板门禁；自动被动只跟随战斗暂停。
var _respect_input_lock: bool
## 一次施放共用的只读状态来源，批量控制不按目标分配新快照。
var _state_source: RepeaterShotContext

## 将 [param battle] 和 [param id] 绑定到调用瞬间的真实场景。
## [param respect_input_lock] 为 false 时供无人操作的周期或持续被动使用。
func _init(battle: MainGameManager, id: StringName, respect_input_lock: bool = true) -> void:
	game = battle
	skill_id = id
	_respect_input_lock = respect_input_lock
	if is_instance_valid(battle):
		board = battle.board
		round_index = battle.curr_game_round
		phase = AdventureSession.get_active_phase(battle.game_para)
		_loadout = AdventureSession.character_skill_loadout_for(battle.game_para)
		rank = _loadout.rank_for(id) if _loadout != null else 0

## 从已学并有效的 [param source] 借用 [param character_id] 的 [param spec]。
## 只能由登记的借用主动授权，拒绝同角色、被动以及其他借用主动。
static func borrowed_for(source: CharacterSkillContext, character_id: StringName, spec: Dictionary) -> CharacterSkillContext:
	if source == null or not source.is_active() or source._borrow_authority != &"" or source._loadout.character_id() == character_id:
		return null
	var authorized: bool = false # 只认实际装备角色的借用技能。
	for own: Dictionary in CharacterSkillRoster.skills_for(source._loadout.character_id()):
		if own.id == source.skill_id and own.effect == CharacterSkillRoster.Effect.POSTMAN_LETTER:
			authorized = true
			break
	if not authorized or CharacterSkillRoster.CHARACTERS.get(character_id, {}).get("hidden", false):
		return null
	for candidate: Dictionary in CharacterSkillRoster.skills_for(character_id):
		if candidate.id != spec.id or candidate.trigger != CharacterSkillRoster.Trigger.ACTIVE or candidate.effect == CharacterSkillRoster.Effect.POSTMAN_LETTER:
			continue
		var borrowed := CharacterSkillContext.new(source.game, candidate.id) # 读取真实场景而非模拟装备。
		borrowed._borrow_authority = source.skill_id
		borrowed.rank = CharacterSkillRoster.effective_rank(candidate, source.rank)
		return borrowed
	return null

## 本人施放时返回入场外观；借用主动只使用被借角色的原版演出。
func outfit_id() -> StringName:
	return _loadout.outfit_id() if _loadout != null and _borrow_authority.is_empty() else &""

## 本次施放的战局和阶段仍存在且允许操作时返回 true。
func is_active() -> bool:
	return is_instance_valid(game) and game.is_inside_tree() and not game.is_queued_for_deletion() \
		and game == Global.main_game and game.get_tree().current_scene == game \
		and game.board == board and board != null and game.curr_game_round == round_index \
		and AdventureCombatAccess.owns_combat(game.game_para) \
		and AdventureSession.get_active_phase(game.game_para) == phase \
		and _loadout != null and AdventureSession.character_skill_loadout_for(game.game_para) == _loadout \
		and rank > 0 and (_borrow_authority == &"" or _loadout.rank_for(_borrow_authority) > 0) \
		and AdventureCombatAccess.is_active(game.game_para) \
		and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME \
		and not game.get_tree().paused and (not _respect_input_lock or not PVZCheat.is_open())

## 为已有需要 RepeaterShotContext 的状态组件建立可验证的本局来源。
## 不伪造植物、出战卡 UID 或攻击倍率；只供战斗状态服务使用。
func state_source() -> RepeaterShotContext:
	if not is_active():
		return null
	if _state_source == null:
		_state_source = RepeaterShotContext.new()
		_state_source.game = game
		_state_source.board = board
		_state_source.round_index = round_index
		_state_source.phase = phase
	return _state_source

## 查询本局所有合法敌对目标。[param bosses] 和 [param structures] 决定包含哪些特殊登记。
## [param require_hurt_box] 为 false 时允许作用于自身动作的效果选中临时无敌的目标。
func hostile_targets(bosses: bool = true, structures: bool = false,
		require_hurt_box: bool = true) -> Array[Character000Base]:
	return CharacterSkillTargetQuery.all_hostiles(self, bosses, structures, require_hurt_box)

## 返回本场正式卡槽的阳光余额入口；无阳光经济的卡槽返回空。
func sun_slots() -> CardSlotBattle:
	if not is_instance_valid(game) or not is_instance_valid(game.card_manager):
		return null
	var slot: CardSlotBattle = game.card_manager.card_slot_battle # 传送带等模式没有标准阳光账户。
	return slot if is_instance_valid(slot) and slot.is_node_ready() and not slot.is_queued_for_deletion() else null
