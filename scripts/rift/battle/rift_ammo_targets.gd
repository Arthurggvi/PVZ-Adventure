## 乱流派生效果范围索敌：复用原生受击形状查询，按距离/实例身份稳定排序。
extends RefCounted
class_name RiftAmmoTargets

## 当前战场；只有触发事件时才执行查询。
var _game: MainGameManager
## 单场复用的圆形查询形状。
var _shape := CircleShape2D.new()

## [param game] 真实战场。
func _init(game: MainGameManager) -> void:
	_game = game

## [param origin] 世界中心；[param radius] 世界像素；[param statuses] 原生受击状态位；
## [param excluded] 已命中/不应命中的角色身份。返回按实际锚点距离稳定排序的候选。
func nearby(origin: Vector2, radius: float, statuses: int, excluded: Dictionary) -> Array[Character000Base]:
	var result: Array[Character000Base] = [] # 仅有效敌方受击框。
	if not RiftShotEmitter.is_battle_active(_game) or radius <= 0.0:
		return result
	_shape.radius = radius
	var areas: Array[Area2D] = CombatExplosion.query_shape(_game.get_world_2d().direct_space_state, _shape, Transform2D(0.0, origin), 512, true) # 真实受击层。
	for target: Character000Base in CombatExplosion.plant_blast_targets(areas, -1, -1, statuses): # 原生阵营与受击状态判定。
		if not excluded.has(target.get_instance_id()):
			result.append(target)
	if result.size() < 2:
		return result
	# 仅在本次同步查询冻结真实锚点；后续连锁命中/死亡仍重新执行物理查询。
	var distances: Dictionary[Character000Base, float] = {}
	for target: Character000Base in result: # 每个候选取一次世界变换，排序不再反复穿过节点接口。
		distances[target] = target.hurt_box_component.global_position.distance_squared_to(origin)
	result.sort_custom(func(a: Character000Base, b: Character000Base) -> bool:
		var da: float = distances[a] # 保持原距离比较与同距实例顺序。
		var db: float = distances[b]
		return a.get_instance_id() < b.get_instance_id() if is_equal_approx(da, db) else da < db)
	return result
