## 真实路线桌面；仅显示已冻结路线，未来卡背不读取或预抽下一房。
extends VBoxContainer
class_name RiftRouteDesk

## [param state] 已提交路线，[param requested] 控制器意图接收函数。
func setup(state: RiftRunState,requested: Callable) -> void:
	add_theme_constant_override("separation",10)
	var heading:=RiftUiStyle.label(self,str(state.rules.cycle.themes[state.data.theme].label),42,RiftUiStyle.GOLD)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var progress:=HBoxContainer.new()
	progress.alignment=BoxContainer.ALIGNMENT_CENTER
	add_child(progress)
	for index: int in range(1,11):
		var mark:=PanelContainer.new()
		mark.custom_minimum_size=Vector2(56,42)
		var tint: Color=Color("505c41") if index<int(state.data.room) else (Color("917951") if index==int(state.data.room) else Color("392d23"))
		mark.add_theme_stylebox_override("panel",RiftUiStyle.style(tint,Color("66533d")))
		progress.add_child(mark)
		var caption:=RiftUiStyle.label(mark,str(index),22)
		caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var future:=CenterContainer.new()
	future.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(future)
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",6)
	future.add_child(stack)
	for depth: int in range(2,0,-1):
		if int(state.data.room)+depth>10:
			continue
		var row:=HBoxContainer.new()
		row.alignment=BoxContainer.ALIGNMENT_CENTER
		stack.add_child(row)
		for index: int in 3:
			var back:=RiftUiArt.picture(row,"card_back",Vector2(100,54) if depth==2 else Vector2(126,68))
			back.modulate.a=0.58 if depth==2 else 0.82
			if back.texture==null:
				var placeholder:=RiftUiStyle.label(back,"◇",30,RiftUiStyle.GOLD)
				placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				placeholder.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
				placeholder.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var title:=RiftUiStyle.label(self,Global.localization.revision_text("ui.rift.ui.production.rift_route_desk.setup", "选择前方的道路"),30)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var choices:=HBoxContainer.new()
	choices.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(choices)
	for id: String in state.data.route:
		if id==RiftEventJourney.FORWARD:
			RiftUiCard.create(choices,"继续前进","保留通行权",Color("b6a1c4"),Vector2(0,236),requested.bind("select",id,{}),true,"event")
			continue
		var room: Dictionary=state.rules.rooms[id]
		var kind: String=str(room.kind)
		var name: String={"combat":"普通战斗","elite":"精英战斗","shop":"商店","blacksmith":"铁匠","event":"奇遇"}[kind]
		var detail: String={"combat":str(room.label).get_slice(" · ",1),"elite":"高压敌军 · 更丰厚奖励","shop":"补充旅途所需","blacksmith":"培养你的构筑","event":"未知的遭遇"}[kind]
		var accent: Color={"combat":Color("c4b08c"),"elite":Color("c58e79"),"shop":Color("9cafa0"),"blacksmith":Color("b9a58e"),"event":Color("b6a1c4")}[kind]
		RiftUiCard.create(choices,name,detail,accent,Vector2(0,236),requested.bind("select",id,{}),true,kind)
