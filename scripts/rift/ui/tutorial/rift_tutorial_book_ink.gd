## 书面可操作墨迹及目录书签，动画控制器不承担控件建造。
extends RefCounted

## [param book] 当前真实指南，只创建一次页签和导航热区。
static func build(book) -> void:
	_label(book,Global.localization.revision_text("ui.rift.ui.tutorial.rift_tutorial_book_ink.build", "乱流旅行指南"),Rect2(65,78,332,66) if Global.mobile.enabled else Rect2(65,65,332,66),36)
	book._ribbon=Panel.new()
	book._ribbon.position=Vector2(64,145)
	book._ribbon.size=Vector2(330,54)
	book._ribbon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	book._ribbon.add_theme_stylebox_override("panel",RiftAssemblyTheme.flat(Color("b9a478"),Color("89724d"),5))
	book._ink.add_child(book._ribbon)
	for index: int in RiftTutorialLessons.CHAPTERS.size():
		var chapter: Array=RiftTutorialLessons.CHAPTERS[index]
		var tab: Button=_button(book,"%02d   %s"%[index+1,chapter[0]],Rect2(77,145+index*63,312,54),book._choose.bind(index),true)
		tab.icon=RiftUiArt.texture(str(chapter[1]))
		tab.expand_icon=true
		tab.add_theme_constant_override("icon_max_width",42)
		book._tabs.append(tab)
	book._toggle=_button(book,"",Rect2(77,661,150,60),book._toggle_guide)
	_button(book,Global.localization.revision_text("ui.rift.ui.tutorial.rift_tutorial_book_ink.build", "重看引导"),Rect2(238,661,150,60),book._reset)
	_button(book,"×",Rect2(1288,82,64,64) if Global.mobile.enabled else Rect2(1307,72,51,53),book._close)
	book._previous=_button(book,"‹",Rect2(482,673,96,47),book._turn.bind(-1))
	book._next=_button(book,"›",Rect2(1251,673,96,47),book._turn.bind(1))
	_button(book,Global.localization.revision_text("ui.rift.ui.tutorial.rift_tutorial_book_ink.build", "重播"),Rect2(846,673,124,47),book._folio.replay)
	book._counter=_label(book,"",Rect2(590,673,235,47),28)

## [param words] 短墨迹，[param area] 设计区，[param px] 字号。
static func _label(book,words: String,area: Rect2,px: int) -> Label:
	var label: Label=RiftRouteConfig.caption(book._ink,words,area.position,area.size,px)
	label.add_theme_color_override("font_color",Color("403a2d"))
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	return label

## [param flat] 目录使用轻纸签而非厚按钮；热区与印面始终一致。
static func _button(book,words: String,area: Rect2,action: Callable,flat: bool=false) -> Button:
	var button:=Button.new()
	button.text=words
	button.position=area.position
	button.size=area.size
	button.add_theme_font_size_override("font_size",30)
	for state: String in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
		button.add_theme_color_override(state,Color("453a27"))
	button.add_theme_color_override("font_disabled_color",Color("a09275"))
	for mode: String in ["normal","hover","pressed","disabled","focus"]:
		var fill: Color=Color.TRANSPARENT if flat else Color("d5c399")
		if mode in ["hover","pressed"]: fill=Color("beaa80")
		if mode=="disabled": fill=Color("d9cfb4")
		var edge: Color=Color.TRANSPARENT if flat and mode!="focus" else Color("9d8b62")
		button.add_theme_stylebox_override(mode,RiftAssemblyTheme.flat(fill,edge,4))
	book._ink.add_child(button)
	button.pressed.connect(action)
	return button

