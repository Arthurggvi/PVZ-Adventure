## 仅在本档有天梯数据时核验连续通关记录，主菜单不预加载天梯目录。
extends RefCounted

## 从 [param checkpoint] 补记 [param state] 的真实入场和最高通关层。
static func observe(state: AdventureState, checkpoint: Dictionary) -> void:
	var checked: Dictionary = LadderCheckpoint.decode(checkpoint) # 最高层须与逐层永久战绩一致。
	if checked.is_empty():
		return
	var highest: int = int(checked.highest) # 只把真实最高通关层作为胜利。
	if highest > 0 or not checked.active.is_empty() or not checked.history.is_empty():
		state.quests.facts["ladder_seen"] = true
	if highest >= 1:
		state.quests.facts["ladder_entered"] = true
	if highest >= 5:
		state.quests.facts["ladder_boss"] = true

## 日常只采信已保存的当日胜利回执；首次通关与重复通关等价。
## 回执的结束日期而非开局日期决定任务周期，永久最高层不能充当当天证据。
static func has_daily_win(checkpoint: Dictionary, day: String) -> bool:
	if checkpoint.is_empty() or day.is_empty():
		return false
	var checked: Dictionary = LadderCheckpoint.decode(checkpoint) # 先复核正式存档契约。
	if checked.is_empty():
		return false
	for receipt: Dictionary in checked.history:
		if receipt.result == "victory" and int(receipt.floor) <= int(checked.highest) \
				and int(receipt.elapsed_ms) > 0 and GameTimeService.date_at(int(receipt.ended_at)) == day:
			return true
	return false
