## 构建任务簿原木框、目录与详情两栏。
extends RefCounted

## 与背包共用纸张、木框和按钮。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 原生内容滚动与目录控件。
const ContentScroll = preload("res://scripts/ui/content_scroll.gd")
const DirectoryView = preload("res://scripts/adventure/ui/quest_directory.gd")
## 与原任务簿宽高一致。
const DESIGN := Vector2(1480, 830)

## 为 [param host] 构建固定框架，返回真实控件。
static func build(host: Control) -> Dictionary:
	# 覆盖整个宿主场景的暗幕。
	var shade := ColorRect.new()
	shade.color = Color(0.035, 0.045, 0.025, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(shade)
	var _canvas := Control.new() # 等比缩放的设计画布。
	_canvas.name = "QuestCanvas"
	_canvas.size = DESIGN
	host.add_child(_canvas)
	Art.panel(_canvas, "panels/wood_ninepatch.png", Vector2.ZERO, DESIGN, 35)
	Art.panel(_canvas, "panels/outer_frame_ninepatch.png", Vector2.ZERO, DESIGN, 42)
	Art.image(_canvas, "res://assets/adventure/ui/bottom_bar/icons/icon_quests.png", Vector2(38, 27), Vector2(64, 64))
	Art.label(_canvas, Global.localization.text("quest.window.title", "任务簿"), Vector2(112, 29), Vector2(360, 60), 40, Color("ffe8b0"))
	var help := Art.action_button(_canvas, "玩法说明", "buttons/action_neutral", Vector2(1120, 33), Vector2(197, 57), host.open_help) # 帮助与关闭同一行，手机允许加高热区。
	var close := Art.button(_canvas, "controls/close", Vector2(1364, 28), Vector2(65, 65), host.request_close) # 保留原皮肤和返回路径。
	if Global.mobile.enabled:
		help.position.y = 25
		help.size.y = 72
		help.add_theme_font_size_override("font_size", Global.mobile.font_size(25, 26, 32))
		close.position = Vector2(1358, 22)
		close.size = Vector2(77, 77)
	Art.panel(_canvas, "panels/parchment_ninepatch.png", Vector2(35, 112), Vector2(390, 678), 30)
	# 仅弱化阅读区域的纸纹；原九宫格边框保持完整。
	var paper := Panel.new()
	var paper_style := StyleBoxFlat.new()
	paper_style.bg_color = Color(0.88, 0.80, 0.64, 0.52)
	paper_style.set_corner_radius_all(12)
	paper.add_theme_stylebox_override("panel", paper_style)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.position = Vector2(54, 131)
	paper.size = Vector2(352, 640)
	_canvas.add_child(paper)
	var heading := Art.label(_canvas, Global.localization.text("quest.window.directory", "任务目录"), Vector2(67, 131), Vector2(320, 50), 29)
	heading.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	var rule := ColorRect.new()
	rule.color = Color(0.46, 0.32, 0.16, 0.24)
	rule.position = Vector2(67, 183)
	rule.size = Vector2(320, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(rule)
	var scroll := ContentScroll.new() # 目录滚动允许将来增加任意数量任务。
	scroll.position = Vector2(57, 193)
	scroll.size = Vector2(345, 568)
	scroll.style_vertical_bar(Color(0.43, 0.30, 0.17, 0.12), Color(0.55, 0.39, 0.21, 0.42), Color("a47b46"), 7)
	_canvas.add_child(scroll)
	var _directory := DirectoryView.new()
	_directory.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_directory)
	var _details := Control.new()
	_details.position = Vector2(445, 112)
	_details.size = Vector2(1000, 678)
	_canvas.add_child(_details)
	return {"canvas": _canvas, "directory": _directory, "details": _details}
