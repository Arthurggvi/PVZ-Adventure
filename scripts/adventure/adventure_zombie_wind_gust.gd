## 三叶草瞬时吹退与持续风场共用目标、屏幕边界和原生位移门禁。
extends RefCounted
class_name AdventureZombieWindGust

## 阵营实时读取角色权威关系，不能根据僵尸物种或名单推断敌友。
const Relations = preload("res://scripts/battle/combat_relations.gd")

const GUST_SECONDS: float = 0.35

static func displacement_cells(flying: bool) -> int:
	return 4 if flying else 2

static func is_wind_elimination(flying: bool, dest_x: float, right_x: float) -> bool:
	return flying and dest_x > right_x

## [param target] 必须是仍在战场中的敌对僵尸；出屏回调也使用此门禁，不要求仍在视野内。
static func is_live_hostile(target: Zombie000Base) -> bool:
	return is_instance_valid(target) and not target.is_death and not target.retiring_from_battle \
			and not target.is_queued_for_deletion() and target.is_inside_tree() \
			and Relations.faction_of(target) == Relations.Side.HOSTILE

## [param manager] 的一维注册表已包含所有阵营，每个真实实例只登记一次。
## 返回快照以防同步吹退、状态回调或退场修改原注册表。
static func _targets(manager: ZombieManager) -> Array[Zombie000Base]:
	var result: Array[Zombie000Base] = [] # 仅保留当前敌对且处于战斗视野内的实例。
	for zombie: Zombie000Base in manager.all_zombies_1d:
		if _eligible(zombie):
			result.append(zombie)
	return result

## [param target] 的实时阵营和视野共同决定风力资格。
static func _eligible(target: Zombie000Base) -> bool:
	if not is_live_hostile(target):
		return false
	var hurt: HurtBoxComponent = target.hurt_box_component # 沿用原生战斗视野资格。
	return not is_instance_valid(hurt) or hurt.is_in_battle_view()

static func blow_all(manager: ZombieManager, extra_cells: int = 0,
		on_target: Callable = Callable(), on_exit: Callable = Callable()) -> void:
	for zombie: Zombie000Base in _targets(manager):
		if not _eligible(zombie):
			continue # 前一目标的同步结算可能改变后续目标的阵营或生命周期。
		var flying: bool = zombie.is_blover_flying_target()
		blow_target(zombie, displacement_cells(flying) + extra_cells, flying, on_target, on_exit)

static func _cell_width(target: Character000Base) -> float:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or game.board == null:
		return 0.0
	return game.board.cell_width_at(target.global_position, target.lane)

static func _visible_right(target: Character000Base) -> float:
	var viewport: Viewport = target.get_viewport()
	var edge: Vector2 = Vector2(viewport.get_visible_rect().size.x, 0.0)
	return (viewport.get_canvas_transform().affine_inverse() * edge).x

## 原生飞行接管余程时只领取实际出屏回调，不再创建第二条强制轨迹。
static func blow_target(target: Zombie000Base, cells: int, flying: bool,
		on_target: Callable = Callable(), on_exit: Callable = Callable()) -> void:
	if not _eligible(target):
		return
	var width: float = _cell_width(target)
	if width <= 0.0 or cells <= 0 or not is_instance_valid(target.move_component):
		return
	if on_target.is_valid():
		on_target.call(target)
	if not _eligible(target):
		return
	var visible_right: float = _visible_right(target)
	var was_inside: bool = target.global_position.x <= visible_right
	var notify_exit := func() -> void:
		if is_live_hostile(target) and was_inside \
				and target.global_position.x > visible_right and on_exit.is_valid():
			on_exit.call(target)
	if target.handle_blover_wind(cells, flying, notify_exit):
		return
	var resolve_exit := func() -> void:
		notify_exit.call()
		if is_live_hostile(target) and is_wind_elimination(flying, target.global_position.x, visible_right):
			target.retire_from_battle()
	target.move_component.apply_forced_displacement(Vector2(width * float(cells), 0.0),
		GUST_SECONDS, 0.0, resolve_exit, MoveComponent.PushMode.LINEAR, Callable(),
		MoveComponent.MotionSource.AIR_EXIT if flying else MoveComponent.MotionSource.CONTROL)

## 持续风力只是与自主行进相反的位移，不创建每帧阻塞行走的击退轨迹。
static func pressure_all(manager: ZombieManager, distance: float) -> void:
	for target: Zombie000Base in _targets(manager):
		if not _eligible(target) or not target.accepts_blover_pressure() or not is_instance_valid(target.move_component):
			continue
		var flying: bool = target.is_blover_flying_target()
		var right: float = _visible_right(target)
		if target.move_component.apply_continuous_push(distance, flying) and is_live_hostile(target) \
				and is_wind_elimination(flying, target.global_position.x, right):
			target.retire_from_battle()
