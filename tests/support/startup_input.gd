## 冷启动验收共用的真实按钮输入，正式游戏没有自动确认分支。
extends RefCounted

## [param tree] 已提交 Bootstrap 切场。等待按钮解锁后点击，返回确认时的单调微秒时间。
static func confirm(tree: SceneTree) -> int:
	await tree.scene_changed
	var boot := tree.current_scene # 必须在本次冷启动页完成操作。
	var button: Button = boot.get_node("StartupWarning/Page/EnterGame") # 使用实际点击区域，随版面缩放。
	var started := Time.get_ticks_usec() # 入树早于首次绘制，可用作阅读时长的下界检查。
	assert(button.disabled)
	while button.disabled and Time.get_ticks_usec() - started < 12_000_000:
		await tree.process_frame
	var click_time := Time.get_ticks_usec() # 与包含阅读等待的整体启动时间分开记录。
	assert(not button.disabled and click_time - started >= 3_000_000)
	assert(tree.current_scene == boot and not boot.get_node("SceneTransition").busy)
	for down: bool in [true, false]: # 在同一个按钮上完成按下与释放。
		var event := InputEventMouseButton.new() # 走视口命中测试和原生按钮状态机。
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		tree.root.push_input(event, true)
	assert(boot.get_node("SceneTransition").busy)
	return click_time
