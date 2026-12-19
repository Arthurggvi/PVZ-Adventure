## 独立天梯战果层，使用航海图色彩、罗盘印记和紧凑回执。
extends CanvasLayer
class_name LadderResultDialog

## 地图、天梯页和计时栏共用的控件与图标。
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")
## 复用地图衬线标题和主要按钮。
const AtlasStyle = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 与兑换弹层共用不受暂停影响的表现容器。
const ModalMotion = preload("res://scripts/ui/transitions/modal_motion.gd")
## 结算面板在战场画布中的逻辑尺寸。
const CARD_SIZE := Vector2(448, 303)
## 按真实失败原因保留简短结果。
const HEADINGS := {"victory": "通关", "timeout": "时间耗尽", "breach": "防线失守",
	"abandoned": "已放弃", "interrupted": "挑战中断"}

## 已持久化的回执；空时由保存回调区分待保存战果与未开战。
var _receipt: Dictionary
## 本局冻结的结果原因。
var _result: String
## 有效战斗用时，单位毫秒。
var _elapsed: int
## 重试同一个结算事务的回调。
var _retry: Callable
## 通过统一切场返回天梯的回调。
var _leave: Callable
## 图标和真实数据共用的水平读数栏。
var _stats: HBoxContainer
## 额外提示显示保存或切场反馈，以及角色成长或首次突破。
var _notice: Label
## 战果持久化或离场的唯一动作。
var _action: Button
## 战果数字沿用天梯页数字字形。
var _digits: Font

## [param receipt]、[param result]、[param elapsed] 为冻结战果；[param leave] 负责返图。
## [param retry] 仅在有待保存的战果时提供。
func present(receipt: Dictionary, result: String, elapsed: int, retry: Callable, leave: Callable) -> void:
	_receipt = receipt
	_result = result
	_elapsed = elapsed
	_retry = retry
	_leave = leave
	layer = 94 # 盖住战斗和原生暂停层，仍位于统一切场遮幕之下。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_refresh()

## 生成一次中心卡片，战果涨落和雾色只在对应结果下播放。
func _build() -> void:
	var won := _result == "victory" # 结果样式与真实冻结原因一致。
	var reduced: bool = Global.config_service.optional_rendering_disabled # 尊重现有可选渲染开关。
	var shade := ColorRect.new() # 结算期间拦截底层指针，保留战场轮廓。
	shade.color = Color(Chrome.INK, 0.65 if won else 0.76)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new() # 只定位静止的槽位，避免容器重排干预入场 Tween。
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dock := Control.new() # 为窄屏和宽屏都提供同一个视觉中心。
	dock.custom_minimum_size = CARD_SIZE
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Global.mobile.enabled:
		var holder := Control.new() # 由居中容器排版外框，内框沿用原有结算动效。
		dock.scale = Vector2.ONE * clampf(1.25 * Global.mobile.ui_scale, 1.2, 1.45)
		holder.custom_minimum_size = CARD_SIZE * dock.scale
		center.add_child(holder)
		holder.add_child(dock)
	else:
		center.add_child(dock)
	var panel := Panel.new() # 海青暗底与天梯情报栏共用同一份颜色。
	panel.theme = AtlasStyle.make_theme()
	var rim := Color("9c8e70") if won else Color("687f7d") # 成功保留铜色，失败回到海青。
	var shell := Chrome.flat(Color(Chrome.SURFACE, 0.98), rim, 9) # 用单层细边保持与航海图的层级一致。
	shell.shadow_color = Color(Chrome.INK, 0.60)
	shell.shadow_size = 14
	shell.shadow_offset = Vector2(0, 5)
	panel.add_theme_stylebox_override(&"panel", shell)
	Chrome.place(dock, panel, Rect2(Vector2.ZERO, CARD_SIZE))
	panel.draw.connect(func() -> void:
		panel.draw_line(Vector2(29, 217), Vector2(419, 217), Color(Chrome.STEEL, 0.73), 1, true))

	var mark := ResultMark.new() # 罗盘和塔冠集中在一个有限时长的绘制节点里。
	mark.won = won
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(panel, mark, Rect2(146, 12, 156, 107))
	var heading := Chrome.label(panel, Rect2(20, 114, 408, 44), LadderDisplayText.caption("result." + _result, HEADINGS.get(_result, "挑战结束")), 34,
		Chrome.GOLD if won else Chrome.CREAM, AtlasStyle.title_font(panel.theme.default_font)) # 战果只保留简短结果。
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_digits = Chrome.display_font(ThemeDB.fallback_font, 0.60)
	_stats = HBoxContainer.new()
	_stats.alignment = BoxContainer.ALIGNMENT_CENTER
	_stats.add_theme_constant_override(&"separation", 15)
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(panel, _stats, Rect2(29, 164, 390, 40))
	_action = AtlasStyle.button(panel, Rect2(29, 228, 390, 45), "", true)
	_action.name = "ResultAction"
	_action.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_action.add_theme_color_override(&"font_focus_color", Color("211b11"))
	_action.focus_mode = Control.FOCUS_NONE
	_action.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action.pressed.connect(_confirm)
	_notice = Chrome.label(panel, Rect2(20, 276, 408, 22), "", Global.mobile.font_size(15, 16, 18), Chrome.MUTE)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var motion := ModalMotion.new() # 胜利随徽章上托，失利下落收住；焦点与点击都属于当前面板。
	motion.target = panel
	motion.backdrop = shade
	motion.hidden_scale = 1.0 if reduced else 0.985
	motion.hidden_offset = Vector2.ZERO if reduced else Vector2(0, 13 if won else -8)
	motion.open_seconds = 0.20 if reduced else 0.36
	add_child(motion)
	motion.opened.connect(_enable_action, CONNECT_ONE_SHOT)
	motion.play_open()
	mark.play(reduced)

## 仅以真实回执填充成绩图标；保存失败期间仍可查看已冻结的用时。
func _refresh() -> void:
	for item: Node in _stats.get_children(): # 重试同一事务时重建读数，不重播过场。
		_stats.remove_child(item)
		item.queue_free()
	if not _receipt.is_empty():
		_add_stat(&"tower", str(_receipt.floor), Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "楼层"), Chrome.MINT)
	var time := "%s.%02d" % [Chrome.minutes(_elapsed / 1000), (_elapsed % 1000) / 10] # 与本层最快纪录使用同一读法。
	_add_stat(&"clock", time, Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "用时"), Chrome.MINT)
	var grade := str(_receipt.get("grade", "")) # 非胜利回执没有评级。
	if not grade.is_empty():
		_add_stat(&"cup", grade, Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "评级"), Chrome.GOLD)
	if not _receipt.is_empty():
		var points := int(_receipt.points) # 保存成功后，零积分也代表一次确定的结算。
		_add_stat(&"gem", "+%d" % points if points > 0 else "0", Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "积分"), Chrome.GOLD)
	if _receipt.is_empty() and _retry.is_valid():
		_notice.text = Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "战果尚未保存")
		_action.text = Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "重试保存")
		_action.tooltip_text = Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "重试保存不会再扣次数")
	elif _receipt.is_empty():
		_notice.text = Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "本次未开战，未消耗次数")
		_action.text = Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "返回天梯")
		_action.tooltip_text = ""
	else:
		var upgrade: Dictionary = _receipt.get("don_upgrade", {}) # 角色确实成长时才显示一行变化。
		_notice.text = Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "%s 升至 %d 级") % [upgrade.name, upgrade.rank] if not upgrade.is_empty() else ""
		if _notice.text.is_empty() and _receipt.get("first_clear", false):
			_notice.text = Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "首次突破奖励")
		_action.text = Global.localization.revision_text("ui.ladder.ladder_result_dialog._refresh", "返回天梯")
		_action.tooltip_text = ""
	_action.accessibility_name = _action.text

## 在回执中加入 [param key]、[param value] 和 [param tint]，[param description] 供悬停和读屏补充含义。
func _add_stat(key: StringName, value: String, description: String, tint: Color) -> void:
	var width := ceilf(_digits.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x) # 数位长度决定列宽。
	var item := Control.new() # 整个读数都有图标对应的查询区域。
	item.custom_minimum_size = Vector2(width + 30, 40)
	item.mouse_filter = Control.MOUSE_FILTER_PASS
	item.accessibility_name = "%s %s" % [description, value]
	item.tooltip_text = item.accessibility_name
	_stats.add_child(item)
	item.draw.connect(func() -> void: Chrome.icon(item, key, Vector2(0, 10), 20, tint))
	Chrome.label(item, Rect2(27, 0, width + 3, 40), value, 22, Chrome.CREAM, _digits)

## 入场后或导航失败时才允许从当前可见按钮继续操作。
func _enable_action() -> void:
	_action.mouse_filter = Control.MOUSE_FILTER_STOP
	_action.focus_mode = Control.FOCUS_ALL
	_action.disabled = false
	_action.grab_focus()

## 切场失败时恢复离场操作，并按真实保存状态显示反馈。
func return_failed() -> void:
	_enable_action()
	_notice.text = Global.localization.revision_text("ui.ladder.ladder_result_dialog.return_failed", "返回失败，请重试") if _receipt.is_empty() else Global.localization.revision_text("ui.ladder.ladder_result_dialog.return_failed", "返回失败，战果已保存")

## 未保存时重试同一次回执；成功保存后才请求离开。
func _confirm() -> void:
	if _action.disabled:
		return
	if _receipt.is_empty() and _retry.is_valid():
		_receipt = _retry.call()
		_refresh()
		return
	_action.disabled = true
	if _leave.call() != true:
		return_failed()


## 天梯塔印使用海图罗盘的刻线，暖金上行与冷青下沉各有收势。
class ResultMark extends Control:
	## 是否为已冻结的胜利。
	var won := false
	## 罗盘外圈与光点共用的进度，到达 1 后停止重绘。
	var sweep := 1.0:
		set(value):
			sweep = value
			queue_redraw()

	## [param reduced] 时使用静止塔印，常规样式只播放一次。
	func play(reduced: bool) -> void:
		if reduced:
			return
		var motion := create_tween().set_ignore_time_scale(true) # 当前结算层在游戏暂停时仍继续处理。
		motion.tween_property(self, "sweep", 1.0, 0.86 if won else 0.65).from(0.0) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	## 先绘制罗盘底纹，随后点亮塔冠和一圈沿风飘散的细光。
	func _draw() -> void:
		var center := size * 0.5 # 塔印围绕实际卡片上方中心展开。
		var ink := Chrome.GOLD if won else Color("8fa8a2") # 两个结果都保持航海图的低饱和调色。
		var fade := 1.0 - smoothstep(0.22, 1.0, sweep) # 瞬时余光在徽章停稳前消失。
		draw_circle(center, 42.0, Color(ink, 0.07), true, -1, true)
		draw_arc(center, 42.0, 0, TAU, 68, Color(ink, 0.30), 1.1, true)
		draw_arc(center, 34.0, 0, TAU, 60, Color(ink, 0.43), 1.0, true)
		for index: int in 16: # 正轴刻线略长，维持与航海图罗盘相同的辨识方式。
			var spoke := Vector2.UP.rotated(index * TAU / 16.0) # 每条刻线从圆心向外量取。
			var inner := 35.0 if index % 4 == 0 else 37.5 # 只强调四个方向。
			draw_line(center + spoke * inner, center + spoke * 40.0, Color(ink, 0.57), 1.0, true)
		if won:
			draw_arc(center, 42.0, -PI / 2.0, -PI / 2.0 + TAU * sweep, 66, Color(ink, 0.82), 1.6, true)
			draw_arc(center, 43.0 + 15.0 * sweep, -PI * 0.96, PI * 0.12, 42, Color(ink, fade * 0.24), 1.2, true)
		else:
			draw_arc(center, 42.0, PI * 0.12, PI * 0.88, 34, Color(ink, 0.58), 1.2, true)
		Chrome.icon(self, &"tower", center - Vector2(19, 19) + Vector2(0, 4.0 * fade if won else -4.0 * fade),
			38, ink.lerp(Chrome.CREAM, 0.38 if won else 0.10))
		if fade <= 0.0:
			return
		for index: int in 12: # 固定方向和速度，退出后不留常驻粒子或随机源。
			var angle := lerpf(-2.94, -0.16, float(index) / 11.0) if won else lerpf(0.16, 2.98, float(index) / 11.0) # 上浮与下沉分属两个半圆。
			var range_from_center := 38.0 + sweep * (11.0 + 9.0 * sin(index * 4.3)) # 近处慢落，边缘逐渐散开。
			var point := center + Vector2.from_angle(angle) * range_from_center # 光点继承罗盘为共同原点。
			draw_circle(point, 0.8 + float(index % 3) * 0.43, Color(ink, fade * sweep * 0.88), true, -1, true)
