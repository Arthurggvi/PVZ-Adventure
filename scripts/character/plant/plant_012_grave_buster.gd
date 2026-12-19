extends Plant000Base
class_name Plant012GraveBuster

const Visual = preload("res://scripts/adventure/research/grave_buster_visual.gd")
const Targets = preload("res://scripts/adventure/research/grave_buster_targets.gd")
const Rewards = preload("res://scripts/adventure/research/grave_buster_rewards.gd")
## 冻结转职决定的常驻服饰，着装后再装配吞噬动画。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_grave_buster_promotion_art.gd")
const BUST_SECONDS: float = 4.5
const CHOMP_VISUAL_AT: float = 0.5
enum EatState { WAITING, EATING, COMPLETE, CANCELLED }

@onready var gpu_particles_2d_grave_buster: GPUParticles2DGraveBuster = %GPUParticles2DGraveBuster
var _eat_state: EatState = EatState.WAITING
var _target: Node
var _elapsed: float = 0.0
var _visual_started: bool = false
var _rules: Dictionary = {}
var _prepared: bool = false
var _eating_visual: Node2D
var _visual_kind: StringName = &"grave"

## 冻结实际出战卡的机制，不查询库存实时变化。
func configure_promotion(event: Dictionary) -> void:
	_rules[str(event.kind)] = event.duplicate(true)

## 在吞噬表现锁定头部尺寸前装配配饰。
func _ready() -> void:
	set_physics_process(false)
	if plant_spawn_profile != null:
		var rank: int = plant_spawn_profile.promotion_tier() # 各档外观与所选转职分支无关。
		if rank > 0:
			PromotionArt.apply_to_body($Body/BodyCorrect, rank)
	super()

## 两次放置预检必须保留同一目标；不得因中间变化偷偷选择另一株。
func prepare_placement_action(_origin: PlantCell.PlacementOrigin = PlantCell.PlacementOrigin.Player) -> bool:
	var selected: Node = Targets.select(plant_cell, _rules)
	if _prepared:
		return is_instance_valid(selected) and selected == _target
	_prepared = true
	_target = selected
	return is_instance_valid(_target)

func ready_norm() -> void:
	super()
	if not _prepared:
		_target = Targets.select(plant_cell, _rules)
	if is_instance_valid(_target) and Targets.claim(_target, self, BUST_SECONDS):
		_eat_state = EatState.EATING
		if _target is TombStone:
			plant_cell.signal_cell_delete_tombstone.connect(_on_grave_removed)
		if _rules.has("grave_rest"):
			hp_component.set_immunity_source(get_instance_id(), true)
			set_action_speedup(get_instance_id(), 1.5)
		_visual_kind = &"grave" if _target is TombStone else &"plant" if _target is Plant000Base else &"zombie"
		_eating_visual = Visual.attach(self, _target as Node2D, _visual_kind, not _rules.is_empty())
		SoundManager.play_character_SFX(&"GraveBusterChomp")
		set_physics_process(true)
		return
	_cancel_missing_target.call_deferred()

func can_relocate() -> bool:
	return false

## 吞噬时钟与动作速度一致；目标失效立刻中止，避免重复奖励。
func _physics_process(delta: float) -> void:
	if _eat_state != EatState.EATING or is_death or is_queued_for_deletion():
		return
	if not _has_target():
		_cancel_missing_target()
		return
	_elapsed += delta * maxf(0.0, speed_factor_product())
	if not _visual_started and _elapsed >= CHOMP_VISUAL_AT:
		_visual_started = true
		if _target is TombStone:
			_target.set_grave_buster_visual(self)
		if _target is TombStone:
			gpu_particles_2d_grave_buster.emitting = true
			gpu_particles_2d_grave_buster.show()
	if is_instance_valid(_eating_visual):
		_eating_visual.update_eating(_target as Node2D, _elapsed / BUST_SECONDS)
	if _elapsed + 0.00001 >= BUST_SECONDS:
		_complete_eating()

func _has_target() -> bool:
	return is_instance_valid(plant_cell) and is_instance_valid(_target) and Targets.owns(_target, self)

func _on_grave_removed(_cell: PlantCell, removed: TombStone) -> void:
	if _eat_state == EatState.EATING and removed == _target:
		_cancel_missing_target()

func _cancel_missing_target() -> void:
	if is_death or is_queued_for_deletion() or _eat_state == EatState.COMPLETE:
		return
	death_recording_enabled = false
	is_can_death_language = false
	character_death()

## 真正完成吞噬后才结算全部分支，并先关闭本体状态以防止同步死亡回调重入。
func _complete_eating() -> void:
	if _eat_state != EatState.EATING or is_death or not _has_target():
		return
	_eat_state = EatState.COMPLETE
	set_physics_process(false)
	var cell: PlantCell = plant_cell
	var origin: Vector2 = global_position
	var target: Node = _target
	var is_grave: bool = target is TombStone
	var is_zombie: bool = target is Zombie000Base
	var refund: int = Targets.refund(target) if target is Plant000Base else 0
	var impact: Vector2 = _eating_visual.mouth_world() if is_instance_valid(_eating_visual) else origin
	death_recording_enabled = false
	if is_grave:
		if not target.consume_by_grave_buster(self):
			_eat_state = EatState.CANCELLED
			_cancel_missing_target()
			return
	else:
		Targets.release(target, self)
		if target is Plant000Base:
			target.death_recording_enabled = false
			target.is_can_death_language = false
			target.character_death()
		elif is_zombie:
			target.retire_from_battle()
	if not is_grave and is_instance_valid(target) and not target.is_queued_for_deletion() and not target.is_death:
		_eat_state = EatState.CANCELLED
		_cancel_missing_target()
		return
	_target = null
	# 在退场前转移石屑并撤销本株独立免疫来源。
	gpu_particles_2d_grave_buster.emitting = false
	gpu_particles_2d_grave_buster.reparent(cell)
	gpu_particles_2d_grave_buster.free_self_after_two_sec()
	hp_component.set_immunity_source(get_instance_id(), false)
	var game: MainGameManager = Global.main_game
	if Rewards._active(game, cell):
		if not _rules.is_empty():
			Visual.emit(cell, impact, _visual_kind)
		if is_grave:
			game.drop_item_manager.dim_coin.spawn_coin(SceneRegistry.COIN_SILVER, impact, origin - impact + Vector2(0, 35))
		Rewards.sun(game, impact, refund + (125 if _rules.has("grave_solar") else 0), origin)
		if _rules.has("grave_rich"):
			Rewards.rich(game, impact, origin)
		if is_zombie and _rules.has("grave_cleanup") and placement_use_context != null:
			Rewards.cleanup_penalty(game, placement_use_context.source_card())
		if _rules.has("grave_dead"):
			Rewards.dead(game, cell)
		if _rules.has("grave_living"):
			var stars: int = int(plant_spawn_profile.snapshot().get("stars", 0)) if plant_spawn_profile != null else 0
			Rewards.living(game, cell, stars, get_instance_id())
	character_death()

## 无敌不拦截主动铲除；蹦极是战斗攻击，不能偷走安息中的植株。
func be_bungi() -> Node2D:
	if _eat_state == EatState.EATING and _rules.has("grave_rest"):
		return null
	return super()

## Combat-only forced instant kill must respect Rest; shovel still bypasses it.
func be_attack_to_death(trigger_be_attack_SFX := true):
	if _eat_state == EatState.EATING and _rules.has("grave_rest"):
		return
	super(trigger_be_attack_SFX)

func character_death() -> void:
	if is_death:
		return
	death_recording_enabled = false
	if _eat_state != EatState.COMPLETE:
		_release_target()
	super()

func _exit_tree() -> void:
	if _eat_state == EatState.EATING:
		_release_target()

func _release_target() -> void:
	_eat_state = EatState.CANCELLED
	set_physics_process(false)
	if is_instance_valid(_target):
		Targets.release(_target, self)
	_target = null
	if is_instance_valid(hp_component):
		hp_component.set_immunity_source(get_instance_id(), false)
	if is_instance_valid(gpu_particles_2d_grave_buster):
		gpu_particles_2d_grave_buster.emitting = false
