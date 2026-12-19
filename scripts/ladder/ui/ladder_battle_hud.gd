## 天梯开战后的常驻计时。额外首领读数及余量线不接管原生卡栏。
extends Panel
class_name LadderBattleHud

## 罗盘图标和数字与航海图、天梯页、战果层一致。
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")
## 普通战斗只占屏幕右上方的一小段逻辑宽度。
const WIDTH := 153.0
## 车道视野以外的稳定读数位置。
const TOP := 76.0

## 已冻结的楼层规则。
var _floor: LadderFloorDefinition
## 剩余时间数字。
var _time: Label
## 首领登场前独立显示的提示。
var _boss_panel: Panel
## 首领还未到场的整秒读数。
var _boss_time: Label
## 上次计时单位为 0.1 秒，常态仅在换秒更新。
var _last_tick := -1
## 上次首领读数为剩余整秒。
var _last_boss_second := -1
## 末尾 15 秒切换配色并显示十分之一秒。
var _closing := false
## 余量线宽占总时限的比例。
var _left := 1.0

## [param floor] 为本场冻结的关卡规则。
func configure(floor: LadderFloorDefinition) -> void:
	_floor = floor

## 在右上角布置固定读数，首领辅助信息从左侧出现。
func _ready() -> void:
	name = "LadderBattleHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -WIDTH - 12.0
	offset_right = -12.0
	offset_top = TOP
	offset_bottom = TOP + 44.0
	add_theme_stylebox_override(&"panel", Chrome.flat(Color(Chrome.SURFACE, 0.96), Chrome.STEEL, 7))
	var digits := Chrome.display_font(ThemeDB.fallback_font, 0.60) # 读数沿用天梯页的正体数字。
	Chrome.label(self, Rect2(29, 0, 36, 39), str(_floor.number), Global.mobile.font_size(17, 19, 20), Chrome.MUTE, digits).accessibility_name = Global.localization.revision_text("ui.ladder.ladder_battle_hud._ready", "第 %d 层") % _floor.number
	_time = Chrome.label(self, Rect2(80, 0, 67, 39), "", 22, Chrome.CREAM, digits)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _floor.is_boss():
		_boss_panel = Panel.new()
		_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boss_panel.add_theme_stylebox_override(&"panel", Chrome.flat(Color(Chrome.SURFACE, 0.96), Chrome.STEEL, 7))
		Chrome.place(self, _boss_panel, Rect2(-76, 0, 70, 44))
		_boss_panel.draw.connect(func() -> void: Chrome.icon(_boss_panel, &"boss", Vector2(9, 11), 19, Chrome.ALERT))
		_boss_time = Chrome.label(_boss_panel, Rect2(30, 0, 36, 41), "", Global.mobile.font_size(16, 18, 19), Chrome.CREAM, digits)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit_phone)
		_fit_phone()
	update_time(0, false)

## 原生选卡结束后随实际时钟出现；入场不持有动画或延迟机制。
func appear() -> void:
	show()
	if Global.config_service.optional_rendering_disabled:
		return
	var resting := position.y # 只动垂直位置，锚点继续控制随视口变化的右侧留白。
	position.y -= 7.0
	modulate.a = 0.0
	var motion := create_tween().set_parallel(true).set_ignore_time_scale(true) # 一次轻落，不卡住操作。
	motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.tween_property(self, "position:y", resting, 0.28)
	motion.tween_property(self, "modulate:a", 1.0, 0.24)

## [param elapsed_ms] 为有效战斗用时；[param boss_started] 决定首领倒数何时撤销。
func update_time(elapsed_ms: int, boss_started: bool) -> void:
	var remaining := maxi(0, _floor.limit_ms - elapsed_ms) # 余量以正式有效时钟为准，单位毫秒。
	_closing = remaining <= 15000
	var tick := ceili(remaining / 100.0) if _closing else ceili(remaining / 1000.0) * 10 # 末尾保留可用精度，通常静置一秒。
	if tick != _last_tick:
		_last_tick = tick
		var timer := Chrome.minutes(tick / 10) # 与战前限时读数一致。
		_time.text = "%s.%d" % [timer, tick % 10] if _closing else timer
		_time.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_battle_hud.update_time", "剩余 %s") % _time.text
		_time.modulate = Chrome.ALERT if _closing else Color.WHITE
		_left = float(remaining) / _floor.limit_ms
		queue_redraw()
	if _boss_panel != null:
		_boss_panel.visible = not boss_started
		if not boss_started:
			var seconds := maxi(0, ceili(LadderFloorDefinition.BOSS_DELAY_SECONDS - elapsed_ms / 1000.0)) # 首领真实登场点。
			if seconds != _last_boss_second:
				_last_boss_second = seconds
				_boss_time.text = Chrome.minutes(seconds)
				_boss_time.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_battle_hud.update_time", "首领 %d 秒后登场") % seconds

## 余量线不闪烁，紧迫时只变暖和缩短。
func _draw() -> void:
	Chrome.icon(self, &"tower", Vector2(9, 10), 18, Chrome.MUTE)
	Chrome.icon(self, &"clock", Vector2(62, 11), 17, Chrome.ALERT if _closing else Chrome.MINT)
	draw_line(Vector2(10, 38), Vector2(WIDTH - 10, 38), Chrome.STEEL, 1.0, true)
	draw_line(Vector2(10, 38), Vector2(10 + _left * (WIDTH - 20), 38),
		Chrome.ALERT if _closing else Chrome.GOLD, 1.3, true)

## 天梯固定一倍速，倒计时紧接菜单下沿，不挤到首行卡槽。
func _fit_phone() -> void:
	var area: Rect2 = Global.mobile.safe_rect(6) # 与主菜单右边对齐。
	position = Vector2(area.end.x - WIDTH, area.position.y + 55)
