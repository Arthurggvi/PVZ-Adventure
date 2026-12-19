## 废弃学校：真实铲除、末敌死亡和结算暂停的相位边界回归。
extends "res://tests/adventure/test_school_dual_phase.gd"

const PayloadArt = preload("res://scripts/adventure/abandoned_school/phase_payload_art.gd")

func _run() -> void:
	# 与正式玩家档案严格隔离。
	var data_dir: String = OS.get_user_data_dir().replace("\\", "/").to_lower()
	if not _check(data_dir.contains("/_review/school_phase_20261205/"), "isolated data directory"):
		get_tree().quit(2)
		return
	if not _check(Global.start_profile_services(), "profile services"):
		get_tree().quit(2)
		return
	if "--school-core" in OS.get_cmdline_user_args():
		await super._run()
		return
	Global.save_service.stop_autosave()
	var user: String = "school-round-end-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "isolated profile loaded"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_round_end_test")
	_runtime.remaining = 60.0
	var director = _game.get_node("SchoolTemporalController")
	var display = director._display
	var era = director._transition
	# 四种提交边界均使用真实战场的一次性胜利入口。解除认领只用于隔离测试下一用例。
	for start_phase: Runtime.Phase in [Runtime.Phase.MONOCHROME, Runtime.Phase.FILM]:
		for after_commit: bool in [false, true]:
			if _runtime.phase != start_phase:
				_runtime.request_switch()
				if not _check(await _wait_settle(start_phase), "fixture reached phase"):
					get_tree().quit(1)
					return
			var wall: Plant000Base = _game.board.cell_at(Vector2i(2, 4)).create_plant(WALL, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)
			if not _check(is_instance_valid(wall), "real shovel target"):
				get_tree().quit(1)
				return
			wall.be_shovel_kill()
			for i: int in range(60):
				await get_tree().physics_frame
				if _runtime.transitioning and (era._swapped == after_commit) and float(display._uniform_cache.get(&"signal_loss", 0.0)) >= 0.99:
					break
			var label: String = "phase %d committed %s" % [start_phase, after_commit]
			_check(_runtime.transitioning and (era._swapped == after_commit) and float(display._uniform_cache.get(&"signal_loss", 0.0)) >= 0.99, label + " blackout reached")
			var committed_phase: Runtime.Phase = _runtime.phase
			var generation: int = _runtime.generation
			_check(_game.try_claim_round_end(), label + " claim accepted")
			get_tree().paused = true
			await _frames(4)
			_check(not display.visible and display._copy.copy_mode == BackBufferCopy.COPY_MODE_DISABLED and not display.is_processing_input(), label + " overlay and input released")
			_check(not _runtime.transitioning and _runtime.phase == committed_phase and _runtime.generation == generation, label + " stable phase retained")
			_check(not _runtime.request_switch(), label + " no late switch")
			_game._round_end_claimed = false
			get_tree().paused = false
			await _frames(4)
			_check(not director._round_suspended and display.visible == (committed_phase == Runtime.Phase.MONOCHROME), label + " continuation restored")
			_runtime.remaining = 60.0
	# 校验聚合只改表现，不丢失队列中任一实际载荷。
	_test_payload_groups()
	if _runtime.phase != Runtime.Phase.FILM:
		_runtime.request_switch()
		if not _check(await _wait_settle(Runtime.Phase.FILM), "film before final mower"):
			get_tree().quit(1)
			return
	var last: Zombie000Base = _spawn(2, 2)
	var plant: Plant000Base = _game.board.cell_at(Vector2i(2, 4)).create_plant(WALL, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)
	await _frames(3)
	if not _check(is_instance_valid(last) and is_instance_valid(plant) and _game.zombie_manager.curr_zombie_num == 1, "only one real zombie remains"):
		get_tree().quit(1)
		return
	plant.be_shovel_kill()
	for i: int in range(60):
		await get_tree().physics_frame
		if _runtime.transitioning and _runtime.phase == Runtime.Phase.FILM and float(display._uniform_cache.get(&"signal_loss", 0.0)) >= 0.99:
			break
	_check(_runtime.phase == Runtime.Phase.FILM and _runtime.transitioning and float(display._uniform_cache.get(&"signal_loss", 0.0)) >= 0.99, "last mower at full static before return commit")
	var mowers: Array[LawnMover] = _game.game_item_manager.gim_lawn_mover.all_lawn_movers
	if not _check(mowers.size() > 2 and is_instance_valid(mowers[2]), "real lane mower"):
		get_tree().quit(1)
		return
	_game.zombie_manager.is_end_wave = true
	mowers[2]._start_mower()
	# 精确注入此帧的碾压回调；其后的死亡、末波清场及奖杯均走原生逻辑。
	mowers[2]._mower_run_one_zombie(last)
	await _frames(10)
	_check(_game._round_end_claimed and _game.zombie_manager.curr_zombie_num == 0, "native mower death claims final victory")
	_check(_game.main_game_progress == MainGameManager.E_MainGameProgress.GAME_OVER, "real victory progress")
	_check(not display.visible and display._copy.copy_mode == BackBufferCopy.COPY_MODE_DISABLED and not _runtime.transitioning, "victory never retains blackout")
	print("SCHOOL_ROUND_END_RESULT failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _test_payload_groups() -> void:
	var art := PayloadArt.new()
	var pending: Array[PhaseAttackPayload] = []
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet014CattailBullet)
	art.bind_payloads(pending)
	add_child(art)
	for i: int in range(1000):
		var payload := PhaseAttackPayload.new()
		payload.scene = scene
		payload.parameters[Bullet000NormBase.E_InitParasAttr.BulletLane] = i % 6
		payload.parameters[Bullet000NormBase.E_InitParasAttr.Position] = Vector2((i % 10) * 14.0, (i % 6) * 12.0)
		payload.parameters[Bullet000NormBase.E_InitParasAttr.Direction] = Vector2.RIGHT
		payload.serial = i
		pending.append(payload)
		art.added(i % 6, 0)
	_check(_count_payloads(art) == 1000 and _matches_reference(art, pending, 0), "cached groups represent all 1000 payloads and latest identities")
	for i: int in range(377):
		art.consumed(pending[i])
	_check(_count_payloads(art) == 623 and _matches_reference(art, pending, 377), "incremental removal preserves counts, identities and order")
	_benchmark_groups(art, pending)
	pending.clear()
	art.changed(0)
	_check(_count_payloads(art) == 0, "cached groups release references on clear")
	art.queue_free()

func _count_payloads(art: Node) -> int:
	var count: int = 0
	for canvas in art._lanes.values():
		for group in canvas.groups.values():
			count += group.count()
	return count

## 原绘制路径逐行扫描剩余载荷，作为完全等价的对照。
func _reference_groups(pending: Array[PhaseAttackPayload], head: int, lane: int) -> Dictionary:
	var groups: Dictionary[String, Array] = {}
	for i: int in range(head, pending.size()):
		var payload: PhaseAttackPayload = pending[i]
		if int(payload.parameters[Bullet000NormBase.E_InitParasAttr.BulletLane]) != lane:
			continue
		var origin: Vector2 = payload.parameters[Bullet000NormBase.E_InitParasAttr.Position]
		var axis: Vector2 = payload.parameters[Bullet000NormBase.E_InitParasAttr.Direction]
		var key: String = "%s:%d:%d:%d" % [payload.scene.resource_path, roundi(origin.x / 14.0), roundi(origin.y / 12.0), roundi(axis.angle() * 10.0)]
		if not groups.has(key):
			groups[key] = [payload, 1]
		else:
			groups[key][0] = payload
			groups[key][1] += 1
	return groups

func _matches_reference(art: Node, pending: Array[PhaseAttackPayload], head: int) -> bool:
	for lane: int in range(6):
		var reference: Dictionary = _reference_groups(pending, head, lane)
		var actual: Dictionary = {}
		for group in art._lanes[lane].ordered_groups():
			actual[group.key] = [group.latest, group.count()]
		if reference.keys() != actual.keys() or reference != actual:
			return false
	return true

## CPU 分组对照：六行全部重绘时，比较原六次扫描与新一次重建。
func _benchmark_groups(art: Node, pending: Array[PhaseAttackPayload]) -> void:
	var repeat: int = 200
	var start: int = Time.get_ticks_usec()
	for i: int in repeat:
		for lane: int in range(6):
			_reference_groups(pending, 0, lane)
	var old_us: int = Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	for i: int in repeat:
		art.changed(0)
	var new_us: int = Time.get_ticks_usec() - start
	print("SCHOOL_GROUP_BENCHMARK iterations=", repeat, " old_us=", old_us, " new_us=", new_us)
