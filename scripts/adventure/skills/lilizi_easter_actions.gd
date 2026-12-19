## 彩蛋实际战斗行为。所有对象变更复用原生战场接口，不接触档案或共享资源。
extends RefCounted
const Entities = preload("res://scripts/adventure/skills/lilizi_corruption_entities.gd")
const Slide = preload("res://scripts/character/zombie_boss/ming_lantern/ming_lantern_plant_slide.gd")
const Pose = preload("res://scripts/adventure/skills/lilizi_crossover_pose.gd")
var _feedback: Callable # 只记录实际提交，不影响战斗判断。
var _pose_count: int = 0
var context: CharacterSkillContext
var rng: RandomNumberGenerator

func _init(source: CharacterSkillContext, random: RandomNumberGenerator, feedback: Callable = Callable()) -> void:
	context = source
	rng = random
	_feedback = feedback

func _record(kind: StringName, data: Dictionary) -> void:
	if _feedback.is_valid(): _feedback.call(kind,data)

## 删除之前仅为可见的前8株/只保留原生部件快照。
func _record_delete(actor: Character000Base) -> void:
	var data: Dictionary = {"p":actor.global_position}
	if _pose_count < 8 and is_instance_valid(actor.body):
		data.pose=Pose.new(actor,0.0)
		_pose_count+=1
	_record(&"delete",data)

## 只在合法地块中搬迁原株；每次最多六株，保留真实生命、卡来源与冷却。
func migrate(limit: int = 6) -> int:
	var plants: Array[Plant000Base] = CharacterSkillTargetQuery.friendly_plants(context)
	var count: int = 0
	while not plants.is_empty() and count < limit and context.is_active():
		var plant: Plant000Base = plants.pop_at(rng.randi_range(0, plants.size() - 1))
		if not is_instance_valid(plant) or not is_instance_valid(plant.plant_cell): continue
		var cell: PlantCell = plant.plant_cell
		var directions: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
		while not directions.is_empty():
			var direction: Vector2i = directions.pop_at(rng.randi_range(0, directions.size() - 1))
			var target: PlantCell = context.board.cell_at(cell.row_col + direction)
			if not is_instance_valid(target): continue
			var occupants: Array[PlantCell]=[cell]
			var positions: Dictionary=Slide.capture(occupants)
			if cell.relocate_plant(plant,target):
				Slide.play(positions,1)
				for moved: Variant in positions:
					if is_instance_valid(moved) and positions[moved].distance_to(moved.global_position)>0.1:
						_record(&"move",{"p":positions[moved],"to":moved.global_position})
				count += 1
				break
	return count

func retreat() -> int:
	var count: int = 0
	for actor: Character000Base in context.hostile_targets(false):
		if actor is Zombie000Base and Entities.ZOMBIES.has(int(actor.zombie_type)):
			var origin: Vector2=actor.global_position
			actor.apply_projectile_knockback(95.0)
			_record(&"retreat",{"p":origin,"to":actor.global_position if actor.global_position.distance_to(origin)>0.1 else origin+Vector2(95,0)})
			count += 1
	return count

## 控制台调用白名单中的真实战斗操作；不使用表达式求值或外部命令。
func console_command(kind: int) -> String:
	if not context.is_active(): return "cancelled"
	var slots: CardSlotBattle = context.sun_slots()
	match kind:
		0:
			var value: int = rng.randi_range(1, 8) * 25
			if slots != null: slots.sun_value += value
			return "sun += %d;" % value
		1:
			var value: int = mini(slots.sun_value, rng.randi_range(1, 5) * 25) if slots != null else 0
			if slots != null: slots.sun_value -= value
			return "sun -= %d;" % value
		2: return "plants.shuffle() -> %d;" % migrate(3)
		3: return "zombies.backspace() -> %d;" % retreat()
		4:
			var count: int = 0
			for child: BulletLinear000Base in ProjectileRuntime.select_native(context.game.bullets, BulletLinear000Base):
				if child.flight_binding == null and not child.umbrella_reflected and not child.is_queued_for_deletion():
					child.direction = -child.direction
					count += 1
			return "projectiles.reverse() -> %d;" % count
		_:
			var cells: Array[PlantCell] = context.board.cells()
			if not cells.is_empty():
				var cell: PlantCell = cells[rng.randi_range(0, cells.size() - 1)]
				BattleSunDrop.spawn(context.game, cell.get_spawn_global_position(), 100)
			return "spawn_sun(100);"

## [param delete_plants] 决定删除阵营。预选真实实例，故障演出后复核，不生成虚假亡语。
func select_delete(delete_plants: bool) -> Array[WeakRef]:
	var selected: Array[WeakRef] = []
	if delete_plants:
		for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(context):
			if Entities._plant_eligible(plant) and rng.randf() < 0.82:
				selected.append(weakref(plant))
	else:
		for actor: Character000Base in context.hostile_targets(false):
			if actor is Zombie000Base and Entities.ZOMBIES.has(int(actor.zombie_type)) and rng.randf() < 0.82:
				selected.append(weakref(actor))
	return selected

func delete_selected(selected: Array[WeakRef], extra: bool) -> int:
	var count: int = 0
	for reference: WeakRef in selected:
		if not context.is_active(): break
		var actor: Character000Base = reference.get_ref() as Character000Base
		if not CharacterSkillTargetQuery.is_valid_unit(context, actor, false): continue
		if actor is Plant000Base and Entities._plant_eligible(actor):
			_record_delete(actor)
			actor.death_recording_enabled = false
			actor.is_can_death_language = false
			PlantRevivalArchive.clear(actor.plant_cell)
			actor.character_death_disappear()
			count += 1
		elif actor is Zombie000Base and not actor.is_hypno and Entities.ZOMBIES.has(int(actor.zombie_type)):
			_record_delete(actor)
			context.game.zombie_manager.retire_converted_zombie(actor)
			count += 1
	if extra and context.is_active():
		for child: Node in context.game.suns.get_children():
			if child is Sun and not child.collected and not child.is_queued_for_deletion():
				if is_instance_valid(child.spawn_sun_tween): child.spawn_sun_tween.kill()
				_record(&"delete",{"p":child.global_position})
				child.collected = true
				child.queue_free()
		var manager: GIM_LawnMover = context.game.game_item_manager.gim_lawn_mover
		for mower: LawnMover in manager.all_lawn_movers:
			if is_instance_valid(mower) and not mower.is_queued_for_deletion() and not mower.is_moving:
				_record(&"delete",{"p":mower.global_position})
				mower.queue_free()
	return count
