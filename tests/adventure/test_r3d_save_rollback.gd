## 真实磁盘故障：通过正式任务服务和 SaveService 触发写入失败、资产回滚和原档保护。
extends Node

## 新版候选文件独有，沿用真实文件故障覆盖同一回滚边界。
const DiskFault = preload("res://tests/support/save_disk_fault.gd")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r3d-save-rollback"))
	Global.save_service.stop_autosave()
	var profile := "r3d-rollback"
	assert(Global.user_manager.add_user(profile).is_empty())
	assert(Global.user_manager.set_current_user(profile) and Global.reload_session_for_current_user())
	var state: AdventureState = Global.global_game_state.adventure_state
	Global.record_quest_event("stage_cleared","zombie_island.lawn/normal")
	assert(AdventureQuestService.completed(state,"first_expedition"))
	assert(Global.save_service.save_now())
	assert(Global.save_service.save_now())
	var path: String = "user://" + profile + "/GlobalSaveGame.json"
	var blocked_backup: String = path + SaveFileStore.BACKUP_SUFFIX
	var main_bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var backup_bytes: PackedByteArray = FileAccess.get_file_as_bytes(path + SaveFileStore.BACKUP_SUFFIX)
	assert(not main_bytes.is_empty() and not backup_bytes.is_empty())
	var before: Dictionary = state.save_snapshot()
	var coin: int = Global.global_game_state.coin_value
	# 备份路径被目录占用，正式文件晋升前必须失败，不修改生产 writer 或 mock persist。
	assert(DiskFault.install(blocked_backup))
	var day: String = AdventureQuestService.checkpoint_today()
	print("EXPECTED_PENDING_FAILURE_BEGIN")
	var issue: String = AdventureQuestService.claim(state, Global.adventure_inventory, Global.global_game_state,
		Global.save_service.save_now, "first_expedition", "", day)
	print("EXPECTED_PENDING_FAILURE_END")
	assert(not issue.is_empty())
	assert(state.save_snapshot() == before and Global.global_game_state.coin_value == coin)
	assert(FileAccess.get_file_as_bytes(path) == main_bytes)
	assert(DiskFault.remove(blocked_backup))
	assert(FileAccess.get_file_as_bytes(path + SaveFileStore.BACKUP_SUFFIX) == backup_bytes)
	issue = AdventureQuestService.claim(state, Global.adventure_inventory, Global.global_game_state,
		Global.save_service.save_now, "first_expedition", "", day)
	assert(issue.is_empty() and AdventureQuestService.claimed(state,"first_expedition"))
	assert(Global.global_game_state.coin_value == coin+2000)
	assert(FileAccess.get_file_as_bytes(path+SaveFileStore.BACKUP_SUFFIX)==main_bytes)
	assert(SaveFileStore.read(path).data.adventure.quests.records.first_expedition.status=="claimed")
	assert(not AdventureQuestService.claim(state,Global.adventure_inventory,Global.global_game_state,
		Global.save_service.save_now,"first_expedition","",day).is_empty())
	assert(Global.global_game_state.coin_value == coin+2000)
	assert(Global.reload_session_for_current_user())
	assert(AdventureQuestService.claimed(Global.global_game_state.adventure_state,"first_expedition"))
	print("R3D_REAL_DISK_ROLLBACK_PASS")
	get_tree().quit(0)
