## 真实接触契约的验收：黑白只准备，胶片只兑现，不持有角色目标引用。
extends "res://tests/adventure/test_school_combat_tasks.gd"

const MINE = CharacterRegistry.PlantType.P005PotatoMine
const SPIKE = CharacterRegistry.PlantType.P022Caltrop
const ROCK = CharacterRegistry.PlantType.P047SpikeRock

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("school_phase_20261202"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-contact-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "new profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_contact")
	_runtime.remaining = 60.0
	var mine := _place(MINE, 0, 3) as Plant005PotatoMine
	var spike := _place(SPIKE, 2, 4) as Plant022Caltrop
	var base := _place(SPIKE, 3, 4)
	await _frames(4)
	var rock := _place(ROCK, 3, 4) as Plant047SpikeRock
	if not _check(is_instance_valid(mine) and is_instance_valid(spike) and is_instance_valid(rock), "native mine spike and upgrade placed"):
		get_tree().quit(1)
		return
	mine.set_prepare_time(0.15)
	var a: Zombie000Base = _enemy(0, 3)
	var b: Zombie000Base = _enemy(2, 4)
	var c: Zombie000Base = _enemy(3, 4)
	var outside: Zombie000Base = _enemy(5, 4)
	await _frames(170)
	var queue = _runtime.combat_queue
	var pending: int = queue.pending_count()
	var lease: int = _runtime.battle_lease.generation
	_check(mine.is_armed_for_digger() and not mine.bomb_component.is_bomb, "armed mine passes intangible contact without consumption")
	var visual: BombEffectBase = mine.bomb_component.bomb_effect
	_check(not mine.bomb_component.bomb_once() and not mine.bomb_component.is_bomb and visual.get_parent() == mine.bomb_component, "rejected contact commit preserves fuse and owned visual")
	_check(pending >= 3, "native spike animation commits pulses; pending " + str(pending))
	for actor: Zombie000Base in [a,b,c,outside]:
		_check(actor.hp_component.curr_hp == 100000, "no black-white contact damage")
	_check(not spike.phase_allows_aim() and not mine.phase_allows_aim(), "no active aim permission during preparation")
	_check(spike.detect_component.enemy_can_be_attacked == null and mine.detect_component.enemy_can_be_attacked == null, "no cached enemy during preparation")
	_check(spike.detect_component.phase_contact_targets().is_empty(), "contact query closed before film")
	_check(_runtime.request_switch(), "request real transition")
	_check(await _wait_settle(Runtime.Phase.FILM), "film execution ready")
	await _frames(15)
	_check(_runtime.battle_lease.generation == lease, "phase changes preserve shared battle lease")
	_check(not is_instance_valid(mine) or mine.is_death, "real mine contact consumes armed trap")
	_check(a.hp_component.curr_hp <= 98200, "mine original blast damages actual target")
	_check(b.hp_component.curr_hp < 100000 and c.hp_component.curr_hp < 100000, "both spike types execute committed pulse")
	_check(outside.hp_component.curr_hp == 100000, "no cross-row contact")
	_check(queue.pending_count() == 0, "committed pulses consumed")
	_check(not spike.phase_allows_attack() and not spike.phase_allows_aim() and spike.detect_component.enemy_can_be_attacked == null, "film plant does not aim or produce")
	_check(not spike.detect_component.phase_contact_targets().is_empty(), "independent contact probe reads actual overlap")
	var after: int = b.hp_component.curr_hp
	await _frames(60)
	_check(b.hp_component.curr_hp == after and queue.pending_count() == 0, "film does not generate extra spike attacks")
	var new_mine := _place(MINE, 4, 3) as Plant005PotatoMine
	if _check(is_instance_valid(new_mine), "new mine in film"):
		new_mine.set_prepare_time(0.25)
		var left: float = new_mine.prepare_timer.get_base_time_left()
		await _frames(40)
		_check(new_mine.prepare_timer.phase_paused and is_equal_approx(new_mine.prepare_timer.get_base_time_left(), left) and not new_mine.is_armed_for_digger(), "new mine preparation pauses in film")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "return black white")
	await _frames(100)
	_check(is_instance_valid(new_mine) and new_mine.is_armed_for_digger(), "mine preparation resumes")
	# 同一租约同时废弃两个缓冲；不需要真实改写正式关卡或玩家存档。
	var pea: Plant000Base = _place(PEA, 1, 1)
	await _frames(150)
	_check(_runtime.payload_buffer.pending_count() > 0 and queue.pending_count() > 0, "both queues own old lease")
	var old_round: int = _game.curr_game_round
	var old_ticket: int = _runtime.battle_lease.generation
	_game.curr_game_round = old_round + 1
	_runtime.battle_lease.synchronize()
	_check(_runtime.battle_lease.generation > old_ticket and not _runtime.battle_lease.is_active(old_ticket), "round invalidates previous lease")
	_check(queue.pending_count() == 0 and _runtime.payload_buffer.pending_count() == 0, "one lease invalidation clears both queues")
	_game.curr_game_round = old_round
	_runtime.battle_lease.synchronize()
	print("SCHOOL_CONTACT_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
