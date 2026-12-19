## 真实战斗机开火回归：原始命中、反射、跨行接触、反射后原射手失效。
extends "res://tests/adventure/test_umbrella_promotions.gd"
const Round = preload("res://scripts/bullet/targeted_hostile_projectile.gd")

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("umbrella-audit"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _normal_fire()
		await _reflect_fire(false)
		await _reflect_fire(true)
		await _direct_return()
		await _hunter_reflect()
	print("UMBRELLA_FIGHTER_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _fighter(cell: PlantCell) -> Zombie034Fighter:
	var manager: ZombieManager = _game.zombie_manager
	var row: int = cell.combat_lane
	var z := manager.create_norm_zombie(CharacterRegistry.ZombieType.Z034Fighter,
		manager.all_zombie_rows[row], {
			Zombie000Base.E_ZInitAttr.Lane: row,
			Zombie000Base.E_ZInitAttr.CurrZombieRowType: cell.get_spawn_terrain_type(),
			Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
		}, cell.get_spawn_global_position()) as Zombie034Fighter
	if _check(is_instance_valid(z), "real fighter spawned"):
		z.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
		z.fighter_attack.set_physics_process(false)
		z.hp_component.max_hp = 5000
		z.hp_component.curr_hp = 5000
	return z

func _fire_round(fighter: Zombie034Fighter, target: Plant000Base) -> Bullet000NormBase:
	fighter.fighter_attack._fire(target)
	for child: Node in _game.bullets.get_children():
		if child is Round and not child.is_queued_for_deletion():
			return child
	_check(false, "real weapon publishes native projectile")
	return null

func _normal_fire() -> void:
	var target := _at(0,3).create_plant(P.P004WallNut, false, false)
	var fighter := _fighter(_at(0,7))
	await _frames(3)
	if target == null or fighter == null:
		return
	var hp: int = target.hp_component.curr_hp
	var shot := _fire_round(fighter, target)
	if shot != null:
		await _frames(45)
		_check(target.hp_component.curr_hp == hp - 10, "ordinary fighter shot deals original 10 damage exactly once")
		_check(not is_instance_valid(shot), "original bullet retires")
	await _clean_shots()
	await _clear()

func _reflect_fire(cross_lane: bool) -> void:
	var guard := _promoted(0,3,["reflect"])
	var fighter := _fighter(_at(1 if cross_lane else 0,7))
	var target := _at(0,1).create_plant(P.P004WallNut, false, false)
	await _frames(4)
	if guard == null or fighter == null or target == null:
		return
	var rect: Rect2 = Reflect.bounds(guard)
	var hp: int = guard.hp_component.curr_hp
	var target_hp: int = target.hp_component.curr_hp
	var fighter_hp: int = fighter.hp_component.curr_hp
	# Position a real fighter so its actual muzzle -> target segment intersects the guard.
	# For the cross-lane case the spatial path, not the shooter's logical row, controls interception.
	var muzzle: Vector2 = fighter.fighter_visual.muzzle_world_position()
	var dest: Vector2 = target.global_position + AttackComponentZombieFighter.IMPACT_OFFSET
	var aim: Vector2 = rect.get_center()
	var ratio: float = (aim.x - dest.x) / (muzzle.x - dest.x)
	fighter.global_position.y += (dest.y + (aim.y - dest.y) / ratio) - muzzle.y
	var shot := _fire_round(fighter, target)
	if shot == null:
		await _clear()
		return
	var shot_ref: WeakRef = weakref(shot)
	var original_speed: float = shot.speed
	_check(await _until(_reflected.bind(shot_ref), 40), "fighter projectile reflects, cross lane=" + str(cross_lane))
	if is_instance_valid(shot) and shot.umbrella_reflected:
		_check(shot.bullet_camp == CharacterRegistry.CharacterType.Plant and shot.direction.x > 0.99, "same projectile changes camp and direction")
		_check(is_equal_approx(shot.speed, original_speed * 1.5) and shot.attack_value == 10, "hostile return preserves damage and accelerates")
		_check(guard.hp_component.curr_hp == hp - roundi(guard.hp_component.max_hp * 0.02), "exactly one health cost")
		var enemy := _spawn(_at(0,6),5000)
		await _frames(2)
		if is_instance_valid(enemy):
			# Put the real hurtbox on the outgoing horizontal path; use the real combat actor.
			var box: Rect2 = DetectComponent.ActiveQuery.bounds(enemy)
			enemy.global_position.y += rect.get_center().y - box.get_center().y
			# Retire the original shooter to prove the reflected shot no longer has its attack callback.
			fighter.retire_from_battle()
			await _frames(45)
			_check(enemy.hp_component.curr_hp == 4990, "return damages a zombie once, even after shooter leaves")
	_check(target.hp_component.curr_hp == target_hp, "original locked plant receives no delayed damage")
	await _clean_shots()
	await _clear()

## 真实机体与高倍速；直接瞄准保护伞时，只扣词条费用，回弹仍命中原机体。
func _direct_return() -> void:
	var guard := _promoted(0,3,["reflect"])
	var fighter := _fighter(_at(0,7))
	await _frames(4)
	if guard == null or fighter == null:
		return
	var guard_hp: int = guard.hp_component.curr_hp
	var fighter_hp: int = fighter.hp_component.curr_hp
	fighter.curr_be_attack_status = Zombie000Base.E_BeAttackStatusZombie.IsSky
	var old_scale: float = Engine.time_scale
	Engine.time_scale = 2.0
	var shot := _fire_round(fighter, guard)
	if shot != null:
		await _frames(55)
		_check(fighter.hp_component.curr_hp == fighter_hp - 10, "fast reflected shot hits airborne shooter exactly once")
		_check(guard.hp_component.curr_hp == guard_hp - roundi(guard.hp_component.max_hp * 0.02),
			"directly targeted guard pays reflection only")
		_check(not is_instance_valid(shot), "fast return retires after real contact")
	Engine.time_scale = old_scale
	await _clean_shots()
	await _clear()

## 原有雪球也走真实弧线；反弹后不能残留给植物装冰壳的旧命中。
func _hunter_reflect() -> void:
	var guard := _promoted(0,3,["reflect"])
	await _frames(4)
	if guard == null:
		return
	var hp: int = guard.hp_component.curr_hp
	var ball := preload("res://scenes/bullet/bullet_hunter_snowball.tscn").instantiate() as HunterSnowball
	var origin: Vector2 = Reflect.bounds(guard).get_center() + Vector2(260, -24)
	if not _check(ball.configure(_game, guard.lane, origin, guard), "native hunter snowball configured"):
		ball.free()
		await _clear()
		return
	ProjectileRuntime.attach(_game.bullets, ball)
	_check(await _until(_reflected.bind(weakref(ball)), 180), "native snowball reflects before plant collision")
	_check(guard.hp_component.curr_hp == hp - roundi(guard.hp_component.max_hp * 0.02),
		"snowball reflection pays only once")
	_check(not guard.is_cold_frozen(), "reflected snowball does not freeze guard")
	await _clean_shots()
	await _clear()
