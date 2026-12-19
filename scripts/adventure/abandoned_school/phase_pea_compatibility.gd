## 学校集中弹道的局部原生能力索引。每物理步采样真实交互区域。
extends RefCounted

const Umbrella = preload("res://scripts/adventure/research/umbrella_reflection.gd")
## 预留原生 Area2D 注册与火炬前40像素优先判定的距离。
const HANDOFF_MARGIN: float = 64.0

class Zone:
	var rect: Rect2
	var reverse_only: bool = false
	var unknown: bool = false

var _game: MainGameManager
var _rows: Dictionary[int, Array] = {}
var _shared: Array[Zone] = []
var _obstacles: bool = false
var _radius: float = 0.0
var _local: bool = false

## 全局门禁只用于真正需要任意弹体节点的特殊模式与未支持的斜面。
static func allows(game: MainGameManager) -> bool:
	if not is_instance_valid(game) or not is_instance_valid(game.bullets) or game.board == null:
		return false
	var loadout: CharacterSkillLoadout = AdventureSession.character_skill_loadout_for(game.game_para)
	if loadout != null and loadout.character_id() == &"lilizi":
		return false
	return not is_instance_valid(game.main_game_slope) or game.main_game_slope.all_slopes.is_empty()

func configure(game: MainGameManager, shape: Shape2D, pose: Transform2D) -> void:
	_game = game
	var rect: Rect2 = pose * shape.get_rect()
	_radius = maxf(rect.position.length(), rect.end.length())

func refresh() -> void:
	_rows.clear()
	_shared.clear()
	_obstacles = _game.board.has_linear_projectile_obstacles()
	var tree: SceneTree = _game.get_tree()
	for node: Node in tree.get_nodes_in_group(Plant023TorchWood.BATTLE_GROUP):
		var torch := node as Plant023TorchWood
		if not is_instance_valid(torch) or not _game.is_ancestor_of(torch) or not torch.can_torch_act():
			continue
		# 自定义增强回调不保证行约束；只按真实几何保护它。
		var lane: int = -1 if torch.payload_modifier.is_valid() else torch.lane
		_add_area(torch.get_node_or_null("Area2DUpBullet") as Area2D, lane, false, true)
	for node: Node in tree.get_nodes_in_group(Umbrella.GROUP):
		var guard := node as Plant038UmbrellaLeaf
		if not Plant038UmbrellaLeaf.active_guard(guard) or not _game.is_ancestor_of(guard):
			continue
		var rect: Rect2 = Umbrella.bounds(guard)
		if rect.has_area():
			_add_rect(rect, guard.lane, true, false)
	for cell: PlantCell in _game.board.cells():
		var ladder: Ladder = cell.ladder
		if is_instance_valid(ladder) and not ladder.is_queued_for_deletion() and ladder.max_hp > 0:
			_add_area(ladder.get_node_or_null("Area2DReal") as Area2D, ladder.lane)
	for node: Node in tree.get_nodes_in_group(EnemyStructureBase.GROUP):
		var structure := node as EnemyStructureBase
		if is_instance_valid(structure) and not structure.is_death and _game.is_ancestor_of(structure):
			_add_actor(structure, structure.lane)
	for boss: ZB000Base in _game.zombie_manager.get_living_bosses():
		_add_actor(boss, -1)
	_local = not _rows.is_empty() or not _shared.is_empty() or _obstacles

## 只采样实际原生受击层，未知形状保守保留该行的原生执行。
func _add_actor(actor: Character000Base, lane: int) -> void:
	if not is_instance_valid(actor.hurt_box_component):
		_add_unknown(lane)
		return
	var found: bool = false
	for child: Node in actor.hurt_box_component.get_children():
		var area := child as Area2D
		if is_instance_valid(area) and (area.collision_layer & 512) != 0:
			_add_area(area, lane)
			found = true
	if not found:
		_add_unknown(lane)

func _add_area(area: Area2D, lane: int, reverse_only: bool = false, torch: bool = false) -> void:
	if not is_instance_valid(area):
		_add_unknown(lane)
		return
	for owner_id: int in area.get_shape_owners():
		if area.is_shape_owner_disabled(owner_id):
			continue
		var pose: Transform2D = area.global_transform * area.shape_owner_get_transform(owner_id)
		for i: int in range(area.shape_owner_get_shape_count(owner_id)):
			var shape: Shape2D = area.shape_owner_get_shape(owner_id, i)
			if shape == null or shape is WorldBoundaryShape2D:
				_add_unknown(lane)
				continue
			_add_rect(pose * shape.get_rect(), lane, reverse_only, torch)

func _add_unknown(lane: int) -> void:
	var zone := Zone.new()
	zone.unknown = true
	_add(zone, lane)

func _add_rect(rect: Rect2, lane: int, reverse_only: bool, torch: bool) -> void:
	var zone := Zone.new()
	zone.rect = rect.grow(_radius + 1.0)
	# 火炬原生延迟碰撞向前检查40像素，必须提前接管该接触。
	if torch:
		zone.rect = zone.rect.grow_side(SIDE_LEFT, 40.0)
	zone.reverse_only = reverse_only
	_add(zone, lane)

func _add(zone: Zone, lane: int) -> void:
	if lane < 0:
		_shared.append(zone)
	else:
		if not _rows.has(lane):
			_rows[lane] = []
		_rows[lane].append(zone)

func has_local_interactions() -> bool:
	return _local

## 输入真实世界线段；全射程用于入队路由，短前瞻用于已在途弹体的动态交互。
func requires_native(lane: int, start: Vector2, finish: Vector2) -> bool:
	if not _local:
		return false
	var path := Rect2(start, Vector2.ZERO).expand(finish)
	var reverse: bool = finish.x < start.x
	if _intersects(_shared, path, reverse):
		return true
	if _rows.has(lane) and _intersects(_rows[lane], path, reverse):
		return true
	return _obstacles and _game.board.first_attack_obstacle(start, finish, AttackInteraction.ALL).is_finite()

static func _intersects(zones: Array, path: Rect2, reverse: bool) -> bool:
	for zone: Zone in zones:
		if zone.reverse_only and not reverse:
			continue
		if zone.unknown or zone.rect.intersects(path, true):
			return true
	return false
