## 真实相位场景的原生步幅对照；不使用 ori_speed 自证 Ground 的速度。
extends "res://tests/adventure/test_school_dual_phase.gd"

const Species = CharacterRegistry.ZombieType
const Factor = Character000Base.E_Influence_Speed_Factor
const FIXED_FRAMES: int = 120
const SAMPLE_WINDOWS: int = 6
var _actors: Array[Zombie000Base] = []
var _starts: Array[float] = []

func _spawn_kind(kind: CharacterRegistry.ZombieType, lane: int, tier: StringName = &"") -> Zombie000Base:
	var cell: PlantCell = _game.board.cell_at(Vector2i(lane, 8))
	var zombie: Zombie000Base = _game.zombie_manager.create_skill_zombie(kind, lane, cell.get_spawn_global_position().x, tier)
	if is_instance_valid(zombie):
		zombie.update_speed_factor(1.0, Factor.InitRandomSpeed)
		zombie.move_component.set_move_rate_source(zombie.move_component.get_instance_id(), 1.0)
	return zombie

func _mark() -> void:
	_starts.clear()
	for actor: Zombie000Base in _actors:
		_starts.append(actor.position.x)

func _distances() -> Array[float]:
	var output: Array[float] = []
	for i: int in range(_actors.size()):
		output.append(_starts[i] - _actors[i].position.x)
	return output

func _reset() -> void:
	for actor: Zombie000Base in _actors:
		var cell: PlantCell = _game.board.cell_at(Vector2i(actor.lane, 8))
		actor.global_position.x = cell.get_spawn_global_position().x
		actor.move_component.update_previous_ground_global_x()

func _measure() -> Array[float]:
	var total: Array[float] = []
	total.resize(_actors.size())
	total.fill(0.0)
	for window: int in range(SAMPLE_WINDOWS):
		_reset()
		_mark()
		await _frames(FIXED_FRAMES)
		var part: Array[float] = _distances()
		for i: int in range(total.size()):
			total[i] += part[i]
	return total

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("school_phase_20261202"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-mist-speed-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "new profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"mist_speed")
	_runtime.remaining = 60.0
	var kinds: Array[CharacterRegistry.ZombieType] = [Species.Z001Norm, Species.Z003Cone, Species.Z004PoleVaulter,
		Species.Z005Bucket, Species.Z006Paper, Species.Z008Football, Species.Z022Ladder, Species.Z024Gargantuar,
		Species.Z025Imp, Species.Z026AllStar, Species.Z023Catapult, Species.Z019Pogo]
	for i: int in range(kinds.size()):
		var zombie: Zombie000Base = _spawn_kind(kinds[i], i % 6)
		if not _check(is_instance_valid(zombie), "spawn native " + str(kinds[i])):
			get_tree().quit(1)
			return
		_actors.append(zombie)
	await _frames(30)
	_reset()
	var expected: Array[float] = []
	for actor: Zombie000Base in _actors:
		var speed: float = actor.move_component.get_uncontrolled_travel_speed()
		expected.append(speed)
		_check(speed > 0.0, "native locomotion source " + str(actor.zombie_type))
		if actor.move_component.move_mode == MoveComponent.E_MoveMode.Ground:
			_check(not actor.move_component._native_stride.selected_clip().is_empty(), "authored ground clip resolved")
	var seconds: float = float(FIXED_FRAMES * SAMPLE_WINDOWS) / 60.0
	var mist: Array[float] = await _measure()
	for i: int in range(_actors.size()):
		var actor: Zombie000Base = _actors[i]
		_check(absf(mist[i] - expected[i] * 0.8 * seconds) < 2.5, "actual mist displacement " + str(actor.zombie_type))
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM), "film active")
	_runtime.remaining = 60.0
	await _frames(30)
	var film: Array[float] = await _measure()
	for i: int in range(_actors.size()):
		var actor: Zombie000Base = _actors[i]
		var ratio: float = mist[i] / maxf(film[i], 0.001)
		print("MIST_SPEED ", actor.zombie_type, " nominal=", expected[i], " film=", film[i]/seconds, " mist=", mist[i]/seconds, " ratio=", ratio)
		# Root stride has authored step oscillation and cycle rebase; compare full moving interval.
		var tolerance: float = 0.09 if actor.move_component.move_mode == MoveComponent.E_MoveMode.Ground else 0.025
		_check(absf(ratio - 0.8) <= tolerance, "measured native free movement ratio " + str(actor.zombie_type))
	var pole: Zombie000Base = _actors[2]
	var paper: Zombie000Base = _actors[4]
	var run: float = pole.move_component.get_uncontrolled_travel_speed()
	var calm: float = paper.move_component.get_uncontrolled_travel_speed()
	var p: AnimationNodeStateMachinePlayback = pole.get_node("AnimationTree").get("parameters/StateMachine/playback")
	var n: AnimationNodeStateMachinePlayback = paper.get_node("AnimationTree").get("parameters/StateMachine/playback")
	p.start(&"Zombie_polevaulter_walk")
	n.start(&"paper_gasp")
	await _frames(18)
	var after_pole: float = pole.move_component.get_uncontrolled_travel_speed()
	var after_paper: float = paper.move_component.get_uncontrolled_travel_speed()
	print("MIST_STANCE run=", run, " spent=", after_pole, " calm=", calm, " rage=", after_paper)
	_check(after_pole < run and after_pole > 0.0, "native run and spent stance differ")
	_check(absf(after_paper / calm - 2.0) < 0.01, "nested paper rage native time scale")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "return to mist")
	# Direct one-step verification isolates modifiers and prevents the old formula from self-validating.
	var norm: Zombie000Base = _actors[0]
	var base: float = norm.move_component.get_uncontrolled_travel_speed()
	norm.update_speed_factor(1.25, Factor.AdventureTierStance)
	norm.update_speed_factor(0.0, Factor.IceFreezeSpeed)
	norm.update_speed_factor(0.0, Factor.ForcedAirborne)
	norm.set_action_speedup(123456, 1.2)
	var boosted: float = norm.move_component.get_uncontrolled_travel_speed()
	_check(absf(boosted/base-1.5) < 0.001, "tier and action acceleration once, controls ignored")
	var x: float = norm.position.x
	norm.move_component._process(0.25)
	_check(absf(x-norm.position.x-base*1.5*0.8*0.25) < 0.001, "actual step applies 0.8 once")
	var star: Zombie000Base = _actors[9]
	var charge: float = star.move_component.get_uncontrolled_travel_speed()
	star.move_component.update_only_move_speed(0.0)
	_check(is_equal_approx(star.move_component.get_uncontrolled_travel_speed(),charge), "temporary self stop preserves speed-mode travel")
	star.move_component.update_only_move_speed(0.64)
	_check(absf(star.move_component.get_uncontrolled_travel_speed()/charge-0.32) < 0.001, "spent charge uses native 0.64 multiplier")
	# 固定结构与临时动作停顿不同：原生组件永久禁用时不允许无碰撞步速。
	star.move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	_check(is_zero_approx(star.move_component.get_uncontrolled_travel_speed()), "explicit disabled native locomotion remains stationary")
	star.move_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
	# 速度模式保留既有控制，黑白临时忽略，胶片恢复正确 curr_speed 而非过期倍率。
	var moving: Zombie000Base = _actors[10]
	moving.set_action_slowdown(777123, 0.5) # mist rejects fresh negative effect
	_check(is_equal_approx(moving.action_rate(), 1.0), "mist rejects new action slowdown")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM), "film for control restoration")
	moving.set_action_slowdown(777123, 0.5)
	var slowed: float = moving.move_component.get_speed_mode_speed()
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "mist temporarily suppresses action control")
	_check(is_equal_approx(moving.action_rate(),1.0) and moving.move_component.get_uncontrolled_travel_speed() > slowed, "mist unfreezes action speed without deleting source")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM), "film restores previous action control")
	_check(is_equal_approx(moving.move_component.get_speed_mode_speed(),slowed), "speed mode restores existing control exactly")
	print("SCHOOL_MIST_SPEED_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
