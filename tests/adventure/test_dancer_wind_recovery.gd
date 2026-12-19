## Regression: dance-group movement must recover after an offscreen ground gust.
extends "res://tests/adventure/test_blover_promotions.gd"

const MoveFactor = MoveComponent.E_MoveFactor
const DanceStatus = JacksonStateMachine.E_JacksonStatus
const Z = CharacterRegistry.ZombieType

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("blover-audit"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _standalone()
		await _clear()
		await _linked()
		await _clear()
	print("DANCER_WIND_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _dance_spawn(kind: CharacterRegistry.ZombieType, row: int, callback: Callable = Callable()) -> Zombie009Jackson:
	var cell: PlantCell = _at(row, 7)
	return _game.zombie_manager.create_norm_zombie(kind, _game.zombie_manager.all_zombie_rows[row], {
		Zombie000Base.E_ZInitAttr.Lane: row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
	}, cell.get_spawn_global_position(), callback) as Zombie009Jackson

func _standalone() -> void:
	var dancer := _dance_spawn(Z.Z010Dancer, 0) as Zombie010Dancer
	if not _check(is_instance_valid(dancer), "standalone dancer created"):
		return
	await _frames(3)
	var manager: JacksonManager = dancer.jackson_manager
	await _gust_and_return(dancer)
	_check(manager.zombie_dancers_is_norm[0], "standalone slot recovered")
	if is_instance_valid(dancer):
		# Separate local holds must not be accidentally released by a finished gust.
		dancer.move_component.update_move_factor(true, MoveFactor.IsDisable)
		dancer.move_component.update_move_factor(true, MoveFactor.IsCharacter)
		dancer.move_component.update_move_factor(false, MoveFactor.IsCharacter)
		_check(not manager.zombie_dancers_is_norm[0], "independent hold preserved")
		dancer.move_component.update_move_factor(false, MoveFactor.IsDisable)
		_check(manager.zombie_dancers_is_norm[0], "last local hold released")
		# Native damage/death must remove the returned enemy from victory accounting.
		dancer.hp_component.Hp_loss_death(false)
		_check(dancer.is_death and not _game.zombie_manager.all_zombies_1d.has(dancer), "native death clears active enemy registration")

func _linked() -> void:
	var leader := _dance_spawn(Z.Z009Jackson, 1)
	if not _check(is_instance_valid(leader), "leader created"):
		return
	await _frames(3)
	var manager: JacksonManager = leader.jackson_manager
	manager.start_anim()
	leader.state_machine.change_jackson_anim_status(DanceStatus.Enter, DanceStatus.Norm)
	var dancer := _dance_spawn(Z.Z010Dancer, 0, manager.call_dancer_init.bind(0)) as Zombie010Dancer
	if not _check(is_instance_valid(dancer), "linked dancer created"):
		return
	if not _check(await _until(func() -> bool: return dancer.state_machine.curr_jackson_status == DanceStatus.Norm, 240), "summoned dancer finishes rise"):
		return
	await _gust_and_return(dancer)
	_check(manager.zombie_dancers_is_norm[0], "linked slot recovered")
	_check(leader.move_component.is_move, "leader not locked by recovered member")
	# A real member stop propagates, and removing that member releases the group.
	dancer.move_component.update_move_factor(true, MoveFactor.IsDisable)
	_check(not leader.move_component.is_move, "linked stop still coordinates group")
	dancer.retire_from_battle()
	await _frames(3)
	_check(leader.move_component.is_move and manager.zombie_dancers[0] == null, "retirement releases membership and gate")
	var convert := _dance_spawn(Z.Z010Dancer, 0, manager.call_dancer_init.bind(3)) as Zombie010Dancer
	if not _check(is_instance_valid(convert), "second linked dancer created"):
		return
	if not _check(await _until(func() -> bool: return convert.state_machine.curr_jackson_status == DanceStatus.Norm, 240), "second dancer finishes rise"):
		return
	convert.be_hypno()
	var solo: JacksonManager = convert.jackson_manager
	_check(convert.dancer_id == 0 and solo.curr_master_id == 0 and solo.zombie_dancers[0] == convert, "hypnosis rebinds formation membership")
	convert.move_component.update_move_factor(true, MoveFactor.IsDisable)
	_check(not solo.zombie_dancers_is_norm[0] and manager.zombie_dancers_is_norm[3], "new group receives local hold only")
	convert.move_component.update_move_factor(false, MoveFactor.IsDisable)
	_check(solo.zombie_dancers_is_norm[0], "hypnotized dancer releases local hold")
	convert.retire_from_battle()
	await _frames(3)

func _gust_and_return(dancer: Zombie010Dancer) -> void:
	var manager: JacksonManager = dancer.jackson_manager
	var slot: int = dancer.dancer_id
	var width: float = _game.board.cell_width_at(dancer.global_position, dancer.lane)
	var right: float = AdventureZombieWindGust._visible_right(dancer)
	dancer.global_position.x = right - width * 0.5
	# 在真实风推期间解除攻击，普通水平外力不再占用舞阵移动门禁。
	dancer.attack_component.signal_change_is_attack.emit(true)
	var blover := _blover([])
	blover.blow_away_fog()
	if not _check(dancer.move_component.horizontal_forced_direction() > 0.0, "real gust accepted"):
		return
	dancer.attack_component.signal_change_is_attack.emit(false)
	_check(manager.zombie_dancers_is_norm[slot], "horizontal wind leaves formation movement available")
	await _frames(30)
	_check(not dancer.is_death and dancer.global_position.x > right, "ground dancer remains alive beyond view")
	_check(is_zero_approx(dancer.move_component.horizontal_forced_direction()), "gust ended")
	_check(manager.zombie_dancers_is_norm[slot] and dancer.move_component.is_move, "dance gate released without another attack event")
	_game.zombie_manager.set_zombie_death_over_view()
	_check(not dancer.is_death and _game.zombie_manager.all_zombies_1d.has(dancer), "retreated dancer stays registered")
	var returned: bool = await _until(func() -> bool: return dancer.hurt_box_component.is_in_battle_view(), 1800)
	_check(returned, "real dance stride returns into hittable view")
	if returned:
		_check(await _until(func() -> bool: return dancer.hurt_box_component.can_be_hit(), 60), "hit eligibility restored after re-entry")
