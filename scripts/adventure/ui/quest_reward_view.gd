## 统一绘制任务奖励，点按格子可读详情或选择待领转职书。
extends RefCounted

## 原任务簿和背包图像、植物名称与数量角标。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
const ItemArt = preload("res://scripts/adventure/ui/inventory_item_art.gd")
const Names = preload("res://scripts/adventure/ui/inventory_data.gd")
const ContentScroll = preload("res://scripts/ui/content_scroll.gd")
## 任务提示与背包共用正式素材弹窗。
const Dialog = preload("res://scripts/adventure/ui/inventory_dialog.gd")
## 选定后沿用背包的书皮与植物头像装配。
const PromotionVisual = preload("res://scripts/adventure/ui/promotion_book_visual.gd")
## 奖励格之间的横向间距，单位为设计像素。
const TILE_GAP := 4

## 在 [param parent] 的指定 [param rect] 内完整排下 [param row] 所有奖励，多排可以纵向滚动。
## [param book_id] 是尚未发放的书目，[param on_choose] 仅在获得选择资格后可触发。
static func draw(parent: Control, row: Dictionary, rect: Rect2, book_id: String, on_choose: Callable) -> void:
	var rewards: Array[Dictionary] = [] # 统一格子只负责呈现，不再限制物资种数。
	for item: Dictionary in row.get("items", []):
		var id: String = item.id
		var definition := Names.item_row(id, int(item.count))
		rewards.append({"title": definition.get("title", id), "description": definition.get("description", ""), "count": item.count,
			"icon": ItemArt.icon_uri(id), "backing": ItemArt.backing_uri(id), "plant": int(definition.get("plant_type", 0))})
	for card: Dictionary in row.get("cards", []):
		var caption := "%d星%s" % [int(card.stars), Names.plant_name(card.plant_type)]
		rewards.append({"title": caption, "description": "领取后加入植物卡背包。", "count": card.count, "plant": card.plant_type})
	var ids: Array = row.get("additional_equipment_rewards", []).duplicate() # 原奖励已领取时，服务不再提供原装备 ID。
	if not str(row.get("equipment_reward", "")).is_empty():
		ids.push_front(row.equipment_reward)
	for id: String in ids:
		var item := EquipmentCatalog.definition(id) # 到期规则和效果取真实装备定义。
		if item == null:
			continue
		var caption: String = row.get("equipment_label", item.display_name) if id == row.get("equipment_reward") else item.display_name
		var life := "领取起%d天 · 角色页装备" % item.lifetime_days if item.lifetime_days > 0 else "角色页装备"
		rewards.append({"title": caption, "description": "%s\n%s" % [life, item.description], "subtitle": life, "count": 1, "texture": item.icon})
	var pending: bool = row.get("choice_pending", false) # 只有任务完成后才可点开选择器。
	# 进行中也预告可选奖励。
	var shows_book: bool = pending or (row.status == "active" and not str(row.get("choice_id", "")).is_empty())
	var tile_width: float = 180.0 if shows_book else 188.0 # 自选书和本任务的其余奖励可同排预览。
	if Global.mobile.enabled:
		tile_width = 286.0
	var scroll := ContentScroll.new() # 所有格子可触摸滚动，名称始终可见。
	scroll.position = rect.position
	scroll.size = rect.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var grid := GridContainer.new() # 按实际格宽和滚动条预留计算列数。
	grid.columns = maxi(1, int((rect.size.x - ContentScroll.BAR_WIDTH + TILE_GAP) / (tile_width + TILE_GAP)))
	grid.add_theme_constant_override("h_separation", TILE_GAP)
	grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(grid)
	if shows_book:
		_tile(grid, _book_reward(book_id, pending), tile_width, on_choose if pending else Callable())
	for reward: Dictionary in rewards: # 自选项置顶，其他奖励保留原顺序。
		_tile(grid, reward, tile_width)

## [param book_id] 为空时显示通用书皮，[param pending] 决定是否提示立即选择。
static func _book_reward(book_id: String, pending: bool) -> Dictionary:
	if book_id.is_empty():
		return {"title": "一阶转职书", "description": "可从已持有植物的一阶转职书中任选一本。",
			"subtitle": "点击选择" if pending else "完成后可选", "count": 1, "icon": ItemArt.promotion_tier_uri(1)}
	var book: Dictionary = Names.item_row(book_id, 1) # 名称和技能说明与背包内的同一本书一致。
	return {"title": book.title, "description": book.description, "subtitle": "点击更换", "count": 1, "book_id": book_id}

## 在 [param grid] 中排入 [param width] 个设计像素宽的 [param reward] 格子。
## [param on_choose] 有效时仍用同一格的点击区处理触屏和键盘交互。
static func _tile(grid: GridContainer, reward: Dictionary, width: float, on_choose: Callable = Callable()) -> void:
	var button := Button.new() # 透明点击区覆盖图标和名称，共用原生输入。
	button.flat = true
	button.custom_minimum_size = Vector2(width, 126 if Global.mobile.enabled else 98)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.mouse_filter = Control.MOUSE_FILTER_PASS # 同正式书架，让滚动区接收触摸拖动。
	button.tooltip_text = "%s ×%d\n%s" % [reward.title, reward.count, reward.description]
	grid.add_child(button)
	var slot := Rect2(2, 15, 64, 64) # 奖励图标和选中框共用同一格的边界。
	Art.image(button, "slots/item_slot_normal.png", slot.position, slot.size)
	if reward.has("book_id"):
		PromotionVisual.draw(button, reward.book_id, slot)
	else:
		if not str(reward.get("backing", "")).is_empty():
			Art.image(button, reward.backing, slot.position, slot.size)
		var icon := Art.image(button, str(reward.get("icon", "")), Vector2(7, 20), Vector2(54, 54)) # 道具贴图保留槽框内边。
		if reward.has("texture"):
			icon.texture = reward.texture
		if int(reward.get("plant", 0)) > 0:
			ItemArt.add_recipe_portrait(button, int(reward.plant), Vector2(36, 47), 0.27)
	Art.count_badge(button, "×%d" % reward.count, Vector2(65, 77))
	var text_width: float = width - 71.0 # 文字从图标右侧开始，末尾保留一个设计像素。
	var label := Art.label(button, reward.title, Vector2(70, 1), Vector2(text_width, 67 if Global.mobile.enabled else 61), Global.mobile.font_size(19, 23, 27)) # 书名和道具名称共用换行。
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if reward.has("subtitle"):
		var subtitle := Art.label(button, reward.subtitle, Vector2(70, 68 if Global.mobile.enabled else 55), Vector2(text_width, 42), Global.mobile.font_size(16, 19, 23)) # 装备期限和选择提示共用第二行。
		subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if on_choose.is_valid():
		button.pressed.connect(on_choose)
		var frame := Art.image(button, "slots/item_slot_selected_frame.png", slot.position, slot.size) # 沿用背包的金色选中框。
		if not reward.has("book_id"):
			frame.modulate.a = 0.36
			# 只在待选期间呼吸，重绘时随格子回收。
			var pulse := frame.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			pulse.tween_property(frame, "modulate:a", 1.0, 0.80)
			pulse.tween_property(frame, "modulate:a", 0.36, 0.80)
	else:
		button.pressed.connect(func(): notice(button, str(reward.title), button.tooltip_text))

## 在 [param host] 上显示 [param title] 与可滚动的 [param message]。
## 独占透明窗口使缩放后的奖励格及地图目标便笺也能复用同一正式弹窗，并随宿主销毁。
static func notice(host: Node, title: String, message: String) -> void:
	if Global.mobile.enabled and host is Control:
		Global.mobile.reading.show_text(host, title, message)
		return
	var window := Window.new() # 仅提供独占输入和视口，不绘制系统默认窗框。
	window.hide()
	window.title = title
	window.borderless = true
	window.transparent_bg = true
	window.unresizable = true
	window.transient = true
	window.exclusive = true
	host.add_child(window)
	var dialog := Dialog.new() # 与背包相同的羊皮纸、木框和按钮。
	dialog.setup(title, message)
	dialog.scroll_message = true
	dialog.draw_backdrop = false
	if host is Control:
		dialog.theme = Theme.new()
		dialog.theme.default_font = host.get_theme_default_font() # 保留任务簿字体而非系统默认字形。
	dialog.closed.connect(window.queue_free)
	window.close_requested.connect(dialog.dismiss)
	window.add_child(dialog)
	var available: Vector2 = host.get_viewport().get_visible_rect().size * 0.9 # 适配小屏幕和横屏。
	var design: Vector2 = dialog.design_size() + Vector2(64, 44) # 画布尺寸只由正式弹窗定义，外侧保留边距。
	var factor: float = minf(1.25, minf(available.x / design.x, available.y / design.y))
	window.popup_centered(Vector2i(design * factor).max(Vector2i.ONE))
