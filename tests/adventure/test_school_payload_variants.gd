## 学校真实多弹口、投手及待发预算验收；不修改正式档案或关卡配置。
extends "res://tests/adventure/test_school_dual_phase.gd"

const Species = CharacterRegistry.PlantType
const Param = Bullet000NormBase.E_InitParasAttr

func _place(species: CharacterRegistry.PlantType, row: int, col: int) -> Plant000Base:
	return _game.board.cell_at(Vector2i(row, col)).create_plant(species, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)

func _run() -> void:
	var parallel_profile: bool = OS.get_user_data_dir().replace("\\", "/").to_lower().contains("/_review/school_phase_20261205/")
	if not _check(parallel_profile or OS.get_user_data_dir().contains("school_phase_20261202"), "isolated user directory"):
		get_tree().quit(2)
		return
	if parallel_profile:
		if not _check(Global.start_profile_services(), "isolated profile services"):
			get_tree().quit(2)
			return
	Global.save_service.stop_autosave()
	var user: String = "school-variants-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "isolated profile loaded"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_variants")
	_runtime.remaining = 60.0
	var three: Plant000Base = _place(Species.P019ThreePeater, 2, 2)
	var split: Plant000Base = _place(Species.P029SplitPea, 4, 2)
	var star: Plant000Base = _place(Species.P030StarFruit, 0, 2)
	var cactus: Plant000Base = _place(Species.P027Cactus, 5, 2)
	var corn: Plant000Base = _place(Species.P035CornPult, 1, 0)
	var melon: Plant000Base = _place(Species.P040MelonPult, 3, 0)
	var actors: Array[Plant000Base] = [three, split, star, cactus, corn, melon]
	for plant: Plant000Base in actors:
		if not _check(is_instance_valid(plant), "native variant placed"):
			get_tree().quit(1)
			return
	var zombie: Zombie000Base = _spawn(2, 10)
	zombie.hp_component.max_hp = 100000
	zombie.hp_component.curr_hp = 100000
	await _frames(300)
	var buffer = _runtime.payload_buffer
	var lanes: Dictionary[int, int] = {}
	var rear: int = 0
	var entry_count: int = 0
	var needles: int = 0
	var corn_count: int = 0
	var melon_count: int = 0
	var star_count: int = 0
	for payload: PhaseAttackPayload in buffer._pending:
		var lane: int = payload.parameters[Param.BulletLane]
		var direction: Vector2 = payload.parameters[Param.Direction]
		var path: String = payload.scene.resource_path
		if is_finite(payload.entry_y):
			lanes[lane] = lanes.get(lane, 0) + 1
			entry_count += 1
		if lane == split.lane and direction.x < -0.1:
			rear += 1
		if path.contains("007_cactus"):
			needles += 1
		if path.contains("010_corn") or path.contains("011_butter"):
			corn_count += 1
		if path.contains("012_melon"):
			melon_count += 1
		if path.contains("008_star") and payload.parameters.get(Param.NativeStarExit, false):
			star_count += 1
	_check(entry_count > 0 and lanes.has(1) and lanes.has(3), "threepeater native lane transitions stored")
	_check(rear > 0, "split pea independently charges rear shots")
	_check(needles > 0, "cactus ground needles stored")
	_check(corn_count > 0 and melon_count > 0, "native corn and melon deferred")
	var frozen_stars: int = 0
	for bullet: Bullet000NormBase in _native_bullets():
		if bullet is Bullet008Star and bullet.phase_suspended:
			frozen_stars += 1
	_check(star_count >= 5 and frozen_stars == 0, "starfruit five rays stored as data without frozen physics nodes")
	_check(buffer._art.get_child_count() <= _game.board.lanes.size(), "at most one stored canvas per lane")
	# 制造待发高密度但不伪造植物状态，验证原生场景实例化预算。
	var attack: AttackComponentBulletBase = split.get_node("AttackComponent")
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = attack.get_bullet_paras(attack.markers_2d_bullet[0].global_position, Vector2.RIGHT)
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet001Pea)
	for i: int in range(160):
		_runtime.store_native_projectile(scene, params, PhaseAttackPayload.Aim.FIXED)
	var queued: int = buffer.pending_count()
	var released_before: int = buffer.released_count
	split.be_shovel_kill() # 源株铲除也是切换入口，已离手载荷不得消失。
	var last: int = buffer.released_count
	var max_step: int = 0
	for i: int in range(120):
		await get_tree().physics_frame
		max_step = maxi(max_step, buffer.released_count - last)
		last = buffer.released_count
		if _runtime.phase == Runtime.Phase.FILM and not _runtime.transitioning:
			break
	_check(_runtime.phase == Runtime.Phase.FILM and not _runtime.transitioning, "source shovel commits film")
	_check(buffer.pending_count() == 0 and buffer.released_count - released_before >= queued, "all queued attacks survive source death")
	_check(max_step <= buffer.RELEASE_PER_STEP and max_step > 0, "bounded release per physics step")
	var restored_stars: int = 0
	for bullet: Bullet000NormBase in _native_bullets():
		if bullet is Bullet008Star and bullet._native_exit and is_instance_valid(bullet._exit_visual):
			restored_stars += 1
	_check(restored_stars > 0, "released starfruit restores native shared exit visual")
	_check(zombie.hp_component.curr_hp < 100000 or not _native_bullets().is_empty(), "real released projectiles or damage")
	print("SCHOOL_VARIANTS queued=", queued, " released=", buffer.released_count - released_before, " max_step=", max_step, " stars=", star_count)
	# 选择仍在飞行的直射弹，下一次黑白保持真实飞行位置。
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "return to monochrome")
	var active: Bullet000NormBase = null
	for bullet: Bullet000NormBase in _native_bullets():
		if bullet is BulletLinear000Base:
			active = bullet
			break
	if _check(is_instance_valid(active) and active.phase_suspended, "in-flight projectile suspends"):
		var frozen: Vector2 = active.global_position
		var hit_count: int = active.curr_attack_num
		await _frames(12)
		_check(is_instance_valid(active) and active.global_position.is_equal_approx(frozen) and active.curr_attack_num == hit_count, "frozen trajectory and impact count retained")
	print("SCHOOL_VARIANTS_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
