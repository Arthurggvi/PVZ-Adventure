## 仅根据同一档案领奖前后新增的装备实例给出“去装备”，不按同款名称猜测。
extends RefCounted

## [param before] 为提交前的同档 UID。只在成功返回当刻截取真实差集。
static func added(state: AdventureState, before: Array) -> Array[String]:
	var gained: Array[String] = [] # 在资产变化通知之前冻结回执。
	for uid: String in state.equipment.owned:
		if uid not in before:
			gained.append(uid)
	return gained

## [param host] 仍持有 [param state]；[param received] 为刚提交的 UID。
static func show_equipment(host: Control, state: AdventureState, received: Array[String]) -> void:
	var gained: Array[String] = [] # 反馈动画期间已移除的实例不能再定位。
	for uid: String in received:
		if state.equipment.owned.has(uid):
			gained.append(uid)
	if gained.is_empty():
		return
	var dialog := ConfirmationDialog.new() # 领取已成功，只让玩家决定是否转到角色页。
	dialog.title = Global.localization.revision_text("ui.adventure.ui.quest_reward_receipt.show_equipment", "装备已领取")
	dialog.ok_button_text = Global.localization.revision_text("ui.adventure.ui.quest_reward_receipt.show_equipment", "去装备")
	dialog.cancel_button_text = Global.localization.revision_text("ui.adventure.ui.quest_reward_receipt.show_equipment", "稍后")
	dialog.transient = true
	dialog.exclusive = true
	host.add_child(dialog)
	var body := VBoxContainer.new() # 新装多件时由玩家选一件定位。
	body.custom_minimum_size = Vector2(390, 120)
	dialog.add_child(body)
	var options := OptionButton.new() # 选择刚刚获得的某一件装备。
	body.add_child(options)
	var info := Label.new() # 期限与描述随当前装备更新。
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if Global.mobile.enabled:
		Global.mobile.style_dialog(dialog, Vector2(724, 386))
		body.add_theme_constant_override("separation", 12)
		options.fit_to_longest_item = false
		options.custom_minimum_size.y = 58 * Global.mobile.ui_scale
		options.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 23, 29))
		InventoryFilterButton.style_selector(options, options.get_popup())
		options.add_theme_constant_override("modulate_arrow", 1)
		var scroll := preload("res://scripts/ui/content_scroll.gd").new() # 先分配宽度再断行，长说明不能推走下方确认按钮。
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(scroll)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 22))
		info.add_theme_color_override("font_color", Color("392518"))
		info.add_theme_constant_override("line_spacing", 6)
		scroll.add_child(info)
		options.item_selected.connect(func(_index: int) -> void: scroll.scroll_vertical = 0)
	else:
		body.add_child(info)
	for uid: String in gained:
		var definition := EquipmentCatalog.definition(state.equipment.owned[uid])
		options.add_item(definition.display_name)
	var preview := func(index: int):
		var uid: String = gained[index]
		var item := EquipmentCatalog.definition(state.equipment.owned[uid])
		var deadline: int = state.equipment.expires_at.get(uid, 0) # 只读已发放的绝对期限。
		var remaining := "" # 永久装备不显示计时。
		if deadline > 0:
			var now := GameTimeService.hot_unix_seconds() # 无有效经济时钟时不伪造剩余天数。
			var seconds := maxi(0, deadline - now)
			remaining = "剩余 %d 天 %d 小时。\n" % [floori(seconds / 86400.0), floori(seconds / 3600.0) % 24] if now > 0 else "有效期请在角色页查看。\n"
		info.text = remaining + item.description + Global.localization.revision_text("ui.adventure.ui.quest_reward_receipt.show_equipment", "\n前往角色页后可自行装备。")
	options.item_selected.connect(preview)
	preview.call(0)
	dialog.confirmed.connect(func():
		if Global.global_game_state != null and Global.global_game_state.adventure_state == state:
			if not AdventureToolbar.navigate_quest({"feature": "player", "equipment_uid": gained[options.selected]}):
				preload("res://scripts/adventure/ui/quest_reward_view.gd").notice(host, "装备", "当前无法打开角色页。")
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_clamped(Vector2i(560, 285), 0.94)
