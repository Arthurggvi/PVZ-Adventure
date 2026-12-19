## 隔离档案下检查早期探索、剧情顺序与玩法门槛，包括原领奖事务和存档重载。
extends Node

## 阶段身份由现有玩法目录提供。
const TEMPLE := AdventureStageRegistry.EDGAR_TEMPLE_ID
const CURRENT := &"wonderland.psychedelic_current"
## 支线目录的稳定领取身份。
const QUEST := AdventureQuestCatalog.Extra.GHOSTLY_LEAD_ID
## 复用真实进度编排与档案保存。
const Tutorial = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
const Onboarding = preload("res://scripts/adventure/quests/quest_onboarding_service.gd")
## 隔离运行允许和桌面玩家实例并行使用不同的文件。
## 首次由戴夫介绍埃德加，以及商店与本次奇境对白，须引用同一原版播放器。
const IslandIntro = preload("res://scripts/adventure/island_intro.gd")
const QuestDialogue = preload("res://scripts/adventure/tutorial/journey_dave_dialogue.gd")

## 由测试运行器提供真实时间上限及受控日志。
func _ready() -> void:
	_run.call_deferred()

## 从新档测试至解锁后重读，并补验旧版已玩的乱流许可。
func _run() -> void:
	assert(OS.get_user_data_dir().contains("wonderland-story"))
	assert(not RiftModeAccess.available(), "未加载档案时隐藏乱流入口")
	assert(Global.start_profile_services())
	assert(Global.user_manager.add_user("wonderland-story").is_empty())
	assert(Global.user_manager.set_current_user("wonderland-story") and Global.reload_session_for_current_user())
	var wallet: GlobalGameState = Global.global_game_state # 隔离档案的钱包与跨模式快照。
	var state: AdventureState = wallet.adventure_state # 重载后重新获取权威对象。
	var day: String = AdventureQuestService.checkpoint_today() # 领取和同步使用同一经济日。
	assert(not DailyTrialEntry.is_available() and not RiftModeAccess.available())
	assert(not AdventureStageCatalog.wonderland_unlocked(state), "新档不得开放大陆")
	assert(not AdventureStageCatalog.is_unlocked(AdventureStageRegistry.PSYCHEDELIC_CURRENT, state))
	var catalog: Script = load("res://scripts/adventure/destination_catalog.gd")
	assert(not catalog._available("wonderland"), "航海图必须同步锁定")
	var locked_layout: Dictionary = catalog.new().load_layout()
	assert(not locked_layout.is_empty() and not locked_layout.destinations.any(func(entry: Dictionary) -> bool: return entry.id == "wonderland"))
	var prior := AdventureState.new()
	AdventureStageCatalog.mark_cleared(prior, CURRENT, StagePhaseDefinition.Kind.NORMAL)
	assert(AdventureStageCatalog.wonderland_unlocked(prior), "保留已经实际通过大陆的旧档")
	AdventureQuestService.synchronize(state, day)
	assert(Onboarding.story_step(state, Onboarding.WONDERLAND_SCENE).is_empty())
	assert(not state.quests.records.has(QUEST) and not state.quests.records.has("daily_rift_settlement"))

	AdventureStageCatalog.mark_cleared(state, TEMPLE, StagePhaseDefinition.Kind.NORMAL)
	assert(DailyTrialEntry.is_available())
	assert(not catalog._available("wonderland"), "神殿普通不开放大陆")
	assert(Onboarding.story_step(state, AdventureSession.MAP_SCENE).is_empty())
	AdventureStageCatalog.mark_cleared(state, TEMPLE, StagePhaseDefinition.Kind.TERMINAL)
	assert(Tutorial.temple_doctor_defeated(state), "旧档缺少新字段时仍补认已结算的终末")
	var island: Dictionary = state.regions[AdventureStageRegistry.REGION_ID] # 新版快捷终末结算明确不记录真正击败。
	island[Tutorial.DOCTOR_DEFEATED] = false
	assert(not catalog._available("wonderland"), "快捷通关不开放大陆")
	assert(Onboarding.story_step(state, AdventureSession.MAP_SCENE).is_empty())
	island[Tutorial.DOCTOR_DEFEATED] = true
	state.tutorial_steps["adventure_guides_disabled"] = true
	assert(Onboarding.story_step(state, AdventureSession.MAP_SCENE) == Tutorial.EDGAR_ESCAPE)
	assert(not catalog._available("wonderland"), "真正击败仍须对白完成")
	assert(Onboarding.story_step(state, "res://scenes/adventure/psychedelic_current_battle.tscn").is_empty())
	await _play_dialogue(state, Tutorial.EDGAR_ESCAPE)
	assert(state.tutorial_steps.get(Tutorial.EDGAR_ESCAPE, false))
	assert(catalog._available("wonderland"))
	var unlocked_layout: Dictionary = catalog.new().load_layout()
	assert(unlocked_layout.destinations.any(func(entry: Dictionary) -> bool: return entry.id == "wonderland" and catalog.can_enter(entry)))
	assert(Onboarding.story_step(state, AdventureSession.MAP_SCENE).is_empty())
	assert(Onboarding.story_step(state, Onboarding.WONDERLAND_SCENE) == Tutorial.WONDERLAND_ARRIVAL)
	assert(Tutorial.mark_step(state, wallet, Global.save_service.save_now, Tutorial.WONDERLAND_ARRIVAL))
	AdventureStageCatalog.mark_cleared(state, CURRENT, StagePhaseDefinition.Kind.NORMAL)
	AdventureQuestService.synchronize(state, day)
	assert(AdventureQuestService.completed(state, QUEST), "提前通关的普通阶段要补认")
	assert(Onboarding.story_step(state, Onboarding.WONDERLAND_SCENE) == Tutorial.TELEPORTER_ACCIDENT, "普通通关立即待播，与领奖无关")
	assert(not Onboarding.battle_entry_error(state, Onboarding.WONDERLAND_SCENE, "wonderland").is_empty())

	assert(not Tutorial.mark_step(state, wallet, func() -> bool: return false, Tutorial.TELEPORTER_ACCIDENT))
	assert(not RiftModeAccess.available())
	await _play_dialogue(state, Tutorial.TELEPORTER_ACCIDENT, true)
	assert(RiftModeAccess.available() and not AdventureQuestService.claimed(state, QUEST), "不领奖也能完成事故，且无动画回调也会释放")
	assert(Onboarding.battle_entry_error(state, Onboarding.WONDERLAND_SCENE, "wonderland").is_empty())
	var coins: int = wallet.coin_value # 失败与重复点击都不可增加钱包。
	var failed: String = AdventureQuestService.claim(state, Global.adventure_inventory, wallet,
		func() -> bool: return false, QUEST, "", day) # 模拟原子写盘失败。
	assert(not failed.is_empty() and not AdventureQuestService.claimed(state, QUEST) and wallet.coin_value == coins)
	assert(AdventureQuestService.claim(state, Global.adventure_inventory, wallet,
		Global.save_service.save_now, QUEST, "", day).is_empty())
	assert(RiftModeAccess.available(), "领奖不重播已完成剧情")
	assert(Onboarding.story_step(state, Onboarding.WONDERLAND_SCENE).is_empty())
	assert(wallet.coin_value == coins + 10000)
	assert(not AdventureQuestService.claim(state, Global.adventure_inventory, wallet,
		Global.save_service.save_now, QUEST, "", day).is_empty())
	assert(wallet.coin_value == coins + 10000)
	assert(RiftModeAccess.available() and Onboarding.story_step(state, Onboarding.WONDERLAND_SCENE).is_empty())
	assert(Global.reload_session_for_current_user())
	state = wallet.adventure_state
	assert(AdventureQuestService.claimed(state, QUEST) and DailyTrialEntry.is_available() and RiftModeAccess.available())
	assert(state.quests.records.has("daily_rift_settlement"))
	assert(IslandIntro.Conversation == QuestDialogue.Conversation)
	assert(load(QuestDialogue.STAGING).can_instantiate())
	assert(load(Onboarding.WONDERLAND_SCENE).can_instantiate())

	var legacy := AdventureState.new() # 独立旧档不能继承当前档案的动作标签或模式条件。
	wallet.adventure_state = legacy
	assert(not RiftModeAccess.is_unlocked(legacy))
	wallet.rift_checkpoint = {"production": {"runs_by_content": {"DEV_RIFT_SETTLEMENT_V1_16": {"schema_version": 1}}}}
	assert(RiftModeAccess.is_unlocked(legacy), "保留旧版已开的正式乱流")
	wallet.adventure_state = state
	wallet.rift_checkpoint = {}
	AdventureStageCatalog.mark_cleared(state, AdventureStageCatalog.LAWN_ID, StagePhaseDefinition.Kind.NORMAL)
	var failed_home := HomeRepository.current_profile(func() -> bool: return false)
	assert(not failed_home.grant_opening_gift() and not Tutorial.home_gift_granted(state))
	var home := HomeRepository.current_profile()
	assert(home.grant_opening_gift() and Tutorial.home_gift_granted(state) and Tutorial.home_opening_pending(state))
	var gift: Dictionary = wallet.home_checkpoint.duplicate(true)
	assert(home.grant_opening_gift() and wallet.home_checkpoint == gift)
	assert(Global.reload_session_for_current_user())
	state = wallet.adventure_state
	assert(Tutorial.home_gift_granted(state) and Tutorial.home_opening_pending(state))
	# JSON 重读将整数表示成浮点数；从重读后的权威快照检查重复播放不改变库存。
	var reloaded_gift: Dictionary = wallet.home_checkpoint.duplicate(true)
	assert(int(reloaded_gift.owned.get(String(HomePlantingRules.POT_ASSET), 0)) == HomeRepository.OPENING_POTS)
	assert(int(reloaded_gift.seeds.get(HomePlantingRules.seed_key(HomePlantingRules.OPENING_PLANT, HomePlantingRules.OPENING_QUALITY), 0)) == 1)
	await _play_dialogue(state, Tutorial.HOME_OPENING, false, true)
	assert(not Tutorial.home_opening_pending(state) and wallet.home_checkpoint == reloaded_gift)
	print("PASS: new/legacy access, real Dave dialogue, missing animation callbacks, automatic final, claim rollback, home gift replay and reload")
	get_tree().quit()

## 真实顺序播放器和演出脚本，不直接写完成标记。末句故意禁用原生动画，证明离场不依赖回调。
func _play_dialogue(state: AdventureState, step: String, drop_animation_callbacks: bool = false, drop_enter: bool = false) -> void:
	var dialogue: Control = QuestDialogue.new()
	dialogue.state = state
	dialogue.step = step
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(dialogue)
	var conversation: Control = dialogue._conversation
	assert(is_instance_valid(conversation), "admitted dialogue")
	if drop_enter:
		conversation.actor.animation_tree.active = false
	var deadline := Time.get_ticks_msec() + 15000
	var final_seen := false
	while is_instance_valid(dialogue) and Time.get_ticks_msec() < deadline:
		if is_instance_valid(conversation) and not conversation.closing:
			var last: int = conversation.dialogue_resource.dialog_detail_list.size() - 1
			if conversation.line_index == last and drop_animation_callbacks:
				final_seen = true
				conversation.actor.animation_tree.active = false
			elif conversation.line_index >= 0 and conversation.hold_timer.is_stopped():
				if drop_enter:
					conversation.actor.start_dialog() # 重复入场回调也不得创建第二条逐句循环。
				conversation.request_advance()
				# 连点不应重复提交末句。
				if is_instance_valid(conversation) and conversation.closing:
					conversation.request_advance()
		await get_tree().process_frame
	assert(not is_instance_valid(dialogue), "dialogue did not close: " + step)
	assert(not drop_animation_callbacks or final_seen)
	layer.queue_free()
	await get_tree().process_frame
