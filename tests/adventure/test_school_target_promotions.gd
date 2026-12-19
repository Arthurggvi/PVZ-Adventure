## 真实转职的独立执行器跨相位：窝瓜王连续落地、磁力菇消化回调与装备价值。
extends "res://tests/adventure/test_school_target_actions.gd"

func _king_executor() -> AdventureSquashAttack:
	for child: Node in _game.bombs.get_children():
		if child is AdventureSquashAttack:
			return child
	return null

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("school_phase_20261202"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-target-promotions-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "new profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_target_promotions")
	_runtime.remaining = 60.0
	var king := _place(Species.P018Squash, 1, 4, ["promotion_squash_rapid","promotion_squash_resentment","promotion_squash_king","promotion_squash_leader"]) as Plant018Squash
	var magnet := _place(Species.P032MagnetShroom, 5, 3, ["promotion_magnet_flux","promotion_magnet_slingshot","promotion_magnet_conversion"]) as Plant032MagnetShroom
	var wall: Plant000Base = _place(WALL, 5, 4)
	if not _check(is_instance_valid(king) and is_instance_valid(magnet) and is_instance_valid(wall), "real promoted cards placed"):
		get_tree().quit(1)
		return
	var iron: Zombie000Base = _iron(5,5)
	var target: Zombie000Base = _enemy(1,4)
	target.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await _frames(15)
	_check(_gate(king).state == State.PREPARED and _gate(magnet).state == State.PREPARED, "promoted sources prepared without target")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM), "film ready")
	var exec: AdventureSquashAttack = null
	for index: int in range(120):
		exec = _king_executor()
		if is_instance_valid(exec):
			break
		await _frames(1)
	if not _check(is_instance_valid(exec), "king transferred native attack to battle"):
		get_tree().quit(1)
		return
	_check(not is_instance_valid(king) or king.is_death, "king source consumed")
	_check(magnet.magnet_component.is_attack_cd and magnet.magnet_component.cycle.items.size() == 1, "promoted magnet real batch")
	var durability: int = magnet.magnet_component.cycle.items[0].hp
	magnet.magnet_component.attack_cd_timer.start_scaled(0.85)
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "early return during committed king and iron digestion")
	if not _check(is_instance_valid(exec), "king survives cut into black"):
		get_tree().quit(1)
		return
	var elapsed: float = exec._elapsed
	var hp: int = target.hp_component.curr_hp
	await _frames(70)
	_check(is_instance_valid(exec) and is_equal_approx(exec._elapsed, elapsed) and target.hp_component.curr_hp == hp, "king coroutine and damage clock frozen")
	_check(exec.process_mode == Node.PROCESS_MODE_DISABLED, "shared execution participant suspended")
	_check(magnet.magnet_component.attack_cd_timer.is_stopped() and magnet.magnet_component.cycle.items.size() == 1 and _gate(magnet).state == State.EXECUTING, "expired iron digestion waits for committed execution")
	_check(wall.hp_component.bonus_armor == 0, "no early armor conversion in black")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM), "resume promoted effects")
	await _frames(160)
	_check(not is_instance_valid(exec), "king finishes remaining native drops")
	_check(target.hp_component.curr_hp < hp, "remaining king damage resumes")
	_check(magnet.magnet_component.cycle.items.is_empty() and not magnet.magnet_component.is_attack_cd, "iron batch consumed once")
	_check(wall.hp_component.bonus_armor == durability and durability > 0, "conversion uses exactly claimed durability")
	_check(not is_instance_valid(iron) or iron.iron_type == Zombie000Base.IronType.Null, "original iron never restored")
	print("SCHOOL_TARGET_PROMOTION_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
