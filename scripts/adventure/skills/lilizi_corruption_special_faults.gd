## 大型异常的原生战斗投影：利用现有爆炸效果、真实伤害入口与相机震动，绝不实例化权威 Boss。
extends RefCounted

## [param context] 锁定当前阶段；[param rng] 为独立随机源；[param owner] 是本阶段故障节点。
static func burst(context: CharacterSkillContext, rng: RandomNumberGenerator, owner: Node, count: int = 2) -> PackedVector2Array:
	var points:=PackedVector2Array()
	if not context.is_active(): return points
	var cells: Array[PlantCell] = context.board.cells()
	if cells.is_empty(): return points
	var profile: CombatExplosionProfile = load("res://resources/combat/jackbox_explosion_profile.tres") as CombatExplosionProfile
	if profile == null: return points
	for _i: int in range(count):
		if not context.is_active(): break
		var cell: PlantCell = cells[rng.randi_range(0, cells.size() - 1)]
		if not CharacterSkillTargetQuery.is_live_grid_cell(context.board, cell): continue
		points.append(cell.get_spawn_global_position())
		CombatExplosion.detonate(context.game, cell.get_spawn_global_position(), cell.combat_lane, owner.get_instance_id(), false, rng.randi_range(350, 1100), profile, true)
	var camera: MainGameCamera = context.game.get_viewport().get_camera_2d() as MainGameCamera
	if camera != null: camera.shake_once(Vector2(8, 6), 0.42, 19.0)
	return points

## 一整行的植物分件跳动，落地使用实际原生爆炸结算；根节点与地块不移动。
static func row_jump(context: CharacterSkillContext, rng: RandomNumberGenerator, owner: Node, visual: Node) -> PackedVector2Array:
	var plants: Array[Plant000Base] = CharacterSkillTargetQuery.friendly_plants(context)
	var points:=PackedVector2Array()
	if plants.is_empty(): return points
	var lane: int = plants[rng.randi_range(0, plants.size() - 1)].lane
	for plant: Plant000Base in plants:
		if plant.lane != lane or not is_instance_valid(plant.body): continue
		visual.bounce(plant.body)
		points.append(plant.global_position)
	var timeline: Tween = owner.create_tween()
	timeline.tween_interval(0.50)
	timeline.tween_callback(_land.bind(context, owner.get_instance_id(), lane, points))
	return points

static func _land(context: CharacterSkillContext, source_id: int, lane: int, points: PackedVector2Array) -> void:
	if not context.is_active(): return
	var profile: CombatExplosionProfile = load("res://resources/combat/jackbox_explosion_profile.tres") as CombatExplosionProfile
	if profile == null: return
	for point: Vector2 in points:
		if not context.is_active(): break
		CombatExplosion.detonate(context.game, point, lane, source_id, true, 550, profile, true)
	var camera: MainGameCamera = context.game.get_viewport().get_camera_2d() as MainGameCamera
	if camera != null: camera.shake_once(Vector2(6, 12), 0.40)
