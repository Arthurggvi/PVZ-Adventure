## 八本叶子保护伞转职书的真实棋盘验收，冻结配方与原生攻击/承伤入口。
extends "res://tests/adventure/test_umbrella_original.gd"
const Reflect = preload("res://scripts/adventure/research/umbrella_reflection.gd")
const Pea = BulletRegistry.BulletType.Bullet001Pea
const Star = BulletRegistry.BulletType.Bullet008Star
const Norm = Zombie000Base.E_BeAttackStatusZombie.IsNorm
const NativeFlight = preload("res://tests/adventure/umbrella_native_flights.gd")
const Boundaries = preload("res://tests/adventure/umbrella_boundary_cases.gd")

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("umbrella-audit"),"isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_books()
	if await _open_board():
		await _expanded()
		await _reflection()
		await _real_piercing()
		await _aura_blast()
		await _repulsion()
		await NativeFlight.run(self)
		await _trap()
		await Boundaries.run(self)
	print("UMBRELLA_PROMOTION_RESULT=", "PASS" if _failures==0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures==0 else 1)

func _books() -> void:
	for id: String in ["reflect","canopy","commander","no_entry","flower_guard","back_off","magic","trap"]:
		_check(ItemRegistry.has_item("promotion_umbrella_"+id),"inventory "+id)
	var record := _record(["canopy","commander","flower_guard"])
	_check(AdventurePromotionCatalog.options(record).is_empty(),"no legal fourth-tier branch")
	record = _record(["reflect","commander","back_off"])
	_check(AdventurePromotionCatalog.options(record).size()==2,"both fourth-tier branches")
	record = _record(["canopy","no_entry","back_off"])
	_check(AdventurePromotionCatalog.options(record).size()==1,"only trap")
	record = _record(["reflect","no_entry","flower_guard"])
	_check(AdventurePromotionCatalog.options(record).size()==1,"only magic")

func _record(suffixes: Array[String]) -> PlantCardInstance:
	var record := PlantCardInstance.new()
	record.uid="PC000038"
	record.plant_type=P.P038UmbrellaLeaf
	record.stars=10
	for i: int in range(suffixes.size()):
		record.set_promotion(i+1,"promotion_umbrella_"+suffixes[i])
	return record

func _promoted(row: int,col: int,suffixes: Array[String]) -> Plant038UmbrellaLeaf:
	var record := _record(suffixes)
	var profile := PlantSpawnProfile.create(record.to_dict(),AdventureResearchBattleEffects.new())
	var plant := _at(row,col).create_plant(P.P038UmbrellaLeaf,false,false,false,false,profile) as Plant038UmbrellaLeaf
	_check(is_instance_valid(plant),"promoted plant: "+str(suffixes))
	return plant

func _expanded() -> void:
	var g := _promoted(0,3,["canopy"])
	if g==null:
		return
	await _frames(3)
	_check(Plant038UmbrellaLeaf.covering(_at(2,5))==g,"5x5 diagonal edge")
	_check(Plant038UmbrellaLeaf.covering(_at(0,6))==null,"third column excluded")
	g.be_shovel_kill()
	_check(Plant038UmbrellaLeaf.covering(_at(2,5))==null,"dead expanded guard removed")
	await _clear()

func _shot(type_: BulletRegistry.BulletType,origin: Vector2,direction_: Vector2,lane: int) -> Bullet000NormBase:
	var bullet := Global.bullet_registry.get_bullet_scenes(type_).instantiate() as Bullet000NormBase
	bullet.init_bullet({Bullet000NormBase.E_InitParasAttr.Position:_game.bullets.to_local(origin),Bullet000NormBase.E_InitParasAttr.BulletLane:lane,Bullet000NormBase.E_InitParasAttr.Direction:direction_})
	_game.bullets.add_child(bullet)
	return bullet

func _reflected(ref: WeakRef) -> bool:
	var b: Variant=ref.get_ref()
	return is_instance_valid(b) and b.umbrella_reflected

func _reflection() -> void:
	var g := _promoted(0,3,["reflect","commander","flower_guard","magic"])
	if g==null:
		return
	await _frames(4)
	var point: Vector2=Reflect.bounds(g).get_center()
	var health: int=g.hp_component.curr_hp
	var pea := _shot(Pea,point+Vector2(95,0),Vector2.LEFT,g.lane)
	var ref: WeakRef=weakref(pea)
	var damage: int=pea.attack_value
	var speed_before: float=pea.speed
	_check(await _until(_reflected.bind(ref),60),"real rear pea reflects")
	_check(pea.direction.x>0.99 and is_equal_approx(pea.speed,speed_before*1.5),"reflection accelerates same projectile")
	_check(pea.max_attack_num==3 and pea.attack_value==roundi(roundi(damage*0.5)*1.2),"magic pea capped piercing and friendly damage")
	_check(g.hp_component.curr_hp==health,"friendly bullet free")
	var reverse := _shot(Pea,point-Vector2(85,0),Vector2.RIGHT,g.lane)
	await _frames(40)
	_check(is_instance_valid(reverse) and not reverse.umbrella_reflected,"backside no reflection")
	var ball := _ball(g,true)
	ball.attack_once(g)
	ball.set_physics_process(true)
	var ball_ref: WeakRef=weakref(ball)
	_check(await _until(_reflected.bind(ball_ref),20),"enemy ball becomes friendly")
	_check(ball.bullet_camp==CharacterRegistry.CharacterType.Plant,"reflected enemy allegiance")
	_check(g.hp_component.curr_hp==health-roundi(g.hp_component.max_hp*0.02),"enemy cost exactly once")
	var star := _shot(Star,point+Vector2(65,0),Vector2.LEFT,g.lane)
	var star_ref: WeakRef=weakref(star)
	_check(await _until(_reflected.bind(star_ref),60),"real rear star reflects")
	_check(star.umbrella_homing and star.attack_value==12,"magic star tracking +20%")
	var z := _spawn(_at(0,7),5000)
	var split := _at(0,5).create_plant(P.P029SplitPea,false,false) as Plant029SplitPea
	await _frames(10)
	_check(split.attack_component._has_direction_target(1),"rear split pea acquires reflected target")
	var aim: Vector2=Reflect.aim(_game,point+Vector2(100,0),Vector2.LEFT,z,-1,8,0.574)
	_check(aim.is_finite(),"star reflected route acquired")
	g.be_shovel_kill()
	_check(not Reflect.aim(_game,point+Vector2(100,0),Vector2.LEFT,z,-1,8,0.574).is_finite(),"dead guard removes reflected route")
	await _clean_shots()
	await _clear()

func _aura_blast() -> void:
	var g := _promoted(0,3,["canopy","commander","flower_guard"])
	var nearby := _at(1,4).create_plant(P.P001PeaShooterSingle,false,false)
	var far := _at(0,5).create_plant(P.P001PeaShooterSingle,false,false)
	if g==null or nearby==null or far==null:
		_check(false,"blast and aura fixture")
		return
	await _frames(16)
	_check(is_equal_approx(nearby.character_skill_attack_rate,1.3),"3x3 attack aura")
	_check(is_equal_approx(far.character_skill_attack_rate,1.0),"5x5 does not expand aura")
	var hp: int=nearby.hp_component.curr_hp
	var outside: int=far.hp_component.curr_hp
	var guard_hp: int=g.hp_component.curr_hp
	var scope := CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.EXPLOSION)
	nearby.be_attacked_bullet(150,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
	g.be_attacked_bullet(150,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
	far.be_attacked_bullet(150,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
	_check(nearby.hp_component.curr_hp==hp and g.hp_component.curr_hp==guard_hp,"explosion absorbed with no damage")
	_check(far.hp_component.curr_hp==outside-150,"outside explosion radius remains vulnerable")
	nearby.be_attacked_bullet(20,BulletRegistry.AttackMode.Norm,false,false)
	_check(nearby.hp_component.curr_hp==hp-20,"direct hit unaffected")
	g.be_shovel_kill()
	await _frames(4)
	_check(is_equal_approx(nearby.character_skill_attack_rate,1.0),"aura removed on death")
	await _clear()

func _repulsion() -> void:
	var g := _promoted(0,3,["canopy","no_entry","back_off"])
	if g==null:
		return
	var z := _spawn(_at(0,4),5000)
	await _frames(3)
	_check(z.move_component.apply_forced_displacement(Vector2(20,0),0.35,40),"real external launch")
	_check(await _until(func(): return z.hp_component.curr_hp<5000,60),"air interception damage")
	var hp: int=z.hp_component.curr_hp
	_check(hp==4800,"no-entry 200 damage")
	await _frames(20)
	_check(z.hp_component.curr_hp==hp,"no repeated per-frame air damage")
	await _clear()

func _trap() -> void:
	var g := _promoted(0,3,["canopy","commander","back_off","trap"])
	var victim := _at(0,5).create_plant(P.P004WallNut,false,false)
	if g==null or victim==null:
		return
	var z := _spawn(_at(0,5),5000)
	var outside := _spawn(_at(0,6),5000)
	await _frames(4)
	var hp: int=g.hp_component.curr_hp
	var attack := z.attack_component as AttackComponentZombieNorm
	attack._apply_bite(victim,10)
	_check(g.hp_component.curr_hp==hp-roundi(g.hp_component.max_hp*0.05),"trap cost 5%")
	_check(z.hp_component.curr_hp==4800 and outside.hp_component.curr_hp==5000,"trap 5x5 damage only inside")
	_check(z.move_component.is_forced_airborne(),"trap applies actual launch")
	await _clear()

func _clean_shots() -> void:
	for child: Node in _game.bullets.get_children():
		if child is Bullet000Base:
			child.queue_free()
	await _frames(3)

## 穿透不是只改属性：一颗真实反弹豌豆必须按顺序命中两个敌人。
func _real_piercing() -> void:
	var g := _promoted(0,2,["reflect","commander","flower_guard","magic"])
	var z1 := _spawn(_at(0,5),5000)
	var z2 := _spawn(_at(0,7),5000)
	await _frames(5)
	var point: Vector2=Reflect.bounds(g).get_center()
	var aim_y: float=DetectComponent.homing_target_point(z1).global_position.y
	var bullet := _shot(Pea,Vector2(point.x+85,aim_y),Vector2.LEFT,g.lane)
	var damage: int=roundi(roundi(bullet.attack_value*0.5)*1.2)
	_check(await _until(func(): return z1.hp_component.curr_hp<5000 and z2.hp_component.curr_hp<5000,180),"one reflected pea hits two zombies")
	_check(z1.hp_component.curr_hp==5000-damage and z2.hp_component.curr_hp==5000-roundi(damage*0.75),"no duplicate damage per target")
	await _clean_shots()
	await _clear()
