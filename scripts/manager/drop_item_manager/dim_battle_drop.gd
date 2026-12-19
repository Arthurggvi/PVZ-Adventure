## 本战场材料入口。每个阶段拥有独立额度；已生成掉落持有其原阶段的预留身份。
extends Node
class_name DIM_BattleDrop

const Allowance = preload("res://scripts/battle/drops/battle_material_allowance.gd")

## 每个阶段最多成功拾取的随机材料堆数，不包含旗帜配方及结算奖励。
@export var max_collected := 20
@onready var coin_bank_label: CoinBankLabel = %CoinBankLabel
@export var all_drop_parent: Node2D

## 本战场最多持有普通、噩梦、终末三个账本。阶段对象是唯一身份，重复查询或重新激活不重置。
var _allowances: Dictionary[StagePhaseDefinition, Allowance] = {}

func _allowance_for(phase: StagePhaseDefinition) -> Allowance:
	if phase == null:
		return null
	if not _allowances.has(phase):
		_allowances[phase] = Allowance.new(max_collected)
	return _allowances[phase]

## [param origin] 为本掉落层的世界坐标。由实际所属战场直接调用，不接受全局广播。
func create_material_drop(origin: Vector2) -> void:
	var battle: MainGameManager = Global.main_game
	if not is_instance_valid(battle) or not battle.is_ancestor_of(self) \
			or not battle.preview_return_scene.is_empty() or not battle.allows_profile_battle_rewards() \
			or not AdventureSession.owns_battle(battle.game_para) or AdventureSession.is_stage_preview \
			or not is_instance_valid(all_drop_parent) or not is_instance_valid(coin_bank_label):
		return
	var phase: StagePhaseDefinition = AdventureSession.active_phase
	var allowance: Allowance = _allowance_for(phase)
	if allowance == null:
		return
	var ticket: int = allowance.reserve()
	if ticket == 0:
		return
	var effects: PlayerEffects = AdventureSession.player_effects_for(battle.game_para)
	var pickup: MaterialPickup = BattleDropService.drop_material(phase, all_drop_parent, coin_bank_label.marker_2d_coin_target, origin, effects)
	if pickup == null:
		allowance.release(ticket)
		return
	# 成功入账与离树互斥消费同一票据，不读取届时的 active_phase。
	pickup.collected.connect(_on_pickup_collected.bind(allowance, ticket), CONNECT_ONE_SHOT)
	pickup.tree_exiting.connect(allowance.release.bind(ticket), CONNECT_ONE_SHOT)

func _on_pickup_collected(_pickup: BattlePickup, allowance: Allowance, ticket: int) -> void:
	allowance.commit(ticket)

## 只读观测入口，供界面或回归核对当前阶段的已消费与在途名额。
func collected_count() -> int:
	var allowance: Allowance = _allowance_for(AdventureSession.active_phase)
	return allowance.collected_count() if allowance != null else 0

func reserved_count() -> int:
	var allowance: Allowance = _allowance_for(AdventureSession.active_phase)
	return allowance.reserved_count() if allowance != null else 0
