## 电豌豆双相专项验收，使用真实攻击动画、实际战场和隔离档案。
extends "res://tests/adventure/test_school_dual_phase.gd"

func _run() -> void:
	var path: String = OS.get_user_data_dir().replace("\\", "/").to_lower()
	if not _check(path.contains("/_review/school_phase_20261205/"), "isolated data"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-electric-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "isolated user"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_electric_test")
	_runtime.remaining = 60.0
	var plant: Plant052ElectricPeashooter = _game.board.cell_at(Vector2i(1, 1)).create_plant(CharacterRegistry.PlantType.P052ElectricPeashooter, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup) as Plant052ElectricPeashooter
	if not _check(is_instance_valid(plant), "native electric pea"):
		get_tree().quit(1)
		return
	_check(not plant.phase_allows_aim() and plant.phase_allows_attack(), "blind charge does not enable mist targeting")
	await _frames(105)
	var queue = _runtime.combat_queue
	var pending: int = queue.pending_count()
	_check(pending >= 1 and _balls().is_empty(), "no-target monochrome produces stored electric volley only")
	var enemy: Zombie000Base = _spawn(1, 5)
	enemy.hp_component.max_hp = 100000
	enemy.hp_component.curr_hp = 100000
	await _frames(5)
	_check(enemy.hp_component.curr_hp == 100000, "mist enemy receives no damage")
	plant.be_shovel_kill()
	_check(await _wait_settle(Runtime.Phase.FILM), "source shovel commits film")
	_check(queue.pending_count() == 0 and queue.released_count == pending, "all electric volleys execute once after source removed")
	var balls: Array[ElectricPeaProjectile] = _balls()
	if not _check(not balls.is_empty(), "real electric projectile emitted"):
		get_tree().quit(1)
		return
	var ball: ElectricPeaProjectile = balls[0]
	var pos: Vector2 = ball.global_position
	await _frames(15)
	_check(is_instance_valid(ball) and ball.global_position.x > pos.x, "electric projectile moves in film")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "return to monochrome")
	if not _check(is_instance_valid(ball), "electric projectile survives phase switch"):
		get_tree().quit(1)
		return
	var age: float = ball._elapsed
	var arc_left: float = ball._bolt_remaining
	pos = ball.global_position
	var hp: int = enemy.hp_component.curr_hp
	await _frames(30)
	_check(is_instance_valid(ball) and ball.global_position.is_equal_approx(pos) and ball._elapsed == age and ball._bolt_remaining == arc_left, "monochrome freezes exact position lifetime and discharge timer")
	_check(enemy.hp_component.curr_hp == hp, "no monochrome contact or arc damage")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM), "resume film")
	await _frames(110)
	_check(enemy.hp_component.curr_hp < hp, "resumed actual electric projectile damage")
	await _leave_during_charge()
	print("SCHOOL_ELECTRIC_RESULT failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 从真实蓄电动作直接销毁战场，已离树的动画播放器不能重新开启待机。
func _leave_during_charge() -> void:
	_runtime.request_switch()
	if not _check(await _wait_settle(Runtime.Phase.MONOCHROME), "return to charge phase before battle exit"):
		return
	# 新植株在黑白相位自行开始盲蓄，避免借用已经被铲除的发射者。
	var plant := _game.board.cell_at(Vector2i(3, 2)).create_plant(CharacterRegistry.PlantType.P052ElectricPeashooter, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup) as Plant052ElectricPeashooter
	if not _check(is_instance_valid(plant), "real exit probe planted"):
		return
	await _frames(3)
	if not _check(plant._animation.current_animation == &"attack" and plant._attack_elapsed >= 0.0, "exit interrupts a live charge"):
		return
	plant.update_speed_factor(0.0, Character000Base.E_Influence_Speed_Factor.IceFreezeSpeed)
	_check(plant._attack_elapsed < 0.0 and plant._animation.current_animation in [&"idle", &"idle2", &"idle3"], "live cancellation still restores native idle")
	plant.update_speed_factor(1.0, Character000Base.E_Influence_Speed_Factor.IceFreezeSpeed)
	for tick: int in range(240): # 真实解冻冷却结束后才能再次蓄电。
		await get_tree().physics_frame
		if plant._attack_elapsed >= 0.0:
			break
	if not _check(plant._attack_elapsed >= 0.0 and plant._animation.current_animation == &"attack", "electric plant naturally charges again after thaw"):
		return
	var restarted: Array[StringName] = [] # 场景销毁期间记录重新启动的动作。
	var player: AnimationPlayer = plant._animation # 只记录真正离树后重启的子播放器。
	player.animation_started.connect(func(clip: StringName) -> void:
		if not player.is_inside_tree():
			restarted.append(clip))
	# 同步卸载当前场景，从相同的蓄电帧进入退出通知。
	_game.get_parent().remove_child(_game)
	_game.free()
	await get_tree().process_frame
	_check(restarted.is_empty(), "battle exit never restarts a detached electric rig")


func _balls() -> Array[ElectricPeaProjectile]:
	var result: Array[ElectricPeaProjectile] = []
	for child: Node in _game.bullets.get_children():
		if child is ElectricPeaProjectile and not child.is_queued_for_deletion():
			result.append(child)
	return result
