## Isolated regression for the reward commit and incremental task UI.
extends Node

const QuestWindow = preload("res://scripts/adventure/ui/quest_window.gd")

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("adventure-persist-test"))
	# 使用隔离写入门及正式开户协议，不能只创建空目录冒充已绑定档案。
	assert(Global.start_profile_services())
	var profile := "quest-claim-%d" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(profile).is_empty())
	assert(Global.user_manager.set_current_user(profile) and Global.reload_session_for_current_user())
	var state: AdventureState = Global.global_game_state.adventure_state
	AdventureStageCatalog.mark_cleared(state, AdventureStageCatalog.LAWN_ID, StagePhaseDefinition.Kind.NORMAL)
	Global.refresh_quests()
	assert(AdventureQuestService.completed(state, "first_expedition"))
	var window := QuestWindow.new()
	add_child(window)
	window._select_task("first_expedition")
	var detail: Node = window._details.get_child(0)
	var button: Button = window._claim_button
	var directory = window._directory
	var daily: Button = directory._rows["daily_frontline_sweep"].button
	var archived: VBoxContainer = directory._sections["已完成"].entries
	var before_coin: int = Global.global_game_state.coin_value
	var before_exp: int = state.experience
	var start: int = Time.get_ticks_usec()
	window._claim_reward()
	print("Quest claim synchronous callback: ", (Time.get_ticks_usec() - start) / 1000.0, " ms")
	assert(AdventureQuestService.claimed(state, "first_expedition"))
	assert(Global.global_game_state.coin_value == before_coin + 2000)
	assert(state.experience == before_exp + 500)
	assert(window._details.get_child(0) == detail)
	assert(window._claim_button == button and button.disabled)
	assert(directory._rows["daily_frontline_sweep"].button == daily)
	assert(directory._rows["first_expedition"].button.get_parent() == archived and archived.visible)
	assert(directory._rows.has("first_craft"))
	assert(window._reward_burst.get_parent() == window._canvas)
	var path := "user://" + profile + "/GlobalSaveGame.json"
	assert(SaveFileStore.read(path).data.adventure.quests.records.first_expedition.status == "claimed")
	var before: Dictionary = state.quests.to_dict()
	assert(not AdventureQuestService.claim(state, Global.adventure_inventory, Global.global_game_state,
		Global.save_service.save_now, "first_expedition", "", AdventureQuestService.today()).is_empty())
	assert(state.quests.to_dict() == before)
	assert(Global.global_game_state.coin_value == before_coin + 2000)
	# Failure injection: no durable commit must undo all reward mutations.
	var day: String = AdventureQuestService.today()
	var record: Dictionary = state.quests.records.daily_frontline_sweep
	record.status = "complete"
	record.progress = 1000
	before = state.quests.to_dict()
	var coins: int = Global.global_game_state.coin_value
	var exp: int = state.experience
	assert(not AdventureQuestService.claim(state, Global.adventure_inventory, Global.global_game_state,
		func(): return false, "daily_frontline_sweep", day, day).is_empty())
	assert(state.quests.to_dict() == before)
	assert(Global.global_game_state.coin_value == coins and state.experience == exp)
	_verify_terminal_materials(state, day)
	window.queue_free()
	await get_tree().process_frame
	# 当前进程只有本测试创建的隔离档案；正式退出交还写入门。
	print("PASS: atomic reward, duplicate prevention, rollback, unchanged row/detail reuse and archive movement")
	get_tree().quit(0)

## Both first claims and pre-upgrade receipts must grant the new materials exactly once.
func _verify_terminal_materials(state: AdventureState, day: String) -> void:
	var id := "hundred_night_battle"
	var wallet: GlobalGameState = Global.global_game_state
	var materials := ["fertilizer_lv5", "growth_agent_lv5"]
	for status: String in ["complete", "claimed"]: # Model unclaimed and legacy claimed task records.
		state.quests.records[id] = {"status": status, "progress": 1, "period": ""}
		var before: Dictionary = state.items.duplicate()
		var coin: int = wallet.coin_value
		var exp: int = state.experience
		assert(AdventureQuestService.claim(state, Global.adventure_inventory, wallet, Global.save_service.save_now, id, "", day).is_empty())
		for material: String in materials:
			assert(int(state.items.get(material, 0)) == int(before.get(material, 0)) + 1)
		assert(state.quests.records[id].reward_packs.terminal_materials_v1)
		assert(wallet.coin_value == coin + (10000 if status == "complete" else 0))
		assert(state.experience == exp + (5000 if status == "complete" else 0))
		before = state.items.duplicate()
		assert(not AdventureQuestService.claim(state, Global.adventure_inventory, wallet, Global.save_service.save_now, id, "", day).is_empty())
		assert(state.items == before)
	print("PASS terminal materials: first claim, legacy supplement, duplicate prevention")
