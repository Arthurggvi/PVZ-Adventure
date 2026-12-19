## 顶栏只消费已提交Run及页面身份，不拥有奖励计算或导航状态。
extends RefCounted
class_name RiftRunHeader

## [param header] 顶栏宿主，[param state] 已提交快照，[param lobby] 是否大厅。
## [param subpage] 当前独立子页，[param requested] 唯一玩家意图出口。
static func render(header: HBoxContainer,state: RiftRunState,lobby: bool,subpage: String,requested: Callable) -> void:
	RiftUiStyle.clear(header)
	if not subpage.is_empty():
		RiftUiStyle.label(header,Global.localization.revision_text("ui.rift.ui.production.rift_run_header.render", "时空乱流"),31,RiftUiStyle.GOLD)
		return
	if state==null or lobby or state.data.phase==RiftRunState.FINISHED:
		RiftUiStyle.label(header,Global.localization.revision_text("ui.rift.ui.production.rift_run_header.render", "时空乱流"),31,RiftUiStyle.GOLD)
		if not lobby:
			RiftUiStyle.button(header,"历史对局",requested.bind("history","",{}))
		return
	var data: Dictionary=state.data
	RiftUiStyle.label(header,Global.localization.revision_text("ui.rift.ui.production.rift_run_header.render", "生命 %d/%d")%[int(data.lives),RiftRunRules.INITIAL_LIVES],27,Color("f2aaa1"))
	RiftUiStyle.label(header,"☀ %d"%int(data.sun),29,RiftUiStyle.GOLD)
	RiftUiStyle.label(header,"Lv.%d"%int(data.level),27)
	var xp:=ProgressBar.new()
	xp.custom_minimum_size=Vector2(124,28)
	xp.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	xp.min_value=float(state.rules.level_threshold(int(data.level))) if int(data.level)>0 else 0.0
	xp.max_value=maxf(xp.min_value+1,float(state.rules.level_threshold(int(data.level)+1)))
	xp.value=float(data.xp)
	xp.show_percentage=false
	xp.add_theme_stylebox_override("background",RiftUiStyle.style(Color("211a16"),Color("67533c"),5))
	xp.add_theme_stylebox_override("fill",RiftUiStyle.style(Color("9e8656"),Color("b5a079"),5))
	header.add_child(xp)
	RiftUiStyle.label(header,Global.localization.revision_text("ui.rift.ui.production.rift_run_header.render", "容量 %d")%state.build.capacity_limit,26)
	RiftUiStyle.label(header,Global.localization.revision_text("ui.rift.ui.production.rift_run_header.render", "第%d层 · 守关战")%int(data.floor) if data.phase==RiftRunState.BOSS else Global.localization.revision_text("ui.rift.ui.production.rift_run_header.render", "第%d层 · %d/10")%[int(data.floor),mini(10,int(data.room))],26)
	var space:=Control.new()
	space.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(space)
	RiftUiStyle.button(header,"背包",requested.bind("inventory","",{}),not RiftCommerceFlow.pending(state) and not RiftEventFlow.active(state))
	RiftUiStyle.button(header,"试炼",requested.bind("contracts","",{}))
