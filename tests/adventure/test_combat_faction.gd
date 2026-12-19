extends "res://tests/adventure/test_hypno_promotions.gd"

const FactionRules = preload("res://scripts/battle/combat_relations.gd")
const CAR = CharacterRegistry.ZombieType.Z023Catapult

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("faction-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(1237)
	if not await _open_board(true):
		get_tree().quit(2)
		return
	await _conversion()
	await _wheel()
	await _pending_throw()
	await _catapult(&"")
	await _catapult(&"tier5")
	await _death_crush()
	await _bungee()
	await _blast_contract()
	await _block_aura_contract()
	await _fighter_contract()
	await _arbiter_contract()
	await _hunter_contract()
	await _missile_contract()
	print("COMBAT_FACTION_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _conversion() -> void:
	var z := _spawn(_at(0,4))
	var foe := _spawn(_at(0,7))
	var ally := _spawn(_at(0,6))
	ally.be_hypno()
	var fired := [0]
	z.signal_character_be_hypno.connect(func(): fired[0] += 1)
	var manager := _game.zombie_manager
	var base_bite: int = (z.attack_component as AttackComponentZombieNorm).curr_attack_value_per_min
	AdventureZombieTimedCombatBuff.grant_immunity(z, 1.0, true)
	AdventureZombieTimedCombatBuff.grant_bite(z, 2.0, 1.0)
	AdventureZombieTimedSpeedBoost.apply_to(z, 2.0, 1.0)
	var before: int = z.faction_revision
	z.be_hypno()
	z.be_hypno()
	_check(z.is_hypno and fired[0] == 1 and z.faction_revision == before + 1, "single conversion")
	_check(manager.all_zombies_be_hypno.has(z) and not manager.all_zombies_2d[z.lane].has(z), "roster atomic")
	_check(z.direction_x_root == -1, "friendly direction")
	_check(z.hp_component.is_damage_immune(), "innate immunity retained on real conversion")
	_check((z.attack_component as AttackComponentZombieNorm).curr_attack_value_per_min == base_bite, "enemy pulse removed")
	var hp: int = ally.hp_component.get_all_hp()
	ally.be_zombie_eat(200,z)
	_check(ally.hp_component.get_all_hp() == hp, "same-side direct bite forbidden")
	var enemy_hp: int = foe.hp_component.get_all_hp()
	foe.be_zombie_eat(20,z)
	_check(foe.hp_component.get_all_hp() < enemy_hp, "opponent bite allowed")
	_check(not FactionRules.can_target(z,ally) and FactionRules.can_target(z,foe), "relations")
	await _clear()

func _catapult(tier: StringName) -> void:
	var car := _spawn(_at(0,4),CAR,0.0,tier) as Zombie023Catapult
	if not _check(is_instance_valid(car), "catapult factory " + str(tier)):
		return
	await _frames(8)
	car.be_hypno()
	await _frames(3)
	var plant := _at(0,4).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	var plant_hp: int = plant.hp_component.get_all_hp()
	var enemy := _spawn(_at(0,7))
	enemy.hp_component.set_spawn_max_health(10000)
	var enemy_hp: int = enemy.hp_component.get_all_hp()
	var ally := _spawn(_at(0,5))
	ally.be_hypno()
	ally.hp_component.set_spawn_max_health(10000)
	var ally_hp: int = ally.hp_component.get_all_hp()
	for i: int in range(750):
		await get_tree().physics_frame
		if enemy.hp_component.get_all_hp() < enemy_hp:
			break
	print("CAR_TEST tier=",tier," shots=",car.curr_num_shoot_bullet," enemy=",enemy.hp_component.get_all_hp(),"/",enemy_hp)
	_check(car.curr_num_shoot_bullet > 0 and enemy.hp_component.get_all_hp() < enemy_hp, "actual friendly projectile " + str(tier))
	_check(is_instance_valid(plant) and not plant.is_death and plant.hp_component.get_all_hp() == plant_hp, "friendly plant untouched " + str(tier))
	_check(is_instance_valid(ally) and not ally.is_death and ally.hp_component.get_all_hp() == ally_hp, "friendly zombie untouched " + str(tier))
	await _clear()

func _death_crush() -> void:
	var giant := _spawn(_at(0,4),CharacterRegistry.ZombieType.Z024Gargantuar,0.0,&"tier5")
	await _frames(6)
	giant.be_hypno()
	var plant := _at(0,4).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	var enemy := _spawn(_at(0,5))
	enemy.hp_component.set_spawn_max_health(10000)
	var hp: int = enemy.hp_component.get_all_hp()
	giant.hp_component.Hp_loss_death(false)
	await _frames(5)
	_check(is_instance_valid(plant) and not plant.is_death, "friendly giant death preserves plant")
	_check(enemy.hp_component.get_all_hp() < hp, "giant death still damages enemy")
	await _clear()

func _bungee() -> void:
	var cell := _at(0,4)
	var plant := cell.create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	var manager := _game.zombie_manager
	var row := manager.all_zombie_rows[cell.combat_lane]
	var z := manager.create_norm_zombie(CharacterRegistry.ZombieType.Z021Bungi,row,{
		Zombie000Base.E_ZInitAttr.Lane:cell.combat_lane,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false
	},cell.get_spawn_global_position(),func(actor: Zombie000Base): (actor as Zombie021Bungi).initialize_spawn(cell,true)) as Zombie021Bungi
	if not _check(is_instance_valid(z), "bungee factory"):
		return
	for i: int in range(200):
		await get_tree().physics_frame
		if not is_instance_valid(z) or z.hurt_box_component.is_enabling:
			break
	if not _check(is_instance_valid(z), "bungee active"):
		return
	z.be_hypno()
	_check(z.is_hypno, "bungee charmed")
	await _frames(450)
	_check(is_instance_valid(plant) and not plant.is_death, "bungee cancels stealing")
	await _clear()


func _wheel() -> void:
	var car := _spawn(_at(0,4), CAR) as Zombie023Catapult
	await _frames(5)
	car.be_hypno()
	await _frames(3)
	var crusher := car.find_child("AttackComponent2",true,false) as AttackComponentZombieZamboni
	if not _check(is_instance_valid(crusher), "secondary crusher"):
		await _clear()
		return
	var shape: CollisionShape2D = crusher.detect_component.get_node("Area2d/CollisionShape2D")
	var plant := _at(0,4).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	car.global_position.x += plant.hurt_box_component.global_position.x - shape.global_position.x
	await _frames(8)
	_check(is_instance_valid(plant) and not plant.is_death, "wheel contact cannot crush plant")
	var enemy := _spawn(_at(0,7))
	enemy.hp_component.set_spawn_max_health(10000)
	enemy.global_position.x += shape.global_position.x - enemy.hurt_box_component.global_position.x
	var hp: int = enemy.hp_component.get_all_hp()
	await _frames(8)
	var after: int = enemy.hp_component.get_all_hp()
	_check(hp - after == 1800, "wheel contact applies one finite enemy hit")
	await _frames(8)
	_check(enemy.hp_component.get_all_hp() == after, "wheel contact does not re-hit every frame")
	await _clear()

func _pending_throw() -> void:
	var car := _spawn(_at(0,5), CAR) as Zombie023Catapult
	var plant := _at(0,2).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	await _frames(8)
	var attack := car.attack_component as AttackComponentBulletPultBase
	attack.request_attack_animation()
	_check(attack.last_target_enemy == plant, "hostile throw armed")
	var scope := CombatHitScope.for_plant_attack(car)
	var shots: int = car.curr_num_shoot_bullet
	car.be_hypno()
	attack._shoot_bullet()
	_check(car.curr_num_shoot_bullet == shots, "old animation callback cannot release")
	_check(scope.permits_target(plant) and not CombatHitScope.for_plant_attack(car).permits_target(plant), "released scope retains side")
	await _clear()

## A real blast resource originally queried only plant detection layers.
func _blast_contract() -> void:
	var source := _spawn(_at(0,1))
	source.be_hypno()
	var foe := _spawn(_at(0,5))
	var ally := _spawn(_at(0,5))
	ally.be_hypno()
	foe.hp_component.set_spawn_max_health(10000)
	ally.hp_component.set_spawn_max_health(10000)
	var plant := _at(0,5).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	await _frames(3)
	var old_foe: int = foe.hp_component.get_all_hp()
	var old_ally: int = ally.hp_component.get_all_hp()
	var old_plant: int = plant.hp_component.get_all_hp()
	var profile := load("res://resources/combat/jackbox_explosion_profile.tres") as CombatExplosionProfile
	CombatExplosion.detonate(_game, foe.global_position, foe.lane, source.get_instance_id(), true, 400, profile)
	_check(old_foe - foe.hp_component.get_all_hp() == 400, "native explosion broad phase includes hostile zombies")
	_check(ally.hp_component.get_all_hp() == old_ally and plant.hp_component.get_all_hp() == old_plant, "native explosion respects friendly camp")
	print("FACTION_EXT blast damage=", old_foe - foe.hp_component.get_all_hp())
	await _clear()

func _fighter_contract() -> void:
	var fighter := _spawn(_at(0,2), CharacterRegistry.ZombieType.Z034Fighter)
	var foe := _spawn(_at(0,7))
	var plant := _at(0,4).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	if not is_instance_valid(fighter):
		await _clear()
		return
	foe.hp_component.set_spawn_max_health(10000)
	fighter.be_hypno()
	var hp: int = foe.hp_component.get_all_hp()
	var php: int = plant.hp_component.get_all_hp()
	await _frames(180)
	_check(fighter.is_hypno and foe.hp_component.get_all_hp() < hp, "fighter uses real friendly gunfire")
	_check(plant.hp_component.get_all_hp() == php, "fighter gunfire leaves plant untouched")
	print("FACTION_EXT fighter damage=", hp - foe.hp_component.get_all_hp())
	await _clear()

func _arbiter_contract() -> void:
	var plane := _spawn(_at(0,4), CharacterRegistry.ZombieType.Z038ArbiterX)
	var foe := _spawn(_at(0,5))
	var plant := _at(0,4).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	if not is_instance_valid(plane):
		await _clear()
		return
	foe.hp_component.set_spawn_max_health(10000)
	plane.be_hypno()
	var hp: int = foe.hp_component.get_all_hp()
	var php: int = plant.hp_component.get_all_hp()
	await _frames(60)
	_check(plane.is_hypno and foe.hp_component.get_all_hp() < hp, "arbiter native contact hits opponents")
	_check(plant.hp_component.get_all_hp() == php, "arbiter preserves friendly plant")
	print("FACTION_EXT arbiter damage=", hp - foe.hp_component.get_all_hp())
	await _clear()

func _hunter_contract() -> void:
	var hunter := _spawn(_at(0,2), CharacterRegistry.ZombieType.Z032Hunter)
	var foe := _spawn(_at(0,5))
	var plant := _at(0,3).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	if not is_instance_valid(hunter):
		await _clear()
		return
	hunter.be_hypno()
	await _frames(3)
	var frozen := false
	for i: int in range(600):
		await get_tree().physics_frame
		if foe.is_cold_frozen():
			frozen = true
			break
	_check(frozen, "hunter releases actual friendly snowball and freezes opponent")
	_check(not plant.is_cold_frozen(), "hunter leaves allied plant unfrozen")
	print("FACTION_EXT hunter frozen=", frozen)
	await _clear()

func _missile_contract() -> void:
	var turret := _spawn(_at(0,8), CharacterRegistry.ZombieType.Z039CannonTurret) as Zombie039CannonTurret
	if not is_instance_valid(turret):
		await _clear()
		return
	var foe := _spawn(_at(0,4))
	foe.hp_component.set_spawn_max_health(10000)
	var plant := _at(1,4).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	turret.be_hypno()
	await _frames(4)
	var hp: int = foe.hp_component.get_all_hp()
	var php: int = plant.hp_component.get_all_hp()
	turret._launch(_game)
	await _frames(2)
	var missiles := ProjectileRuntime.select_native(_game.bullets, CannonTurretMissile)
	if _check(not missiles.is_empty(), "cannon native launch creates missile"):
		var missile := missiles[0] as CannonTurretMissile
		_check(missile.combat_faction() == FactionRules.Side.FRIENDLY and not missile.can_receive_hypnosis(), "missile immutable launch camp")
		turret.retire_from_battle()
		for i: int in range(1200):
			await get_tree().physics_frame
			if foe.hp_component.get_all_hp() < hp:
				break
		_check(foe.hp_component.get_all_hp() < hp, "friendly missile hits enemy after source retires")
		_check(plant.hp_component.get_all_hp() == php, "missile preserves allied plant")
		print("FACTION_EXT missile damage=", hp - foe.hp_component.get_all_hp())
	await _clear()

## Continuous global protection must rebind immediately in either conversion order.
func _block_aura_contract() -> void:
	var source := _spawn(_at(0,1))
	var receiver := _spawn(_at(0,5))
	var other := _spawn(_at(0,7))
	var aura := ZombieBlockAura.new()
	source.add_child(aura)
	aura.setup(_game.zombie_manager, 30, false, source)
	_check(receiver.hp_component.damage_block.value == 30 and other.hp_component.damage_block.value == 30, "old camp receives protection")
	receiver.be_hypno()
	_check(receiver.hp_component.damage_block.value == 0 and other.hp_component.damage_block.value == 30, "recipient conversion revokes old aura immediately")
	source.be_hypno()
	_check(receiver.hp_component.damage_block.value == 30 and other.hp_component.damage_block.value == 0, "source conversion rebinds aura")
	other.be_hypno()
	_check(other.hp_component.damage_block.value == 30, "new ally receives active aura without a new spawn")
	aura.clear()
	_check(receiver.hp_component.damage_block.value == 0 and other.hp_component.damage_block.value == 0, "aura cleanup removes every source")
	print("FACTION_EXT aura conversion and cleanup verified")
	await _clear()
