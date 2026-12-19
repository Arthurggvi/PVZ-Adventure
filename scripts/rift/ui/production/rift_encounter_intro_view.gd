## 正式遭遇入口：只消费已冻结的房间身份，不预载战斗资源或改变切场时机。
extends HBoxContainer
class_name RiftEncounterIntroView

## [param kind] 当前已提交的遭遇种类，[param caption] 真实遭遇名称，[param enter] 玩家进入意图。
func setup(kind: String,caption: String,enter: Callable) -> void:
	add_theme_constant_override("separation",32)
	alignment=BoxContainer.ALIGNMENT_CENTER
	var hero:=RiftRoomEmblem.new()
	hero.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	hero.size_flags_stretch_ratio=0.82
	add_child(hero)
	hero.setup(kind,RiftUiStyle.GOLD,350.0)
	var text:=VBoxContainer.new()
	text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	text.alignment=BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation",14)
	add_child(text)
	RiftUiStyle.label(text,caption,48,RiftUiStyle.GOLD)
	var warning: String="守关者 · 战败将结束旅程" if kind=="boss" else "准备构筑后进入战场"
	var description:=RiftUiStyle.label(text,warning,27)
	if kind=="boss":
		description.add_theme_color_override("font_color",Color("d6a396"))
	var action:=RiftUiStyle.button(text,Global.localization.revision_text("ui.rift.ui.production.rift_encounter_intro_view.setup", "挑战守关者") if kind=="boss" else Global.localization.revision_text("ui.rift.ui.production.rift_encounter_intro_view.setup", "进入战场"),enter)
	action.custom_minimum_size.y=68
