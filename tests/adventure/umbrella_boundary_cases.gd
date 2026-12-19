## 精确伤害、跨行追踪及最后一发保护的真实战斗边界。
extends RefCounted
const Reflect = preload("res://scripts/adventure/research/umbrella_reflection.gd")
const P = CharacterRegistry.PlantType

static func run(test: Node) -> void:
	await _tracking(test)
	await _lethal_reflect(test)
	await _air_cancellation(test)

static func _tracking(test: Node) -> void:
	var branches: Array[String]=["reflect","commander","flower_guard","magic"]
	var guard: Plant038UmbrellaLeaf=test._promoted(0,2,branches)
	if guard==null:
		return
	var target: Zombie000Base=test._spawn(test._at(1,6),5000)
	await test._frames(4)
	var origin: Vector2=Reflect.bounds(guard).get_center()
	var shot: Bullet000NormBase=test._shot(BulletRegistry.BulletType.Bullet008Star,origin+Vector2(80,0),Vector2.LEFT,guard.lane)
	var expected: int=roundi(roundi(shot.attack_value*0.5)*1.2)
	test._check(await test._until(func(): return target.hp_component.curr_hp<5000,200),"reflected star crosses lanes and actually hits")
	test._check(target.hp_component.curr_hp==5000-expected,"tracked star retains half then gains 20%")
	await test._clean_shots()
	await test._clear()

static func _lethal_reflect(test: Node) -> void:
	var branches: Array[String]=["reflect"]
	var guard: Plant038UmbrellaLeaf=test._promoted(0,3,branches)
	if guard==null:
		return
	await test._frames(3)
	guard.hp_component.curr_hp=roundi(guard.hp_component.max_hp*0.02)
	var ball: Bullet000ParabolaBase=test._ball(guard,true)
	var reference: WeakRef=weakref(ball)
	ball.attack_once(guard)
	ball.set_physics_process(true)
	test._check(await test._until(test._reflected.bind(reference),25),"last paid enemy ball is still reflected")
	test._check(not is_instance_valid(guard) or guard.is_death or guard.hp_component.curr_hp==0,"health cost can be lethal")
	await test._frames(3)
	test._check(Plant038UmbrellaLeaf.covering(test._at(0,3))==null,"dead reflector cannot block another attack")
	await test._clean_shots()
	await test._clear()

static func _air_cancellation(test: Node) -> void:
	var branches: Array[String]=["canopy","no_entry","back_off"]
	var guard: Plant038UmbrellaLeaf=test._promoted(0,3,branches)
	if guard==null:
		return
	var target: Zombie000Base=test._spawn(test._at(0,4),5000)
	var far: Zombie000Base=test._spawn(test._at(0,7),5000)
	await test._frames(5)
	test._check(target.hp_component.curr_hp==5000,"grounded enemy does not trigger no-entry")
	far.move_component.apply_forced_displacement(Vector2(20,0),0.35,40.0)
	await test._frames(8)
	test._check(far.hp_component.curr_hp==5000,"airborne outside 5x5 not intercepted")
	target.move_component.apply_forced_displacement(Vector2(20,0),0.35,40.0)
	await test._frames(5)
	test._check(target.has_meta(UmbrellaRepulsion.AIR_KEY),"air contact marks one flight")
	target.move_component.cancel_forced_displacement()
	test._check(not target.has_meta(UmbrellaRepulsion.AIR_KEY),"cancelled flight clears one-shot mark")
	await test._clear()
