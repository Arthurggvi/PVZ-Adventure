## 原生与集中直射在同一正式战场的命中、冻结、回退及结算对照。
extends "res://tests/adventure/test_school_dual_phase.gd"

const Param = Bullet000NormBase.E_InitParasAttr
const PeaScene: PackedScene = preload("res://scenes/bullet/bullet_001_pea.tscn")

func _run() -> void:
	var path: String = OS.get_user_data_dir().replace("\\", "/").to_lower()
	if not _check(path.contains("/_review/school_phase_20261205/"), "isolated data"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "compact-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "isolated profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_compact_equivalence")
	_runtime.remaining = 60.0
	_runtime.request_switch()
	if not _check(await _wait_settle(Runtime.Phase.FILM), "film active"):
		get_tree().quit(1)
		return
	_runtime.remaining = 60.0
	var compact = _runtime.payload_buffer.compact
	for reverse: bool in [false, true]:
		var a: Zombie000Base = _cone(0 if not reverse else 2)
		var b: Zombie000Base = _cone(1 if not reverse else 3)
		await _frames(3)
		var initial_a: Vector2i = _hp(a)
		var initial_b: Vector2i = _hp(b)
		var dir: Vector2 = Vector2.LEFT if reverse else Vector2.RIGHT
		var a_params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = _params(a, dir)
		var b_params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = _params(b, dir)
		var before_hits: int = compact.hit_count
		for i: int in range(3):
			var native := PeaScene.instantiate() as BulletLinear000Base
			native.init_bullet(a_params)
			_game.bullets.add_child(native)
			_check(compact.admit(_payload(b_params)), "ordinary pea accepted into compact backend")
		await _frames(25)
		var native_loss: Vector2i = initial_a - _hp(a)
		var compact_loss: Vector2i = initial_b - _hp(b)
		print("COMPACT_DAMAGE reverse=", reverse, " native=", native_loss, " compact=", compact_loss)
		_check(compact.hit_count - before_hits == 3 and native_loss == compact_loss and native_loss.x + native_loss.y > 0, "each shot matches native body and armor loss")
	# 在无命中位置留下真实集中弹，验证渲染位置与逻辑数据一致。
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {
		Param.BulletLane: 4, Param.Position: Vector2(300, 520), Param.Direction: Vector2.RIGHT,
		Param.IsActivateLane: true, Param.CanAttackZombieState: 1, Param.DamageMultiplier: 1.0}
	_check(compact.admit(_payload(params)), "free flight admitted")
	await _frames(3)
	# SceneTreeTimer 在显示帧节点处理后触发；Headless 验证提交的数据，图形版验证真实实例。
	await get_tree().create_timer(0.0, false, false).timeout
	var flight = compact._rows[4][0]
	var lane_art = compact._art._lanes[4]
	var shown: Vector2 = Vector2(lane_art.body_data[3], lane_art.body_data[7])
	if DisplayServer.get_name() != "headless":
		shown = lane_art.body.multimesh.get_instance_transform_2d(0).origin
	_check(shown.is_equal_approx(flight.position), "batched native texture follows latest logical position after display submission")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "freeze flight")
	var frozen: Vector2 = flight.position
	await _frames(10)
	_check(flight.position.is_equal_approx(frozen), "data flight position remains frozen")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM), "resume flight")
	await _frames(4)
	_check(flight.position.x > frozen.x, "same data flight resumes")
	# 新增其他行真实火炬不得造成全场回退。
	var torch: Plant000Base = _game.board.cell_at(Vector2i(5, 7)).create_plant(CharacterRegistry.PlantType.P023TorchWood, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)
	_check(is_instance_valid(torch), "native torchwood enters")
	var old_fallback: int = compact.fallback_count
	await _frames(3)
	_check(compact.count() == 1 and compact.fallback_count == old_fallback, "unrelated torchwood never restores unrelated compact flight")
	print("SCHOOL_COMPACT_RESULT failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _cone(row: int) -> Zombie000Base:
	var cell: PlantCell = _game.board.cell_at(Vector2i(row, 6))
	var zombie: Zombie000Base = _game.zombie_manager.create_skill_zombie(CharacterRegistry.ZombieType.Z003Cone, row, cell.get_spawn_global_position().x)
	zombie.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
	return zombie

func _hp(zombie: Zombie000Base) -> Vector2i:
	var hp := zombie.hp_component as HpComponentZombie
	return Vector2i(hp.curr_hp, hp.curr_hp_armor1)

func _params(target: Zombie000Base, dir: Vector2) -> Dictionary[Bullet000NormBase.E_InitParasAttr, Variant]:
	var point: Vector2 = target.hurt_box_component.hurt_box_real.global_position - dir * 50.0
	return {Param.BulletLane: target.lane, Param.Position: _game.bullets.to_local(point), Param.Direction: dir,
		Param.IsActivateLane: true, Param.CanAttackZombieState: 1, Param.DamageMultiplier: 1.0}

func _payload(params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant]) -> PhaseAttackPayload:
	var data := PhaseAttackPayload.new()
	data.scene = PeaScene
	data.parameters = params.duplicate()
	data.aim = PhaseAttackPayload.Aim.FIXED
	return data
