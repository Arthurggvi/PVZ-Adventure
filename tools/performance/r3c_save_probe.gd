## 实际档案快照与持久化事务的独立测量；不使用真实玩家档。
extends Node

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r3c-save-probe"))
	Global.save_service.stop_autosave()
	var profile := "r3c-probe"
	DirAccess.make_dir_recursive_absolute("user://" + profile)
	Global.user_manager.curr_user_name = profile
	assert(Global.reload_session_for_current_user())
	var output: Dictionary = {}
	for count: int in [32, 512]:
		while Global.adventure_inventory.list_cards().size() < count:
			var uid: String = Global.adventure_inventory.add_card(CharacterRegistry.PlantType.P001PeaShooterSingle)
			assert(not uid.is_empty())
		assert(Global.save_service.save_now())
		var rows: Array[Dictionary] = []
		var path: String = "user://" + profile + "/GlobalSaveGame.json"
		for index: int in 20:
			Global.global_game_state.coin_value += 1
			var start: int = Time.get_ticks_usec()
			var data: Dictionary = Global.save_service._capture_save_data()
			var captured: int = Time.get_ticks_usec()
			assert(not data.is_empty())
			assert(Global.save_service._persist_snapshot(path, data))
			var finished: int = Time.get_ticks_usec()
			var checked: Dictionary = SaveFileStore.read(path, true)
			assert(checked.ok and int(checked.data.coin_value) == Global.global_game_state.coin_value)
			assert(checked.data.adventure.cards.size() == count)
			var backup: Dictionary = SaveFileStore.read(path + SaveFileStore.BACKUP_SUFFIX)
			assert(backup.ok and int(backup.data.coin_value) == Global.global_game_state.coin_value - 1)
			rows.append({"capture_ms":float(captured-start)/1000.0,"persist_ms":float(finished-captured)/1000.0,"total_ms":float(finished-start)/1000.0,"bytes":checked.source.size()})
		output[str(count)] = rows
	assert(Global.save_service.save_now())
	var args: PackedStringArray = OS.get_cmdline_user_args()
	assert(args.size() == 1)
	var file: FileAccess = FileAccess.open(args[0], FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(output))
	file.close()
	print("R3C_SAVE_PROBE_PASS")
	get_tree().quit(0)
