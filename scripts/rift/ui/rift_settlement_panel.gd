## 公开已落盘回执；不读取历史库存，不重复计算或领取。
extends VBoxContainer
class_name RiftSettlementPanel

## [param receipt] 已保存结算回执，[param state] 终局元数据。
func setup(receipt: Dictionary,state: RiftRunState) -> void:
	if receipt.is_empty():
		_line("结算尚未保存。",true)
		return
	_line("旅途终结 · 第%d层 / 第%d房 · Boss %d"%[int(state.data.floor),int(state.data.room),int(state.data.boss_wins)],true)
	_line("总耗时 "+duration(int(receipt.elapsed_ms)))
	_line("最终结算分数  %d / 10000"%int(receipt.score),true)
	_line("进度基准  %d"%int(receipt.progress))
	_line("最终构筑估值  %.1f"%(float(receipt.build_x2)/2.0))
	var names: Array[String]=["构筑质量","敌军击破","战斗表现"] # 对应三项权重。
	for index: int in names.size():
		var delta: float=float(receipt.adjustments[index]) # 已冻结的修正值。
		_line("%s  %.1f%% · %s%.2f分"%[names[index],float(receipt.quality[index])*100.0,"+" if delta>=0 else "",delta])
	var weights: Array[float]=state.rules.settlement.quality_weights # 实际配置，不在UI重建评分常量。
	_line("累计击破威胁 %.2f · 普通及精英 %d胜/%d负"%[float(state.data.statistics.threat_x4)/4.0,int(state.data.wins)-int(state.data.boss_wins),int(state.data.losses)])
	_line("三项按%.0f%% / %.0f%% / %.0f%%加权；修正受进度上限约束，最后统一取整。"%[weights[0]*100.0,weights[1]*100.0,weights[2]*100.0])
	_line("每日此前累计 %d分 · 奖励效率 %.2f%%"%[int(receipt.prior_score),float(receipt.efficiency)*100.0])
	_line("有效奖励分  %d"%int(receipt.effective),true)
	_line("已发放金币  %d"%int(receipt.coins),true)
	if receipt.has("prior_coins"):
		_line("今日金币 %d / %d"%[int(receipt.prior_coins)+int(receipt.coins),RiftSettlementProfile.DAILY_COIN_CAP])
	for level: int in range(1,4):
		_line("%d级生长剂 × %d"%[level,int(receipt.items.get("growth_agent_lv%d"%level,0))])
	_line("奖励与历史已保存至当前玩家档案。每日效率不影响真实成绩。")

## [param milliseconds] 实际前台毫秒；小时不取模。
static func duration(milliseconds: int) -> String:
	var seconds: int=maxi(0,milliseconds/1000) # 只在展示时转换单位。
	return "%02d:%02d:%02d"%[seconds/3600,seconds/60%60,seconds%60]

## [param message] 普通文本，[param heading] 重要数值。
func _line(message: String,heading: bool=false) -> void:
	var node:=Label.new() # 原生文字，无资源预载。
	node.text=message
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if heading:
		node.add_theme_font_size_override("font_size",24)
	add_child(node)
