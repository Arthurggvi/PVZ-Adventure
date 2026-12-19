## 固定角色、胜场角色和普通培养角色的独立回归；真实园丁战斗只装配一个主动。
extends Node

var _battle: MainGameManager
var _runtime: CharacterSkillRuntime

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(60.0,true,false,true).timeout.connect(func(): push_error("GROWTH TIMEOUT"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("growth-policy-user"))
	Global.save_service.stop_autosave()
	var username: String = "growth-policy-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var progress: CharacterSkillProgress = state.character_skills
	var farmer: Array[Dictionary] = CharacterSkillRoster.skills_for(CharacterSkillRoster.DEFAULT_CHARACTER)
	assert(farmer.size()==1 and CharacterSkillRoster.active_count(CharacterSkillRoster.DEFAULT_CHARACTER)==1)
	assert(progress.rank_for(farmer[0])==1 and progress.advance(farmer[0])==0 and progress.advance_from_victory(farmer[0])==0)
	var fixed_definition: CharacterSkillDefinition = CharacterSkillCatalog.active_definition(farmer[0],7,CharacterSkillCatalog.original_for(CharacterSkillRoster.DEFAULT_CHARACTER),0.0)
	assert(fixed_definition.rank==1 and fixed_definition.cooldown_seconds==90.0)
	var equipment:=PlayerEquipmentService.new(state.equipment)
	var don_uid: String=equipment.grant(DonVictoryProgress.ROLE)
	var whale_uid: String=equipment.grant(&"deepseek_whale")
	assert(not don_uid.is_empty() and not whale_uid.is_empty())
	for role: StringName in [CharacterSkillRoster.DEFAULT_CHARACTER,DonVictoryProgress.ROLE]:
		assert(CharacterSkillRoster.crystal_id(role).is_empty())
		assert(not ItemRegistry.has_item("character_crystal_"+String(role)))
	var crystals: int=0
	for item: String in ItemRegistry.ITEMS:
		if ItemRegistry.ITEMS[item].has("character_crystal_tint"):
			crystals+=1
	assert(crystals==9 and not ItemRegistry.has_item(""))
	var research:=CharacterSkillResearch.new(state,Global.adventure_inventory,func():return true,func():return true)
	assert(research.characters()==[&"deepseek_whale"])
	assert(not research.quote(CharacterSkillRoster.DEFAULT_CHARACTER,farmer[0].id).ready)
	for skill: Dictionary in CharacterSkillRoster.skills_for(DonVictoryProgress.ROLE):
		assert(progress.rank_for(skill)==1 and progress.advance(skill)==0)
		assert(not research.quote(DonVictoryProgress.ROLE,skill.id).ready)
		assert(not research.purchase(DonVictoryProgress.ROLE,skill.id,1).get("ok",false))
	var whale: Dictionary=CharacterSkillRoster.skills_for(&"deepseek_whale")[0]
	assert(progress.advance_from_victory(whale)==0 and progress.advance(whale)==2)
	assert(equipment.equip(don_uid))
	var loadout: CharacterSkillLoadout=CharacterSkillLoadout.capture(state.equipment,progress)
	assert(DonVictoryProgress.eligible(loadout))
	for i: int in range(5):
		assert(DonVictoryProgress.record(state,loadout,i).is_empty())
		assert(state.don_victory_progress==i+1)
	var upgrade: Dictionary=DonVictoryProgress.record(state,loadout,123)
	assert(not upgrade.is_empty() and upgrade.rank==2 and state.don_victory_progress==0)
	assert(equipment.unequip(don_uid))
	print("GROWTH PASS policy, 9 crystals, exclusive victory advancement, research gating")
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot.uid))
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
	_battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"growth_policy")
	_runtime = _battle.character_skill_runtime
	assert(_runtime._actives.size()==1 and _runtime.definition(0).id==&"default_farmer_refresh")
	assert(_runtime.definition(1)==null and _runtime.definition(2)==null)
	assert(_runtime.definition(0).cooldown_seconds==90.0 and _runtime.definition(0).rank==1)
	var card: Card=_battle.card_slot_root.curr_cards[0]
	card.add_cooldown_penalty(10.0)
	assert(_runtime.try_activate(0) and is_zero_approx(card._cool_timer))
	assert(is_equal_approx(_runtime.remaining_seconds(0),90.0))
	print("GROWTH PASS real farmer single active and fixed cooldown")
	# 用实际关卡掉落配置验证晶石奖励，及真实天梯仓库的兑换门禁。
	var phase: StagePhaseDefinition = AdventureSession.active_phase
	var reward_service: Script = load("res://scripts/adventure/adventure_reward_service.gd")
	var wallet: GlobalGameState = Global.global_game_state
	wallet.ladder_checkpoint = LadderCheckpoint.empty()
	wallet.ladder_checkpoint["points"] = 1000
	# 固定时钟注入，不接触系统日期或生产时钟存档。
	var clock: Callable = func(): return 1796000000
	var ladder := LadderRepository.new(wallet,Global.adventure_inventory,func():return true,func():return true,clock,clock)
	for role: StringName in [CharacterSkillRoster.DEFAULT_CHARACTER,DonVictoryProgress.ROLE]:
		var removed_id: String = "character_crystal_"+String(role)
		var rng := RandomNumberGenerator.new()
		rng.seed=1234
		var reward: Dictionary = reward_service.prepare(phase,phase.drop_table,state.claimed_rewards,false,rng)
		assert(reward.get("ok",false) and not reward.items.has(removed_id))
		assert(not Global.adventure_inventory.add_item(removed_id,1))
		assert(not ladder.exchange(role,1) and int(ladder.view().points)==1000)
	var rng := RandomNumberGenerator.new()
	rng.seed=1234
	var reward: Dictionary = reward_service.prepare(phase,phase.drop_table,state.claimed_rewards,false,rng)
	var crystal: String = CharacterSkillRoster.crystal_id(&"deepseek_whale")
	assert(reward.get("ok",false) and not reward.items.has(crystal) and not reward.floor_items.has(crystal))
	assert(ladder.exchange(&"deepseek_whale",1) and int(ladder.view().points)==1000-LadderShopCatalog.CRYSTAL_PRICE)
	print("GROWTH PASS no campaign crystal; ladder exchange preserved")
	print("GROWTH POLICY PASS")
	get_tree().quit(0)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout
