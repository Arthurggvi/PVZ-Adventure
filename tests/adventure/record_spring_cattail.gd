## 小璐的真实冒险战场录制入口：隔离档案，正式选卡，真实角色技能运行时，不修改正式关卡数值。
extends Node

## 录制入口只在隔离用户目录下运行。
const MARKER: String = "cattail-review-user"
## 本次录制等级，命令行缺省为一级。
var _rank: int = 1
## 本次正式战场。
var _battle: MainGameManager
## 录制用受击演员，由正式出怪工厂生成。
var _actors: Array[Zombie000Base] = []
## 本次技能是否真实提交。
var _commits: int = 0

## 换场后入口继续运行；异常须退出而非留在录片。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(90.0, true, false, true).timeout.connect(func():
		push_error("CATTAIL CAPTURE TIMEOUT")
		get_tree().quit(1))
	_run.call_deferred()

## 使用真实用户、角色装备、研究等级和正式选卡入口。
func _run() -> void:
	assert(OS.get_user_data_dir().contains(MARKER), "Isolated capture directory required")
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--rank="):
			_rank = clampi(int(argument.trim_prefix("--rank=")), 1, 7)
	Global.save_service.stop_autosave()
	var username: String = "cattail-preview-%s" % Time.get_ticks_usec() # 新建本次独立档案。
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state # 仅操作本次测试档案。
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var equipment := PlayerEquipmentService.new(state.equipment) # 使用已有装备授予及装配逻辑。
	var uid: String = equipment.grant(&"spring_cattail")
	assert(not uid.is_empty() and equipment.equip(uid))
	for skill: Dictionary in CharacterSkillRoster.skills_for(&"spring_cattail"):
		while state.character_skills.rank_for(skill) < _rank:
			assert(state.character_skills.advance(skill) > 0)
		var info: Dictionary = CharacterSkillCatalog.presentation(skill, _rank, CharacterSkillCatalog.original_for(&"spring_cattail")) # 核验界面与战斗资源均有效。
		assert(not info.is_empty(), "Missing skill definition")
		print("CATTAIL RANK ", _rank, " ", info)
	var selected: Array[String] = [] # 真实背包卡牌。
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot["uid"]))
	assert(Global.adventure_inventory.set_deck(selected))
	assert(AdventureSession.enter_stage(1), AdventureSession.error_message)
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	_battle = Global.main_game
	while _battle.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not _battle.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = _battle.card_manager.card_slot_norm # 正式选卡面板。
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
	_battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"cattail_review")
	var runtime: CharacterSkillRuntime = _battle.character_skill_runtime # 正式技能 HUD 和 Cut-in 监听的同一实例。
	assert(runtime != null)
	for slot: int in range(3):
		var definition: CharacterSkillDefinition = runtime.definition(slot)
		assert(definition != null and definition.rank == _rank)
		assert(is_equal_approx(definition.cooldown_seconds, CharacterSkillRoster.rank_value(100.0, 70.0, _rank)))
		# 录制只跳过开场等待；真正施放、特效和冷却仍走生产路径。
		runtime._actives[slot].remaining = 0.0
		runtime.state_changed.emit(slot)
	runtime.cast_committed.connect(func(_slot: int, _definition: CharacterSkillDefinition): _commits += 1)
	assert(is_equal_approx(CharacterSkillRuntime.coin_drop_scale_for(_battle), CharacterSkillRoster.rank_value(1.06, 1.5, _rank)))
	# 使用原生植物场景搭建前排阵容，仅停射击以免录制前提前消灭目标。
	for row: int in range(_battle.board.extent.x):
		for col: int in [1, 3]:
			var cell: PlantCell = _battle.board.cell_at(Vector2i(row, col))
			var plant: Plant000Base = cell.create_plant(CharacterRegistry.PlantType.P001PeaShooterSingle, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)
			if is_instance_valid(plant):
				var attack: AttackComponentBase = plant.get_node_or_null("AttackComponent") as AttackComponentBase
				if attack != null:
					attack.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
	await _spawn_actors()
	print("CATTAIL_CAPTURE_START frame=", Engine.get_process_frames(), " rank=", _rank)
	await _wait(0.6)
	for slot: int in range(3):
		if slot > 0:
			await _spawn_actors()
			await _wait(0.25)
		print("CATTAIL_CAST slot=", slot, " frame=", Engine.get_process_frames(), " targets=", _actors.size())
		var before_hp: int = _actor_hp()
		assert(runtime.try_activate(slot), "Actual runtime rejected cast")
		assert(runtime.remaining_seconds(slot) > 0.0)
		await _wait(6.8 if slot == 2 else (5.4 if slot == 0 else 4.8))
		var after_hp: int = _actor_hp()
		print("CATTAIL DAMAGE slot=", slot, " before=", before_hp, " after=", after_hp)
		assert(after_hp < before_hp, "No combat damage")
	assert(_commits == 3)
	print("CATTAIL_CAPTURE_END frame=", Engine.get_process_frames(), " rank=", _rank)
	print("CATTAIL CAPTURE PASS rank=", _rank)
	get_tree().quit(0)

## [param seconds] 使用战斗秒等待，暂停不提前兑现录制步骤。
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

## 在正式棋盘布置可持续受击的真实僵尸，不改变技能、伤害、受击框或健康值。
func _spawn_actors() -> void:
	for actor: Zombie000Base in _actors:
		if is_instance_valid(actor) and not actor.is_death:
			actor.queue_free()
	_actors.clear()
	await get_tree().process_frame
	for row: int in range(_battle.board.extent.x):
		for col: int in [5, 7, 9]:
			if col >= _battle.board.extent.y:
				continue
			var cell: PlantCell = _battle.board.cell_at(Vector2i(row, col))
			if cell == null:
				continue
			var species: CharacterRegistry.ZombieType = CharacterRegistry.ZombieType.Z005Bucket if col != 7 else CharacterRegistry.ZombieType.Z008Football
			var actor: Zombie000Base = _battle.zombie_manager.create_skill_zombie(species, row, cell.get_spawn_global_position().x, &"elite")
			assert(is_instance_valid(actor))
			actor.move_component.set_move_rate_source(get_instance_id(), 0.0)
			_actors.append(actor)
	await _wait(0.45)
	assert(_actors.size() >= 10)
	assert(is_equal_approx(CharacterSkillRuntime.armor_vulnerability_for(_actors[0]), CharacterSkillRoster.rank_value(0.06, 0.5, _rank)))

## 当前录制僵尸的实际本体及防具生命总和；已经死亡的敌人不计。
func _actor_hp() -> int:
	var total: int = 0 # 本次观察的真实血池。
	for actor: Zombie000Base in _actors:
		if is_instance_valid(actor) and not actor.is_death:
			total += int(actor.hp_component.get_all_hp())
	return total
