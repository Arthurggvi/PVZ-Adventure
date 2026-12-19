## 等级、试炼及主题选择的公共卡面；所有候选都来自已保存Run。
extends VBoxContainer
class_name RiftGrowthView

## [param state] 当前进度，[param requested] 控制器请求。
func setup(state: RiftRunState,requested: Callable) -> void:
	var phase: String=str(state.data.phase) # 已冻结的待选择状态。
	var title: String=""
	var subtitle: String=""
	var options: Array[Dictionary]=[]
	match phase:
		RiftRunState.LEVEL:
			title="成长"
			subtitle="等级 %d · 保底容量 +%d"%[int(state.data.level)+1,state.rules.level_curve.capacity_gain(int(state.data.level)+1)]
			for id: String in state.data.level_offers:
				var parts: PackedStringArray=str(state.rules.level_rewards[id].label).split(" · ",true,1)
				options.append({"id":id,"title":parts[0],"detail":parts[1] if parts.size()>1 else "","enabled":true,"command":"level"})
		RiftRunState.FLOOR:
			title="签下试炼"
			var remaining: int=(2 if state.data.trial_context=="after_boss" else 1)-state.data.trial_picks.size()
			subtitle="还需选择 %d 项 · 强化持续至本局结束"%remaining
			for id: String in state.data.trial_offers:
				var parts: PackedStringArray=str(state.rules.cycle.trial_definition(id,int(state.data.floor)).label).split(" · ",true,1)
				options.append({"id":id,"title":parts[0],"detail":parts[1] if parts.size()>1 else "","enabled":not id in state.data.trial_picks,"command":"trial"})
		RiftRunState.THEME:
			title="下一段旅程"
			subtitle="选择新的战场，复访会大幅提高难度。"
			for id: String in state.data.theme_offers:
				var label: String=RiftThemeHistory.label(state,id)
				options.append({"id":id,"title":str(state.rules.cycle.themes[id].label),"detail":label.trim_prefix(str(state.rules.cycle.themes[id].label)).strip_edges(),"enabled":true,"command":"theme"})
	var heading: Label=RiftUiStyle.label(self,title,48,RiftUiStyle.GOLD)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var info: Label=RiftUiStyle.label(self,subtitle,28)
	info.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var cards:=HBoxContainer.new() # 同一批次一次展示，无隐藏滚动。
	cards.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(cards)
	for option: Dictionary in options:
		RiftUiCard.create(cards,option.title,option.detail,RiftUiStyle.GOLD,Vector2(0,250),requested.bind(option.command,option.id,{}),option.enabled)
