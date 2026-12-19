## 战场拥有的主动攻击查询。仅复用候选身份；每次查询重验实时受击、阵营和几何。
extends RefCounted

const FactionRules = preload("res://scripts/battle/combat_relations.gd")

enum Scope { PHYSICAL, LANE_FORWARD, NEIGHBOR_FORWARD, FIELD, LANE_BOTH }
var _frame: int = -1
var _round: int = -1
var _field: Array[Character000Base] = []
var _rows: Array[Array] = []
## 不归僵尸管理器或设施组管理的真实可受击实体（例如拦截型导弹）。
## 只保存身份弱引用，由实际实体的入树、退场和换行协议维护；不扫描普通弹体层。
var _external_targets: Dictionary[int, WeakRef] = {}

## [param target] 为已经入树的额外敌方受击实体；登记不改变阵营、自然波次或死亡奖励。
func register_external_target(target: Character000Base) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion() or target.is_death:
		return
	var identity: int = target.get_instance_id() # 同一个实际实体只登记一次。
	if _external_targets.has(identity):
		return
	_external_targets[identity] = weakref(target)
	invalidate()

## [param identity] 为真实离场实体的身份；死亡时先撤销，脱树时幂等回收。
func unregister_external_target(identity: int) -> void:
	if _external_targets.erase(identity):
		invalidate()

## Registration/lane transitions can occur within the same physics frame.
func invalidate() -> void:
	_frame = -1

## 同一物理步只构建一次逻辑行索引；不是每株植物独立扫场。
func _refresh(game: MainGameManager) -> void:
	var frame: int = Engine.get_physics_frames()
	if _frame == frame and _round == game.curr_game_round:
		return
	_frame = frame
	_round = game.curr_game_round
	# Keep prior read-only snapshots intact for a synchronous in-flight query.
	_field = []
	_rows = []
	var manager: ZombieManager = game.zombie_manager
	for row: int in manager.all_zombie_rows.size():
		_rows.append([])
	for zombie: Variant in manager.all_zombies_1d:
		if is_instance_valid(zombie):
			_register(zombie, manager)
	for boss: ZB000Base in manager.get_living_bosses():
		_register(boss, manager)
	for structure: Node in game.get_tree().get_nodes_in_group(EnemyStructureBase.GROUP):
		if structure is EnemyStructureBase and game.is_ancestor_of(structure):
			_register(structure, manager)
	# 额外可拦截对象仍使用完全相同的行登记及实时受击资格，不扩大普通地面武器的状态掩码。
	for identity: int in _external_targets:
		var target := _external_targets[identity].get_ref() as Character000Base # 不延长实际弹体生命周期。
		if is_instance_valid(target) and target.is_inside_tree() and not target.is_death \
				and not target.is_queued_for_deletion() and game.is_ancestor_of(target) and not _field.has(target):
			_register(target, manager)

## 多行载具登记到所有可命中的逻辑行；Boss 的真实范围在查询时复核。
func _register(target: Character000Base, manager: ZombieManager) -> void:
	_field.append(target)
	for row: int in _rows.size():
		if not manager.is_lane_open(row):
			continue
		if target is ZB000Base or target.lane == row \
				or (target is Zombie000Base and target.covers_attack_lane(row)):
			_rows[row].append(target)

## 查询结果只允许调用方读取。不可保存为跨帧锁敌结果。
func field(game: MainGameManager) -> Array[Character000Base]:
	if not is_instance_valid(game) or not is_instance_valid(game.zombie_manager):
		return []
	_refresh(game)
	return _field

## 植物主动索敌统一资格；不允许魅惑、退场、展示、阶段不可受击的敌人。
static func eligible(target: Character000Base, states: int) -> bool:
	if not is_instance_valid(target) or target.is_death or FactionRules.faction_of(target) != FactionRules.Side.HOSTILE \
			or target.is_queued_for_deletion() or not target.is_inside_tree() \
			or not target.phase_allows_hit() or not is_instance_valid(target.hurt_box_component) \
			or not target.hurt_box_component.can_be_hit() \
			or not is_instance_valid(target.hurt_box_component.hurt_box_real):
		return false
	if target is Zombie000Base:
		return not target.retiring_from_battle and (target.curr_be_attack_status & states) != 0
	return (target is ZB000Base or target is EnemyStructureBase) \
		and target.character_init_type == Character000Base.E_CharacterInitType.IsNorm \
		and (states & Zombie000Base.E_BeAttackStatusZombie.IsNorm) != 0

## 真正受击形状的世界包围盒，包含形状自身的局部偏移。
static func bounds(target: Character000Base) -> Rect2:
	if not is_instance_valid(target) or not is_instance_valid(target.hurt_box_component):
		return Rect2()
	var area: Area2D = target.hurt_box_component.hurt_box_real
	if not is_instance_valid(area):
		return Rect2()
	if area.get_child_count() == 1:
		var collider := area.get_child(0) as CollisionShape2D
		if collider != null:
			return Rect2() if collider.disabled or collider.shape == null else collider.global_transform * collider.shape.get_rect()
	var result := Rect2()
	var initialized: bool = false
	for id: int in area.get_shape_owners():
		if area.is_shape_owner_disabled(id):
			continue
		var pose: Transform2D = area.global_transform * area.shape_owner_get_transform(id)
		for index: int in area.shape_owner_get_shape_count(id):
			var shape: Shape2D = area.shape_owner_get_shape(id, index)
			if shape == null:
				continue
			var rect: Rect2 = pose * shape.get_rect()
			result = result.merge(rect) if initialized else rect
			initialized = true
	return result

## 前向区间使用形状边缘而非角色脚点，贴脸的大型目标不会被中心坐标排除。
static func in_direction(rect: Rect2, origin_x: float, direction: float, reach: float) -> bool:
	if not rect.has_area():
		return false
	if direction >= 0.0:
		return rect.end.x >= origin_x and (reach < 0.0 or rect.position.x <= origin_x + reach)
	return rect.position.x <= origin_x and (reach < 0.0 or rect.end.x >= origin_x - reach)

## 使用实际行基线判定跨行 Boss，不将无行 Boss 强制绑定到所有植物。
static func _covers_boss_row(game: MainGameManager, row: int, rect: Rect2) -> bool:
	var rows: Array[ZombieRow] = game.zombie_manager.all_zombie_rows
	if row < 0 or row >= rows.size() or not rect.has_area():
		return false
	var y: float = rows[row].zombie_create_position.global_position.y
	var pitch: float = 80.0
	if rows.size() > 1:
		var neighbor: int = row - 1 if row > 0 else row + 1
		pitch = absf(y - rows[neighbor].zombie_create_position.global_position.y)
	return rect.end.y >= y - pitch and rect.position.y <= y

## 行候选的收集与开火判定共用相同资格及方向。局部范围由实际攻击声明控制。
func lane_targets(game: MainGameManager, row: int, origin_x: float, direction: float,
		states: int, reach: float = -1.0, first_only: bool = false) -> Array[Character000Base]:
	var result: Array[Character000Base] = []
	if not is_instance_valid(game) or not is_instance_valid(game.zombie_manager):
		return result
	_refresh(game)
	if row < 0 or row >= _rows.size() or not game.zombie_manager.is_lane_open(row):
		return result
	for reference: Variant in _rows[row]:
		if not is_instance_valid(reference):
			continue
		var target: Character000Base = reference
		if not target is ZB000Base and target.lane != row \
				and not (target is Zombie000Base and target.covers_attack_lane(row)):
			continue
		var rect: Rect2 = bounds(target)
		if target is ZB000Base and not _covers_boss_row(game, row, rect):
			continue
		if not in_direction(rect, origin_x, direction, reach) or not eligible(target,states):
			continue
		result.append(target)
		if first_only:
			break
	return result

## 首击选择只共享身份，不共享目标。等距按实例身份稳定消歧。
func nearest(game: MainGameManager, origin: Vector2, states: int, prefer_air: bool = false,
		excluded: Dictionary[int, bool] = {}) -> Character000Base:
	var best: Character000Base
	var score: float = INF
	var air: bool = false
	for reference: Variant in field(game):
		if not is_instance_valid(reference) or not eligible(reference, states):
			continue
		var target: Character000Base = reference
		if excluded.has(target.get_instance_id()):
			continue
		var rect: Rect2 = bounds(target)
		if not rect.has_area():
			continue
		var sky: bool = prefer_air and target is Zombie000Base \
			and (target.curr_be_attack_status & Zombie000Base.E_BeAttackStatusZombie.IsSky) != 0
		var distance: float = origin.distance_squared_to(rect.get_center())
		if best == null or (sky and not air) or (sky == air and (distance < score \
				or (is_equal_approx(distance, score) and target.get_instance_id() < best.get_instance_id()))):
			best = target
			score = distance
			air = sky
	return best

## 全场候选按实际使用者状态位筛选，不由全局检测器的固定状态位裁剪。
func field_targets(game: MainGameManager, states: int, first_only: bool = false) -> Array[Character000Base]:
	var result: Array[Character000Base] = []
	for reference: Variant in field(game):
		if is_instance_valid(reference) and eligible(reference, states):
			result.append(reference)
			if first_only:
				break
	return result

## Read-only row snapshot shared by native zombie weapons and plant targeting.
## Includes both camps and external interceptable actors; the consumer applies live eligibility.
func row_actors(game: MainGameManager, row: int) -> Array:
	if not is_instance_valid(game) or not is_instance_valid(game.zombie_manager):
		return []
	_refresh(game)
	return _rows[row] if row >= 0 and row < _rows.size() else []
