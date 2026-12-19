## 草坪首胜的战斗验收共用原生戴夫输入、剧情事务与礼包回执。
extends RefCounted

## 真实战斗在检查点临时挂载的家园对白脚本。
const Opening := preload("res://scripts/adventure/tutorial/journey_dave_dialogue.gd")
## 独立读取对白和礼包的档案收据。
const Progress := preload("res://scripts/adventure/tutorial/tutorial_progress.gd")

## 在 [param controller] 下逐句点击首次家园对白；等覆盖层退出，再校验本次对白与礼包均已记录。
static func read_home_opening(controller: AdventureContinuationController) -> bool:
	var state: AdventureState = Global.global_game_state.adventure_state # 当前隔离档案。
	var tree := controller.get_tree() # 暂停中的战斗仍推进原生对白及其输入计时器。
	var deadline := Time.get_ticks_msec() + 20000 # 上限包含钱币入场、对白和戴夫离场。
	var dialogue: Opening # 捕获本次战斗的实例，地图补播不能冒充首胜演出。
	while Time.get_ticks_msec() < deadline and not is_instance_valid(dialogue):
		for child in controller.find_children("*", "Control", true, false): # 只在续战控制器下寻找首胜对白。
			if child is Opening and child.step == Progress.HOME_OPENING:
				dialogue = child
				break
		if not is_instance_valid(dialogue):
			await tree.process_frame
	if not is_instance_valid(dialogue) or Progress.story_resolved(state, Progress.HOME_OPENING):
		return false
	var last_read := -1 # 记录实际输入的最后一句，避免一次停顿被多次计数。
	var total: int = dialogue._conversation.dialogue_resource.dialog_detail_list.size() # 使用当前正式剧本。
	while Time.get_ticks_msec() < deadline and is_instance_valid(dialogue) and not dialogue.is_queued_for_deletion():
		if not tree.paused or is_instance_valid(controller.dialog):
			return false
		var speech: Control = dialogue._conversation # 原生面板负责停顿、防连点与最终保存。
		if is_instance_valid(speech) and not speech.closing and speech.line_index == last_read + 1 and speech.hold_timer.is_stopped():
			last_read = speech.line_index
			speech.request_advance()
		await tree.process_frame
	return last_read == total - 1 and Progress.story_resolved(state, Progress.HOME_OPENING) and Progress.home_gift_granted(state)
