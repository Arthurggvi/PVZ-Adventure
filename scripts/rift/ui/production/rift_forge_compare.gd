## 待决定纸样的等权对照；纸样形成后才出现，玩家决定之前保持稳定。
extends RefCounted
class_name RiftForgeCompare

## 两份真实词条使用同样的语义图标、字号和对照行。
const Readout = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout.gd")
## 词条效果与其它读卡入口同源。
const ReadoutData = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")

## [param host] 校样宿主。整组只有一片消退到木面里的读纸阴影。
static func shade(host: Control) -> TextureRect:
	var ramp:=Gradient.new() # 两侧空气感来自连续透明边缘。
	ramp.offsets=PackedFloat32Array([0.0,.61,1.0])
	ramp.colors=PackedColorArray([Color("18150eea"),Color("18150ed2"),Color("18150e00")])
	var soft:=GradientTexture2D.new() # 短时对读用一张小的拉伸椭圆，不采屏和模糊。
	soft.width=128
	soft.height=48
	soft.fill=GradientTexture2D.FILL_RADIAL
	soft.fill_from=Vector2(.5,.52)
	soft.fill_to=Vector2(1.0,.52)
	soft.gradient=ramp
	var ground:=TextureRect.new() # 背景不拦截任何输入。
	ground.texture=soft
	ground.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	ground.mouse_filter=Control.MOUSE_FILTER_IGNORE
	host.add_child(ground)
	RiftForgeSkin.place(ground,Vector2(251,476),Vector2(909,326))
	return ground

## [param bench] 当前工作台，[param state] 当前局，[param pending] 已付款的旧、新词条。
static func show(bench: RiftForgeBench,state: RiftRunState,pending: Dictionary) -> void:
	RiftUiStyle.clear(bench.reveal_tray)
	for side: String in ["before","after"]: # 两栏共用同一条校样阅读线。
		if side=="after":
			var dividing:=ColorRect.new() # 细铜线只提示左右两份，不围住任何校样。
			dividing.color=Color("cfaa7278")
			dividing.custom_minimum_size=Vector2(1,116)
			dividing.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			dividing.mouse_filter=Control.MOUSE_FILTER_IGNORE
			bench.reveal_tray.add_child(dividing)
		var book: Dictionary=pending[side] # 已经持久化的候选记录。
		var plate:=Control.new() # 展读区以同一宽度展开，材料仍来自实际纸样。
		plate.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
		bench.reveal_tray.add_child(plate)
		var data: Dictionary=ReadoutData.book(state.rules.build_catalog.affix_catalog,book) # 实际品质的触发及数值。
		var header:=HBoxContainer.new() # 纸样标识与阶位共用一行，独立于下方名称。
		header.mouse_filter=Control.MOUSE_FILTER_IGNORE
		header.add_theme_constant_override("separation",8)
		plate.add_child(header)
		RiftForgeSkin.place(header,Vector2(9,-9),Vector2(282,22))
		RiftForgeSkin.label(header,Global.localization.revision_text("ui.rift.ui.production.rift_forge_compare.show", "原样") if side=="before" else Global.localization.revision_text("ui.rift.ui.production.rift_forge_compare.show", "新样"),14,Color("bdab84"))
		if int(data.grades)>1: RiftForgeSkin.label(header,RiftAssemblyPopover.roman(int(data.quality)),14,Color("bdab84"))
		var title:=RiftForgeSkin.label(plate,str(data.name),24,data.color) # 不在标题重复书本稀有度。
		title.max_lines_visible=1
		title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		RiftForgeSkin.place(title,Vector2(9,24),Vector2(308,35))
		var scroll := ScrollContainer.new() # 较长的触发条件可读全，按钮位置保持一致。
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		plate.add_child(scroll)
		RiftForgeSkin.place(scroll,Vector2(9,63),Vector2(307,66))
		var summary: String=str(data.summary) # 数值型词条一眼就能比，固定词条保留具体作用。
		var effect: HBoxContainer=Readout.effect_line(scroll,str(data.key),ReadoutData.effect(data) if summary==str(data.category) else summary) # 效果图案与背包共用。
		effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		RiftAssemblyHover.bind(scroll,data)
		var button:=RiftForgeSkin.ink(plate,"保留" if side=="before" else "换上  →",bench.decision.emit.bind(side=="after"),20) # 阅读尾部的文字动作与普通台沿同样留白。
		if side=="after": button.add_theme_color_override("font_color",Color("ebc68b"))
		button.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_forge_compare.show", "保留原词条，费用不退") if side=="before" else Global.localization.revision_text("ui.rift.ui.production.rift_forge_compare.show", "换上新词条")
		RiftForgeSkin.place(button,Vector2(9,132),Vector2(306,44))
		RiftForgeSkin.info(button,data)
