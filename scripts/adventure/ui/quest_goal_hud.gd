## 港口和地图共用的贴边目标便笺。追踪与折叠偏好仍由当前档案保存。
extends Control

## 复用任务界面的通用排字工具。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 使用正式任务和地图入口投影。
const Journey = preload("res://scripts/adventure/quests/quest_journey.gd")
## 与冒险任务簿相同的中文字体。
const FONT = preload("res://assets/fonts/方正少儿_GBK.ttf")
## 原羊皮纸贴图，绘制时只采样纸纹与斑点。
const PAPER_TEXTURE = preload("res://assets/adventure/ui/inventory/panels/parchment_ninepatch.png")
## 便笺的基础宽高，单位为设计像素。
const PAPER_SIZE := Vector2(350, 198)
## 展开候选时向下露出的纸张高度，单位为设计像素。
const CHOICES_HEIGHT := 48.0
## 便笺展开后与屏幕左缘的距离，仍压在页签下。
const PAPER_INSET := 21.0
## 页签的交互尺寸，与便笺伸缩无关。
const TAB_SIZE := Vector2(34, 62)
## 页签在纸面坐标中的顶部位置。
const TAB_TOP := 52.0

## 当前真实档案。
var _state: AdventureState
## 当前地图路径，用于判定地区及重置临时菜单。
var _path := ""
## 最近一次任务投影及动作的可用性。
var _projection: Dictionary = {}
## 当前页签指向的档案折叠状态。
var _folded := true
## 纸面横向展开量，0 为完全离屏，1 为展开。
var _reveal := 0.0
## 控制纸面、字迹与页签箭头的同一个补间。
var _fold_motion: Tween
## 是否展开临时的目标候选。
var _switching := false
## 候选区域的展开量，范围为 0 至 1。
var _choices_reveal := 0.0
## 控制候选纸边和遮罩高度的补间。
var _choices_motion: Tween
## 平移便笺与其内容，收起完成后整组隐藏。
var _paper: Control
## 主体高度，长提示增加所需的行高。
var _body_height := PAPER_SIZE.y
## 固定内容层随纸面移动，并在拉出时显影。
var _ink: Control
## 裁掉尚未展开的候选区域。
var _choices_clip: Control
## 候选按钮与字迹共用淡入淡出。
var _choices_ink: Control
## 固定在左沿的实体按钮，展开和收起共用焦点及命中区域。
var _tab: Button

## 构造常驻纸面、候选层及页签，首次投影前隐藏。
func _ready() -> void:
	theme = Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 17
	_setup_button_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

	_paper = Control.new()
	_paper.mouse_force_pass_scroll_events = false
	_paper.size = PAPER_SIZE
	_paper.draw.connect(_draw_paper)
	add_child(_paper)
	_ink = Control.new()
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.add_child(_ink)
	_choices_clip = Control.new()
	_choices_clip.clip_contents = true
	_choices_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.add_child(_choices_clip)
	_choices_ink = Control.new()
	_choices_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices_clip.add_child(_choices_ink)

	_tab = Button.new()
	_tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tab.position.y = TAB_TOP
	_tab.size = TAB_SIZE
	if Global.mobile.enabled:
		_style_mobile_tab()
		Global.mobile.layout_changed.connect(_place)
		set_process_input(true)
	else:
		for style_name: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]: # 桌面页签由自身纸纹绘制。
			_tab.add_theme_stylebox_override(style_name, StyleBoxEmpty.new())
		_tab.draw.connect(_draw_tab)
		set_process_input(false)
	_tab.pressed.connect(_toggle)
	add_child(_tab)
	get_viewport().size_changed.connect(_place)
	_place()
	_set_folded(true, false)
	_set_choices(false, false)

## 沿用任务簿图标与海滨档案的暖黑、黄铜和纸色，展开后保持完整纸纹内容。
func _style_mobile_tab() -> void:
	_tab.theme_type_variation = &"MemoPrimary"
	_tab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tab.icon = preload("res://scripts/adventure/ui/toolbar_slot_skin.gd").asset("icons/icon_quests.png")
	_tab.expand_icon = true
	_tab.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_tab.add_theme_constant_override("icon_max_width", 48)
	_tab.add_theme_constant_override("h_separation", 8)
	for state: StringName in [&"normal", &"hover", &"pressed"]: # 三态维持相同内边距，触摸中标题不跳位。
		var plate := StyleBoxFlat.new() # 仅面板带阴影，字形不重复描边。
		plate.bg_color = Color("211d16e8") if state == &"normal" else Color("413321f5")
		plate.border_color = Color("b89762") if state != &"pressed" else Color("ffe29d")
		plate.set_border_width_all(1)
		plate.set_corner_radius_all(13)
		plate.set_content_margin_all(6)
		plate.content_margin_right = 14
		plate.shadow_size = 5
		plate.shadow_offset = Vector2(0, 2)
		plate.shadow_color = Color("120c0a73")
		_tab.add_theme_stylebox_override(state, plate)

## [param state] 为当前档案，[param path] 为当前地图。内容刷新与折叠补间分别处理。
func refresh(state: AdventureState, path: String) -> void:
	var context_changed := _state != state or _path != path # 换档或换地图时直接使用新上下文的偏好。
	var projection: Dictionary = Journey.project(state, path) if state != null and not state.cards.is_empty() else {} # 当前目标及可用候选。
	if not projection.is_empty():
		projection["book_unlocked"] = AdventureQuestService.quests_unlocked(state)
		projection["tracking_manual"] = state.quests.tracking_manual
	if context_changed or projection != _projection:
		_projection = projection
		_rebuild_content()
	_state = state
	_path = path
	if context_changed or not _has_choices():
		_set_choices(false, not context_changed and visible)
	if not _projection.is_empty():
		if Global.mobile.enabled:
			# 保留当前追踪和桌面偏好。手机首次露出一行目标，玩家需要时向上展开原纸面。
			_set_folded(context_changed or _folded, false)
			_place()
		else:
			_set_folded(_state.quests.tracking_collapsed, not context_changed and visible)

## [param allowed] 由宿主统一裁决。模态窗口和切场期间，把补间收束到已提交的目标状态。
func allow_input(allowed: bool) -> void:
	var showing := allowed and not _projection.is_empty() # 只有处在可操作地图且有投影时才占画面。
	if showing == visible:
		return
	visible = showing
	if not showing:
		_set_folded(Global.mobile.enabled or _folded, false)
		_set_choices(not Global.mobile.enabled and _switching, false)

## 返回实际页签在主视口中的区域。覆盖内容的临时展开层不改变下方牌匾的锚点。
func tab_rect() -> Rect2:
	return _tab.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _tab.size)

## 页签居于屏幕左侧偏下，缩放期间保留当前补间进度。
func _place() -> void:
	if Global.mobile.enabled:
		var area: Rect2 = Global.mobile.safe_rect(12) # 纸面放在最下方的目标标签上面。
		var zoom := minf(1.04 * Global.mobile.ui_scale, area.size.y / (_body_height + CHOICES_HEIGHT + 88.0)) # 换目标时也不越出顶部。
		scale = Vector2.ONE * zoom
		_tab.position = Vector2.ZERO
		_tab.size = Vector2(278, 60)
		_tab.add_theme_font_size_override("font_size", mini(27, roundi(20 * Global.mobile.text_scale)))
		position = Vector2(area.position.x, area.end.y - _tab.size.y * zoom).round()
		return
	var extent := get_viewport_rect().size # CanvasLayer 所在视口的实际逻辑尺寸。
	var factor := minf(minf(extent.x / 1500.0, extent.y / 810.0), 1.0) # 统一缩放便笺及可点击面积。
	scale = Vector2.ONE * factor
	position = Vector2(0, roundf(extent.y * 0.66 - (TAB_TOP + TAB_SIZE.y * 0.5) * factor))

## [param folded] 来自已提交的档案，[param animate] 控制是否从当前姿态过渡。
func _set_folded(folded: bool, animate: bool) -> void:
	if _folded == folded and animate:
		return
	_folded = folded
	_tab.accessibility_name = Global.localization.revision_text("ui.adventure.ui.quest_goal_hud._set_folded", "展开当前目标") if folded else Global.localization.revision_text("ui.adventure.ui.quest_goal_hud._set_folded", "收起当前目标")
	if Global.mobile.enabled and not _projection.is_empty():
		var current := str(_projection.row.get("title", "当前目标")) # 仅展示投影结果，原有任务信息仍在可展开纸面上。
		_tab.text = current if folded else Global.localization.text("mobile.fold_goal", "收起目标")
		if folded:
			_tab.accessibility_name += " · " + current
	if _fold_motion != null:
		_fold_motion.kill()
		_fold_motion = null
	var target := 0.0 if folded else 1.0 # 折叠终点为离屏，展开终点与页签相接。
	if not animate or is_equal_approx(_reveal, target):
		_apply_reveal(target)
		return
	_apply_reveal(_reveal)
	var seconds := (0.26 if folded else 0.32) * sqrt(absf(target - _reveal)) # 反向时缩短剩余路程的用时。
	_fold_motion = create_tween()
	_fold_motion.tween_method(_apply_reveal, _reveal, target, seconds).set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_IN_OUT if folded else Tween.EASE_OUT)

## [param value] 同时驱动纸面位移、字迹显影和箭头转向，移动中的纸面不拦截输入。
func _apply_reveal(value: float) -> void:
	_reveal = value
	if Global.mobile.enabled:
		_paper.position = Vector2(0, -_paper.size.y - 8)
		_paper.modulate.a = value
	else:
		_paper.position.x = lerpf(-PAPER_SIZE.x - 12, PAPER_INSET, value)
	_paper.visible = value > 0.0
	_ink.modulate.a = smoothstep(0.34, 0.92, value)
	var interactive := not _folded and is_equal_approx(value, 1.0) # 字迹完整入位后才接收点击和键盘焦点。
	_paper.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if interactive else Control.MOUSE_BEHAVIOR_DISABLED
	_paper.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if interactive else Control.FOCUS_BEHAVIOR_DISABLED
	_tab.queue_redraw()

## [param opened] 为候选的目标状态，[param animate] 只在当前便笺可见时使用。
func _set_choices(opened: bool, animate: bool) -> void:
	if _switching == opened and animate:
		return
	_switching = opened
	if _choices_motion != null:
		_choices_motion.kill()
		_choices_motion = null
	var target := 1.0 if opened else 0.0 # 纸张的下沿伸出或收回。
	if not animate or is_equal_approx(_choices_reveal, target):
		_apply_choices(target)
		return
	_apply_choices(_choices_reveal)
	_choices_motion = create_tween()
	_choices_motion.tween_method(_apply_choices, _choices_reveal, target, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## [param value] 控制纸张下沿和候选裁切，纸面稳定前候选不可操作。
func _apply_choices(value: float) -> void:
	_choices_reveal = value
	_paper.size.y = _body_height + CHOICES_HEIGHT * value
	if Global.mobile.enabled:
		_paper.position.y = -_paper.size.y - 8
	_choices_clip.position.y = _body_height - 5
	_paper.queue_redraw()
	_choices_clip.size = Vector2(PAPER_SIZE.x, CHOICES_HEIGHT * value)
	_choices_clip.visible = value > 0.0
	_choices_ink.modulate.a = smoothstep(0.30, 0.88, value)
	var interactive := _switching and is_equal_approx(value, 1.0) # 避免点击被裁掉或只显露部分的按钮。
	_choices_clip.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if interactive else Control.MOUSE_BEHAVIOR_DISABLED
	_choices_clip.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if interactive else Control.FOCUS_BEHAVIOR_DISABLED

## 返回当前投影是否提供可操作的更换目标或自动推荐入口。
func _has_choices() -> bool:
	return not _projection.is_empty() and _projection.book_unlocked \
		and (not _projection.alternatives.is_empty() or _projection.tracking_manual)

## 仅替换任务字迹与动作，保留当前纸面姿态和操作页签。
func _rebuild_content() -> void:
	for child: Node in _ink.get_children(): # 裁切层持续存在，避免候选补间中途被移除。
		if child != _choices_clip:
			_ink.remove_child(child)
			child.queue_free()
	for child: Node in _choices_ink.get_children(): # 丢弃旧档案或旧任务对应的入口。
		_choices_ink.remove_child(child)
		child.queue_free()
	if _projection.is_empty():
		return

	var row: Dictionary = _projection.row # 当前目标，允许没有可推荐任务。
	var dest: Dictionary = _projection.destination # 前往动作可以为空。
	Art.label(_ink, Global.localization.revision_text("ui.adventure.ui.quest_goal_hud._rebuild_content", "当前目标"), Vector2(22, 10), Vector2(278, 24), 16, Color("77583e"))
	Art.label(_ink, row.get("title", "暂无追踪目标"), Vector2(21, 42), Vector2(305, 36), 28, Color("3b291f"))
	var line: String = dest.get("hint", row.get("objective", "可从任务簿手动选择目标。")) # 优先使用能指导下一步的文字。
	if row.get("status") == "complete":
		line = "目标已完成，可领取任务奖励。"
	elif row.get("status") == "claimed":
		line = "基础奖励已领，可回任务簿选书。" if row.get("choice_pending", false) else "已领取奖励，可换个目标。"
	var detail := Art.label(_ink, line, Vector2(22, 80), Vector2(304, 47), 19, Color("513b2b")) # 优先保留两行的紧凑布局，长提示增加纸高。
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var extra := maxi(0, detail.get_line_count() - 2) * (detail.get_line_height() + detail.get_theme_constant("line_spacing")) # 避免材料说明挤到奖励行。
	detail.size.y += extra
	_body_height = PAPER_SIZE.y + extra + (16.0 if Global.mobile.enabled else 0.0)
	_apply_choices(_choices_reveal)
	var amounts := PackedStringArray() # 只列出该任务提供的金币及物资种类。
	if int(row.get("coins", 0)) > 0:
		amounts.append("%d金币" % int(row.coins))
	var count: int = row.get("items", []).size() + row.get("cards", []).size() # 卡片也计入物资种类。
	if count > 0:
		amounts.append("%d种物资" % count)
	if not amounts.is_empty():
		Art.label(_ink, Global.localization.revision_text("ui.adventure.ui.quest_goal_hud._rebuild_content", "奖励 · ") + "、".join(amounts), Vector2(22, 126 + extra), Vector2(304, 22), 16, Color("77583e"))

	var action_x := 21.0 # 无前往目的地时，余下按钮仍从纸面的左列排起。
	var action_y := 155.0 + extra # 长提示把整行操作等距向下推。
	if not dest.is_empty():
		_button(_ink, dest.label, Vector2(action_x, action_y), 137, _go.bind(dest), true)
		action_x += 143
	if _has_choices():
		_button(_ink, Global.localization.revision_text("ui.adventure.ui.quest_goal_hud._rebuild_content", "换个目标"), Vector2(action_x, action_y), 90, _toggle_choices)
		action_x += 96
	if _projection.book_unlocked:
		_button(_ink, Global.localization.revision_text("ui.adventure.ui.quest_goal_hud._rebuild_content", "任务簿"), Vector2(action_x, action_y), 68, _open_directory)
	if not _has_choices():
		return
	var choice_x := 21.0 # 两个候选与自动推荐共用一行，不挤占主按钮。
	for alternative: Dictionary in _projection.alternatives: # 使用稳定任务 ID 绑定动作。
		_button(_choices_ink, alternative.title, Vector2(choice_x, 7), 98, _track.bind(alternative.id))
		choice_x += 104
	if _projection.tracking_manual:
		_button(_choices_ink, Global.localization.revision_text("ui.adventure.ui.quest_goal_hud._rebuild_content", "自动推荐"), Vector2(choice_x, 7), 98, _track.bind(""))

## 在 [param parent] 的 [param at] 创建 [param caption] 按钮，宽度为 [param width]。
## 正常点击和键盘派发 [param action]，[param primary] 用于区分主要前往动作。
func _button(parent: Control, caption: String, at: Vector2, width: float, action: Callable, primary: bool = false) -> void:
	var button := Button.new() # 保留原生焦点与按压语义，外观使用纸面内按钮的主题。
	button.text = caption
	button.theme_type_variation = &"MemoPrimary" if primary else &"MemoAction"
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.mouse_force_pass_scroll_events = false
	button.pressed.connect(action)
	parent.add_child(button)
	button.position = at
	button.size = Vector2(width, 34)
	if Global.mobile.enabled:
		button.size.y = 46 if parent == _ink else 40
		button.add_theme_font_size_override("font_size", 19)

## 纸面按钮共享焦点描边，主动作以暖深棕底压住层级。
func _setup_button_theme() -> void:
	var focus := StyleBoxFlat.new() # 细焦点线和按压底色可以同时出现。
	focus.draw_center = false
	focus.border_color = Color("f8e8ba")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(5)
	for variant: StringName in [&"MemoAction", &"MemoPrimary"]: # 主、次动作共用尺寸和交互状态。
		var primary := variant == &"MemoPrimary" # 仅主要动作反白文字。
		theme.set_type_variation(variant, &"Button")
		var fills := PackedColorArray([Color("694832"), Color("805839"), Color("513624")]) if primary \
			else PackedColorArray([Color("f9ebc666"), Color("fcf0d0b3"), Color("ae8d5a66")]) # 常态、悬停、按下。
		var states: Array[StringName] = [&"normal", &"hover", &"pressed"] # 与三种填色对应。
		for index: int in states.size(): # 所有状态共用轮廓，避免悬停时文字移动。
			var plate := StyleBoxFlat.new() # 保留适合纸面的薄边与内留白。
			plate.bg_color = fills[index]
			plate.border_color = Color("65462e") if primary else Color("9a795b")
			plate.set_border_width_all(1)
			plate.set_corner_radius_all(5)
			plate.content_margin_left = 6
			plate.content_margin_right = 6
			theme.set_stylebox(states[index], variant, plate)
		theme.set_stylebox(&"focus", variant, focus)
		for color_name: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]: # 各态保持可读。
			theme.set_color(color_name, variant, Color("fff2cb") if primary else Color("563c2b"))

## 用原纸纹绘制薄纸、翻角和接触阴影，拉出候选时纸纹保持原比例。
func _draw_paper() -> void:
	var right := _paper.size.x # 右侧裁口。
	var bottom := _paper.size.y # 随候选伸缩的纸边。
	var outline := PackedVector2Array([Vector2(1, 4), Vector2(116, 1), Vector2(right - 18, 3),
		Vector2(right - 1, 21), Vector2(right - 3, bottom - 7), Vector2(right - 8, bottom - 2),
		Vector2(179, bottom), Vector2(2, bottom - 3)]) # 微斜的裁切边沿及缺角。
	_paper.draw_set_transform(Vector2(5, 7))
	_paper.draw_colored_polygon(outline, Color("35251835"))
	_paper.draw_set_transform(Vector2(2, 3))
	_paper.draw_colored_polygon(outline, Color("35251863"))
	_paper.draw_set_transform(Vector2.ZERO)
	var uvs := PackedVector2Array() # 从原羊皮纸中仅采样没有木框的内侧。
	for point: Vector2 in outline: # 纹理坐标与纸面的基础尺寸绑定。
		uvs.append(Vector2(0.09, 0.09) + point / Vector2(PAPER_SIZE.x, _body_height + CHOICES_HEIGHT) * 0.82)
	_paper.draw_polygon(outline, PackedColorArray([Color.WHITE]), uvs, PAPER_TEXTURE)
	_paper.draw_colored_polygon(outline, Color("fff0ca58"))
	_paper.draw_polyline(outline + PackedVector2Array([outline[0]]), Color("806345"), 1.4, true)
	_paper.draw_colored_polygon(PackedVector2Array([outline[2], Vector2(right - 20, 22), outline[3]]), Color("f5dfae"))
	_paper.draw_line(Vector2(right - 20, 22), outline[3], Color("aa895f"), 1.2, true)
	_paper.draw_line(Vector2(22, 36), Vector2(right - 30, 36), Color("92684d89"), 1.0, true)
	if _choices_reveal > 0.0:
		var rule_y := _choices_clip.position.y # 候选栏上沿随说明长度调整。
		var rule_ink := Color("92684d89") # 随候选舒展同步显影。
		rule_ink.a *= _choices_reveal
		_paper.draw_line(Vector2(22, rule_y), Vector2(right - 23, rule_y), rule_ink, 1.0, true)

## 页签固定在左沿。折叠时同时保留便笺图形和指向展开方向的箭头。
func _draw_tab() -> void:
	var mode := _tab.get_draw_mode() # 随原生悬停、按压和键盘焦点更新。
	var pressed := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED # 按下时压暗底色。
	var active := _tab.is_hovered() or _tab.has_focus() # 可见的交互反馈与箭头动画互不打断。
	var fill := Color("725034") if pressed else (Color("9a7049") if active else Color("835c3b")) # 贴边的暖棕皮面。
	var outline := PackedVector2Array([Vector2(-1, 2), Vector2(24, 4), Vector2(32, 12),
		Vector2(32, 51), Vector2(25, 58), Vector2(-1, 60)]) # 屏幕外侧平直，内侧收角。
	_tab.draw_set_transform(Vector2(2, 2))
	_tab.draw_colored_polygon(outline, Color("30211770"))
	_tab.draw_set_transform(Vector2.ZERO)
	_tab.draw_colored_polygon(outline, fill)
	_tab.draw_polyline(outline, Color("573c29"), 1.4, true)
	_tab.draw_polyline(PackedVector2Array([Vector2(0, 5), Vector2(23, 7), Vector2(29, 13),
		Vector2(29, 49), Vector2(24, 55), Vector2(0, 57)]), Color("efcd90ae" if active else "dfba7d8c"), 1.0, true)
	var ink := Color("f8e6b9") # 页签小图标和箭头共用暖白色。
	_tab.draw_polyline(PackedVector2Array([Vector2(10, 15), Vector2(18, 15), Vector2(22, 19),
		Vector2(22, 29), Vector2(10, 29), Vector2(10, 15)]), ink, 1.4, true)
	_tab.draw_line(Vector2(13, 22), Vector2(19, 22), ink, 1.1, true)
	_tab.draw_line(Vector2(13, 25), Vector2(17, 25), ink, 1.1, true)
	_tab.draw_set_transform(Vector2(16, 43), PI * _reveal)
	_tab.draw_polyline(PackedVector2Array([Vector2(-2, -4), Vector2(2, 0), Vector2(-2, 4)]), ink, 1.8, true)
	_tab.draw_set_transform(Vector2.ZERO)

## 在常驻页签上切换档案折叠状态，由正式刷新触发动画。
func _toggle() -> void:
	if Global.mobile.enabled:
		_set_folded(not _folded, true)
		if _folded:
			_set_choices(false, false)
		return
	_save(_state.quests.tracked_id, _state.quests.tracking_manual, not _state.quests.tracking_collapsed)

## [param event] 在纸面打开时先收起候选或详情，保持当前地图和关卡。
func _input(event: InputEvent) -> void:
	if Global.mobile.enabled and visible and not _folded and event.is_action_pressed("ui_cancel"):
		if _switching:
			_set_choices(false, true)
		else:
			_toggle()
		get_viewport().set_input_as_handled()

## 只切换临时候选菜单，不触发持久化。
func _toggle_choices() -> void:
	_set_choices(not _switching, true)

## [param id] 为空时恢复自动推荐。保存成功后收起临时候选。
func _track(id: String) -> void:
	if _save(id, not id.is_empty(), Global.mobile.enabled and _state.quests.tracking_collapsed):
		_set_choices(false, true)

## [param dest] 只定位。入口被撤销时提供可读反馈。
func _go(dest: Dictionary) -> void:
	if not AdventureToolbar.navigate_quest(dest):
		preload("res://scripts/adventure/ui/quest_reward_view.gd").notice(self, "任务目标", "当前无法前往，请稍后重试。")

## 从便笺打开普通任务簿。
func _open_directory() -> void:
	AdventureToolbar.request_feature("quests")

## 尝试保存 [param id]、手动偏好 [param manual] 与折叠偏好 [param collapsed]。写盘失败时保留原状态。
func _save(id: String, manual: bool, collapsed: bool) -> bool:
	if Journey.track(_state, id, manual, collapsed):
		return true
	preload("res://scripts/adventure/ui/quest_reward_view.gd").notice(self, "任务目标", "保存失败，请重试。")
	return false
