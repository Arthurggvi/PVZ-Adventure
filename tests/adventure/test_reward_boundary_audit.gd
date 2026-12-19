## 对抗审计：真实周期计时、任务收益边界、真实制作预览配方。仅隔离档案。
extends "res://tests/adventure/test_battle_drop_spatial.gd"

func _geometry_and_death() -> void:
	if "--preview" in OS.get_cmdline_user_args():
		await _preview_reward()
	else:
		await _duke_quest()

func _grave_waves() -> void:
	pass

func _duke_quest() -> void:
	var manager: ZombieManager=_game.zombie_manager
	var waves: ZombieWaveManager=manager.zombie_wave_manager
	var config: BossEncounterDefinition=null
	for entry: BossEncounterDefinition in AdventureSession.active_phase.boss_encounters:
		if str(entry.encounter_id).ends_with("white_duke_retreat"):
			config=entry
			break
	if not _check(config!=null,"actual white duke retreat config"):
		return
	var encounter:=AdventureBossEncounter.new()
	_game.add_child(encounter)
	if not _check(encounter.begin(config,waves,manager,AdventureStageCatalog.tier_ids()),"actual encounter starts"):
		return
	await get_tree().process_frame
	var boss:=encounter.boss as ZB003WhiteDuke
	boss.set_physics_process(false)
	boss._graves.set_process(false)
	var state: AdventureState=Global.global_game_state.adventure_state
	var day: String=AdventureQuestService.today()
	AdventureQuestService.synchronize(state,day)
	var id: String="daily_frontline_sweep"
	var task: Dictionary=state.quests.records.get(id,{})
	if not _check(not day.is_empty() and task.get("status","")=="active","actual daily task active"):
		print("TASK_STATE ",task," day=",day)
		return
	# 只在隔离档案模拟已经完成999个有效击杀，验证最后一只的真实奖励资格。
	task["progress"]=999
	var wallet: int=Global.global_game_state.coin_value
	_check(is_instance_valid(encounter.summon_timer) and is_equal_approx(encounter.summon_timer.wait_time, 5.0 / 0.9), "僵尸岛白爵士的实际援军间隔")
	await encounter.summon_timer.timeout
	encounter.summon_timer.stop()
	var source: Zombie000Base=null
	for ref: WeakRef in encounter._summons.values():
		source=ref.get_ref()
		if is_instance_valid(source):break
	if not _check(is_instance_valid(source) and not source.allows_loot_drops,"actual timer summoned restricted enemy"):
		return
	source.global_position=_game.board.cell_at(Vector2i(source.lane,4)).get_spawn_global_position()
	source.drop_item_component.drop_coin_rate=1.0
	source.be_attack_to_death(false)
	_check(_active_pickups().is_empty(),"no direct restricted death rewards")
	var after: Dictionary=state.quests.records.get(id,{})
	print("QUEST_SOURCE_RESULT progress=",after.get("progress",0)," status=",after.get("status",""))
	_check(int(after.get("progress",0))==999,"restricted death cannot advance paid task")
	if after.get("status","")=="complete":
		var issue: String=AdventureQuestService.claim(state,Global.adventure_inventory,Global.global_game_state,Global.save_service.save_now,id,str(after.get("period","")),day)
		print("QUEST_CLAIM_RESULT issue=",issue," coin_delta=",Global.global_game_state.coin_value-wallet)
		_check(not issue.is_empty() or Global.global_game_state.coin_value==wallet,"restricted death cannot unlock paid quest reward")

func _preview_reward() -> void:
	# 从正式场景实际离树，使用冻土自身的无 Global.game_para 制作预览入口。
	AdventureSession.commit_map_return()
	if not _check(get_tree().change_scene_to_file("res://scenes/adventure/frozen_tundra_battle.tscn")==OK,"open real tundra preview"):
		return
	await get_tree().process_frame
	await get_tree().process_frame
	_game=get_tree().current_scene as MainGameManager
	if not _check(is_instance_valid(_game) and AdventureSession.is_stage_preview and not _game.preview_return_scene.is_empty(),"actual preview scene identity"):
		return
	for frame: int in range(1500):
		if _game.main_game_progress==MainGameManager.E_MainGameProgress.CHOOSE_CARD and _game.card_manager.is_norm_appeared:break
		await get_tree().process_frame
	var chooser: CardSlotNorm=_game.card_manager.card_slot_norm
	for uid: String in Global.global_game_state.adventure_state.selected_card_uids:
		var candidate: CardCandidateContainer=chooser.card_slot_candidate.get_adventure_candidate(uid)
		if candidate!=null:candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	for frame: int in range(1500):
		if _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME:break
		await get_tree().process_frame
	if not _check(_game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME,"actual preview battle starts"):
		return
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	_parent=_game.drop_item_manager.dim_coin.all_drop_coin_parent
	var manager: ZombieManager=_game.zombie_manager
	var waves: ZombieWaveManager=manager.zombie_wave_manager
	var runtime: AdventureBattleRuntime=_game.adventure_runtime
	waves.stop_wave_refresh()
	var flag: int=runtime.phase.wave_profile.flag_wave_numbers()[0]
	waves.curr_wave=flag-2
	waves.start_next_wave()
	for frame: int in range(1500):
		if runtime._started_waves.has(flag):break
		await get_tree().process_frame
	if not _check(runtime._started_waves.has(flag),"real preview flag started"):
		return
	for z: Zombie000Base in manager.all_zombies_1d.duplicate():
		if not z.is_death:
			z.global_position=_game.board.cell_at(Vector2i(z.lane,4)).get_spawn_global_position()
			z.drop_item_component.drop_coin_rate=1.0
			z.be_attack_to_death(false)
	_check(runtime._cleared_waves.has(flag),"real preview flag cleared")
	var pickups: Array[BattlePickup]=_active_pickups()
	print("PREVIEW_SOURCE_RESULT count=",pickups.size())
	_check(pickups.is_empty(),"preview cannot generate profile reward pickup")
	for p: BattlePickup in pickups:
		if p is MaterialPickup:
			var item: String=str(p.item_id)
			var before: int=Global.adventure_inventory.get_item_count(item)
			p.collect(0.1,false)
			await get_tree().create_timer(0.2,false).timeout
			var after: int=Global.adventure_inventory.get_item_count(item)
			print("PREVIEW_GRANT_RESULT item=",item," delta=",after-before)
			_check(after==before,"actual preview collection cannot write inventory")
