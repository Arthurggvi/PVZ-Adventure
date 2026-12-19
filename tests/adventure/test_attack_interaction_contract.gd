## 三类阻挡、喷雾、跨后端火炬的真实战场回归。
extends "res://tests/adventure/test_torchwood_promotions.gd"

const FumePath = preload("res://scripts/adventure/research/fume_path.gd")
const Pulse = preload("res://scripts/adventure/research/fume_pulse.gd")
const Dart = preload("res://scenes/bullet/heath_seeker_dart.tscn")
const Missile = preload("res://scenes/bullet/a11_missile.tscn")
const A = preload("res://scripts/battle/attack_interaction.gd")

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("torchwood-audit"), "isolated directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_mask_matrix()
	if await _open_board():
		await _native_blocking()
		await _fume_propagation()
		await _dart_terminal()
		await _cannon_flight()
		await _hostile_missile_blocking()
	print("ATTACK_INTERACTION_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(int(_failures > 0))

## 构造世界轴对齐障碍，位置由实际战场锚点或独立棋盘给出。
func _polygon(x: float, y: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x,y-35), Vector2(x+8,y-35), Vector2(x+8,y+35), Vector2(x,y+35)])

func _mask_matrix() -> void:
	var board := BoardRuntime.new()
	board.definition = BoardDefinition.new()
	board.definition.linear_projectile_obstacles = [_polygon(10,0), _polygon(30,0), _polygon(50,0)]
	board.definition.linear_obstacle_blocking = PackedInt32Array([A.PROJECTILE,A.NON_PENETRATING,A.TERRAIN])
	board.configure_linear_projectile_obstacles(Transform2D.IDENTITY)
	for item: Array in [[A.Kind.PROJECTILE,false,10.0],[A.Kind.PROJECTILE,true,10.0],
			[A.Kind.PROPAGATION,false,30.0],[A.Kind.PROPAGATION,true,50.0],[A.Kind.DIRECT,true,50.0]]:
		var mask: int = A.blocking_mask(item[0],item[1])
		_check(board.first_attack_obstacle(Vector2.ZERO,Vector2(80,0),mask).is_equal_approx(Vector2(item[2],0)), "fixed mask %s" % str(item))
	_check(board.set_projectile_obstacle_source(42,_polygon(5,0),A.NON_PENETRATING),"temporary nonpiercing")
	_check(not board.set_projectile_obstacle_source(42,_polygon(1,0),A.ALL + 1),"invalid mask rejected")
	_check(board.first_attack_obstacle(Vector2.ZERO,Vector2(80,0),A.ALL).x==5.0,"invalid change retains original")
	_check(board.first_attack_obstacle(Vector2.ZERO,Vector2(80,0),A.PROJECTILE|A.TERRAIN).x==10.0,"piercing skips temporary nonpiercing")
	board.clear_projectile_obstacle_source(42)

## 实际弹体按障碍物分类退场，不能依靠弹种硬编码。
func _native_blocking() -> void:
	var cell: PlantCell = _at(0,2)
	var start: Vector2 = cell.get_spawn_global_position()+Vector2(0,-37.5)
	for row: Array in [[A.PROJECTILE,GREEN,1,false],[A.PROJECTILE,GREEN,3,false],
		[A.NON_PENETRATING,GREEN,1,false],[A.NON_PENETRATING,GREEN,3,true],
		[A.PROJECTILE,4,-1,true],[A.NON_PENETRATING,4,-1,true],[A.TERRAIN,4,-1,false]]:
		_game.board.set_projectile_obstacle_source(42,_polygon(start.x+65,start.y),row[0])
		var bullet: Bullet000NormBase = _shot(row[1],start,cell.combat_lane)
		bullet.max_attack_num = row[2]
		var ref: WeakRef = weakref(bullet)
		await _frames(24)
		var live: Bullet000NormBase = ref.get_ref() as Bullet000NormBase
		_check((is_instance_valid(live) and live.global_position.x>start.x+73) == row[3],"real blocker %s" % str(row))
		await _remove_shots()
		_game.board.clear_projectile_obstacle_source(42)

## 真正喷雾不属于实体投射物；同一个传播路径既用于索敌，也用于海神脉冲。
func _fume_propagation() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0,3,["scorch"])
	var plant := _at(0,1).create_plant(CharacterRegistry.PlantType.P011FumeShroom,false,false) as Plant011FumeShroom
	var near: Zombie000Base = _zombie(NORM,0,3)
	var far: Zombie000Base = _zombie(NORM,0,5)
	plant.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await _frames(3)
	var bullet: Bullet000NormBase = _shot(4,torch.global_position+Vector2(-50,-37.5),torch.lane)
	await _frames(20)
	_check(is_instance_valid(bullet) and not bullet.is_physical_projectile() and bullet.torchwood_infusion==null and not bullet.torchwood_base_boosted,"real fume rejects torch")
	await _remove_shots()
	var mouth: Vector2 = plant.attack_component.markers_2d_bullet[0].global_position
	var near_x: float = near.hurt_box_component.hurt_box_real.global_position.x
	var far_x: float = far.hurt_box_component.hurt_box_real.global_position.x
	var wall: PackedVector2Array = _polygon((near_x+far_x)*0.5,mouth.y)
	plant.fume_range.set_full_row(true)
	_game.board.set_projectile_obstacle_source(42,wall,A.PROJECTILE)
	await _frames(2)
	var targets: Array[Character000Base] = plant.fume_range.targets(1)
	_check(targets.has(near) and targets.has(far),"fume ignores projectile-only wall")
	_check(plant.fume_range.can_reach(far),"fume detector primes same-frame geometry")
	_game.board.set_projectile_obstacle_source(42,wall,A.TERRAIN)
	_check(not plant.fume_range.can_reach(far),"same-frame barrier change invalidates detector cache")
	targets = plant.fume_range.targets(1)
	_check(targets.has(near) and not targets.has(far),"fume range stops at terrain")
	_check(plant.fume_range.can_reach(near) and not plant.fume_range.can_reach(far),"fume detector matches damage path")
	var before_near: int = near.hp_component.curr_hp
	var before_far: int = far.hp_component.curr_hp
	var effect: AdventureFumeHitEffects = AdventureFumeHitEffects.capture(plant,{})
	Pulse.resolve(effect,null,20,1,targets)
	_check(before_near-near.hp_component.curr_hp==20 and before_far==far.hp_component.curr_hp,"poseidon real damage stops at terrain")
	_game.board.clear_projectile_obstacle_source(42)
	_check(plant.fume_range.can_reach(far),"same-frame barrier removal restores propagation")
	await _clear()

func _dart_terminal() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0,3,["electrocute"])
	var target: Zombie000Base = _zombie(NORM,0,5)
	await _frames(3)
	var source: RepeaterShotContext = RepeaterShotContext.from_plant(torch)
	var dart: HeathSeekerDart = Dart.instantiate()
	dart.init_bullet({Bullet000NormBase.E_InitParasAttr.Position:_game.bullets.to_local(torch.global_position+Vector2(-45,-37.5)),
		Bullet000NormBase.E_InitParasAttr.BulletLane:torch.lane})
	dart.configure(source,100,200)
	ProjectileRuntime.attach(_game.bullets,dart)
	var ref: WeakRef = weakref(dart)
	var before: int = target.hp_component.curr_hp
	_check(await _until(func(): return ref.get_ref()==null,180),"dart resolves actual hit")
	_check(before-target.hp_component.curr_hp==420,"dart terminal uses same 2.1 factor as piercing")
	await _clear()

func _cannon_flight() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0,3,["electrocute"])
	var target: Zombie000Base = _zombie(NORM,0,6)
	await _frames(3)
	var cannon: Bullet016CobCannon = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet016CobCannon).instantiate()
	cannon.init_cannon(target.hurt_box_component.global_position)
	cannon.position = _game.bullets.to_local(torch.global_position+Vector2(0,-37.5))
	cannon.configure_source(RepeaterShotContext.from_plant(torch))
	ProjectileRuntime.attach(_game.bullets,cannon)
	var ref: WeakRef = weakref(cannon)
	var before: int = target.hp_component.curr_hp
	await _frames(3)
	_check(is_instance_valid(cannon) and cannon.torchwood_base_boosted and cannon.torchwood_infusion!=null and cannon.bomb_component.resolved_damage()==3780,"native cannon actually receives torch while ascending")
	_check(await _until(func(): return ref.get_ref()==null,330),"cannon finishes")
	_check(before-target.hp_component.curr_hp==3780,"native cannon blast inherits real infusion")
	await _clear()

## 独立敌方实弹也必须消费同一环境阻挡协议。
func _hostile_missile_blocking() -> void:
	var origin: Vector2 = _at(0,2).get_spawn_global_position() + Vector2(0,-37.5)
	for mask: int in [A.PROJECTILE,A.NON_PENETRATING,A.TERRAIN]:
		_game.board.set_projectile_obstacle_source(42,_polygon(origin.x+110,origin.y),mask)
		var missile: Node2D = Missile.instantiate()
		missile.configure(_game,0,origin,true,null,true)
		ProjectileRuntime.attach(_game.bullets,missile)
		var ref: WeakRef = weakref(missile)
		_check(await _until(func(): return ref.get_ref()==null,90),"hostile A11 obeys mask %d" % mask)
		_game.board.clear_projectile_obstacle_source(42)
		await _remove_shots()
	await _clear()
