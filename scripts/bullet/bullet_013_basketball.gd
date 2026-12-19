## 原生篮球：先触发撑伞，反弹状态生效后才取消伤害。
extends Bullet000ParabolaBase

## 仅持有当前命中对象；等待期间重新核对保护资格。
var _pending_target: WeakRef
var _pending_cell: WeakRef
const Umbrella = preload("res://scripts/adventure/research/umbrella_reflection.gd")

func attack_once(enemy: Character000Base) -> void:
	if is_bounce or is_queued_for_deletion() or _pending_target != null:
		return
	if not is_attack_active():
		queue_free()
		return
	var plant := enemy as Plant000Base
	if not is_instance_valid(plant) or bullet_camp != CharacterRegistry.CharacterType.Zombie:
		super(enemy)
		return
	if _try_guard(plant):
		return
	super(enemy)

## [param plant] 当前真实受击植物；只有篮球使用此入口。
func _try_guard(plant: Plant000Base) -> bool:
	var guard := Plant038UmbrellaLeaf.covering(plant.plant_cell)
	if guard == null:
		return false
	if guard.guard_state == Plant038UmbrellaLeaf.GuardState.REFLECTING:
		_pending_target = null
		_pending_cell = null
		SoundManager.play_bullet_attack_SFX(SoundManagerClass.TypeBulletSFX.Pea, self, global_position)
		if guard.has_rule("umbrella_reflect") and start_world_position.x > guard.global_position.x:
			var point: Vector2 = global_position
			if Umbrella.reflect(self,guard,point):
				target_enemy = null
				return true
		be_umbrella_bounce()
	else:
		guard.trigger_guard()
		_pending_target = weakref(plant)
		_pending_cell = weakref(plant.plant_cell)
	return true

## 原版触发阶段不结算伤害；每物理步复核，撑开后才弹走。
func _physics_process(delta: float) -> void:
	if umbrella_reflected:
		if not is_attack_active():
			queue_free()
			return
		var previous: Vector2 = global_position
		var destination: Vector2 = previous + Vector2.RIGHT*speed*delta
		if stop_at_projectile_source(global_position,destination):
			return
		global_position=destination
		update_shadow_global_pos()
		if global_position.distance_to(start_world_position)>max_distance or finish_at_viewport_edge(previous,global_position):
			queue_free()
		return
	if _pending_target == null:
		super(delta)
		return
	if not is_attack_active():
		queue_free()
		return
	var cell := _pending_cell.get_ref() as PlantCell
	var plant := _pending_target.get_ref() as Plant000Base
	if not is_instance_valid(cell) or cell.is_queued_for_deletion():
		_pending_target = null
		_pending_cell = null
		super.attack_once(null)
		return
	# 目标在等待期被铲除或移动时，重新读取原落点实际占用。
	if not _can_attack_character(plant) or plant.plant_cell != cell:
		plant = cell.get_bungi_target()
	if not _can_attack_character(plant):
		_pending_target = null
		_pending_cell = null
		super.attack_once(null)
		return
	if _try_guard(plant):
		return
	# 原保护伞触发期间被移除：本次命中恢复普通伤害。
	_pending_target = null
	_pending_cell = null
	super.attack_once(plant)

## 被弹开的篮球只剩视觉轨迹，不再触发地形或自定义屏障的命中事件。
func stop_at_projectile_source(start: Vector2, finish: Vector2) -> bool:
	if is_bounce:
		return false
	return super(start, finish)
