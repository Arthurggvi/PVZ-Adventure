## 密集学校弹药压力测试；隔离存档、真实场景和原生弹体。
extends "res://tests/adventure/test_school_dual_phase.gd"

const Param = Bullet000NormBase.E_InitParasAttr
var _times: Array[float] = []
var _peak_live: int = 0
var _peak_pending: int = 0

func _run() -> void:
	var data_dir: String = OS.get_user_data_dir().replace("\\", "/").to_lower()
	if not _check(data_dir.contains("/_review/school_ammo_20261205/"), "isolated data"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "ammo-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "new profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_ammo_bench")
	_runtime.remaining = 1000.0
	var plant: Plant000Base = _game.board.cell_at(Vector2i(0, 0)).create_plant(PEA, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)
	var attack := plant.get_node("AttackComponent") as AttackComponentBulletBase
	# 收集正常攻击参数，而非伪造子弹类型或伤害入口。
	var base: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = attack.get_bullet_paras(attack.markers_2d_bullet[0].global_position, Vector2.RIGHT)
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet001Pea)
	for lane: int in range(6):
		for col: int in range(7, 11):
			var enemy: Zombie000Base = _spawn(lane, col)
			enemy.hp_component.max_hp = 100000
			enemy.hp_component.curr_hp = 100000
	await _frames(30)
	print("AMMO_BENCH_START")
	var buffer = _runtime.payload_buffer
	var enqueue_us: int = 0
	var total: int = 3000
	var native_before: int = buffer.pending_count()
	# 每个实际枪口重复入队，多种方向和 60 个不同位置，持续 120 帧。
	for frame: int in range(120):
		var start: int = Time.get_ticks_usec()
		for i: int in range(25):
			var serial: int = frame * 25 + i
			var lane: int = serial % 6
			var col: int = (serial / 6) % 10
			var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = base.duplicate()
			params[Param.BulletLane] = lane
			params[Param.Position] = _game.bullets.to_local(_game.board.cell_at(Vector2i(lane, col)).get_spawn_global_position() + Vector2(0, -40))
			params[Param.Direction] = Vector2.RIGHT
			_runtime.store_native_projectile(scene, params, PhaseAttackPayload.Aim.FIXED)
		enqueue_us += Time.get_ticks_usec() - start
		var stamp: int = Time.get_ticks_usec()
		await get_tree().process_frame
		_times.append(float(Time.get_ticks_usec() - stamp) / 1000.0)
	_report("accumulate")
	print("AMMO_ENQUEUE_US ", enqueue_us, " pending=", buffer.pending_count(), " native_before=", native_before)
	_check(buffer.pending_count() >= total, "all queued native payloads retained")
	await _sample(60, "frozen")
	var release_before: int = buffer.released_count
	var queued_before: int = buffer.pending_count()
	_runtime.request_switch()
	await _sample(160, "release_and_flight")
	print("AMMO_AFTER_160 pending=", buffer.pending_count(), " released=", buffer.released_count - release_before)
	var drain_frames: int = 160
	while buffer.pending_count() > 0 and drain_frames < 450:
		await get_tree().process_frame
		drain_frames += 1
	print("AMMO_DRAIN frames<=", drain_frames, " pending=", buffer.pending_count())
	_check(buffer.pending_count() == 0 and buffer.released_count - release_before >= queued_before, "all queued payloads materialized during film")
	_runtime.remaining = 1000.0
	await _sample(60, "film_steady")
	print("AMMO_COMPACT admitted=", buffer.compact.admitted, " hits=", buffer.compact.hit_count, " fallback=", buffer.compact.fallback_count, " fallback_peak=", buffer.compact.peak_fallback_step, " geometry_refreshes=", buffer.compact.geometry_refreshes, " live=", buffer.compact.count())
	print("AMMO_BENCH_RESULT failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _sample(frames: int, label: String) -> void:
	for i: int in frames:
		var stamp: int = Time.get_ticks_usec()
		await get_tree().process_frame
		_times.append(float(Time.get_ticks_usec() - stamp) / 1000.0)
		_peak_live = maxi(_peak_live, _runtime._projectiles.count() + _runtime.payload_buffer.compact.count())
		_peak_pending = maxi(_peak_pending, _runtime.payload_buffer.pending_count())
	_report(label)

func _report(label: String) -> void:
	_times.sort()
	var mean: float = 0.0
	for time: float in _times:
		mean += time
	var count: int = _times.size()
	print("AMMO_METRIC ", label, " mean_ms=", mean / count, " p95_ms=", _times[int((count-1)*0.95)], " max_ms=", _times.back(), " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " nodes=", get_tree().get_node_count(), " peak_live=", _peak_live, " peak_pending=", _peak_pending)
	_times.clear()
	_peak_live = 0
	_peak_pending = 0
