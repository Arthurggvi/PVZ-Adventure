## 每日试炼的登场预警。用战斗时钟驱动读秒、风幕和压拍，画面不接管输入。
extends Control
class_name DailyTrialWarning

## 战场边缘开始压入红沙的剩余秒数。
const PRESSURE_SECONDS: float = 10.0
## 大字读秒切入的剩余秒数。
const FINAL_SECONDS: float = 3.0
## 首领名牌的可见时长，单位战斗秒。
const ARRIVAL_SECONDS: float = 1.55
## 战场边缘的风幕材质，只在最后十秒和切入时绘制。
const WARNING_SHADER: Shader = preload("res://shaders/daily_trial_warning.gdshader")
## 数字沿用战场阳光数字的造型。
const DIGIT_FONT: Font = preload("res://assets/fonts/Bake_Soda.otf")
## 中文使用战场界面的既有字体。
const TITLE_FONT: Font = preload("res://assets/fonts/方正少儿_GBK.ttf")
## 沿用黑将军演出的低沉践踏音，读秒和登场使用不同音高。
const THUMP: AudioStream = preload("res://assets/audio/SFX/zombie/gargantuar_thump.ogg")

## 播放本轮红沙和掠过屏边的冲击纹。
var _field: ColorRect
## 各场战斗独立更新的风幕材质。
var _field_ink: ShaderMaterial
## 随最终读秒移入画面、随登场退场的焦黑牌面。
var _plaque: Control
## 提示当前是准备还是强敌登场。
var _heading: Label
## 准备时显示数字，登场时显示本轮 Boss 的名字。
var _value: Label
## 只持有本段演出的短音，暂停和结束由其宿主控制。
var _accent: AudioStreamPlayer
## 准备总长，用于让风沙滚动时间跨过登场点。
var _duration: float = 0.0
## 已展示的整秒；每个整秒只触发一次压拍。
var _last_whole: int = -1
## 是否采用大字读秒或登场名牌布局。
var _wide: bool = false
## 当前是否在播放登场名牌。
var _arriving: bool = false
## 牌面热度，分别对应准备、预警和最终压拍。
var _heat: float = 0.0
## 牌面两端迸出的暗红碎边，随最近一次重拍收回。
var _plaque_strike: float = 0.0

## 创建不拦截鼠标和触摸的显示层，等待本局正式可种植。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = -1 # 把屏边压暗和牌面放在原生暂停界面及战果提示的下方。
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_field_ink = ShaderMaterial.new()
	_field_ink.shader = WARNING_SHADER
	_field = ColorRect.new()
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.material = _field_ink
	add_child(_field)
	_field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_plaque = Control.new()
	_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plaque)
	_plaque.draw.connect(_draw_plaque)
	_heading = _make_label(TITLE_FONT, 6)
	_value = _make_label(DIGIT_FONT, 10)
	_accent = AudioStreamPlayer.new()
	_accent.bus = &"SFX"
	_accent.stream = THUMP
	add_child(_accent)
	clear()

## 给牌面添加一个只读文本。[param font] 控制字形，[param outline] 是描边像素数。
func _make_label(font: Font, outline: int) -> Label:
	var label := Label.new() # 参与牌面布局，不获取焦点和指针事件。
	label.add_theme_font_override(&"font", font)
	label.add_theme_color_override(&"font_outline_color", Color(0.07, 0.015, 0.016))
	label.add_theme_constant_override(&"outline_size", outline)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plaque.add_child(label)
	return label

## 从 [param seconds] 个有效战斗秒开始备战读秒。
func begin_preparation(seconds: float) -> void:
	_duration = seconds
	_last_whole = -1
	_wide = false
	_arriving = false
	_heading.text = Global.localization.revision_text("ui.daily_trial.daily_trial_warning.begin_preparation", "强敌将至")
	_value.add_theme_font_override(&"font", DIGIT_FONT)
	show()
	update_preparation(seconds)

## 用 [param remaining] 的精确战斗时间推进视觉。10 秒点燃风幕，最后 3 秒逐秒击打。
func update_preparation(remaining: float) -> void:
	var whole: int = ceili(remaining) # 剩余时间向上取整，避免预先显示零秒。
	var tick_age: float = float(whole) - remaining # 本整秒内的相对时间，用于收束压拍。
	var pressure_age: float = maxf(0.0, PRESSURE_SECONDS - remaining) # 从最后十秒起加速红沙与暗幕。
	var pressure: float = smoothstep(0.0, 0.45, pressure_age) * (0.35 + 0.65 * pow(pressure_age / PRESSURE_SECONDS, 0.84)) # 先拉起红沙，再逐秒前压。
	var strike: float = 0.0 # 普通秒数只更新数字，关键读秒额外打出冲击。
	var accent: bool = whole == int(PRESSURE_SECONDS) or whole == 6 # 稳住最后三秒之前的包围节奏。
	_wide = remaining <= FINAL_SECONDS
	if whole != _last_whole:
		_last_whole = whole
		_value.text = str(whole) if _wide else "%02d:%02d" % [floori(float(whole) / 60.0), whole % 60]
		_heat = 1.0 if _wide else (0.62 if remaining <= PRESSURE_SECONDS else 0.16)
		_layout_text()
		if _wide or accent:
			var pitch: float = 0.72 + 0.10 * (FINAL_SECONDS - float(whole)) if _wide else 0.76 # 最后几拍略微抬高音调。
			_play_strike(pitch, -7.0)
	if _wide or accent:
		strike = pow(maxf(0.0, 1.0 - tick_age / 0.48), 1.7)
	var slide: float = smoothstep(0.0, 0.27, FINAL_SECONDS - remaining) # 大字沿右上入侵方向收进战场。
	_place_plaque(slide, strike)
	_set_field(_duration - remaining, pressure, strike, -1.0)

## 到达登场点后用 [param boss_title] 替换读秒，并打出一次全屏边缘冲击。
func show_arrival(boss_title: String) -> void:
	_wide = true
	_arriving = true
	_heat = 1.0
	_heading.text = Global.localization.revision_text("ui.daily_trial.daily_trial_warning.show_arrival", "强敌来袭")
	_value.text = boss_title
	_value.add_theme_font_override(&"font", TITLE_FONT)
	_layout_text()
	_play_strike(0.59, -3.0)
	update_arrival(0.0)

## [param elapsed] 是登场后的有效秒数。时间到后隐藏牌面并停止绘制。
func update_arrival(elapsed: float) -> void:
	if elapsed >= ARRIVAL_SECONDS:
		clear()
		return
	var exit_fade: float = 1.0 - smoothstep(0.72, ARRIVAL_SECONDS, elapsed) # 给首领名字留出完整阅读时间。
	var strike: float = exp(-5.4 * elapsed) # 登场重击快速回落，避免持续震荡。
	_place_plaque(1.0, strike)
	_plaque.position.x += 74.0 * (1.0 - smoothstep(0.0, 0.24, elapsed))
	_plaque.modulate.a = exit_fade
	_set_field(_duration + elapsed, exit_fade, strike, elapsed)

## 战斗结束、离场或演出完成时同步清理显示和声音。
func clear() -> void:
	hide()
	_field.hide()
	_plaque.modulate.a = 1.0
	_accent.stop()

## 按当前牌面大小布置标题和数字。大字读秒用同一组节点替换，不重复显示计时。
func _layout_text() -> void:
	var plaque_size := Vector2(350.0, 143.0) if _wide else Vector2(290.0, 64.0) # 右上角小牌和最终大字分别留出文字净空。
	_plaque.size = plaque_size
	_plaque.pivot_offset = plaque_size * 0.5
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if _wide else HORIZONTAL_ALIGNMENT_LEFT
	_heading.add_theme_font_size_override(&"font_size", 23 if _wide else 21)
	_heading.add_theme_color_override(&"font_color", Color(1.0, 0.73, 0.53) if _heat > 0.2 else Color(0.94, 0.79, 0.58))
	_heading.position = Vector2(18.0, 10.0) if _wide else Vector2(32.0, 0.0)
	_heading.size = Vector2(plaque_size.x - 36.0, 32.0) if _wide else Vector2(94.0, plaque_size.y)
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if _wide else HORIZONTAL_ALIGNMENT_RIGHT
	_value.add_theme_font_size_override(&"font_size", 65 if _arriving else (97 if _wide else 36))
	_value.add_theme_color_override(&"font_color", Color(1.0, 0.90, 0.74))
	_value.position = Vector2(24.0, 33.0) if _wide else Vector2(126.0, 0.0)
	_value.size = Vector2(plaque_size.x - 48.0, 102.0) if _wide else Vector2(143.0, plaque_size.y)
	_plaque.queue_redraw()

## [param slide] 把牌面从右上角拉到战场入口上方，[param strike] 是本次落点的收束幅度。
func _place_plaque(slide: float, strike: float) -> void:
	var corner := Vector2(size.x - 171.0, 83.0) # 卡槽与菜单之间的紧凑告警位置。
	var focus := Vector2(size.x * 0.68, size.y * 0.31) # 靠近敌人来的方向，并在卡槽下方留空。
	var center: Vector2 = corner.lerp(focus, slide) # 备战结束前平顺地把视线引向入口。
	var kick: float = strike * (0.18 if _wide else 0.045) # 只有关键数值瞬间压出更大的字面。
	_plaque.position = center - _plaque.size * 0.5 + Vector2(kick * 60.0, -kick * 17.0)
	_plaque.scale = Vector2(1.0 + kick, 1.0 + kick * 0.46)
	_plaque.rotation = -kick * 0.18
	var fragment_kick: float = strike if _wide else 0.0 # 只有大字与登场把碎边推出牌面。
	if not is_equal_approx(_plaque_strike, fragment_kick):
		_plaque_strike = fragment_kick
		_plaque.queue_redraw()

## 绘制焦黑金属牌面、压出的棱角和断续的炭火描边。
func _draw_plaque() -> void:
	var w: float = _plaque.size.x # 牌面宽度，单位界面像素。
	var h: float = _plaque.size.y # 牌面高度，单位界面像素。
	var face := PackedVector2Array([Vector2(22, 1), Vector2(w - 12, 1), Vector2(w - 1, 12),
		Vector2(w - 23, h - 1), Vector2(9, h - 1), Vector2(1, h - 12)]) # 六边裁切，右侧向战场入口倾斜。
	var inset := PackedVector2Array([Vector2(25, 7), Vector2(w - 18, 7), Vector2(w - 8, 15),
		Vector2(w - 28, h - 7), Vector2(14, h - 7), Vector2(8, h - 14)]) # 凹下的内衬压住亮边。
	var rim: Color = Color(0.56, 0.31, 0.16).lerp(Color(0.99, 0.26, 0.13), _heat) # 从旧铜色烧成焦红。
	var coal := Color(0.065, 0.019, 0.027, 0.93) # 内衬中段吸光，保持文字对比。
	var lacquer: Color = Color(0.123, 0.034, 0.029, 0.91).lerp(Color(0.25, 0.024, 0.036, 0.88), _heat) # 两端泛出烧红的漆色。
	_plaque.draw_colored_polygon(face, Color(0.13, 0.047, 0.043, 0.82))
	_plaque.draw_polygon(inset, PackedColorArray([lacquer, coal, lacquer, lacquer, coal, lacquer]))
	if _wide:
		_draw_strike_fragments(w, h, rim)
	face.append(face[0])
	_plaque.draw_polyline(face, rim, 2.0, true)
	_plaque.draw_line(Vector2(28, 7), Vector2(w * 0.55, 7), rim.darkened(0.46), 1.0, true)
	_plaque.draw_line(Vector2(w * 0.49, h - 6), Vector2(w - 29, h - 6), rim.darkened(0.26), 1.0, true)
	for index: int in 3: # 一侧斜刻口由宽渐窄，给牌面保留刀切般的边缘。
		var y: float = h - 13.0 - float(index) * 7.0 # 从左下角往上排列。
		_plaque.draw_line(Vector2(11.0 + index * 3.0, y), Vector2(32.0 + index * 3.0, y),
			rim.darkened(0.13 + 0.19 * index), 2.0, true)

## [param w] 与 [param h] 是牌面尺寸，[param rim] 给受力两侧的断口着色。
func _draw_strike_fragments(w: float, h: float, rim: Color) -> void:
	var reach: float = 38.0 + _plaque_strike * 70.0 # 每次重拍先掀开锋边，再收成暗刃。
	var shard: Color = Color(rim, 0.31 + _plaque_strike * 0.48) # 刃口随着拍点变亮。
	_plaque.draw_colored_polygon(PackedVector2Array([Vector2(-reach, h * 0.70), Vector2(29.0, h * 0.39),
		Vector2(19.0, h * 0.58), Vector2(-reach * 0.50, h * 0.76)]), shard)
	_plaque.draw_colored_polygon(PackedVector2Array([Vector2(w + reach, h * 0.23), Vector2(w - 27.0, h * 0.61),
		Vector2(w - 17.0, h * 0.43), Vector2(w + reach * 0.53, h * 0.22)]), shard)

## [param seconds] 为沿战斗时钟滚动的时间，[param pressure] 控制风幕覆盖。
## [param strike] 是短促的读秒冲击，[param arrival] 为登场经过的秒数，准备时传 -1。
func _set_field(seconds: float, pressure: float, strike: float, arrival: float) -> void:
	_field.visible = (pressure > 0.005 or strike > 0.0) and not Global.config_service.optional_rendering_disabled
	if not _field.visible:
		return
	_field_ink.set_shader_parameter(&"elapsed", seconds)
	_field_ink.set_shader_parameter(&"pressure", pressure)
	_field_ink.set_shader_parameter(&"strike", strike)
	_field_ink.set_shader_parameter(&"arrival", arrival)

## 播放战场预警的低沉重音。[param pitch] 调整音高，[param gain] 为分贝。
func _play_strike(pitch: float, gain: float) -> void:
	_accent.pitch_scale = pitch
	_accent.volume_db = gain
	_accent.play()
