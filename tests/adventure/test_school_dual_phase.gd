## 实际学校场景的首轮相位协议验收；禁止访问正式玩家档案。
extends Node

const Runtime = preload("res://scripts/adventure/abandoned_school/school_phase_runtime.gd")
const PEA = CharacterRegistry.PlantType.P001PeaShooterSingle
const WALL = CharacterRegistry.PlantType.P004WallNut
var _failures: int = 0
var _game: MainGameManager
var _runtime: Runtime

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	print("SCHOOL ", "PASS " if ok else "FAIL ", label)
	if not ok:
		_failures += 1
	return ok

func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame

func _open() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.board_definition = load("res://resources/adventure/stages/boards/wonderland_abandoned_school.tres")
	level.is_day = false
	level.is_day_sun = false
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.start_sun = 10000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, PEA)]
	Global.game_para = level
	var stage: StageDefinition = AdventureStageRegistry.resolve(AdventureStageRegistry.ABANDONED_SCHOOL) # 与正式地图使用同一场景注册。
	if not _check(stage != null, "school registered stage"):
		return false
	var result: Error = get_tree().change_scene_to_file(stage.battle_scene)
	if not _check(result == OK, "load registered production school"):
		return false
	for i: int in range(1200):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			_runtime = _game.battle_phase_policy as Runtime
			return _check(_runtime != null, "real battle owns phase policy")
	return _check(false, "school active")

func _wait_settle(phase: Runtime.Phase) -> bool:
	for i: int in range(120):
		await get_tree().physics_frame
		if _runtime.phase == phase and not _runtime.transitioning:
			return true
	return false

func _spawn(row: int, col: int) -> Zombie000Base:
	var cell: PlantCell = _game.board.cell_at(Vector2i(row, col))
	var zombie: Zombie000Base = _game.zombie_manager.create_skill_zombie(
		CharacterRegistry.ZombieType.Z001Norm, row, cell.get_spawn_global_position().x)
	return zombie

## 只统计实际战斗弹体，不把共享画布当作弹药节点。
func _native_bullets() -> Array[Bullet000NormBase]:
	var result: Array[Bullet000NormBase] = []
	for child: Node in _game.bullets.get_children():
		if child is Bullet000NormBase:
			result.append(child)
	return result

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("school_phase_20261202"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-phase-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "isolated profile loaded"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_phase_test")
	_runtime.remaining = 60.0
	var cell: PlantCell = _game.board.cell_at(Vector2i(2, 1))
	var pea: Plant000Base = cell.create_plant(PEA, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)
	var wall: Plant000Base = _game.board.cell_at(Vector2i(2, 4)).create_plant(WALL, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)
	var zombie: Zombie000Base = _spawn(2, 6)
	if not _check(is_instance_valid(pea) and is_instance_valid(wall) and is_instance_valid(zombie), "native plant and zombie creation"):
		get_tree().quit(1)
		return
	await _frames(5)
	var attack: AttackComponentBulletBase = pea.get_node("AttackComponent")
	_check(pea.phase_allows_hit() and pea.phase_allows_attack(), "monochrome plant can produce and receive")
	_check(not zombie.phase_allows_hit() and not zombie.phase_allows_attack(), "mist zombie logical gate")
	_check(not zombie.hurt_box_component.can_be_hit() and not zombie.hurt_box_component.hurt_box_real.monitorable, "mist removes physical attack area")
	_check(not zombie.can_receive_negative_effects(), "negative effects rejected")
	var hp: int = zombie.hp_component.curr_hp
	zombie.be_attacked_bullet(100)
	_check(zombie.hp_component.curr_hp == hp, "direct hit rejected")
	var x: float = zombie.global_position.x
	await _frames(20)
	_check(zombie.global_position.x < x and not zombie.is_attack, "mist moves without attack")
	_check(is_equal_approx(_runtime.mist_move_multiplier(zombie), 0.8), "mist movement multiplier is exactly 0.8")
	# 用已知的原生速度因素隔离一次真实移动步，验证不是只改了界面数值。
	var old_random: float = zombie.influence_speed_factors.get(Character000Base.E_Influence_Speed_Factor.InitRandomSpeed, 1.0)
	zombie.update_speed_factor(1.0, Character000Base.E_Influence_Speed_Factor.InitRandomSpeed)
	var base_stride: float = zombie.move_component.get_uncontrolled_travel_speed()
	zombie.update_speed_factor(1.25, Character000Base.E_Influence_Speed_Factor.AdventureTierStance)
	var before_step: float = zombie.position.x
	zombie.move_component._process(0.25)
	var expected: float = base_stride * 1.25 * 0.8 * 0.25
	_check(is_equal_approx(before_step - zombie.position.x, expected), "mist real step preserves tier speed then multiplies 0.8")
	zombie.update_speed_factor(old_random, Character000Base.E_Influence_Speed_Factor.InitRandomSpeed)
	zombie.update_speed_factor(1.0, Character000Base.E_Influence_Speed_Factor.AdventureTierStance)
	_check(attack.is_attack_res, "native untargeted pea cadence enabled")
	await _frames(150)
	var buffer = _runtime.payload_buffer
	if not _check(buffer.pending_count() > 0, "native animation produced deferred payload data"):
		get_tree().quit(1)
		return
	var first: PhaseAttackPayload = buffer._pending[buffer._head]
	var position: Vector2 = _game.bullets.to_global(first.parameters[Bullet000NormBase.E_InitParasAttr.Position])
	_check(_native_bullets().is_empty(), "unreleased payloads use no physics nodes")
	await _frames(12)
	_check(buffer._pending[buffer._head] == first and _game.bullets.to_global(first.parameters[Bullet000NormBase.E_InitParasAttr.Position]) == position, "stored attack identity and origin are stable")
	# 投手由真实攻击时钟与动画离手生产，不提前索敌。
	var cabbage: Plant000Base = _game.board.cell_at(Vector2i(2, 0)).create_plant(CharacterRegistry.PlantType.P033CabbagePult, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)
	if not _check(is_instance_valid(cabbage), "native cabbage placed"):
		get_tree().quit(1)
		return
	var pult: AttackComponentBulletPultBase = cabbage.get_node("AttackComponent")
	await _frames(130)
	var lob_count: int = 0
	for payload: PhaseAttackPayload in buffer._pending:
		if payload.aim == PhaseAttackPayload.Aim.LOB:
			lob_count += 1
			_check(not payload.parameters.has(Bullet000NormBase.E_InitParasAttr.Enemy), "lob data has no real target")
	_check(lob_count > 0 and not is_instance_valid(pult.last_target_enemy), "native pult stores unbound attacks")
	# 追踪弹适配器独立校验，使用真实香蒲场景的标准初始化参数，不伪造目标。
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = attack.get_bullet_paras(attack.markers_2d_bullet[0].global_position, Vector2.RIGHT)
	var track_scene: PackedScene = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet014CattailBullet)
	_check(_runtime.store_native_projectile(track_scene, params, PhaseAttackPayload.Aim.TRACK), "tracking payload uses shared buffer")
	var released_before: int = buffer.released_count
	_check(_runtime.request_switch() and not _runtime.request_switch(), "single transition request")
	if not _check(await _wait_settle(Runtime.Phase.FILM), "real film gate commits and settles"):
		get_tree().quit(1)
		return
	_check(_runtime.generation == 1 and not pea.phase_allows_attack() and pea.phase_allows_hit(), "film plant vulnerable but cannot fire")
	_check(zombie.phase_allows_attack() and zombie.hurt_box_component.can_be_hit(), "film zombie restored")
	_check(attack.bullet_attack_cd_timer.phase_paused, "independent attack clock freeze")
	_check(buffer.pending_count() == 0 and buffer.released_count > released_before, "film consumes pending data")
	var bullet: Bullet000NormBase = null
	var lob: Bullet000ParabolaBase = null
	var track: Bullet000TrackBase = null
	for candidate: Bullet000NormBase in _native_bullets():
		if candidate is Bullet000ParabolaBase:
			lob = candidate
		elif candidate is Bullet000TrackBase:
			track = candidate
		elif candidate is BulletLinear000Base:
			bullet = candidate
	var moving_pea: bool = is_instance_valid(bullet) and not bullet.phase_suspended and bullet.global_position.x > position.x
	for row: Array in buffer.compact._rows:
		for flight in row:
			if _game.bullets.to_global(flight.position).x > position.x:
				moving_pea = true
	_check(moving_pea, "native or compact pea projectile materializes and moves")
	_check(is_instance_valid(lob) and is_instance_valid(lob.target_enemy) and lob.target_enemy == zombie, "lob chooses real target after commit")
	_check(is_instance_valid(track) and is_instance_valid(track.target_enemy) and track.target_enemy == zombie, "tracking chooses real target after commit")
	_check(is_equal_approx(_runtime.mist_move_multiplier(zombie), 1.0), "film removes mist movement multiplier")
	var body_before: int = zombie.hp_component.curr_hp
	zombie.be_attacked_bullet(20)
	_check(zombie.hp_component.curr_hp < body_before, "film damage routes normally")
	# 原生植物铲除事件必须双向切换，无额外按钮。
	wall.be_shovel_kill()
	if not _check(await _wait_settle(Runtime.Phase.MONOCHROME), "native shovel returns to monochrome"):
		get_tree().quit(1)
		return
	_check(_runtime.generation == 2 and attack.is_attack_res and not attack.bullet_attack_cd_timer.phase_paused, "native attack cadence restored")
	# 结算前验证相位暂停与倍速无关，随后检查自然切换。
	var remaining: float = _runtime.remaining
	get_tree().paused = true
	await _frames(8)
	_check(is_equal_approx(remaining, _runtime.remaining), "pause stops phase clock")
	get_tree().paused = false
	_runtime.remaining = 0.01
	_check(await _wait_settle(Runtime.Phase.FILM), "natural timed transition")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "return for breach fixture")
	# 强制清场不能与战斗处决共用无条件免疫。
	var retired: Zombie000Base = _spawn(0, 8)
	await _frames(3)
	retired.hp_component.grant_bonus_armor(200)
	var armor_before: int = retired.hp_component.bonus_armor
	retired.hp_component.apply_unblocked_loss(retired.hp_component.get_all_hp())
	_check(not retired.is_death and retired.hp_component.bonus_armor == armor_before, "mist execution rejects before armor mutation")
	retired.retire_from_battle()
	_check(retired.is_death and retired.hp_component.get_all_hp() == 0, "forced retirement retains original death routing")
	var breach: Zombie000Base = _spawn(1, 0)
	await _frames(5)
	if _check(is_instance_valid(breach) and not breach.hurt_box_component.hurt_box_real.monitorable, "new zombie inherits current phase"):
		var home: MainGameHome = _game.background_manager.home
		breach.global_position.x = home.get_defeat_front_x() - 1.0
		_check(home.check_phase_breach(breach), "geometry breach independent of hurtbox")
		_check(not home.check_phase_breach(breach), "breach submitted exactly once")
	print("SCHOOL_PHASE_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
