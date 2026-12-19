## 分开记录包含阅读时间的启动耗时和点击后耗时，均不含引擎启动。
## 同一入口在无头与图形模式下使用隔离存档验收。
extends Node

## 新版候选文件独有，沿用真实文件故障覆盖同一回滚边界。
const DiskFault = preload("res://tests/support/save_disk_fault.gd")

## 复用回城验收的背景细节检查。
const CoastalFrameCheck = preload("res://tests/adventure/coastal_frame_check.gd")

var _started_usec := 0

func _ready() -> void:
	assert(OS.get_user_data_dir().contains("startup-boot-test"), "Must isolate user data")
	get_tree().current_scene = null
	get_tree().create_timer(20.0, true, false, true).timeout.connect(func():
		push_error("FAIL: bootstrap never reached an interactive menu")
		get_tree().quit(1))
	_started_usec = Time.get_ticks_usec()
	if get_tree().change_scene_to_file("res://scenes/main/00Bootstrap.tscn") != OK:
		push_error("FAIL: bootstrap scene cannot be instantiated")
		get_tree().quit(1)
		return
	var clicked := await preload("res://tests/support/startup_input.gd").confirm(get_tree()) # 经过正式阅读页的点击时刻。
	_watch(clicked)

## [param clicked] 是确认进入游戏的单调微秒时间，终点为已完成揭幕的城镇。
func _watch(clicked: int) -> void:
	while true:
		var scene: Node = get_tree().current_scene
		if is_instance_valid(scene) and scene.scene_file_path == 				"res://scenes/main/01StartMenuCoastal.tscn":
			var transition: Node = scene.get_node_or_null("SceneTransition")
			if transition != null and scene.is_visual_ready() and not transition.busy:
				if AllCards.is_catalog_materialized():
					push_error("FAIL: main menu unexpectedly initialized card catalogue")
					get_tree().quit(1)
					return
				var ready_usec := Time.get_ticks_usec() # 揭幕耗时不含验收读回。
				var ready_ms := roundi(float(ready_usec - _started_usec) / 1000.0) # 含阅读等待的总耗时。
				var graphical := DisplayServer.get_name() != "headless" # 无渲染设备只核对冷启动流程。
				if graphical:
					await RenderingServer.frame_post_draw
					var sampler_error := CoastalFrameCheck.sampler_budget_error(scene.host) # 验证正式合成的各次绘制。
					if not sampler_error.is_empty():
						push_error("FAIL: " + sampler_error)
						get_tree().quit(1)
						return
					var town_frame: Image = scene.host.capture_image() # 仅检查最终城镇背景，避免 UI 掩盖白屏。
					var frame_error := CoastalFrameCheck.error_for(town_frame) # 揭幕后的画面失败原因。
					if not frame_error.is_empty():
						push_error("FAIL: " + frame_error)
						get_tree().quit(1)
						return
				print("PASS: bootstrap → interactive coastal menu; elapsed_ms=", ready_ms,
					"; click_to_menu_ms=", roundi((ready_usec - clicked) / 1000.0),
					"; visual_check=", "passed" if graphical else "skipped (headless)")
				if OS.get_cmdline_user_args().has("--confirmed-exit"):
					_confirm_menu_exit(scene)
				else:
					get_tree().quit(0)
				return
		await get_tree().process_frame

## 真实确认入口：访客/登录档案、拒绝保存故障与同帧重复确认。
func _confirm_menu_exit(scene: Node) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--exit-profile"):
		var user: String = "audio-exit-test"
		assert(Global.user_manager.add_user(user).is_empty())
		assert(Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user())
		assert(Global.save_service.save_now())
		if args.has("--exit-save-failure"):
			var blocked_backup: String = "user://" + user + "/GlobalSaveGame.json" + SaveFileStore.BACKUP_SUFFIX
			assert(DiskFault.install(blocked_backup))
			scene.dialogs.open_exit_confirmation(true)
			print("EXPECTED_SAVE_FAILURE_BEGIN")
			scene._confirm_exit()
			print("EXPECTED_SAVE_FAILURE_END")
			assert(not scene._exit_committed and not SoundManager._quit_committed)
			assert(scene.dialogs.panel.visible and not scene.dialogs.confirm.visible)
			assert(DiskFault.remove(blocked_backup))
			scene.dialogs.close_panel()
			print("AUDIO_EXIT_SAVE_FAILURE_PRESERVED")
	scene.dialogs.open_exit_confirmation(not Global.user_manager.curr_user_name.is_empty())
	scene.dialogs.exit_confirmed.emit()
	assert(scene._exit_committed and SoundManager._quit_committed)
	# 同一帧第二次确认不得再次保存或重启退出事务。
	scene._confirm_exit()
	print("AUDIO_EXIT_CONFIRMED_PASS")
