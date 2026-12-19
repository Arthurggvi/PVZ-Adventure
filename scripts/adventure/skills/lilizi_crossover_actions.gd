## 串台彩蛋的真实战斗接口。只在事件执行时查询，所有战斗结算走现有接口。
extends RefCounted
const Entities = preload("res://scripts/adventure/skills/lilizi_corruption_entities.gd")
const Pose = preload("res://scripts/adventure/skills/lilizi_crossover_pose.gd")
var context: CharacterSkillContext
var rng: RandomNumberGenerator
var _owner: WeakRef
var _blast: CombatExplosionProfile
var _capture: WeakRef
var _capture_body: WeakRef
var _capture_hidden: bool = false
var _capture_active: bool = false

func _init(source: CharacterSkillContext, random: RandomNumberGenerator, owner: Node) -> void:
	context = source
	rng = random
	_owner = weakref(owner)

func cells() -> Array[PlantCell]:
	var result: Array[PlantCell] = []
	for cell: PlantCell in context.board.cells():
		if CharacterSkillTargetQuery.is_live_grid_cell(context.board,cell): result.append(cell)
	return result

func point(cell: PlantCell) -> Vector2:
	return cell.get_spawn_global_position()-Vector2(0,25)

func actor_point(actor: Character000Base) -> Vector2:
	if is_instance_valid(actor.hurt_box_component) and is_instance_valid(actor.hurt_box_component.hurt_box_real):
		return actor.hurt_box_component.hurt_box_real.global_position
	return actor.global_position

func actors() -> Array[Character000Base]:
	var result: Array[Character000Base] = []
	result.assign(CharacterSkillTargetQuery.friendly_plants(context))
	result.append_array(context.hostile_targets(false,false,false))
	result.append_array(CharacterSkillTargetQuery.allied_zombies(context))
	return result

## 原生双阵营爆炸：临时圆形几何、原爆炸动画预算、实际承伤分配。
func bomb(at: Vector2, radius: float, damage: int = 700) -> int:
	if not context.is_active(): return 0
	if _blast == null:
		var template: CombatExplosionProfile = load("res://resources/combat/jackbox_explosion_profile.tres") as CombatExplosionProfile
		_blast = template.duplicate() as CombatExplosionProfile
		var shape := CircleShape2D.new()
		shape.radius = radius
		_blast.shape = shape
		_blast.hit_offset = Vector2.ZERO
		_blast.visuals_offset = Vector2.ZERO
		_blast.visuals_scale = 0.75
		# 命中结算与原作声画完全分开，禁用 PVZ 小丑爆炸贴图和音效。
		_blast.visuals = null
		_blast.sound = &""
		_blast.lane_radius = -1
		_blast.collision_mask = 2 | 4 | 16 | 32 | 512 | 1024 | 2048
	return CombatExplosion.detonate(context.game,at,-1,_owner.get_ref().get_instance_id(),false,damage,_blast,true)

## 同一次药水结算期间监听植物本体的确认致死信号，涵盖护盾与代伤。
func harming(at: Vector2, radius: float, hit: Callable) -> int:
	var affected: int = 0
	var scope: CombatHitScope = CombatHitScope.for_area()
	var roster: Array[Character000Base] = actors()
	var watches: Array[Dictionary] = []
	for actor: Character000Base in roster:
		if actor is Plant000Base and CharacterSkillTargetQuery.is_valid_unit(context,actor,false):
			var hp: HpComponent = actor.hp_component
			var observer: Callable = _plant_death.bind(actor,hit)
			hp.before_death.connect(observer,CONNECT_ONE_SHOT)
			watches.append({"hp":weakref(hp),"observer":observer})
	for actor: Character000Base in roster:
		if not CharacterSkillTargetQuery.is_valid_unit(context,actor): continue
		if actor_point(actor).distance_to(at)>radius: continue
		if actor is Plant000Base:
			actor.be_attacked_bullet(maxi(1800,roundi(actor.hp_component.max_hp*1.8)),BulletRegistry.AttackMode.Penetration,false,false,0,-1,null,scope)
			affected+=1
		elif actor is Zombie000Base:
			actor.hp_component.heal(roundi(actor.hp_component.max_hp*0.60))
			affected+=1
	# 立即撤销幸存者的临时监听，不能把下一次正常死亡误归因于药水。
	for watch: Dictionary in watches:
		var hp: HpComponent=watch.hp.get_ref() as HpComponent
		if is_instance_valid(hp) and hp.before_death.is_connected(watch.observer):
			hp.before_death.disconnect(watch.observer)
	return affected

func _plant_death(_cause: CombatHitScope.DeathCause, actor: Plant000Base, hit: Callable) -> void:
	if is_instance_valid(actor) and hit.is_valid(): hit.call(actor)

func beam(from: Vector2, to: Vector2, width: float, seen: Dictionary) -> int:
	var affected: int = 0
	var axis: Vector2 = to-from
	if axis.length_squared()<1.0: return 0
	for actor: Character000Base in actors():
		if not CharacterSkillTargetQuery.is_valid_unit(context,actor): continue
		var id: int = actor.get_instance_id()
		if seen.has(id): continue
		var at: Vector2 = actor_point(actor)
		var ratio: float = clampf((at-from).dot(axis)/axis.length_squared(),0.0,1.0)
		if at.distance_to(from+axis*ratio)>width: continue
		seen[id]=true
		actor.be_attacked_bullet(220,BulletRegistry.AttackMode.Penetration,false,false)
		affected+=1
	return affected

func eject() -> Dictionary:
	var candidates: Array[Plant000Base] = []
	for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(context):
		if Entities._plant_eligible(plant): candidates.append(plant)
	if candidates.is_empty(): return {}
	var plant: Plant000Base = candidates[rng.randi_range(0,candidates.size()-1)]
	var pose := Pose.new(plant,0.0)
	plant.death_recording_enabled=false
	plant.is_can_death_language=false
	PlantRevivalArchive.clear(plant.plant_cell)
	plant.character_death_disappear()
	return {"pose":pose,"name":pose.label}

func pow_hit() -> int:
	var count: int=0
	for actor: Character000Base in context.hostile_targets(false):
		if not CharacterSkillTargetQuery.is_valid_hostile(context,actor): continue
		var zombie := actor as Zombie000Base
		if zombie==null or zombie.is_native_airborne() or zombie.is_blover_flying_target(): continue
		if is_instance_valid(zombie.move_component):
			zombie.move_component.apply_forced_displacement(Vector2(16,0),0.48,62.0)
		zombie.be_attacked_bullet(450,BulletRegistry.AttackMode.Norm,false,false)
		count+=1
	return count

func choose_capture() -> Zombie000Base:
	var candidates: Array[Zombie000Base] = []
	for actor: Character000Base in context.hostile_targets(false):
		if actor is Zombie000Base and Entities.ZOMBIES.has(int(actor.zombie_type)) and actor.can_receive_control_effects():
			candidates.append(actor)
	return candidates[rng.randi_range(0,candidates.size()-1)] if not candidates.is_empty() else null

## 只暂时隐藏被球捕获的身体，实际阵营/受击和复原由原生接口处理。
func begin_capture(zombie: Zombie000Base) -> bool:
	if not CharacterSkillTargetQuery.is_valid_hostile(context,zombie): return false
	_capture=weakref(zombie)
	_capture_body=weakref(zombie.body)
	_capture_hidden=zombie.body.visible
	if _capture_hidden: zombie.body.hide()
	zombie.set_action_slowdown(_owner.get_ref().get_instance_id(),0.045)
	_capture_active=true
	return true

func finish_capture(success: bool) -> bool:
	if not _capture_active: return false
	_capture_active=false
	var zombie: Zombie000Base = _capture.get_ref() as Zombie000Base
	var body: Node2D = _capture_body.get_ref() as Node2D
	if is_instance_valid(body) and _capture_hidden: body.show()
	if not is_instance_valid(zombie): return false
	zombie.set_action_slowdown(_owner.get_ref().get_instance_id(),1.0)
	if not success or not CharacterSkillTargetQuery.is_valid_hostile(context,zombie,false): return false
	zombie.be_hypno()
	return zombie.is_hypno

## 五芒星移除普通敌人且不虚增击杀/亡语/掉落，Boss与特殊编组不参加清屏。
func erase() -> int:
	var count: int=0
	for actor: Character000Base in context.hostile_targets(false):
		if not context.is_active(): break
		if actor is Zombie000Base and Entities.ZOMBIES.has(int(actor.zombie_type)):
			context.game.zombie_manager.retire_converted_zombie(actor)
			count+=1
	if context.is_active():
		for child: Node in context.game.suns.get_children():
			if child is Sun and not child.collected and not child.is_queued_for_deletion():
				if is_instance_valid(child.spawn_sun_tween): child.spawn_sun_tween.kill()
				child.collected=true
				child.queue_free()
	return count

## 归还被捕获对象的临时表现及行动状态。
func shutdown() -> void:
	finish_capture(false)
