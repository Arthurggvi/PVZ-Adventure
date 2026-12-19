## 原生炸弹的已离手快照：范围、原生伤害、特殊结算器与真正的爆炸美术一同转移。
extends PhaseCombatTask
class_name PhaseBlastTask

var game: MainGameManager
var lane: int
var radius: int
var statuses: int
var damage: int
var boss_cap: int
var ash: bool
## 离手后原植物可能已释放，保留直接引爆来源。独立转职执行器跳过该字段。
var direct_card := 0
var fire_based: bool = true
var context: PlantAttackContext
var shape: Shape2D
var pose: Transform2D
var mask: int
var origin: Vector2
var sound: StringName
var visual: BombEffectBase
var _visual_transferred: bool = false
## 特殊爆炸由既有战场执行器承接，不能绑定母株方法。
var resolver: Callable
var retained: RefCounted
var executor: Node
## 辣椒整行原生事件；毁灭菇保留独立梯子清理。
var whole_lane: bool = false
var lane_visual: bool = false
var origin_column: int = 0
## 辣椒脱离母株后用于原生整行火焰的色阶。
var flame_promotion_rank: int = 0
var shake: bool = false
var exclude_ladders: bool = false
var doom_cell: PlantCell

## [param bomb] 仍处于真实场景树中；所有伤害从原组件读取，不复制基础数值。
static func capture(bomb: BombComponentBase, effect: BombEffectBase = null) -> PhaseBlastTask:
	var task := PhaseBlastTask.new()
	task.game = Global.main_game
	task.lane = bomb.owner.lane
	task.radius = bomb.bomb_lane
	task.statuses = bomb.can_attack_zombie_status
	task.damage = bomb.resolved_damage()
	task.boss_cap = bomb.boss_blast_damage_cap()
	task.ash = bomb.is_cherry_bomb
	task.direct_card = int(bomb.owner.plant_type) if task.ash else 0
	task.context = (bomb.owner as Plant000Base).capture_attack_context()
	task.origin = bomb.global_position
	task.sound = bomb.bomb_sfx
	task.visual = effect
	if is_instance_valid(bomb.area_2d_bomb):
		task.mask = bomb.area_2d_bomb.collision_mask
		task.origin = bomb.area_2d_bomb.global_position
		var collider := bomb.area_2d_bomb.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
		if collider != null and collider.shape != null:
			task.shape = collider.shape
			task.pose = collider.global_transform
	return task

## 爆炸动画仍使用原实例、原表现额度及原锚点；只转移所有权，不提前启动。
func detach_visual() -> void:
	if is_instance_valid(visual) and is_instance_valid(game.bombs):
		if visual.get_parent() != game.bombs:
			visual.reparent(game.bombs)
		_visual_transferred = true
		visual.hide()

func execute() -> void:
	if not is_instance_valid(game) or not game.zombie_manager.is_lane_open(lane):
		discard()
		return
	SoundManager.play_character_SFX(sound, game.bombs, origin, 3)
	if shake:
		EventBus.push_event(MainGameCamera.SHAKE_EVENT, [Vector2(4.0, 7.0), 0.22])
	if is_instance_valid(visual):
		visual.activate_bomb_effect()
		if is_instance_valid(game.battle_phase_policy):
			game.battle_phase_policy.register_execution_participant(visual)
	if exclude_ladders and is_instance_valid(doom_cell):
		preload("res://scripts/character/plant/doom_shroom_classic_rules.gd").clear_ladders(doom_cell)
	if resolver.is_valid():
		resolver.call()
		return
	if whole_lane:
		if lane_visual:
			for cell: PlantCell in game.board.row_cells(lane):
				JalapenoFireVisual.spawn_cell(cell, origin_column, false, flame_promotion_rank)
		EventBus.push_event("jalapeno_bomb_lane_zombie", [lane, damage, boss_cap])
		EventBus.push_event("jalapeno_bomb_item_lane", [lane])
		return
	var areas: Array[Area2D] = CombatExplosion.query_shape(game.get_world_2d().direct_space_state, shape, pose, mask, true)
	if exclude_ladders:
		var enemies: Array[Area2D] = []
		for area: Area2D in areas:
			if not area.owner is Ladder:
				enemies.append(area)
		areas = enemies
	CombatExplosion.resolve_plant_blast(areas, lane, radius, statuses, damage, ash, context, boss_cap, true, Callable(), fire_based, null, Vector2.ZERO, null, direct_card)

func discard() -> void:
	if _visual_transferred and is_instance_valid(visual):
		visual.queue_free()
	if is_instance_valid(executor):
		executor.queue_free()
