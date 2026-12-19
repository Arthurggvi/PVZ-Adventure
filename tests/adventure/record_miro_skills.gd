## 米露正式战斗录制：验证派送、真实卡牌计时、借用技能与冻结掉落倍率。
extends Node

## 必须使用独立录制用户目录。
const MARKER: String = "miro-review-user"
## 本次录制等级。
var _rank: int = 1
## 本次正式冒险战场。
var _battle: MainGameManager
## 本次出战技能唯一控制器。
var _runtime: CharacterSkillRuntime
## 本次实际提交成功的主动槽位。
var _commits: Array[int] = []
## 实际接纳的借用技能读数。
var _borrowed: Array[StringName] = []
## 每种植物最高星快照，仅供检查派送配方。
var _best_stars: Dictionary[int, int] = {}

## 换场后保留观察入口，独立超时。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(110.0, true, false, true).timeout.connect(func():
		push_error("MIRO CAPTURE TIMEOUT")
		get_tree().quit(1))
	_run.call_deferred()

## 正式建档、装配、选卡及入场。全部操作只发生在隔离用户目录。
func _run() -> void:
	assert(OS.get_user_data_dir().contains(MARKER))
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--rank="):
			_rank = clampi(int(argument.trim_prefix("--rank=")), 1, 7)
	Global.save_service.stop_autosave()
	var username: String = "miro-preview-%s" % Time.get_ticks_usec() # 隔离档案。
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state # 只写本次独立档案。
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var equipment := PlayerEquipmentService.new(state.equipment) # 沿用装备服务。
	var outfit: String = equipment.grant(&"rainy_postman_miro")
	assert(not outfit.is_empty() and equipment.equip(outfit))
	for skill: Dictionary in CharacterSkillRoster.skills_for(&"rainy_postman_miro"):
		while state.character_skills.rank_for(skill) < _rank:
			assert(state.character_skills.advance(skill) > 0)
		var info: Dictionary = CharacterSkillCatalog.presentation(skill, _rank, CharacterSkillCatalog.original_for(&"rainy_postman_miro")) # 正式界面资源与数值。
		assert(not info.is_empty())
		print("MIRO RANK ", _rank, " ", info)
	var selected: Array[String] = [] # 初始真实卡组。
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot.uid))
	for species: int in [CharacterRegistry.PlantType.P004WallNut, CharacterRegistry.PlantType.P003CherryBomb, CharacterRegistry.PlantType.P006SnowPea, CharacterRegistry.PlantType.P008PeaShooterDouble]:
		var uid: String = Global.adventure_inventory.add_card(species, 2) # 增加可抽取的真实独立背包卡。
		assert(not uid.is_empty())
		if selected.size() < 4:
			selected.append(uid)
	assert(Global.adventure_inventory.set_deck(selected))
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		var species: int = int(snapshot.plant_type) # 对照每物种最高星。
		_best_stars[species] = maxi(_best_stars.get(species, 0), int(snapshot.stars))
	assert(AdventureSession.enter_stage(1), AdventureSession.error_message)
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	_battle = Global.main_game
	while _battle.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not _battle.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = _battle.card_manager.card_slot_norm # 原生选卡。
	for uid: String in state.selected_card_uids:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(uid)
		assert(candidate != null)
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while _battle.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	await _wait(1.3)
	_battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"miro_review")
	_runtime = _battle.character_skill_runtime
	assert(_runtime != null)
	for slot: int in range(3):
		var skill: CharacterSkillDefinition = _runtime.definition(slot) # 正式技能装配。
		assert(skill != null and skill.rank == _rank)
		var endpoints: Vector2 = [Vector2(60,30), Vector2(60,45), Vector2(70,50)][slot] # 与用户指定两端一致。
		assert(is_equal_approx(skill.cooldown_seconds, CharacterSkillRoster.rank_value(endpoints.x,endpoints.y,_rank)))
		assert(_runtime.remaining_seconds(slot) == 0.0)
	_runtime.cast_committed.connect(func(slot: int, _skill: CharacterSkillDefinition): _commits.append(slot))
	_runtime.borrowed_cast_accepted.connect(_on_borrowed)
	assert(is_equal_approx(AdventureSession.player_effects_for(_battle.game_para).drop_chance_multiplier, CharacterSkillRoster.rank_value(1.05,1.30,_rank)))
	_check_borrow_authority()
	await _spawn_actors()
	var cards: Array[Card] = _battle.card_slot_root.curr_cards # 原生出战卡槽。
	assert(not cards.is_empty())
	var card: Card = cards[0] # 测量实际冷却变化，不调用模拟时间轴。
	for active: Card in cards:
		active.add_cooldown_penalty(42.0)
	var base_speed: float = CharacterSkillRoster.rank_value(1.05,1.30,_rank)
	assert(is_equal_approx(CharacterSkillRuntime.card_recovery_scale_for(card),base_speed))
	var before: float = card._cool_timer # 观察原生计时。
	await _wait(1.0)
	assert(absf(before - card._cool_timer - base_speed) < 0.18)
	print("MIRO PASS passive card speed=", before - card._cool_timer, " drop=", AdventureSession.player_effects_for(_battle.game_para).drop_chance_multiplier)
	print("MIRO CAPTURE START frame=", Engine.get_process_frames())
	await _wait(0.4)
	print("MIRO CAST slot=0 frame=", Engine.get_process_frames())
	assert(_runtime.try_activate(0))
	await _wait(2.75)
	_check_parcels()
	await _wait(7.8)
	assert(_battle.card_manager.curr_temp_cards.is_empty(), "Parcel expiry failed")
	print("MIRO PASS parcels expired at 8s each")
	for active: Card in cards:
		active.add_cooldown_penalty(40.0)
	print("MIRO CAST slot=1 frame=", Engine.get_process_frames())
	assert(_runtime.try_activate(1))
	await _wait(1.55)
	var boosted: float = base_speed + CharacterSkillRoster.rank_value(0.8,1.0,_rank) # 加速常驻与主动相加。
	assert(is_equal_approx(CharacterSkillRuntime.card_recovery_scale_for(card), boosted))
	before = card._cool_timer
	await _wait(1.0)
	assert(absf(before - card._cool_timer - boosted) < 0.18)
	print("MIRO PASS dance actual rate=", before - card._cool_timer)
	await _wait(CharacterSkillRoster.rank_value(4.0,12.0,_rank))
	assert(is_equal_approx(CharacterSkillRuntime.card_recovery_scale_for(card),base_speed), "Dance bonus did not expire")
	_battle.card_manager.card_slot_battle.sun_value = 1000 # 隔离录制保证正常付费借用可参与抽选。
	print("MIRO CAST slot=2 frame=", Engine.get_process_frames())
	assert(_runtime.try_activate(2))
	await _wait(12.0)
	assert(_commits == [0,1,2], "Borrow must only commit its own slot once")
	assert(not _borrowed.is_empty())
	assert(_runtime.remaining_seconds(2) > 0.0)
	print("MIRO CAPTURE END frame=", Engine.get_process_frames())
	print("MIRO CAPTURE PASS rank=", _rank, " borrowed=", _borrowed)
	get_tree().quit(0)

## 确认借用资格只来自已学信函，同等级且不修改实际装配。
func _check_borrow_authority() -> void:
	var source := CharacterSkillContext.new(_battle, &"miro_express_postage")
	var invalid := CharacterSkillContext.new(_battle, &"rainy_postman_airmail")
	var count: int = 0 # 仅统计真实登记的其他角色主动。
	for role: StringName in CharacterSkillRoster.CHARACTERS.keys():
		for spec: Dictionary in CharacterSkillRoster.skills_for(role):
			var candidate: CharacterSkillContext = CharacterSkillContext.borrowed_for(source, role, spec)
			if role == &"rainy_postman_miro" or spec.trigger != CharacterSkillRoster.Trigger.ACTIVE:
				assert(candidate == null)
			else:
				assert(candidate != null and candidate.rank == CharacterSkillRoster.effective_rank(spec, _rank) and candidate.is_active())
				assert(CharacterSkillContext.borrowed_for(invalid,role,spec) == null)
				count += 1
	print("MIRO PASS borrow authority candidates=",count)

## 检查每张真实临时卡的星级与零费属性。
func _check_parcels() -> void:
	var cards: Array[Card] = _battle.card_manager.curr_temp_cards # 只检查已登记到场的实卡。
	assert(cards.size() == roundi(CharacterSkillRoster.rank_value(2.0,4.0,_rank)))
	var unique: Dictionary[int,bool] = {} # 本录制背包足够不同物种。
	for card: Card in cards:
		var snapshot: Dictionary = card.plant_spawn_profile.snapshot()
		var species: int = int(snapshot.plant_type)
		assert(not unique.has(species) and card.is_free_temporary)
		unique[species] = true
		assert(int(snapshot.stars) == mini(10,_best_stars[species] + roundi(CharacterSkillRoster.rank_value(1.0,2.0,_rank))))
	print("MIRO PASS delivery count=",cards.size(), " stars=",unique.keys())

## [param skill] 和 [param context] 来自实际借用接纳事件。
func _on_borrowed(skill: CharacterSkillDefinition, context: CharacterSkillContext) -> void:
	var expected: int = 1 if skill.id == &"default_farmer_refresh" else _rank
	assert(skill.rank == expected and context.rank == expected and context.skill_id == skill.id)
	assert(_runtime.definition(2).id == &"miro_express_postage")
	_borrowed.append(skill.id)

## 生成真实僵尸并固定于实格，保留原生受击、技能状态和掉落。
func _spawn_actors() -> void:
	for row: int in range(_battle.board.extent.x):
		for col: int in [5,7]:
			var cell: PlantCell = _battle.board.cell_at(Vector2i(row,col))
			if cell == null:
				continue
			var zombie: Zombie000Base = _battle.zombie_manager.create_skill_zombie(CharacterRegistry.ZombieType.Z005Bucket,row,cell.get_spawn_global_position().x,&"elite")
			assert(is_instance_valid(zombie))
			zombie.move_component.set_move_rate_source(get_instance_id(),0.0)
	await _wait(0.45)

## [param seconds] 是正常战斗秒，暂停时不推进。
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout
