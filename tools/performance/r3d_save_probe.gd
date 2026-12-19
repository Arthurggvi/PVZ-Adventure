## 同一真实存档协议：独立快照、字段验证、实际磁盘事务及读档恢复。
## --instrumented 仅供仓外临时分项计时的原样写入器；普通正式代码无计时分支。
extends Node

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r3d-save-probe"))
	Global.save_service.stop_autosave()
	var profile := "r3d-probe"
	DirAccess.make_dir_recursive_absolute("user://" + profile)
	Global.user_manager.curr_user_name = profile
	assert(Global.reload_session_for_current_user())
	var args: PackedStringArray = OS.get_cmdline_user_args()
	assert(args.size() >= 1)
	var store: Script = load("res://scripts/autoload/global/save_file_store.gd")
	var output: Dictionary = {}
	for count: int in [32,512,2048,4096]:
		var state: AdventureState = Global.global_game_state.adventure_state
		for index: int in range(state.cards.size(),count):
			var card := PlantCardInstance.new()
			card.uid = "PC%06d" % (index + 1)
			card.plant_type = 1 if index % 2 == 0 else 2
			card.stars = index % 11
			state.cards[card.uid] = card
			state.card_order_uids.append(card.uid)
		state.next_card_id = count + 1
		state.discover_character("plant",1)
		state.discover_character("plant",2)
		assert(Global.save_service.save_now())
		var path: String = "user://" + profile + "/GlobalSaveGame.json"
		var rows: Array[Dictionary] = []
		for index: int in 12:
			Global.global_game_state.coin_value += 1
			var start: int = Time.get_ticks_usec()
			var data: Dictionary = Global.save_service._capture_save_data()
			var captured: int = Time.get_ticks_usec()
			assert(not data.is_empty() and AdventureState.validate_save_snapshot(data.adventure))
			var validated: int = Time.get_ticks_usec()
			var stages: Dictionary = {}
			if args.has("--instrumented"):
				assert(store.call("write",path,data,stages))
			else:
				assert(SaveFileStore.write(path,data))
			var finished: int = Time.get_ticks_usec()
			var checked: Dictionary = SaveFileStore.read(path,true)
			assert(checked.ok and int(checked.data.coin_value) == Global.global_game_state.coin_value)
			assert(checked.data.adventure.cards.size() == count)
			var backup: Dictionary = SaveFileStore.read(path+SaveFileStore.BACKUP_SUFFIX)
			assert(backup.ok and int(backup.data.coin_value)==Global.global_game_state.coin_value-1)
			var read_start: int = Time.get_ticks_usec()
			var restored: AdventureState = AdventureState.from_dict(checked.data.adventure)
			var read_end: int = Time.get_ticks_usec()
			assert(restored != null and restored.card_order_uids == state.card_order_uids)
			rows.append({"capture_ms":float(captured-start)/1000.0,"validate_ms":float(validated-captured)/1000.0,
				"io_ms":float(finished-validated)/1000.0,"total_ms":float(finished-start)/1000.0,
				"hydrate_ms":float(read_end-read_start)/1000.0,"bytes":checked.source.size(),"stages":stages})
		output[str(count)] = rows
		print("R3D_SAVE_COUNT ",count)
	assert(Global.save_service.save_now())
	var file: FileAccess = FileAccess.open(args[0],FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(output));file.close()
	print("R3D_SAVE_PROBE_PASS")
	get_tree().quit(0)
