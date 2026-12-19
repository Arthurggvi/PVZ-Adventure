## 原生源株动作事务：无目标准备、真实吞噬、落地消耗、装备竞争和换相位续播。
extends "res://tests/adventure/test_school_combat_tasks.gd"
const State = PhaseTargetAction.State
const Bucket = CharacterRegistry.ZombieType.Z005Bucket

func _iron(row: int, col: int) -> Zombie000Base:
	var cell: PlantCell = _game.board.cell_at(Vector2i(row,col))
	var zombie: Zombie000Base = _game.zombie_manager.create_skill_zombie(Bucket, row, cell.get_spawn_global_position().x)
	zombie.hp_component.max_hp = 100000
	zombie.hp_component.curr_hp = 100000
	zombie.move_component.set_process(false)
	zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	return zombie

func _gate(plant: Plant000Base) -> PhaseTargetAction:
	return plant.get_node("PhaseTargetAction") as PhaseTargetAction

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("school_phase_20261202"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-action-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "new profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_action")
	_runtime.remaining = 60.0
	var chomper := _place(Species.P007Chomper, 0, 3) as Plant007Chomper
	var squash := _place(Species.P018Squash, 2, 4) as Plant018Squash
	var magnet := _place(Species.P032MagnetShroom, 5, 4) as Plant032MagnetShroom
	var competitor := _place(Species.P032MagnetShroom, 5, 3) as Plant032MagnetShroom
	if not _check(is_instance_valid(chomper) and is_instance_valid(squash) and is_instance_valid(magnet) and is_instance_valid(competitor), "real target actors placed"):
		get_tree().quit(1)
		return
	var prey: Zombie000Base = _enemy(0, 3)
	var victim: Zombie000Base = _enemy(2, 4)
	var iron: Zombie000Base = _iron(5,5)
	for zombie: Zombie000Base in [prey,victim]:
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var armor: int = iron.hp_component.curr_hp_armor1
	await _frames(20)
	for plant: Plant000Base in [chomper,squash,magnet,competitor]:
		_check(_gate(plant).state == State.PREPARED, "one prepared credential " + plant.name)
	_check(not chomper.is_bite and not chomper.is_chewing and not squash.is_attack, "no blind animation consumption")
	_check(iron.hp_component.curr_hp_armor1 == armor and not iron.iron_node.is_be_magnet, "mist iron not claimed")
	_check(not magnet.magnet_component.cycle.absorb(magnet.magnet_component,magnet,_game), "closed window rejects direct equipment claim")
	_check(chomper.detect_component.enemy_can_be_attacked == null and squash.detect_component.enemy_can_be_attacked == null, "no active target cache")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM), "film ready")
	await _frames(10)
	_check(chomper.is_bite or chomper.is_chewing, "real prepared bite began")
	_check(squash.is_attack, "real prepared squash began")
	_check(chomper.detect_component.enemy_can_be_attacked == null and squash.detect_component.enemy_can_be_attacked == null, "film only transient target selection")
	var claims: int = magnet.magnet_component.cycle.items.size() + competitor.magnet_component.cycle.items.size()
	_check(claims == 1 and iron.iron_type == Zombie000Base.IronType.Null, "two magnets claim real iron exactly once")
	var winner: Plant032MagnetShroom = magnet if magnet.magnet_component.is_attack_cd else competitor
	var loser: Plant032MagnetShroom = competitor if winner == magnet else magnet
	_check(_gate(loser).state == State.PREPARED and loser.magnet_component.attack_cd_timer.is_stopped(), "no equipment means no cooldown consumed")
	# 在动作尚未结束时截断胶片，检查冻结位置与动作许可；不伪造动画回调。
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "early return to black")
	if is_instance_valid(squash) and not squash.is_death:
		var held: Vector2 = squash.global_position
		await _frames(18)
		_check(squash.global_position.is_equal_approx(held) and _gate(squash).holds_animation(), "committed squash pose and tween suspend")
	_check(iron.iron_type == Zombie000Base.IronType.Null, "claimed equipment not restored or re-claimed")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM), "committed actions resume in film")
	await _frames(170)
	_check(not is_instance_valid(prey) or prey.is_death, "native real swallow")
	_check(chomper.is_chewing and not chomper.chew_timer.is_stopped(), "only real swallow starts digestion")
	_check(not is_instance_valid(squash) or squash.is_death, "native squash retires once")
	_check(victim.hp_component.curr_hp <= 98200, "real native squash landing damage")
	_check(_gate(loser).state == State.PREPARED and not loser.magnet_component.is_attack_cd, "unspent credential persists while no real iron")
	# 新磁力菇在胶片不能凭空生产凭证。
	var fresh := _place(Species.P032MagnetShroom, 4, 2) as Plant032MagnetShroom
	var new_iron: Zombie000Base = _iron(4,2)
	await _frames(8)
	_check(_gate(fresh).state == State.EMPTY, "new film source cannot prepare")
	# 在新相位、武器替换后不得继承旧回调的无目标能力声明。
	var pea: Plant000Base = _place(PEA, 1, 1)
	var attack: AttackComponentBulletBase = pea.get_node("AttackComponent")
	_check(attack.supports_unbound_phase_charge(), "native fixed payload capability")
	attack.install_shoot_override(_dummy, AttackComponentBulletBase.PayloadTargetRequirement.UNBOUND)
	_check(attack.supports_unbound_phase_charge(), "explicit override capability")
	attack.shoot_override = _dummy_other
	_check(not attack.supports_unbound_phase_charge(), "replaced override cannot inherit old capability")
	attack.shoot_override = Callable()
	_check(attack.supports_unbound_phase_charge(), "native capability restored")
	print("SCHOOL_TARGET_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _dummy() -> void:
	pass
func _dummy_other() -> void:
	pass
