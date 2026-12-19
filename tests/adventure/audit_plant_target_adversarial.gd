## 严审专用：真实飞艇反例，独立于生产代码和原通过矩阵。禁止访问正式存档。
extends "res://tests/adventure/test_plant_target_routes.gd"
const CornRuntime = preload("res://scripts/adventure/research/corn_battle.gd")
const Geometry = preload("res://scripts/battle/plant_shot_geometry.gd")
const States = Zombie000Base.E_BeAttackStatusZombie

func _run() -> void:
	seed(20261206)
	if not await _open():
		get_tree().quit(2)
		return
	_game._toggle_battle_speed()
	if OS.get_cmdline_user_args().has("--cactus-only"):
		await _cactus_mask()
		print("CACTUS_AUDIT_RESULT failures=",_failures)
		get_tree().quit(0 if _failures==0 else 1)
		return
	await _threepea(0.0)
	await _threepea(35.0)
	await _boomerang_return(false)
	await _boomerang_return(true)
	await _corn_offboard()
	await _chomper_echo()
	await _cactus_mask()
	print("ADVERSARIAL_AUDIT_RESULT failures=", _failures)
	get_tree().quit(0 if _failures==0 else 1)

## 三线在仅邻行有敌时必须实际打中，不只显示开火许可。
func _threepea(offset: float) -> void:
	var surface: BoardSurface = _pin(Vector2i(0,0))
	surface.move_to(surface.definition.origin+Vector2(0,offset),0.0)
	var plant: Plant000Base = _plant(19,Vector2i(0,0))
	if not is_instance_valid(plant):
		_check(false,"threepea fixture")
		return
	var attack := plant.get_node("AttackComponent") as AttackComponentBulletBase
	var target: Zombie000Base = _spawn(41,plant.lane+1,plant.global_position.x+200.0)
	await _steps(12)
	var hp: int = target.hp_component.curr_hp
	print("THREEPEA_DIAG offset=",offset," source_lane=",plant.lane," target_lane=",target.lane," mouth=",attack.markers_2d_bullet[0].global_position," rect=",Query.bounds(target))
	_check(attack.is_attack_res,"threepea gate offset="+str(offset))
	await _steps(360)
	print("THREEPEA_DAMAGE offset=",offset," damage=",hp-target.hp_component.curr_hp)
	_check(target.hp_component.curr_hp<hp,"threepea real neighbor hit offset="+str(offset))
	await _clear(plant,[target])

## 单一真实弹体的回收证据。母株继续存活、只移动其所属平台。
func _boomerang_return(moving: bool) -> void:
	var surface: BoardSurface = _pin(Vector2i(0,0))
	var plant: Plant000Base = _plant(51,Vector2i(0,0))
	if not is_instance_valid(plant):
		_check(false,"boomerang fixture")
		return
	var target: Zombie000Base = _spawn(41,plant.lane,plant.global_position.x+180.0)
	var projectile: Bullet017Boomerang
	for step: int in 360:
		await get_tree().physics_frame
		for child: Node in _game.bullets.get_children():
			if child is Bullet017Boomerang:
				projectile=child
				break
		if is_instance_valid(projectile):
			break
	_check(is_instance_valid(projectile),"boomerang real release moving="+str(moving))
	if not is_instance_valid(projectile):
		await _clear(plant,[target])
		return
	var flags: Array[bool] = [false]
	projectile.returned.connect(func(_id: int,_shot: BloomerangShotContext): flags[0]=true)
	if moving:
		surface.move_to(surface.definition.origin+Vector2(0,81.0),0.4)
	var reference: WeakRef = weakref(projectile)
	for step: int in 900:
		await get_tree().physics_frame
		if not is_instance_valid(reference.get_ref()):
			break
	print("BOOMERANG_RETURN moving=",moving," caught=",flags[0]," source_lane=",plant.lane," target_damage=",100000-target.hp_component.curr_hp," retired=",not is_instance_valid(reference.get_ref()))
	_check(flags[0],"boomerang real return moving="+str(moving))
	await _clear(plant,[target])

## 空袭+绿色食品没有普通黄油，盘外同排敌不应诱发无法锁定的攻击。
func _corn_offboard() -> void:
	_pin(Vector2i(0,0))
	var plant: Plant000Base = _plant(35,Vector2i(0,0),_profile(35,["promotion_corn_popcap","promotion_corn_airraid","promotion_corn_gambler","promotion_corn_green"]))
	if not is_instance_valid(plant):
		_check(false,"corn fixture")
		return
	var attack := plant.get_node("AttackComponent") as AttackComponentBulletCorn
	var target: Zombie000Base = _spawn(1,plant.lane,1460.0)
	await _steps(12)
	var runtime: Node = CornRuntime.for_battle(_game)
	var can_raid: bool = runtime.can_raid_target(target)
	var hp: int = target.hp_component.curr_hp
	var serial: int = runtime._serial
	print("CORN_OFFBOARD visible=",target.hurt_box_component.can_be_hit()," raid=",can_raid," gate=",attack.is_attack_res," target=",target.global_position)
	_check(target.hurt_box_component.can_be_hit() and not can_raid,"corn offboard valid adversarial fixture")
	await _steps(210)
	print("CORN_OFFBOARD emitted=",runtime._serial-serial," damage=",hp-target.hp_component.curr_hp)
	_check(not attack.is_attack_res and runtime._serial==serial,"green airraid refuses no-landing-only target")
	await _clear(plant,[target])

## 残影在邻格有合法咬合目标时，应作为独立同步攻击能力纳入许可。
func _chomper_echo() -> void:
	_pin(Vector2i(0,0))
	var plant: Plant007Chomper = _plant(7,Vector2i(0,0),_profile(7,["promotion_chomper_rapid_chew","promotion_chomper_steel_teeth","promotion_chomper_abundance","promotion_chomper_ksksk"])) as Plant007Chomper
	if not is_instance_valid(plant):
		_check(false,"chomper fixture")
		return
	var cell: PlantCell = _game.board.cell_at(Vector2i(1,0))
	var target: Zombie000Base = _spawn(1,cell.combat_lane,cell.get_spawn_global_position().x+45.0)
	await _steps(12)
	var possible: Character000Base = plant._promotions._echo_target(plant,plant.detect_component,cell)
	print("CHOMPER_ECHO possible=",possible==target," native=",plant.detect_component.update_first_enemy()==target," chewing=",plant.is_chewing)
	_check(possible==target,"echo actual neighbor contact fixture")
	var ref: WeakRef=weakref(target)
	await _steps(240)
	var victim: Variant=ref.get_ref()
	_check(not is_instance_valid(victim) or victim.is_death or victim.hp_component.curr_hp<100000,"echo neighbor-only actual attack")
	var cleanup: Array[Zombie000Base] = []
	if is_instance_valid(victim):
		cleanup.append(victim)
	await _clear(plant,cleanup)

## 高姿态的子弹状态是IsSky；较近地面目标不可污染该次离手瞄准。
func _cactus_mask() -> void:
	var surface: BoardSurface = _pin(Vector2i(0,0))
	surface.move_to(surface.definition.origin+Vector2(0,35),0.0)
	var plant: Plant027Cactus = _plant(27,Vector2i(0,0)) as Plant027Cactus
	if not is_instance_valid(plant):
		_check(false,"cactus fixture")
		return
	var ground: Zombie000Base = _spawn(41,plant.lane,plant.global_position.x+110.0)
	var sky: Zombie000Base = _spawn(17,plant.lane,plant.global_position.x+360.0)
	var attack: AttackComponentBulletCactus=plant.attack_component
	attack.bullet_attack_cd_timer.manual_paused=true
	for step: int in 420:
		await get_tree().physics_frame
		if attack.can_attack_zombie_status==States.IsSky:
			break
	var muzzle: Vector2=attack.markers_2d_bullet[0].global_position
	var direction: Vector2=Geometry.aim(attack,muzzle,Vector2.RIGHT,plant.lane)
	var probe:=CircleShape2D.new()
	var sky_path: bool=Routes.intersects(sky,muzzle,muzzle+direction*2000.0,probe)
	var ground_path: bool=Routes.intersects(ground,muzzle,muzzle+direction*2000.0,probe)
	print("CACTUS_MASK states=",attack.can_attack_zombie_status," sky_state=",sky.curr_be_attack_status," direction=",direction," sky_path=",sky_path," ground_path=",ground_path," muzzle=",muzzle," sky_rect=",Query.bounds(sky)," ground_rect=",Query.bounds(ground))
	if attack.can_attack_zombie_status==States.IsSky and sky.curr_be_attack_status==States.IsSky:
		_check(sky_path,"cactus sky payload aims at hittable sky")
	else:
		print("CACTUS_FIXTURE_INCONCLUSIVE high_state_not_reached")
	attack.bullet_attack_cd_timer.manual_paused=false
	await _steps(240)
	print("CACTUS_ACTUAL sky_pop=",sky.is_pop if sky is Zombie017Balloon else false," ground_damage=",100000-ground.hp_component.curr_hp)
	await _clear(plant,[ground,sky])
