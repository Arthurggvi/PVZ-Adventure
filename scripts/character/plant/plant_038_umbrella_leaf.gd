## 原版叶子保护伞：逻辑邻格、单株优先级与撑伞状态机。
extends Plant000Base
class_name Plant038UmbrellaLeaf

## 叶子保护伞的转职叶色沿用七片原生动画分件。
const UmbrellaLeafArt = preload("res://scripts/adventure/plant_art/adventure_umbrella_leaf_promotion_art.gd")

enum GuardState { IDLE, TRIGGERED, REFLECTING }

## 原版五个百分之一秒逻辑步；撑开后直到动画结束均可反弹。
const REFLECT_DELAY: float = 0.05
const ORDER_KEY: StringName = &"umbrella_placement_sequence"
@export var is_activate_umbrella: bool = false
var guard_state: GuardState = GuardState.IDLE
var _placement_order: int = 0
var _trigger_remaining: float = 0.0
var _resting_z: int = 0
## 出战配置只保存本株已冻结的合法词条。
var promotion_rules: Dictionary[String, Dictionary] = {}
const Aura = preload("res://scripts/adventure/research/umbrella_attack_aura.gd")
const PromotionVisual = preload("res://scripts/adventure/research/umbrella_promotion_visual.gd")

func configure_promotion(event: Dictionary) -> void:
	promotion_rules[String(event.kind)] = event.duplicate(true)

func has_rule(kind: String) -> bool:
	return promotion_rules.has(kind)

func protection_radius() -> int:
	return int(promotion_rules.get("umbrella_canopy", {}).get("radius", 1))

## 所有防护查询使用同一逻辑地块，而非屏幕固定碰撞矩形。
func covers_cell(cell: PlantCell, radius: int = -1) -> bool:
	if not active_guard(self) or not is_instance_valid(cell) or cell.board != plant_cell.board:
		return false
	var reach: int = protection_radius() if radius < 0 else radius
	return cell in plant_cell.board.neighbors(plant_cell, reach)

static func active_guard(guard: Plant038UmbrellaLeaf) -> bool:
	return is_instance_valid(guard) and guard.is_inside_tree() and not guard.is_death \
		and not guard.is_queued_for_deletion() and not guard.is_being_relocated \
		and not guard.is_activity_blocked() \
		and is_instance_valid(guard.plant_cell) and guard.plant_cell.board != null \
		and guard.character_init_type == E_CharacterInitType.IsNorm

## 技能消耗固定扣除自身最大生命百分比，不由其他护卫代偿。
func pay_health(fraction: float) -> void:
	if not is_death and fraction > 0.0:
		hp_component.apply_body_loss(maxi(1, roundi(hp_component.max_hp * fraction)))
		hp_component.signal_hp_loss.emit(hp_component.curr_hp, false)


## 出战时按本株冻结转数给原生伞叶设置色阶。
func _ready() -> void:
	if plant_spawn_profile != null:
		UmbrellaLeafArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()


## 棋盘独占种植次序；同一株保护伞搬运时保留原顺序。
func ready_norm() -> void:
	super()
	if is_instance_valid(plant_cell) and plant_cell.board != null:
		var board: BoardRuntime = plant_cell.board
		_placement_order = int(board.get_meta(ORDER_KEY, 0)) + 1
		board.set_meta(ORDER_KEY, _placement_order)
	if not promotion_rules.is_empty():
		add_to_group(&"promoted_umbrella")
		if has_rule("umbrella_reflect"):
			add_to_group(&"umbrella_reflectors")
			if is_instance_valid(Global.main_game) and is_instance_valid(Global.main_game.detect_component_global):
				Global.main_game.detect_component_global.enable_component(ComponentNormBase.E_IsEnableFactor.Global)
		if has_rule("umbrella_no_entry"):
			add_to_group(&"umbrella_air_guards")
		if has_rule("umbrella_flower_guard"):
			var aura := Aura.new()
			aura.configure(self)
			add_child(aura)
	set_physics_process(false)

## [param cell] 为实际受袭地块；选择中心及八邻格最先种植的有效保护伞。
static func covering(cell: PlantCell) -> Plant038UmbrellaLeaf:
	if not is_instance_valid(cell) or cell.is_queued_for_deletion():
		return null
	var chosen: Plant038UmbrellaLeaf
	for candidate: PlantCell in cell.get_plant_cell_surrounding():
		var reference: Variant = candidate.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm)
		if not is_instance_valid(reference) or not reference is Plant038UmbrellaLeaf:
			continue
		var guard: Plant038UmbrellaLeaf = reference
		if not active_guard(guard) or guard.plant_cell != candidate:
			continue
		if chosen == null or guard._placement_order < chosen._placement_order:
			chosen = guard
	if cell.get_tree().has_group(&"promoted_umbrella"):
		for entry: Node in cell.get_tree().get_nodes_in_group(&"promoted_umbrella"):
			var guard := entry as Plant038UmbrellaLeaf
			if not active_guard(guard) or guard.protection_radius() == 1 or not guard.covers_cell(cell):
				continue
			if chosen == null or guard._placement_order < chosen._placement_order:
				chosen = guard
	return chosen

## 专属范围技能只从拥有对应转职的存活植株选取一个实际来源。
static func covering_rule(cell: PlantCell, kind: String, radius: int = -1) -> Plant038UmbrellaLeaf:
	if not is_instance_valid(cell) or not cell.is_inside_tree() or not cell.get_tree().has_group(&"promoted_umbrella"):
		return null
	var selected: Plant038UmbrellaLeaf
	for entry: Node in cell.get_tree().get_nodes_in_group(&"promoted_umbrella"):
		var guard := entry as Plant038UmbrellaLeaf
		if not active_guard(guard) or not guard.has_rule(kind) or not guard.covers_cell(cell, radius):
			continue
		if selected == null or guard._placement_order < selected._placement_order:
			selected = guard
	return selected

## 按真实占格拦截爆炸，所有层和双格植物均复用同一入口。
static func absorb_blast(victim: Plant000Base, scope: CombatHitScope) -> bool:
	if not is_instance_valid(victim) or scope == null or scope.plant_impact != CombatHitScope.PlantImpact.EXPLOSION:
		return false
	for cell: PlantCell in victim.battle_placement_cells:
		var guard := covering_rule(cell, "umbrella_commander", 1)
		if guard != null:
			guard.trigger_guard()
			PromotionVisual.emit_at(guard,guard.global_position+Vector2(0,-45),&"blast")
			return true
	return false

## 多颗篮球或多个蹦极共享一次撑伞过程，不消耗植物生命。
func trigger_guard() -> void:
	if guard_state != GuardState.IDLE or is_death or is_queued_for_deletion():
		return
	guard_state = GuardState.TRIGGERED
	is_activate_umbrella = true
	_trigger_remaining = REFLECT_DELAY
	_resting_z = z_index
	var playback: AnimationNodeStateMachinePlayback = $AnimationTree.get("parameters/StateMachine/playback")
	playback.start(&"Umbrellaleaf_block")
	set_physics_process(true)

## 仅在触发阶段计时；展示实例和待机状态不参与战斗逻辑。
func _physics_process(delta: float) -> void:
	if guard_state != GuardState.TRIGGERED or is_death or is_queued_for_deletion():
		set_physics_process(false)
		return
	_trigger_remaining -= delta
	if _trigger_remaining <= 0.000001:
		guard_state = GuardState.REFLECTING
		z_index = 101
		set_physics_process(false)

## 原生撑伞动画最后一帧复位；下一次威胁可立即重新触发。
func activate_umbrella_once() -> void:
	guard_state = GuardState.IDLE
	is_activate_umbrella = false
	z_index = _resting_z
	set_physics_process(false)
