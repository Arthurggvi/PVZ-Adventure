## 真实飞艇战场：覆盖几何漏检、跨行许可、反向射击、多行受击和独立追踪。
extends Node
const Query = preload("res://scripts/battle/plant_target_query.gd")
var _game: MainGameManager
var _failures: int = 0

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(60.0, true, false, true).timeout.connect(func():
		printerr("TARGET_SCOPE_TIMEOUT")
		get_tree().quit(2))
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("TARGET_SCOPE ", "PASS " if ok else "FAIL ", label)
	if not ok:
		_failures += 1

func _steps(count: int) -> void:
	for step: int in count:
		await get_tree().physics_frame

func _open() -> bool:
	return await _open_stage(AdventureStageRegistry.GARDEN_AIRSHIP)

func _open_stage(stage: int) -> bool:
	if not OS.get_user_data_dir().contains("target-scope-test"):
		return false
	if not Global.start_profile_services():
		return false
	Global.save_service.stop_autosave()
	var username: String = "target-scope-" + str(Time.get_ticks_usec())
	if not Global.user_manager.add_user(username).is_empty() or not Global.user_manager.set_current_user(username) \
			or not Global.reload_session_for_current_user():
		return false
	if not AdventureSession.prepare_adventure() or not AdventureSession.complete_intro():
		return false
	var state: AdventureState = Global.global_game_state.adventure_state
	state.all_stages_unlocked_by_cheat = true # 仅隔离测试账号：跳过与索敌无关的剧情门禁。
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	AdventureStageCatalog.mark_cleared(state, &"wonderland.resting_plain", StagePhaseDefinition.Kind.NORMAL)
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot["uid"]))
	if not Global.adventure_inventory.set_deck(selected) or not AdventureSession.enter_stage(stage):
		printerr(AdventureSession.error_message)
		return false
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	_game = Global.main_game
	while _game.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not _game.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = _game.card_manager.card_slot_norm
	for uid: String in state.selected_card_uids:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(uid)
		if candidate == null:
			return false
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while _game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	_game.zombie_manager.zombie_wave_manager.process_mode = Node.PROCESS_MODE_DISABLED
	return true

func _plant(kind: int, at: Vector2i, profile: PlantSpawnProfile = null) -> Plant000Base:
	var cell: PlantCell = _game.board.cell_at(at)
	return cell.create_plant(kind, false, false, false, false, profile, PlantCell.PlacementOrigin.LevelSetup) if cell != null else null

func _profile(kind: int, books: Array[String]) -> PlantSpawnProfile:
	var card := PlantCardInstance.new()
	card.uid = "PC000033" if kind == 33 else "PC000035"
	card.plant_type = kind
	card.stars = 10
	for index: int in books.size():
		card.set_promotion(index + 1, books[index])
	return PlantSpawnProfile.create(card.to_dict(), AdventureResearchBattleEffects.new())

func _spawn(kind: int, row: int, x: float) -> Zombie000Base:
	var manager: ZombieManager = _game.zombie_manager
	var at: Vector2 = manager.all_zombie_rows[row].zombie_create_position.global_position
	at.x = x
	var zombie: Zombie000Base = manager.create_norm_zombie(kind, manager.all_zombie_rows[row], {
		Zombie000Base.E_ZInitAttr.Lane: row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: CharacterRegistry.ZombieRowType.Land,
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
	}, at)
	if is_instance_valid(zombie):
		zombie.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
		if is_instance_valid(zombie.attack_component):
			zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		zombie.hp_component.max_hp = 100000
		zombie.hp_component.curr_hp = 100000
	return zombie

func _run() -> void:
	seed(20261206)
	if not await _open():
		printerr("TARGET_SCOPE_SETUP_FAILED")
		get_tree().quit(2)
		return
	_check(_game.board.extent == Vector2i(5,17), "production airship")
	var cell: PlantCell = _game.board.cell_at(Vector2i(0,0))
	var platform := cell.get_parent() as BoardSurface
	platform.move_to(platform.definition.origin + Vector2(0,35), 0.0)
	var repeater: Plant000Base = _plant(8, Vector2i(0,0))
	if not is_instance_valid(repeater):
		get_tree().quit(2)
		return
	var weapon := repeater.get_node("AttackComponent") as AttackComponentBulletBase
	await _steps(8)
	_check(not weapon.is_attack_res, "no enemy no fire")
	var rocket: Zombie000Base = _spawn(41, repeater.lane, repeater.global_position.x + 65.0)
	if not is_instance_valid(rocket):
		get_tree().quit(2)
		return
	await _steps(12)
	_check(rocket.hurt_box_component.can_be_hit(), "rocket imp legal target")
	_check(weapon.detect_component.active_candidates().has(rocket), "rocket imp discoverable at moving deck")
	_check(weapon.is_attack_res, "repeater opens fire")
	var before: int = rocket.hp_component.curr_hp
	await _steps(210)
	_check(rocket.hp_component.curr_hp < before, "repeater actual damage on moving deck")
	rocket.queue_free()
	await _steps(10)
	_check(not weapon.is_attack_res, "target removal clears permission")
	var cab: Plant000Base = _plant(33, Vector2i(1,0), _profile(33, ["promotion_cabbage_gold", "promotion_cabbage_split"]))
	if not is_instance_valid(cab):
		get_tree().quit(2)
		return
	var pult := cab.get_node("AttackComponent") as AttackComponentBulletPultBase
	var neighbor: int = cab.lane + 1 if cab.lane < 4 else cab.lane - 1
	var adjacent: Zombie000Base = _spawn(1, neighbor, cab.global_position.x + 150.0)
	if not is_instance_valid(adjacent):
		get_tree().quit(2)
		return
	await _steps(10)
	_check(pult.is_attack_res and pult.choose_detected_pult_target() == adjacent, "split cabbage adjacent-only attack")
	_check(not weapon.detect_component.active_candidates().has(adjacent), "ordinary repeater rejects wrong row")
	var old_hp: int = adjacent.hp_component.curr_hp
	await _steps(240)
	_check(adjacent.hp_component.curr_hp < old_hp, "split cabbage actual damage")
	adjacent.queue_free()
	await _steps(10)
	var split: Plant000Base = _plant(CharacterRegistry.PlantType.P029SplitPea, Vector2i(0,1)) # 使用裂荚射手的后向弹口。
	if not is_instance_valid(split):
		get_tree().quit(2)
		return
	var split_weapon := split.get_node("AttackComponent") as AttackComponentBulletSplitPea # 分别检查前后两个方向。
	var rear: Zombie000Base = _spawn(1, split.lane, split.global_position.x - 70.0)
	if not is_instance_valid(rear):
		get_tree().quit(2)
		return
	await _steps(10)
	_check(split_weapon._has_direction_target(1), "split pea rear-only fire")
	var front: Zombie000Base = _spawn(1, split.lane, split.global_position.x + 150.0)
	if not is_instance_valid(front):
		get_tree().quit(2)
		return
	await _steps(8)
	var global_detector: DetectComponent = _game.detect_component_global
	_check(global_detector.update_enemy_track_bullet(Query.bounds(rear).get_center(), 1) == rear, "tracking selects rear independently")
	_check(global_detector.update_enemy_track_bullet(Query.bounds(front).get_center(), 1) == front, "tracking selects front independently")
	rear.queue_free()
	front.queue_free()
	await _steps(10)
	var arbiter: Zombie000Base = _spawn(38, 1, repeater.global_position.x + 180.0)
	if not is_instance_valid(arbiter):
		get_tree().quit(2)
		return
	await _steps(10)
	_check(weapon.detect_component.active_candidates().has(arbiter), "arbiter covers adjacent row")
	var sample: Bullet000NormBase = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet001Pea).instantiate()
	sample.is_activate_lane = true
	sample.lane = repeater.lane
	sample.bullet_camp = CharacterRegistry.CharacterType.Plant
	_check(sample._can_attack_character(arbiter), "projectile respects multi-row hurt contract")
	sample.free()
	_check(_game._toggle_battle_speed(), "three-times mode")
	await _steps(12)
	_check(weapon.is_attack_res, "three-times target permission")
	arbiter.hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await _steps(12)
	_check(not weapon.is_attack_res, "disabled hurtbox clears permission")
	print("TARGET_SCOPE_RESULT ", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
