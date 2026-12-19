## 使用真实战场与卡槽验证原版毁灭菇的引信、伤害和逻辑占格边界。
extends RefCounted

static func run(suite: Variant) -> void:
	await _natural_fuse(suite)
	await _interrupted_fuse(suite)
	await _crush(suite)

## 睡眠时仍可受伤，唤醒后恰当引爆；独立清理梯子且非火伤不解冻。
static func _natural_fuse(suite: Variant) -> void:
	var origin: PlantCell = suite._at(0, 4)
	var near: Zombie000Base = suite._spawn(suite._at(0, 7), 100000)
	var far: Zombie000Base = suite._spawn(suite._at(5, 4), 100000)
	var empty: Array[String] = []
	var plant: Plant016DoomShroom = suite._plant(origin, empty)
	if not is_instance_valid(plant):
		await suite._clear()
		return
	var shape := plant.bomb_component.area_2d_bomb.get_node(^"CollisionShape2D") as CollisionShape2D
	suite._check(shape.shape is CircleShape2D and is_equal_approx(shape.shape.radius, 250.0) and plant.bomb_component.bomb_lane == 3, "classic circle radius and row limit")
	var initial: int = plant.hp_component.curr_hp
	plant.be_zombie_eat(10, null)
	suite._check(plant.hp_component.curr_hp == initial - 10, "sleeping doom takes bite damage")
	await suite._frames(70)
	suite._check(is_instance_valid(plant) and plant.is_sleeping and not is_instance_valid(origin.crater), "sleeping does not advance fuse")
	# 三行三列的对角梯子在圆形外，四列梯子不应被清理。
	var inside: PlantCell = suite._at(3, 7)
	var outside: PlantCell = suite._at(0, 8)
	inside.install_prepared_ladder(inside.prepare_ladder(), &"base")
	outside.install_prepared_ladder(outside.prepare_ladder(), &"base")
	var original_ladder: Ladder = inside.ladder
	var spared: Ladder = outside.ladder
	near.apply_ice_shroom_cold(0.0, 20.0)
	var expected: int = plant.bomb_component.resolved_damage()
	plant.sleep_component.wake_permanently()
	plant.be_zombie_eat(100, null)
	suite._check(plant.hp_component.curr_hp == initial - 10, "awake doom ignores bite damage")
	await suite._frames(50)
	suite._check(is_instance_valid(plant) and not plant.bomb_component.is_bomb and near.hp_component.curr_hp == 100000, "fuse cannot detonate before one second")
	await suite._frames(15)
	suite._check(is_instance_valid(origin.crater) and not is_instance_valid(plant), "fuse detonates naturally and creates crater")
	suite._check(near.hp_component.curr_hp == 100000 - expected, "circle reaches third column")
	suite._check(far.hp_component.curr_hp == 100000, "distant lane is untouched")
	suite._check(near.has_stored_cold(), "surviving chilled zombie retains cold after nonfire ash")
	suite._check(not is_instance_valid(original_ladder) and is_instance_valid(spared), "ladders use independent seven by seven grid")
	if is_instance_valid(spared):
		spared.ladder_death()
	await suite._clear()

## 普通致死、铲除、休眠死亡不能触发爆炸或弹坑。
static func _interrupted_fuse(suite: Variant) -> void:
	var empty: Array[String] = []
	var cell: PlantCell = suite._at(0, 4)
	var target: Zombie000Base = suite._spawn(suite._at(0, 5), 100000)
	var plant: Plant016DoomShroom = suite._plant(cell, empty)
	if is_instance_valid(plant):
		plant.sleep_component.wake_permanently()
		await suite._frames(5)
		plant.be_attacked_bullet(plant.hp_component.get_all_hp() + 1, BulletRegistry.AttackMode.Penetration)
		await suite._frames(65)
		suite._check(not is_instance_valid(plant) and not is_instance_valid(cell.crater) and target.hp_component.curr_hp == 100000, "lethal projectile does not detonate")
	plant = suite._plant(cell, empty)
	if is_instance_valid(plant):
		plant.be_shovel_kill()
		await suite._frames(3)
		suite._check(not is_instance_valid(cell.crater) and target.hp_component.curr_hp == 100000, "shoveling sleeping doom does not detonate")
	await suite._clear()

## 清醒碾压提前引爆，休眠碾压只删除植物。
static func _crush(suite: Variant) -> void:
	var empty: Array[String] = []
	var cell: PlantCell = suite._at(0, 4)
	var target: Zombie000Base = suite._spawn(suite._at(0, 5), 100000)
	var plant: Plant016DoomShroom = suite._plant(cell, empty)
	if is_instance_valid(plant):
		plant.be_flattened_from_enemy(null)
		await suite._frames(3)
		suite._check(not is_instance_valid(cell.crater) and target.hp_component.curr_hp == 100000, "sleeping crush is not a detonation")
	plant = suite._plant(cell, empty)
	if is_instance_valid(plant):
		plant.sleep_component.wake_permanently()
		await suite._frames(3)
		var expected: int = plant.bomb_component.resolved_damage()
		plant.be_flattened_from_enemy(null)
		await suite._frames(3)
		suite._check(is_instance_valid(cell.crater) and target.hp_component.curr_hp == 100000 - expected, "awake crush immediately detonates")
	await suite._clear()
