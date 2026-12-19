## 正式战场的钟表匠验证：真实植物状态、借用冷却与正常种植。
extends Node

## 独立测试目录标识。
const MARKER := "koro-review-user"
## 录制的技能等级。
var _rank: int = 1
## 当前正式战场及原生运行时。
var _battle: MainGameManager
var _runtime: CharacterSkillRuntime
## 本次观察的普通僵尸。
var _actors: Array[Zombie000Base] = []
## 已真实提交的主动槽。
var _commits: Array[int] = []

## 换场后保留观察入口及限时失败门禁。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(90.0,true,false,true).timeout.connect(func(): push_error("KORO TIMEOUT"); get_tree().quit(1))
	_run.call_deferred()

## 创建隔离档案，使用正式选卡与技能运行时。
func _run() -> void:
	assert(OS.get_user_data_dir().contains(MARKER))
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--rank="):
			_rank = clampi(int(argument.trim_prefix("--rank=")),1,7)
	Global.save_service.stop_autosave()
	var username: String = "koro-preview-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var equipment := PlayerEquipmentService.new(state.equipment)
	var uid: String = equipment.grant(&"midnight_clockmaker_koro")
	assert(not uid.is_empty() and equipment.equip(uid))
	for spec: Dictionary in CharacterSkillRoster.skills_for(&"midnight_clockmaker_koro"):
		while state.character_skills.rank_for(spec) < _rank:
			assert(state.character_skills.advance(spec) > 0)
		var info: Dictionary = CharacterSkillCatalog.presentation(spec,_rank,CharacterSkillCatalog.original_for(&"midnight_clockmaker_koro"))
		assert(not info.is_empty())
		print("KORO RANK ",_rank," ",info)
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot.uid))
	for species: int in [CharacterRegistry.PlantType.P004WallNut, CharacterRegistry.PlantType.P006SnowPea]:
		var card_uid: String = Global.adventure_inventory.add_card(species,0)
		assert(not card_uid.is_empty())
		selected.append(card_uid)
	assert(Global.adventure_inventory.set_deck(selected))
	assert(AdventureSession.enter_stage(1),AdventureSession.error_message)
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	_battle = Global.main_game
	while _battle.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not _battle.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = _battle.card_manager.card_slot_norm
	for card_uid: String in state.selected_card_uids:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(card_uid)
		assert(candidate != null)
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while _battle.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	await _wait(1.3)
	_battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"koro_review")
	_runtime = _battle.character_skill_runtime
	for slot: int in range(3):
		var definition: CharacterSkillDefinition = _runtime.definition(slot)
		assert(definition != null and definition.rank == _rank)
		var ranges: Vector2 = [Vector2(75,50),Vector2(200,140),Vector2(90,60)][slot]
		assert(is_equal_approx(definition.cooldown_seconds,CharacterSkillRoster.rank_value(ranges.x,ranges.y,_rank)))
	_runtime.cast_committed.connect(func(slot: int, _definition: CharacterSkillDefinition): _commits.append(slot))
	assert(_runtime.remaining_seconds(0) == 0.0 and _runtime.remaining_seconds(2) == 0.0)
	assert(_runtime.remaining_seconds(1) > 0.0)
	_battle.card_manager.card_slot_battle.sun_value = 2000
	var a_cell: PlantCell = _battle.board.cell_at(Vector2i(0,1))
	var b_cell: PlantCell = _battle.board.cell_at(Vector2i(1,1))
	var c_cell: PlantCell = _battle.board.cell_at(Vector2i(2,1))
	var a: Plant000Base = a_cell.create_plant(CharacterRegistry.PlantType.P001PeaShooterSingle,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	var b: Plant000Base = b_cell.create_plant(CharacterRegistry.PlantType.P002SunFlower,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	assert(is_instance_valid(a) and is_instance_valid(b))
	var attack: AttackComponentBulletBase = a.get_node("AttackComponent") as AttackComponentBulletBase
	var expected_speed: float = CharacterSkillRoster.rank_value(1.05,1.5,_rank)
	assert(is_equal_approx(attack._attack_rate_multiplier,expected_speed))
	var a_hp: int = a.hp_component.curr_hp
	var b_hp: int = b.hp_component.curr_hp
	var zombie: Zombie000Base = _battle.zombie_manager.create_skill_zombie(CharacterRegistry.ZombieType.Z005Bucket,0,_battle.board.cell_at(Vector2i(0,7)).get_spawn_global_position().x,&"elite")
	assert(is_instance_valid(zombie))
	zombie.move_component.set_move_rate_source(get_instance_id(),0.0)
	print("KORO CAPTURE START frame=",Engine.get_process_frames())
	assert(_runtime.try_activate(0))
	var raw_rate: float = 1.0/CharacterSkillRoster.rank_value(8.0,12.0,_rank)
	var actual_rate: float = zombie.control_resilience.slow_rate(raw_rate) if zombie.has_control_resilience() else raw_rate
	assert(is_equal_approx(zombie.action_rate(),actual_rate))
	print("KORO PASS slow raw= ",raw_rate," effective= ",zombie.action_rate())
	await _wait(2.0)
	a.hp_component.Hp_loss(100,BulletRegistry.AttackMode.Norm,false,false)
	b.be_attack_to_death(false)
	var c: Plant000Base = c_cell.create_plant(CharacterRegistry.PlantType.P004WallNut,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	assert(a.hp_component.curr_hp < a_hp and is_instance_valid(c))
	await _wait(3.45)
	_runtime._actives[1].remaining = 0.0
	_runtime.state_changed.emit(1)
	var history: Node = _runtime.plant_history()
	assert(history.can_rewind() and history._frames.size() <= 22)
	print("KORO REWIND frame=",Engine.get_process_frames()," frames=",history._frames.size())
	assert(_runtime.try_activate(1),"rewind rejected")
	assert(a.hp_component.curr_hp == a_hp,"living plant HP did not rewind")
	assert(c_cell.living_plants().is_empty(),"new plant not removed")
	var restored: Plant000Base = b_cell.living_plants()[0]
	assert(is_instance_valid(restored) and restored.hp_component.curr_hp == b_hp and restored.plant_type == CharacterRegistry.PlantType.P002SunFlower)
	assert(a.hp_component.is_damage_immune() and restored.hp_component.is_damage_immune())
	assert(_battle.plant_cell_manager.curr_plant_num.get(CharacterRegistry.PlantType.P002SunFlower,0) == 1,"rewind plant count duplicated")
	a.hp_component.Hp_loss(100,BulletRegistry.AttackMode.Norm,false,false)
	assert(a.hp_component.curr_hp == a_hp)
	var protected_seconds: float = CharacterSkillRoster.rank_value(0.2,3.0,_rank)
	await _wait(maxf(1.95, protected_seconds+0.15)) # 让回溯光印和幕布完整交接。
	assert(not a.hp_component.is_damage_immune() and not restored.hp_component.is_damage_immune())
	print("KORO PASS history rollback, max frames=",history._frames.size()," immunity=",protected_seconds)
	var cards: Array[Card] = _battle.card_manager.card_slot_battle.curr_cards
	assert(cards.size() >= 4)
	for card: Card in cards:
		card.add_cooldown_penalty(20.0)
	print("KORO CONTRACT CAST frame=", Engine.get_process_frames())
	assert(_runtime.try_activate(2))
	await _wait(1.24) # 开幕之后再展示实际可透支的卡和三个偿还回执。
	var expected_repayment: float = CharacterSkillRoster.rank_value(1.0,0.6,_rank)
	var expected_recharge: float = CharacterSkillRoster.rank_value(0.5,2.0,_rank)
	for index: int in range(3):
		var card: Card = cards[index]
		assert(card._is_cooling and card.is_can_click and CharacterSkillRuntime.can_borrow_card_cooldown(card))
		var outstanding: float = card._cool_timer
		var base: float = card._fixed_cooldown_seconds if card._fixed_cooldown_seconds >= 0.0 else card.cool_time*card.adventure_cooldown_multiplier
		var before: float = _runtime.remaining_seconds(2)
		_battle.hand_manager._click_card(card)
		assert(_battle.hand_manager.hm_character.curr_card == card)
		assert(_battle.hand_manager.hm_character.click_cell(_battle.board.cell_at(Vector2i(index,3))))
		_battle.hand_manager.curr_hm_status = HandManager.E_HandManagerStatus.Null
		assert(absf(card._cool_timer-base-outstanding*expected_repayment) < 0.05,"debt mismatch")
		assert(not CharacterSkillRuntime.can_borrow_card_cooldown(card) and not card.is_can_click)
		assert(absf(before-_runtime.remaining_seconds(2)-expected_recharge) < 0.05)
		print("KORO PASS debt ",index," repayment=",expected_repayment," cooldown=",card._cool_timer)
		await _wait(0.6)
	assert(not CharacterSkillRuntime.can_borrow_card_cooldown(cards[3]))
	assert(_commits == [0,1,2])
	await _wait(2.0)
	print("KORO CAPTURE END frame=",Engine.get_process_frames())
	print("KORO CAPTURE PASS rank=",_rank)
	get_tree().quit(0)

## [param seconds] 是正常战斗秒。
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout
