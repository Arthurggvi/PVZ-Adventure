## 天梯的五层轨道。用稳定楼层号保留卡片，快速换层时从当前姿态继续移动。
extends Control

## 楼层延续航海图的海青与暖金。
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")
## 轨道可见的楼层数。
const WINDOW_SIZE := 5
## 相邻楼层卡的逻辑间距。
const ROW_STEP := Vector2(-4, 60)
## 卡片热区大小，饰边保留在热区内。
const ROW_SIZE := Vector2(89, 48)
## 最高圆点的槽位原点。
const FIRST_SLOT := Vector2(26, 5)
## 圆点在原生点击区域中的轴心。
const PIN := Vector2(25, 24)

## 玩家选中可访问的 [param number]。
signal floor_selected(number: int)
## 左栏滚轮朝 [param direction] 翻阅五层。
signal page_requested(direction: int)
## 原焦点退出且新层无法取得焦点时交还给页面导航。
signal focus_transfer_needed

## 当前可见和正在离开的卡片；离场完成释放。
var _rows: Dictionary[int, FloorButton] = {}
## 当前目标窗口最低层，为零表示初次展示。
var _first := 0
## 当前选中楼层，决定高亮与键盘焦点。
var _selected := 0
## 唯一轨道动效，新操作从 Tween 当前值接续。
var _motion: Tween
## 所有层数共用正体数字。
var _number_font: Font

## 初始化滚轮命中与统一数码字形。
func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	_number_font = Chrome.display_font(ThemeDB.fallback_font, 0.60)

## 按 [param number] 显示最近的五层；[param highest] 为已通关最高层，[param animate] 控制初次定位是否移动。
func show_floor(number: int, highest: int, animate: bool) -> void:
	var first := clampi(number - 2, 1, LadderFloorCatalog.MAX_FLOOR - WINDOW_SIZE + 1) # 两端仍显示完整五层。
	var shift := clampi(first - _first, -WINDOW_SIZE, WINDOW_SIZE) # 远距离跳转使用同样的有限位移。
	var displaced := Vector2(-ROW_STEP.x, -ROW_STEP.y) * clampf(float(shift) * 0.55, -1.7, 1.7) # 旧卡与新卡的进出方向。
	var transfer_focus := false # 只有焦点所在楼层离开时才主动迁移。
	if _motion != null and _motion.is_valid():
		_motion.kill()
	for old_number: int in _rows.keys(): # 释放前一次已经离开的卡片，保留新窗口仍需要的任意卡片。
		if not _within(old_number, first) and not _within(old_number, _first):
			transfer_focus = transfer_focus or _rows[old_number].has_focus()
			_remove_row(old_number)
	_first = first
	_selected = number
	if animate:
		_motion = create_tween().set_parallel().set_ignore_time_scale(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for floor_number: int in range(first + WINDOW_SIZE - 1, first - 1, -1): # 高层在上方。
		var row: FloorButton = _rows.get(floor_number) # 原有楼层保留当前偏移、透明度和焦点。
		var target := _slot(floor_number) # 该楼层在最新窗口的目标位置。
		if row == null:
			row = _add_row(floor_number, target + displaced if animate else target, animate)
		var floor := LadderFloorCatalog.floor_at(floor_number) # 仅查本卡轻量定义。
		row.show_status(floor, highest)
		row.focus_mode = Control.FOCUS_ALL
		var weight := 1.0 if floor_number == number else 0.0 # 仅当前地标带金色高亮。
		if animate:
			_motion.tween_property(row, "position", target, 0.23)
			_motion.tween_property(row, "modulate:a", 1.0, 0.18)
			_motion.tween_property(row, "emphasis", weight, 0.23)
		else:
			row.position = target
			row.modulate.a = 1.0
			row.emphasis = weight
	for old_number: int in _rows.keys(): # 余下旧卡退往轨道两端，期间立即关闭交互。
		if _within(old_number, first):
			continue
		var row := _rows[old_number] # 退场卡片本轮结束后移出树。
		transfer_focus = transfer_focus or row.has_focus()
		if not animate:
			_remove_row(old_number)
			continue
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.focus_mode = Control.FOCUS_NONE
		move_child(row, 0)
		_motion.tween_property(row, "position", row.position - displaced, 0.22)
		_motion.tween_property(row, "emphasis", 0.0, 0.16)
		_motion.tween_property(row, "modulate:a", 0.0, 0.17)
	move_child(_rows[number], -1)
	if animate:
		_motion.chain().tween_callback(_trim)
	if transfer_focus and not focus_selected():
		focus_transfer_needed.emit()

## 尝试聚焦当前楼层，锁定地标也可浏览。
func focus_selected() -> bool:
	var row: FloorButton = _rows.get(_selected) # 地标已建立时可直接预览。
	if row == null:
		return false
	row.grab_focus()
	return true

## [param number] 是否在以 [param first] 为最低层的五层窗口。
func _within(number: int, first: int) -> bool:
	return first > 0 and number >= first and number < first + WINDOW_SIZE

## [param number] 对应的海图圆点槽位。
func _slot(number: int) -> Vector2:
	return FIRST_SLOT + ROW_STEP * (_first + WINDOW_SIZE - 1 - number)

## 插入 [param number] 的卡片；[param at] 为初始位置，[param entering] 从透明开始。
func _add_row(number: int, at: Vector2, entering: bool) -> FloorButton:
	var row := FloorButton.new() # 只建立有机会显示的楼层。
	row.number = number
	row.face = _number_font
	row.name = "Floor%d" % number
	row.modulate.a = 0.0 if entering else 1.0
	Chrome.custom_button(row)
	Chrome.place(self, row, Rect2(at, ROW_SIZE))
	row.pressed.connect(floor_selected.emit.bind(number))
	_rows[number] = row
	return row

## 释放上一轮已经退场的所有卡片。
func _trim() -> void:
	for number: int in _rows.keys(): # 保留当前窗口内五张卡片。
		if not _within(number, _first):
			_remove_row(number)

## 立即撤销 [param number] 的命中，帧末释放视觉节点。
func _remove_row(number: int) -> void:
	var row := _rows[number] # 对字典和树的删除在同一帧完成。
	_rows.erase(number)
	remove_child(row)
	row.queue_free()

## [param event] 为落在轨道上的滚轮输入，其他交互仍由楼层按钮处理。
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				page_requested.emit(1)
				accept_event()
			MOUSE_BUTTON_WHEEL_DOWN:
				page_requested.emit(-1)
				accept_event()

## 地标之间沿用海图航线的短虚线，翻层时固定在同一条路径上。
func _draw() -> void:
	var first_pin := FIRST_SLOT + PIN # 最高槽位的轨迹锚点。
	draw_dashed_line(first_pin, first_pin + ROW_STEP * (WINDOW_SIZE - 1),
		Color(Chrome.GOLD, 0.65), 1.5, 3.5, true, true)


## 原生按钮以海图圆点、锁、勾和首领标记表示楼层状态。
class FloorButton extends Button:
	## 由正式楼层目录提供的编号。
	var number: int
	## 楼层数字的正体字形。
	var face: Font
	## 关卡是否为首领遭遇。
	var _boss := false
	## 真实档案是否已有本层通关。
	var _cleared := false
	## 只影响地标状态；挑战资格由右栏开战入口统一判断。
	var _locked := false
	## 选中量，范围 0–1，从当前值补间。
	var emphasis := 0.0:
		set(value):
			emphasis = value
			queue_redraw()

	## 显示 [param floor] 相对已通关 [param highest] 的状态，允许锁定层预览。
	func show_status(floor: LadderFloorDefinition, highest: int) -> void:
		_boss = floor.is_boss()
		_cleared = number <= highest
		_locked = number > highest + 1 or not floor.is_available()
		mouse_filter = Control.MOUSE_FILTER_STOP
		var status := Global.localization.revision_text("ui.ladder.ladder_floor_rail._draw", "未解锁") if _locked else (Global.localization.revision_text("ui.ladder.ladder_floor_rail._draw", "已通关") if _cleared else Global.localization.revision_text("ui.ladder.ladder_floor_rail._draw", "可挑战")) # 图形状态同样供读屏和悬停查询。
		accessibility_name = Global.localization.text("ladder.floor.accessibility", "第 %d 层") % number
		accessibility_description = "%s%s" % [status, Global.localization.text("ladder.floor.boss_suffix", "，首领") if _boss else ""]
		tooltip_text = "%s · %s" % [accessibility_name, accessibility_description]
		queue_redraw()

	## 以描边、实心差异和状态符号标识地标，在水面上保持数字对比。
	func _draw() -> void:
		var ink := Chrome.MUTE if _locked else Chrome.CREAM # 可浏览层与可挑战层共用易读的亮字。
		var edge := Chrome.STEEL if _locked else Chrome.MINT # 选中时转为航海图的金色。
		var lit := is_hovered() or has_focus() # 键盘与指针获得同样的高亮。
		var fill := Chrome.SURFACE if lit else Chrome.INK # 深底贯穿日光和水面。
		var radius := (21.0 if Global.mobile.enabled else 18.0) + 2.5 * emphasis # 选中标记略大，整个轨道仍然轻巧。
		draw_circle(PIN + Vector2(0, 2), radius + 2, Color(Chrome.INK, 0.56), true, -1, true)
		draw_circle(PIN, radius, fill.lerp(Chrome.GOLD, emphasis), true, -1, true)
		draw_arc(PIN, radius, 0, TAU, 48, edge.lerp(Chrome.GOLD, emphasis), 1.3, true)
		if lit:
			draw_arc(PIN, radius + 3.0, 0, TAU, 48, Chrome.CREAM, 1.2, true)
		var digits := str(number) # 最后几层可容纳三位数。
		var pixels: int = Global.mobile.font_size(17, 19, 21) + roundi(emphasis * 3) # 正体维持稳定中线。
		var width := face.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x # 字宽用于光学居中。
		var baseline := PIN.y + (face.get_ascent(pixels) - face.get_descent(pixels)) * 0.5 # 对齐数字而非字体方框。
		draw_string(face, Vector2(PIN.x - width * 0.5, baseline), digits, HORIZONTAL_ALIGNMENT_LEFT,
			-1, pixels, ink.lerp(Chrome.INK, emphasis))
		if _locked:
			_draw_mark(&"lock", Vector2(54, 15), Chrome.MUTE)
		elif _cleared:
			_draw_mark(&"cleared", Vector2(54, 15), Chrome.MINT)
		if _boss:
			_draw_mark(&"boss", Vector2(74, 15) if _locked or _cleared else Vector2(54, 15), Chrome.ALERT)

	## 在 [param at] 给 [param key] 状态图标加一层低调的深底，[param ink] 为符号颜色。
	func _draw_mark(key: StringName, at: Vector2, ink: Color) -> void:
		draw_circle(at + Vector2(8, 8), 9.5, Color(Chrome.INK, 0.9), true, -1, true)
		Chrome.icon(self, key, at, 16, ink)
