## 真实闪电芦苇离手快照、折射和独立源株生命周期。
extends "res://tests/adventure/test_school_combat_tasks.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("school_phase_20261202"), "isolated profile"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-reed-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "new profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_reed")
	_runtime.remaining = 60.0
	var reed: Plant000Base = _place(Species.P050LightningReed, 2, 1)
	if not _check(is_instance_valid(reed), "native reed planted"):
		get_tree().quit(1)
		return
	var enemies: Array[Zombie000Base] = [_enemy(2,4), _enemy(2,5), _enemy(3,4)]
	await _frames(150)
	var queue = _runtime.combat_queue
	var pending: int = queue.pending_count()
	_check(pending >= 1, "reed windup commits native discharge")
	for enemy: Zombie000Base in enemies:
		_check(enemy.hp_component.curr_hp == 100000, "monochrome does not electrocute")
	reed.be_shovel_kill()
	_check(await _wait_settle(Runtime.Phase.FILM), "shovel switches phase")
	await _frames(90)
	_check(not is_instance_valid(reed) or reed.is_death, "source retired")
	_check(queue.pending_count() == 0 and queue.released_count == pending, "each committed reed task consumed once")
	for enemy: Zombie000Base in enemies:
		_check(enemy.hp_component.curr_hp < 100000, "real native first hit or bounce after source retirement")
	_check(is_instance_valid(_game.bullets.get_node_or_null("LightningReedEffectPool")), "native lightning presentation pool")
	print("SCHOOL_REED_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
