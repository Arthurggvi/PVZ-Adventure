## 家园单盆种植面板。显示存档与统一时钟的投影，经济操作只提交给场景。
extends Control
class_name HomePlantingPanel

## 玩家主动关闭；场景调用 [method dismiss] 时不发出。
signal closed()
## 确认消耗一粒 [param plant] 物种、[param quality] 品质的种子。
signal sow_requested(plant: int, quality: int)
## 玩家请求给当前可浇水的花盆浇水，与场景气泡使用同一项事务。
signal water_requested()
## 玩家请求采收当前花盆。
signal harvest_requested()
## 玩家确认回收当前金盏花。
signal recycle_requested()
## 面板在右侧露出的 [param width]，单位为相机视口的逻辑像素。
signal inset_changed(width: float)

## 贴齐原有房间导航的右边距。
const EDGE := 22.0
## 面板从导航下方开始展开。
const TOP := 78.0
## 与工作台沿用相同的家园控件。
const SideStyle = preload("res://scripts/home/ui/home_panel_skin.gd")
## 家园通用暖白文字。
const INK := SideStyle.INK
## 次要信息的低亮度灰绿。
const MUTED := SideStyle.MUTED
## 可操作、生长进展与成功反馈的强调色。
const MINT := SideStyle.MINT
## 确认动作和成熟收益的暖金色。
const AMBER := SideStyle.AMBER
## 保存失败等明确阻止操作的反馈色。
const ALERT := SideStyle.ALERT
## 阶段条从已播种推进至成熟，顺序与规则枚举一致。
const STAGE_NAMES := ["已播种", "发芽", "长叶", "成熟"]
## 空选择或空盆使用同一哨兵值，正常键包含物种和品质。
const NO_SEED := Vector2i(-1, -1)
## 种子、花盆和采收回执都沿用背包的物种显示名。
const InventoryData = preload("res://scripts/adventure/ui/inventory_data.gd")
## 面板专属的短采收动效，只在采收后开始绘制。
const Reward = preload("res://scripts/home/ui/home_planting_reward.gd")

## 卡片是实际拦截世界点击的区域。
var _card: PanelContainer
## 标题中显示花盆或已播种植物的名称。
var _title: Label
## 标题辅助信息显示选种提示或当前作物品质。
var _subtitle: Label
## 关闭按钮也是打开卡片后的初始键盘焦点。
var _close: HomeCloseButton
## 详情可滚动；提交操作固定在底部。
var _scroll: ScrollContainer
## 当前有库存的种子按钮及空库存提示的容器。
var _seed_list: VBoxContainer
## 无可用种子时显示一次状态说明。
var _no_seeds: Label
## 非空花盆的生长和收益详情。
var _crop_details: VBoxContainer
## 连续展示各阶段是否已经到达的四条色线。
var _stage_lines: Array[ColorRect] = []
## 当前阶段强调，历史和未来阶段保持不同亮度。
var _stage_labels: Array[Label] = []
## 成熟时间、当日状态或时钟不可用的提示。
var _time: Label
## 预计的金币或植物卡收益。
var _yield: Label
## 金盏花每日可采、其他作物采完清盆的简述。
var _yield_rule: Label
## 事务反馈和回收确认提示，不随时钟刷新清除。
var _feedback: Label
## 底部主操作，随选种、缺水、成熟及确认回收切换。
var _primary: Button
## 金盏花的回收入口，确认中作为取消。
var _secondary: Button
## 与卡片同步放置但不截获手势的收益回执。
var _reward: Reward

## 当前正在查看的稳定花盆 ID。
var _pot := ""
## 花盆已播种的物种及品质；空盆为 [constant NO_SEED]。
var _crop := NO_SEED
## 播种 UTC 秒，用于识别连续播种同一种子的状态变化。
var _planted_at := 0
## 最后展示的生长阶段；临时无法读时钟时保留同一作物的已知阶段。
var _stage: int = HomePlantingRules.Stage.EMPTY
## 当前种子库存快照；同一数据不重建控件。
var _stock: Array[Dictionary] = []
## 用物种与品质定位现有选种按钮。
var _seed_buttons: Dictionary[Vector2i, Button] = {}
## 已选种子身份，库存仍有效时跨刷新保留。
var _selected := NO_SEED
## 第一次点击回收后等待明确确认。
var _confirm_recovery := false
## 本次同步能否读取有效逻辑秒。
var _clock_ready := false
## 已成熟且本次快照允许采收；事务会再次核对。
var _harvest_ready := false
## 仓库确认的浇水资格，涵盖缺水作物与教学的首次浇水。
var _water_ready := false
## 实际盆内正在播放浇水反馈；主键保留浇水语义，避免第二下误采。
var _watering := false
## 目标显示状态，区别于短暂的退场遮挡期。
var _open := false
## 面板位移与淡入比例，0 收起，1 展开。
var _reveal := 0.0
## 可被反向或在关闭时取消的进退场动画。
var _motion: Tween
## 上一次发给相机的右侧占位，单位为逻辑像素。
var _inset := 0.0
## 面板打开前持有焦点的家园控件。
var _return_focus: Control

## 在家园导航下装配一次控件，面板外保留原有世界手势。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	resized.connect(_layout)
	_layout()

## 展示 [param pot_id]、已存档的 [param plot]、正库存 [param seeds] 和逻辑 UTC 秒 [param now]。
## [param watering] 阻止切换到新主操作，直到同一盆的水壶动画结束。
## [param water_ready] 与场景水滴共用仓库判定，可包含教程的首次浇水机会。
## 保留同一空盆中的选择和滚动位置，仅在作物或库存变更时改动对应部分。
func present(pot_id: String, plot: Dictionary, seeds: Array[Dictionary], now: int, watering: bool, water_ready: bool) -> void:
	if pot_id.is_empty():
		dismiss()
		return
	var opening := not _open # 只在真正打开时重新播放入场。
	var changed_pot := opening or pot_id != _pot # 新花盆不继承旧花盆的选择和回执。
	var crop := NO_SEED if plot.is_empty() else Vector2i(int(plot.plant), int(plot.quality)) # 作物展示键与种子键相同。
	var planted_at := int(plot.get("planted_at", 0)) # 空盆没有播种 UTC 秒。
	var changed_crop := changed_pot or crop != _crop or planted_at != _planted_at # 同一作物的每日采收不算更换。
	_pot = pot_id
	_crop = crop
	_planted_at = planted_at
	_clock_ready = now > 0
	_watering = watering
	if changed_pot:
		_reward.clear()
	if changed_crop:
		_set_seed_selection(NO_SEED)
		_confirm_recovery = false
		feedback("")
		_scroll.scroll_vertical = 0
		_seed_list.visible = crop == NO_SEED
		_crop_details.visible = crop != NO_SEED
		if crop == NO_SEED:
			_title.text = Global.localization.revision_text("ui.home.home_planting_panel.present", "花盆")
			_subtitle.text = Global.localization.revision_text("ui.home.home_planting_panel.present", "选择种子")
			_subtitle.add_theme_color_override("font_color", MUTED)
		else:
			_title.text = InventoryData.plant_name(crop.x)
			_subtitle.text = _quality_name(crop.y)
			_subtitle.add_theme_color_override("font_color", _quality_color(crop.y))
			_yield_rule.text = Global.localization.revision_text("ui.home.home_planting_panel.present", "每日一次") if _is_marigold() else Global.localization.revision_text("ui.home.home_planting_panel.present", "采收后空盆")
			_yield.text = Global.localization.revision_text("ui.home.home_planting_panel.present", "%s 金币") % GlobalUtils.format_number_with_commas(HomePlantingRules.coins_for(crop.y)) if _is_marigold() else Global.localization.revision_text("ui.home.home_planting_panel.present", "%d 星植物卡") % crop.y
	if crop == NO_SEED:
		_water_ready = false
		_sync_seeds(seeds)
	else:
		_water_ready = _clock_ready and water_ready
		_sync_crop(plot, now, changed_crop)
	_sync_actions()
	if changed_crop:
		_layout()
	if opening:
		_open = true
		_return_focus = get_viewport().gui_get_focus_owner()
		_card.show()
		_slide_to(1.0)
	if changed_pot:
		_close.grab_focus()

## 返回可引导的实际选种、播种或浇水按钮。面板收起或所选其他作物时返回空。
func guide_opening_control() -> Button:
	if not _open:
		return null
	var opening_seed := Vector2i(HomePlantingRules.OPENING_PLANT, HomePlantingRules.OPENING_QUALITY) # 种子和作物使用同一个身份。
	if _crop == NO_SEED:
		return _primary if _selected == opening_seed else _seed_buttons.get(opening_seed)
	return _primary if _crop == opening_seed and _water_ready and not _watering else null

## 收起面板。短暂退场期间仍挡住其可见区域，不再提交操作。
func dismiss() -> void:
	if not _open:
		return
	_open = false
	_pot = ""
	_reward.clear()
	_slide_to(0.0)

## 判断视口中的 [param point] 是否在当前卡片上。
func covers(point: Vector2) -> bool:
	return is_instance_valid(_card) and _card.is_visible_in_tree() and _card.get_global_rect().has_point(point)

## 显示场景传来的 [param text]；[param failed] 时强调错误，空文字收起反馈行。
func feedback(text: String, failed := false) -> void:
	_feedback.text = text
	_feedback.visible = not text.is_empty()
	_feedback.add_theme_color_override("font_color", ALERT if failed else MINT)

## 为已保存成功的采收 [param result] 播放对应的到账回执。
func play_harvest(result: Dictionary) -> void:
	if not _open or not bool(result.get("ok", false)):
		return
	var coins := int(result.get("coins", 0)) # 金盏花成功时为本次实际发放的金额。
	if coins > 0:
		_reward.start(Global.localization.revision_text("ui.home.home_planting_panel.play_harvest", "＋%s 金币") % GlobalUtils.format_number_with_commas(coins), true, AMBER)
	elif not str(result.get("card_uid", "")).is_empty():
		var quality := int(result.quality) # 新卡星数与种子品质一一对应。
		var plant_name := InventoryData.plant_name(int(result.plant)) # 植物卡到账前已由仓库生成独立 UID。
		_reward.start(Global.localization.revision_text("ui.home.home_planting_panel.play_harvest", "%d 星 · %s") % [quality, plant_name], false, _quality_color(quality))

## 用 [param seeds] 替换变化的库存行；已有的有效选择仍可确认。
func _sync_seeds(seeds: Array[Dictionary]) -> void:
	if _stock == seeds:
		return
	_stock = seeds.duplicate(true)
	var old_scroll := _scroll.scroll_vertical # 仍显示同一花盆时保持浏览位置。
	var focus := get_viewport().gui_get_focus_owner() # 移除旧按钮之前记录焦点来源。
	var refocus := focus != null and _seed_list.is_ancestor_of(focus) # 只恢复种子列表自己持有的焦点。
	for button: Button in _seed_buttons.values(): # 先移出布局，等待树安全释放。
		_seed_list.remove_child(button)
		button.queue_free()
	_seed_buttons.clear()
	for row: Dictionary in seeds: # 权威规则只为玩家拥有的种子提供行。
		var count := int(row.count) # 只显示可消费的正库存。
		if count <= 0:
			continue
		var key := Vector2i(int(row.plant), int(row.quality)) # 相同物种的不同品质分别选择。
		var button := _seed_button(key, count) # 原生按钮支持鼠标、触控和键盘。
		_seed_buttons[key] = button
		_seed_list.add_child(button)
	if not _seed_buttons.has(_selected):
		_selected = NO_SEED
	else:
		_seed_buttons[_selected].set_pressed_no_signal(true)
	_no_seeds.visible = _seed_buttons.is_empty()
	_scroll.set_deferred("scroll_vertical", old_scroll)
	if refocus:
		var next_focus: Button = _seed_buttons.get(_selected, _close) # 原选择消失时回到关闭键。
		next_focus.grab_focus()
	_layout()

## 创建 [param key] 对应的种子行，并展示当前拥有 [param count] 粒。
func _seed_button(key: Vector2i, count: int) -> Button:
	var button := SideStyle.button(false) # 选中边框带上该档品质色。
	var ink := _quality_color(key.y) # 同一品质在列表及作物标题中共用色值。
	var active := SideStyle.surface(Color("#315046"), ink, 8) # 同时有高亮边缘和背景变化。
	button.toggle_mode = true
	button.custom_minimum_size.y = 51.0
	button.add_theme_stylebox_override("pressed", active)
	button.add_theme_stylebox_override("hover_pressed", active)
	var row := HBoxContainer.new() # 深色底板中的三列分别为品质线、名称、库存。
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10.0
	row.offset_right = -12.0
	row.add_theme_constant_override("separation", 9)
	var line := ColorRect.new() # 文字与色条同时标明品质。
	line.color = ink
	line.custom_minimum_size = Vector2(3, 27)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var words := VBoxContainer.new() # 名称与品质在同一个种子条目内对齐。
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	var plant_name := InventoryData.plant_name(key.x) # 使用现有库存的物种显示名。
	var title := SideStyle.label(plant_name, 18, INK) # 长名字截断时仍能从工具提示读全。
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(title)
	words.add_child(SideStyle.label(_quality_name(key.y), 16, ink))
	var amount := SideStyle.label("× %d" % count, 18, MUTED) # 数量放在条目的右侧。
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(amount)
	button.tooltip_text = Global.localization.revision_text("ui.home.home_planting_panel._seed_button", "%s · %s · %d 粒") % [plant_name, _quality_name(key.y), count]
	button.accessibility_name = button.tooltip_text
	button.pressed.connect(_on_seed_pressed.bind(key))
	return button

## 用地块 [param plot] 和逻辑秒 [param now] 刷新阶段、期限、浇水和采收入口。
## [param changed_crop] 在换盆或重新播种时清除上次作物的时间推断。
func _sync_crop(plot: Dictionary, now: int, changed_crop: bool) -> void:
	var stage: int = HomePlantingRules.stage(plot, now) if _clock_ready else (HomePlantingRules.Stage.SOWN if changed_crop else _stage) # 暂时失去时钟时保留同一作物的已知阶段。
	if stage != _stage or changed_crop:
		_stage = stage
		for index: int in STAGE_NAMES.size(): # 暗色为未达阶段，亮色标记当前阶段。
			var position_in_growth := index + HomePlantingRules.Stage.SOWN # 阶段一对应展示索引零。
			_stage_lines[index].color = AMBER if position_in_growth == stage else (Color("#79ae94") if position_in_growth < stage else Color("#395c51"))
			_stage_labels[index].add_theme_color_override("font_color", AMBER if position_in_growth == stage else MUTED)
	_harvest_ready = _clock_ready and HomePlantingRules.can_harvest(plot, now)
	if not _clock_ready:
		_time.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_crop", "等待时钟同步")
	elif stage < HomePlantingRules.Stage.MATURE:
		var ready_at := int(plot.ready_at) # 浇水成功后的期限来自事务快照。
		_time.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_crop", "%s 成熟") % _date_text(ready_at)
		var drought := HomePlantingRules.drought_at(plot) # 可浇水时按钮已显示效果，只在冷却中提示下次时间。
		if not _water_ready and drought > now and drought < ready_at:
			_time.text += Global.localization.revision_text("ui.home.home_planting_panel._sync_crop", "\n%s 可浇水") % _date_text(drought)
		elif _water_ready and ready_at - now <= HomePlantingRules.WATERING_SAVED_SECONDS:
			_time.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_crop", "浇水即成熟")
	elif _is_marigold() and not _harvest_ready:
		var unlocks := HomePlantingRules.next_daily_harvest_at(plot) # 采用已领取日期的次日，兼容读回来自未来日期的旧档。
		_time.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_crop", "%s 可再采收") % _date_text(unlocks)
	else:
		_time.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_crop", "已成熟")

## 将 [param seconds] 转为游戏统一经济时区（UTC+8）的日期和分钟。
func _date_text(seconds: int) -> String:
	var date := Time.get_datetime_dict_from_unix_time(mini(seconds + GameTimeService.DAY_OFFSET_SECONDS, 253402300799)) # 与经济日使用同一个固定时区。
	return Global.localization.revision_text("ui.home.home_planting_panel._date_text", "%02d/%02d  %02d:%02d") % [date.month, date.day, date.hour, date.minute]

## 选择库存中的 [param key]，此时还不扣除种子。
func _on_seed_pressed(key: Vector2i) -> void:
	if _open and _crop == NO_SEED and _seed_buttons.has(key):
		_set_seed_selection(key)
		feedback("")
		_sync_actions()

## 将 [param key] 投影到选中按钮，不触发播种信号。
func _set_seed_selection(key: Vector2i) -> void:
	if _seed_buttons.has(_selected):
		_seed_buttons[_selected].set_pressed_no_signal(false)
	_selected = key
	if _seed_buttons.has(_selected):
		_seed_buttons[_selected].set_pressed_no_signal(true)

## 根据当前详情及确认状态同步底部主、次按钮。
func _sync_actions() -> void:
	_secondary.visible = _is_marigold()
	_secondary.disabled = _watering
	_secondary.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_actions", "取消") if _confirm_recovery else Global.localization.revision_text("ui.home.home_planting_panel._sync_actions", "回收种子")
	_primary.size_flags_stretch_ratio = 1.8 if _water_ready and not _confirm_recovery else 1.0
	if _watering:
		_primary.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_actions", "浇水中")
		_primary.disabled = true
	elif _confirm_recovery:
		_primary.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_actions", "确认回收")
		_primary.disabled = false
	elif _crop == NO_SEED:
		_primary.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_actions", "确认播种")
		_primary.disabled = not _clock_ready or _selected == NO_SEED
	elif _stage < HomePlantingRules.Stage.MATURE:
		_primary.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_actions", "浇水 · 提前 1 小时") if _water_ready else Global.localization.revision_text("ui.home.home_planting_panel._sync_actions", "浇水")
		_primary.disabled = not _water_ready
	else:
		_primary.text = Global.localization.revision_text("ui.home.home_planting_panel._sync_actions", "采收")
		_primary.disabled = not _harvest_ready
	_primary.accessibility_name = _primary.text
	_primary.tooltip_text = Global.localization.revision_text("ui.home.home_planting_panel._sync_actions", "等待时钟同步") if not _clock_ready and not _confirm_recovery else ""

## 将当前主操作交给场景。保存前面板不自行变更库存、收益或作物。
func _on_primary_pressed() -> void:
	if not _open or _primary.disabled:
		return
	feedback("")
	if _confirm_recovery:
		recycle_requested.emit()
	elif _crop == NO_SEED:
		sow_requested.emit(_selected.x, _selected.y)
	elif _water_ready:
		water_requested.emit()
	else:
		harvest_requested.emit()

## 回收任意阶段的金盏花前确认会清空花盆。
func _on_recovery_pressed() -> void:
	if not _open or not _is_marigold() or _secondary.disabled:
		return
	_confirm_recovery = not _confirm_recovery
	feedback(Global.localization.revision_text("ui.home.home_planting_panel._on_recovery_pressed", "回收后将清空花盆。") if _confirm_recovery else "")
	_sync_actions()

## 玩家主动关闭时清除场景中的花盆选中态。
func _on_close_pressed() -> void:
	if _open:
		dismiss()
		closed.emit()

## 向 [param target] 滑动，可在收起途中切换到另一个花盆。
func _slide_to(target: float) -> void:
	if is_instance_valid(_motion):
		_motion.kill()
	_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_method(_set_reveal, _reveal, target, .24 * maxf(.45, absf(_reveal - target)))
	if target == 0.0:
		_motion.tween_callback(_finish_dismiss)

## 令 [param reveal] 同时控制真实遮挡位置、可见度和取景占位。
func _set_reveal(reveal: float) -> void:
	_reveal = reveal
	_layout()

## 动画结束后收起卡片，必要时把键盘焦点还给原入口。
func _finish_dismiss() -> void:
	var focus := get_viewport().gui_get_focus_owner() # 若已点其他家园控件则保留新焦点。
	var restore := focus != null and _card.is_ancestor_of(focus) # 离开面板时焦点不能消失在隐藏按钮上。
	_card.hide()
	if restore and is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	_return_focus = null

## 保持卡片在窄窗口内可读，过长的种子列表与详情都可滚动。
func _layout() -> void:
	var edge := minf(EDGE, size.x * .05) # 更窄时减小留白。
	var width := minf(maxf(1.0, size.x - edge * 2.0), clampf(size.x * .31, 252.0, 333.0)) # 给家园主体保留空间。
	var top := minf(TOP, size.y * .27) # 常用窗口对齐现有扩建卡。
	var desired := 350.0 if _crop != NO_SEED else clampf(165.0 + 57.0 * _seed_buttons.size(), 214.0, 406.0) # 留出两行时间信息和一行浇水回执。
	if Global.mobile.enabled:
		width = clampf(size.x * 0.34 * Global.mobile.ui_scale, 350.0, 433.0)
		desired += 66.0
	_card.size = Vector2(width, minf(desired, maxf(1.0, size.y - top - 12.0)))
	var inset := (_card.size.x + edge) * _reveal # 用相同的位移驱动场景取景与 UI 命中范围。
	_card.position = Vector2(size.x - inset, top)
	_card.modulate.a = smoothstep(0.0, .78, _reveal)
	_reward.position = _card.position
	_reward.size = _card.size
	if not is_equal_approx(_inset, inset):
		_inset = inset
		inset_changed.emit(inset)

## 组装标题、可滚动详情和常驻操作区。
func _build() -> void:
	_card = PanelContainer.new()
	_card.name = &"PlantingCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := SideStyle.surface(Color("#19322ffa"), Color("#698f7e"), 13, 12.0) # 延续家园海绿色外壳。
	frame.shadow_color = Color("#0a1a1660")
	frame.shadow_size = 8
	frame.shadow_offset = Vector2(0, 4)
	_card.add_theme_stylebox_override("panel", frame)
	add_child(_card)
	var column := VBoxContainer.new() # 标题和操作区不会随详情滚动。
	column.add_theme_constant_override("separation", 9)
	_card.add_child(column)
	var header := HBoxContainer.new() # 名称在左，原生关闭按钮在右。
	column.add_child(header)
	var heading := VBoxContainer.new() # 细分名称和品质，保持主视线聚焦。
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_constant_override("separation", 0)
	header.add_child(heading)
	_title = SideStyle.label(Global.localization.revision_text("ui.home.home_planting_panel._build", "花盆"), 25, INK)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(_title)
	_subtitle = SideStyle.label(Global.localization.revision_text("ui.home.home_planting_panel._build", "选择种子"), 18, MUTED)
	heading.add_child(_subtitle)
	_close = HomeCloseButton.new()
	_close.tooltip_text = Global.localization.revision_text("ui.home.home_planting_panel._build", "关闭种植面板")
	_close.pressed.connect(_on_close_pressed)
	header.add_child(_close)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	column.add_child(_scroll)
	var content := VBoxContainer.new() # 活跃详情撑满滚动区宽度。
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(content)
	_seed_list = VBoxContainer.new()
	_seed_list.add_theme_constant_override("separation", 6)
	content.add_child(_seed_list)
	_no_seeds = SideStyle.label(Global.localization.revision_text("ui.home.home_planting_panel._build", "暂无可播种的种子"), 16, MUTED)
	_no_seeds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_no_seeds.custom_minimum_size.y = 48.0
	_no_seeds.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seed_list.add_child(_no_seeds)
	_build_crop_details(content)
	_feedback = SideStyle.label("", 17, MINT)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.hide()
	column.add_child(_feedback)
	var actions := HBoxContainer.new() # 一枚主操作，金盏花才有次操作。
	actions.add_theme_constant_override("separation", 7)
	column.add_child(actions)
	_primary = SideStyle.button(true)
	_primary.name = &"PlantingPrimary"
	_primary.pressed.connect(_on_primary_pressed)
	actions.add_child(_primary)
	_secondary = SideStyle.button(false)
	_secondary.name = &"PlantingRecovery"
	_secondary.pressed.connect(_on_recovery_pressed)
	actions.add_child(_secondary)
	_reward = Reward.new()
	add_child(_reward)
	_card.hide()

## 在 [param parent] 中放置阶段、游戏时间和成熟收益。
func _build_crop_details(parent: VBoxContainer) -> void:
	_crop_details = VBoxContainer.new()
	_crop_details.add_theme_constant_override("separation", 11)
	parent.add_child(_crop_details)
	var stages := HBoxContainer.new() # 四段共用一条进展带，间距与各自阶段对齐。
	stages.add_theme_constant_override("separation", 4)
	_crop_details.add_child(stages)
	for stage_name: String in STAGE_NAMES: # 每个阶段由一条色线和同宽说明构成。
		var step := VBoxContainer.new() # 让阶段带的四格等宽。
		step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		step.add_theme_constant_override("separation", 4)
		var progress := ColorRect.new() # 线条高度固定，颜色随阶段更新。
		progress.custom_minimum_size.y = 4.0
		progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
		step.add_child(progress)
		_stage_lines.append(progress)
		var label := SideStyle.label(HomeDisplayText.caption("crop.stage.%d" % STAGE_NAMES.find(stage_name), stage_name), 16, MUTED) # 窄窗口也保留每一步的文字。
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		step.add_child(label)
		_stage_labels.append(label)
		stages.add_child(step)
	_time = SideStyle.label("", 18, INK)
	_time.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_time.mouse_filter = Control.MOUSE_FILTER_PASS
	_crop_details.add_child(_time)
	var well := PanelContainer.new() # 稳定呈现最终收益，不用战斗场景预览。
	well.add_theme_stylebox_override("panel", SideStyle.surface(Color("#102924"), Color("#3d6658"), 9, 10.0))
	_crop_details.add_child(well)
	var info := VBoxContainer.new() # 收益正文用暖金强调，规则用较小字号。
	info.add_theme_constant_override("separation", 3)
	well.add_child(info)
	info.add_child(SideStyle.label(Global.localization.revision_text("ui.home.home_planting_panel._build_crop_details", "收获"), 17, MINT))
	_yield = SideStyle.label("", 23, AMBER)
	info.add_child(_yield)
	_yield_rule = SideStyle.label("", 17, MUTED)
	_yield_rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_yield_rule)
	_crop_details.hide()

## 当前有可回收为种子的金盏花时返回 [code]true[/code]。
func _is_marigold() -> bool:
	return _crop.x == HomePlantingRules.MARIGOLD

## 返回 [param quality] 品质的显示名称，品质由仓库提供且从一开始。
func _quality_name(quality: int) -> String:
	return HomeDisplayText.quality_name(quality)

## 返回 [param quality] 品质的文字或边线色，品质从一开始。
func _quality_color(quality: int) -> Color:
	return HomePlantingRules.QUALITY_COLORS[quality - 1]
