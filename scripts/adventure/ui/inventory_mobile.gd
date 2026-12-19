## 背包的触控布局。沿用原素材、格子、资源批次及窗口的操作回调，只决定每页能容纳多少内容。
extends RefCounted

## 与桌面共用物品、分页、侧签和木框皮肤。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 分类键、页签名称和整理文案由原构造器维护。
const Builder = preload("res://scripts/adventure/ui/inventory_builder.gd")
## 格子在未缩放的设计画布里沿用原有插画大小。
const PITCH := Vector2(96, 106)
## 图标外侧间距只需要保留在格子之间。
const GUTTER := Vector2(10, 10)

## 按实际可用区和玩家设置确定同一份分页数据。首次批次与翻页切片使用相同计算。
static func layout() -> Dictionary:
	var area: Rect2 = Global.mobile.safe_rect(10.0) # 直接在主窗口的安全区内布置，避开横屏镜头。
	var frame := area.size.clamp(Vector2(964, 562), Vector2(1480, 840)) # 分屏小于最小排版时，外层才整体缩小。
	var zoom: float = Global.mobile.ui_scale # 控件尺寸优先影响格子密度，不影响物品索引。
	var side := roundf(clampf(151 * zoom, 145, 176)) # 左侧四个分类均可用拇指点选。
	var detail := roundf(clampf(frame.x * 0.305, 334, 440)) # 长说明与危险操作独立于物品区域。
	var field := Rect2(side + 33, 103, frame.x - side - detail - 70, frame.y - 197) # 为上下搜索、分页各留一整行。
	var columns := clampi(floori((field.size.x + GUTTER.x) / (PITCH.x * zoom)), 3, 9) # 横向折叠后不沿用旧列数。
	var rows := clampi(floori((field.size.y + GUTTER.y) / (PITCH.y * zoom)), 3, 6) # 下方始终保留翻页入口。
	return {"frame": frame, "side": side, "detail": detail, "field": field, "columns": columns, "rows": rows, "count": columns * rows}

## [param owner] 仍持有唯一的搜索、整理、选择、关闭和丢弃流程。返回桌面版窗口已经使用的控件字典。
static func build(owner: Control) -> Dictionary:
	owner.set_meta("covers_toolbar", true)
	var shade := ColorRect.new() # 背后任何旧命中区域均不可穿透。
	shade.color = Color("120e0ba8")
	owner.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var canvas := Control.new() # 只在窗口入场、关闭和小分屏时做整体变换。
	owner.add_child(canvas)
	var wood := Art.panel(canvas, "panels/wood_ninepatch.png", Vector2.ZERO, Vector2.ONE, 22) # 深色木框贯穿标题及两侧。
	wood.self_modulate = Color("9e795e")
	var paper := Art.panel(canvas, "panels/parchment_ninepatch.png", Vector2.ZERO, Vector2.ONE, 26) # 网格和翻页区。
	var info := Art.panel(canvas, "panels/parchment_ninepatch.png", Vector2.ZERO, Vector2.ONE, 26) # 当前所选物品的固定详情栏。
	var side := Art.panel(canvas, "sidebar/sidebar_wood.png", Vector2.ZERO, Vector2.ONE, 28) # 顶部和根部保留树叶与石块。
	side.patch_margin_top = 118
	side.patch_margin_bottom = 108
	var title := Art.label(canvas, Global.localization.text("mobile.backpack", "背包"), Vector2.ZERO, Vector2(135, 62), 33, Color("ffeac2")) # 标题与分类栏居中对齐。
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color("301e10"))
	var field := Art.panel(canvas, "controls/search_field.png", Vector2.ZERO, Vector2.ONE, 14) # 亮底搜索，保持足够对比度。
	var search := LineEdit.new() # 使用系统键盘、选区和清除操作。
	search.placeholder_text = Global.localization.text("mobile.search", "搜索名称 / UID")
	search.flat = true
	search.clear_button_enabled = true
	search.add_theme_font_size_override("font_size", mini(27, roundi(19 * Global.mobile.text_scale)))
	search.add_theme_color_override("font_color", Color("352213"))
	search.add_theme_color_override("font_placeholder_color", Color("70563e"))
	search.add_theme_color_override("caret_color", Color("503621"))
	search.text_changed.connect(owner.search_changed)
	search.text_submitted.connect(func(_value: String) -> void: search.release_focus())
	canvas.add_child(search)
	var organize := Art.action_button(canvas, Builder.ORGANIZE_CAPTION, "buttons/action_neutral", Vector2.ZERO, Vector2(164, 60), owner.organize_backpack) # 原整理动作包含保存失败回滚。
	organize.name = "InventoryOrganizeButton"
	organize.add_theme_font_size_override("font_size", mini(26, roundi(20 * Global.mobile.text_scale)))
	var coin := Art.label(canvas, "0", Vector2.ZERO, Vector2(214, 58), 25, Color("ffe1a0")) # 当前档案金钱，币值仍由窗口更新。
	coin.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	coin.add_theme_color_override("font_shadow_color", Color("301e10"))
	var close := Art.button(canvas, "controls/close", Vector2.ZERO, Vector2(68, 68), owner.request_close) # 手机关闭操作同系统返回。
	close.name = "InventoryCloseButton"
	close.accessibility_name = Global.localization.text("mobile.close", "关闭")
	var tabs := {} # 使用原分类 ID 关联相同的页签材质和选中状态。
	for index: int in Builder.CATEGORIES.size(): # 四个分类不随屏幕方向改变。
		var key: String = Builder.CATEGORIES[index] # 值由控制器解析，不在视图重建物品列表。
		var tab := Art.button(canvas, "tabs/tab", Vector2.ZERO, Vector2(150, 64), owner.choose_category.bind(key)) # 组内选中外观由窗口更新。
		tab.accessibility_name = Builder.CAPTIONS[index]
		Art.image(tab, "icons/" + Builder.ICONS[index] + ".png", Vector2(8, 8), Vector2(48, 48))
		Art.label(tab, Builder.CAPTIONS[index], Vector2(60, 0), Vector2(78, 64), mini(26, roundi(20 * Global.mobile.text_scale)))
		tabs[key] = tab
	var cells := Control.new() # 不创建第二份库存数据。按钮和拖放目标仍在原有格子上。
	canvas.add_child(cells)
	var prev := Art.button(canvas, "controls/arrow", Vector2.ZERO, Vector2(58, 63), owner.change_page.bind(-1)) # 左向箭头沿用原有翻页回调。
	prev.flip_h = true
	prev.accessibility_name = Global.localization.text("mobile.previous", "上一页")
	var next := Art.button(canvas, "controls/arrow", Vector2.ZERO, Vector2(58, 63), owner.change_page.bind(1)) # 末页不再请求相同内容。
	next.accessibility_name = Global.localization.text("mobile.next", "下一页")
	var count := Art.label(canvas, "1 / 1", Vector2.ZERO, Vector2(165, 62), mini(28, roundi(21 * Global.mobile.text_scale))) # 左右直接显示真实页数。
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var detail := Control.new() # 与桌面共用展示和丢弃确认代码。
	canvas.add_child(detail)
	return {"canvas": canvas, "wood": wood, "paper": paper, "info": info, "side": side, "title": title, "search": search,
			"field": field, "organize_button": organize, "coin": coin, "close": close, "tabs": tabs, "cells": cells,
			"previous": prev, "next": next, "page_label": count, "detail": detail}

## 根据 [param spec] 重新布置 [param ui]，转屏与分屏时保留焦点、输入法状态及当前选择。
static func place(ui: Dictionary, spec: Dictionary) -> void:
	var frame: Vector2 = spec.frame # 统一画布上限，下方所有元素使用同一设计单位。
	var sidebar: float = spec.side # 木质分类背景宽度。
	var field: Rect2 = spec.field # 不含上一页、下一页入口的内容区。
	var detail_x: float = frame.x - spec.detail - 12 # 右侧说明的起点。
	ui.canvas.size = frame
	ui.canvas.pivot_offset = frame * 0.5
	Global.mobile.fit(ui.canvas, frame, 10, 1.0)
	ui.wood.size = frame
	_place_rect(ui.side, Rect2(9, 79, sidebar, frame.y - 90))
	_place_rect(ui.paper, Rect2(sidebar + 14, 80, detail_x - sidebar - 19, frame.y - 92))
	_place_rect(ui.info, Rect2(detail_x, 80, spec.detail, frame.y - 92))
	_place_rect(ui.title, Rect2(9, 13, sidebar, 58))
	_place_rect(ui.field, Rect2(sidebar + 18, 14, detail_x - sidebar - 201, 60))
	_place_rect(ui.search, Rect2(sidebar + 36, 17, ui.field.size.x - 36, 54))
	ui.organize_button.position = Vector2(detail_x - 174, 14)
	_place_rect(ui.coin, Rect2(detail_x, 14, spec.detail - 91, 58))
	ui.close.position = Vector2(frame.x - 81, 9)
	var step := clampf((frame.y - 232.0) / 4.0, 68, 93) # 在木条中间排开，避开首尾装饰。
	for index: int in Builder.CATEGORIES.size(): # 单个页签内的图标和文字保持原始比例。
		var button: TextureButton = ui.tabs[Builder.CATEGORIES[index]] # 原分类控件保持连接。
		button.size.x = sidebar + 2
		button.position = Vector2(10, 80 + (frame.y - 92) * 0.5 - 32 + (index - 1.5) * step)
	var grid := Vector2(spec.columns, spec.rows) * PITCH - GUTTER # 物品继续占 86×96 设计像素。
	Builder.fit_content(ui.cells, grid, field)
	var page_y := frame.y - 86 # 翻页条位于网格下方。
	ui.previous.position = Vector2(field.get_center().x - 145, page_y)
	ui.page_label.position = Vector2(field.get_center().x - 82.5, page_y)
	ui.next.position = Vector2(field.get_center().x + 87, page_y)
	_place_rect(ui.detail, Rect2(detail_x + 9, 88, spec.detail - 18, frame.y - 109))

## 将顶层 [param item] 安置到 [param rect]，不改动控件的行为及主题。
static func _place_rect(item: Control, rect: Rect2) -> void:
	item.position = rect.position
	item.size = rect.size
