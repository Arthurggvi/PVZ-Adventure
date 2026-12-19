## 已离手回旋镖的相位兑现。保留原回收身份，源株退场不吞掉攻击。
extends RefCounted
const Emitter = preload("res://scripts/character/plant/bloomerang_emitter.gd")

## [param shot] 与 [param origin]、[param lane] 已在真实离手时冻结。
## 源株只用于原版真实回收，不成为已承诺攻击的门禁。
static func execute(shot: BloomerangShotContext, origin: Vector2, lane: int,
		states: int, plant_states: int, sound_tier: int) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var plant: Plant000Base = instance_from_id(shot.source_id) as Plant000Base if is_instance_id_valid(shot.source_id) else null
	if not shot.source_present(plant):
		plant = null
	var launch: Marker2D = plant.get_node_or_null(^"Body/BodyCorrect/Launch") as Marker2D if is_instance_valid(plant) else null
	var bullet: Bullet017Boomerang = Emitter.create_at(plant, launch, shot, origin, lane, states, plant_states, sound_tier)
	if bullet == null:
		return
	if is_instance_valid(plant) and plant.has_method("register_committed_boomerang"):
		plant.call("register_committed_boomerang", bullet)
	ProjectileRuntime.attach(shot.game.bullets, bullet)
