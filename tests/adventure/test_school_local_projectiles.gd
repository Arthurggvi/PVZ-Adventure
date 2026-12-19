## 学校局部交互路由与同步几何失效专项：真实火炬、反弹伞、梯子和高密度冻结。
extends "res://tests/adventure/test_school_compact_pea.gd"

const Reflect = preload("res://scripts/adventure/research/umbrella_reflection.gd")

func _run() -> void:
	var path: String = OS.get_user_data_dir().replace("\\", "/").to_lower()
	if not _check(path.contains("/_review/school_phase_20261205/"), "isolated data"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-local-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "isolated profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_local_test")
	_runtime.remaining = 60.0
	_runtime.request_switch()
	if not _check(await _wait_settle(Runtime.Phase.FILM), "film active"):
		get_tree().quit(1)
		return
	_runtime.remaining = 60.0
	var compact = _runtime.payload_buffer.compact
	var free_point: Vector2 = _game.board.cell_at(Vector2i(5, 0)).get_spawn_global_position() + Vector2(0, -40)
	var admitted: int = compact.admitted
	for i: int in range(1000):
		compact.admit(_data(5, free_point, Vector2.RIGHT))
	_check(compact.admitted - admitted == 1000 and compact.count() == 1000, "1000 independent compact flights")
	var watched: Array[ProjectileRuntime.Handle] = ProjectileRuntime.visible_handles(_game.bullets, 7)
	_check(watched.size() == 7 and watched[0].canvas_position().is_finite(), "data flights visible within presentation cap")
	_check(compact.count() == 1000, "read does not materialize or limit flights")
	await _torch()
	await _umbrella()
	await _ladder()
	await _callback_geometry()
	# 其余1000枚仍独立存在，不受其他行原生交互影响。
	_check(compact._rows[5].size() == 1000 and compact.peak_fallback_step <= 1, "unrelated dense row never mass restores")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "dense flight freeze")
	var frozen: Vector2 = compact._rows[5][0].position
	await _frames(12)
	_check(compact._rows[5].size() == 1000 and compact._rows[5][0].position == frozen, "1000 frozen data flights preserve exact position")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM), "dense flight resume")
	await _frames(2)
	_check(compact._rows[5][0].position.x > frozen.x, "same dense flights resume")
	print("SCHOOL_LOCAL_RESULT failures=", _failures, " fallback_peak=", compact.peak_fallback_step)
	get_tree().quit(0 if _failures == 0 else 1)

func _torch() -> void:
	var compact = _runtime.payload_buffer.compact
	var torch := _game.board.cell_at(Vector2i(0, 6)).create_plant(CharacterRegistry.PlantType.P023TorchWood, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup) as Plant023TorchWood
	if not _check(is_instance_valid(torch), "real torch"):
		return
	await _frames(2)
	var shape := torch.get_node("Area2DUpBullet/CollisionShape2D") as CollisionShape2D
	var point: Vector2 = shape.global_position
	var initial: Vector2 = point - Vector2(115, 0)
	var native: PhaseAttackPayload = _data(0, initial, Vector2.RIGHT)
	_check(not compact.admit(native), "intersecting full ray routes native at release")
	_release(native)
	# 只暂时撤销本测试火炬登记，模拟已经离手后才出现的动态能力。
	torch.remove_from_group(Plant023TorchWood.BATTLE_GROUP)
	await _frames(2)
	var dynamic_origin: Vector2 = point - Vector2(255, 0)
	_check(compact.admit(_data(0, dynamic_origin, Vector2.RIGHT)), "pre-existing flight accepted before interaction appears")
	var observed := ProjectileRuntime.track(_game.bullets, compact._rows[0].back()) # 记录当前数据弹，经过原生接管和火炬换形。
	var before: int = compact.fallback_count
	torch.add_to_group(Plant023TorchWood.BATTLE_GROUP)
	var native_fire: bool = false
	var dynamic_fire: bool = false
	for i: int in range(88):
		await _frames(1)
		for bullet: Bullet000NormBase in _native_bullets():
			if bullet.bullet_type != BulletRegistry.BulletType.Bullet006PeaFire:
				continue
			if bullet.start_world_position.is_equal_approx(initial) and bullet.attack_value == 40:
				native_fire = true
			if bullet.start_world_position.is_equal_approx(dynamic_origin) and bullet.attack_value == 40:
				dynamic_fire = true
				_check(observed.current() == bullet, "tracked data flight follows both native handoff and ignition")
		if native_fire and dynamic_fire:
			break
	_check(native_fire, "native route actually converts to double damage fire pea")
	_check(dynamic_fire and compact.fallback_count == before + 1, "local handoff actually converts and preserves original range origin")
	_check(compact._rows[5].size() == 1000, "torch keeps all unrelated flights compact")

func _umbrella() -> void:
	var compact = _runtime.payload_buffer.compact
	var record := PlantCardInstance.new()
	record.uid = "PC000038"
	record.plant_type = CharacterRegistry.PlantType.P038UmbrellaLeaf
	record.stars = 10
	record.set_promotion(1, "promotion_umbrella_reflect")
	var profile := PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())
	var guard := _game.board.cell_at(Vector2i(2, 5)).create_plant(record.plant_type, false, false, false, false, profile, PlantCell.PlacementOrigin.LevelSetup) as Plant038UmbrellaLeaf
	if not _check(is_instance_valid(guard) and guard.has_rule("umbrella_reflect"), "real promoted umbrella"):
		return
	await _frames(2)
	var point: Vector2 = Reflect.bounds(guard).get_center()
	var incoming: PhaseAttackPayload = _data(2, point + Vector2(105, 0), Vector2.LEFT)
	_check(not compact.admit(incoming), "backward ray intersecting umbrella routes native")
	_release(incoming)
	_check(compact.admit(_data(2, point - Vector2(85, 0), Vector2.RIGHT)), "forward ray remains compact despite same-row umbrella")
	var reflected: bool = false
	for i: int in range(50):
		await _frames(1)
		for bullet: Bullet000NormBase in _native_bullets():
			if bullet.lane == 2 and bullet.umbrella_reflected and bullet.direction.x > 0.99 and bullet.attack_value == 10 and is_equal_approx(bullet.speed, 450.0):
				reflected = true
		if reflected:
			break
	_check(reflected, "actual friendly reflection retains original damage and speed rules")

func _ladder() -> void:
	var cell: PlantCell = _game.board.cell_at(Vector2i(4, 5))
	var plant: Plant000Base = cell.create_plant(WALL, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)
	var ladder: Ladder = cell.be_ladder(&"veteran", plant)
	if not _check(is_instance_valid(ladder) and ladder.max_hp > 0, "actual high-tier ladder"):
		return
	await _frames(2)
	var area := ladder.get_node("Area2DReal") as Area2D
	var shape := area.get_node("CollisionShape2D") as CollisionShape2D
	var point: Vector2 = shape.global_position
	var data: PhaseAttackPayload = _data(4, point - Vector2(75, 0), Vector2.RIGHT)
	_check(not _runtime.payload_buffer.compact.admit(data), "ladder route uses native hitbox")
	var hp: int = ladder.current_hp
	_release(data)
	await _frames(35)
	_check(ladder.current_hp == hp - 20, "native handoff damages ladder exactly once")

func _callback_geometry() -> void:
	var a: Zombie000Base = _spawn(3, 6)
	var b: Zombie000Base = _spawn(3, 9)
	await _frames(3)
	b.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
	var origin: Vector2 = a.hurt_box_component.hurt_box_real.global_position
	var destination: Vector2 = origin + Vector2(125, 0)
	var hp_a: int = a.hp_component.get_all_hp()
	var hp_b: int = b.hp_component.get_all_hp()
	(a.hp_component as HpComponentZombie).received_attack.connect(func(_damage: int) -> void:
		b.global_position += destination - b.hurt_box_component.hurt_box_real.global_position
	, CONNECT_ONE_SHOT)
	var compact = _runtime.payload_buffer.compact
	_check(compact.admit(_data(3, origin, Vector2.RIGHT)) and compact.admit(_data(3, destination, Vector2.RIGHT)), "two sequential compact hits")
	await _frames(3)
	_check(a.hp_component.get_all_hp() < hp_a and b.hp_component.get_all_hp() < hp_b, "unknown synchronous callback invalidates geometry before next hit")

func _data(lane: int, point: Vector2, direction: Vector2) -> PhaseAttackPayload:
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {
		Param.BulletLane: lane, Param.Position: _game.bullets.to_local(point), Param.Direction: direction,
		Param.IsActivateLane: true, Param.CanAttackZombieState: 1, Param.DamageMultiplier: 1.0}
	return _payload(params)

func _release(data: PhaseAttackPayload) -> void:
	var candidates: Array[Character000Base] = []
	_runtime.payload_buffer._release(data, candidates, _runtime.battle_lease.generation)
