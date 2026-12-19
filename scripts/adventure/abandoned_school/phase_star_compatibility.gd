## 晨星兼容门禁；所有火炬均有物理投射物交互，只对真实局部弹道接管。
extends RefCounted

const PeaCompatibility = preload("res://scripts/adventure/abandoned_school/phase_pea_compatibility.gd")
const Reflect = preload("res://scripts/adventure/research/umbrella_reflection.gd")
var _game: MainGameManager
var _global: bool=false
var _torch: Array[Rect2]=[]
var _reflect: Array[Rect2]=[]
var _radius: float

func configure(game: MainGameManager,radius: float) -> void:
	_game=game
	_radius=radius

func refresh() -> void:
	_global=not PeaCompatibility.allows(_game) or not _game.zombie_manager.get_living_bosses().is_empty()
	_torch.clear()
	_reflect.clear()
	if _global:
		return
	var tree: SceneTree=_game.get_tree()
	if tree.has_group(EnemyStructureBase.GROUP):
		_global=true
		return
	for cell: PlantCell in _game.board.cells():
		if is_instance_valid(cell.ladder) and cell.ladder.max_hp>0:
			_global=true
			return
	for node: Node in tree.get_nodes_in_group(Plant023TorchWood.BATTLE_GROUP):
		var torch:=node as Plant023TorchWood
		if not is_instance_valid(torch) or not _game.is_ancestor_of(torch) or not torch.can_torch_act():
			continue
		var shape:=torch.get_node_or_null("Area2DUpBullet/CollisionShape2D") as CollisionShape2D
		if not is_instance_valid(shape) or shape.shape==null:
			_global=true
			return
		_torch.append((shape.global_transform*shape.shape.get_rect()).grow(_radius))
	for node: Node in tree.get_nodes_in_group(Reflect.GROUP):
		var guard:=node as Plant038UmbrellaLeaf
		if Plant038UmbrellaLeaf.active_guard(guard) and _game.is_ancestor_of(guard):
			var rect: Rect2=Reflect.bounds(guard)
			if rect.has_area():
				_reflect.append(rect)

func requires_native(start: Vector2,finish: Vector2) -> bool:
	if _global:
		return true
	# 障碍存在不代表全场都必须回退，只有实际相交的晨星转原生。
	if _game.board.first_attack_obstacle(start, finish, AttackInteraction.ALL).is_finite():
		return true
	for rect: Rect2 in _torch:
		if is_finite(Reflect._entry_fraction(rect,start,finish)):
			return true
	if finish.x<start.x:
		for rect: Rect2 in _reflect:
			if start.x>=rect.get_center().x and is_finite(Reflect._entry_fraction(rect,start,finish)):
				return true
	return false
