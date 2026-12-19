## 冷启动阅读页。只计可见的真实时间并收取一次确认，资源准备和切场由宿主负责。
extends ColorRect

## 阅读完毕后玩家主动确认，提前按下和长按都不保留。
signal confirmed

## 首次完整绘制后的最短阅读时长，单位为微秒，与游戏倍速无关。
const READ_USEC := 3_000_000
## 肖像金边和底图取景共用设计坐标。
const CENTER := Vector2(857, 246)
## 内圈半径，单位为设计像素。
const RADIUS := 140.0
## 黄铜印线也用于章节编号和建议年龄。
const GOLD := Color("e3bd87")
## 标题色略暖，正文沿用场景主题的低亮度纸白。
const IVORY := Color("fff2da")

## 阅读页的整张版面，在设备安全区内等比居中。
@onready var _page: Control = $Page
## 唯一入口。鼠标、触控、键盘和手柄均走原生按钮的按下与释放。
@onready var _enter: Button = $Page/EnterGame
## 尚需阅读的微秒数，归零后不再逐帧刷新。
var _remaining := READ_USEC
## 上次可见帧的单调时钟，零表示刚从后台恢复。
var _last_tick := 0
## 只在倒计时跨秒时刷新按钮文字。
var _shown_seconds := 0
## 切到后台后的时间不计入阅读。
var _suspended := false

## 页面先以锁定状态呈现，等待宿主确认首帧。
func _ready() -> void:
	set_process(false)
	var backdrop: ShaderMaterial = $Page/Backdrop.material # 同一套坐标控制印线与取景，避免更换头像时错边。
	backdrop.set_shader_parameter("cameo", Vector3(CENTER.x, CENTER.y, RADIUS))
	_build_text()
	_page.draw.connect(_draw_ornaments)
	_enter.draw.connect(_draw_button)
	_enter.pressed.connect(_confirm)
	_show_seconds()
	resized.connect(_layout)
	Global.mobile.layout_changed.connect(_layout)
	_layout()

## 从宿主收到的首帧通知起计时，不把启动耗时抵扣为阅读时间。
func begin_reading() -> void:
	_last_tick = Time.get_ticks_usec()
	set_process(true)

## [param what] 区分桌面切窗与手机挂起，恢复的首帧只重新采样时钟。
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_suspended = true
			_last_tick = 0
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_suspended = false
			_last_tick = 0

## [param _delta] 受引擎时间缩放影响，仅从单调时钟累计真实阅读时长。
func _process(_delta: float) -> void:
	if _suspended or not is_visible_in_tree():
		_last_tick = 0
		return
	var now := Time.get_ticks_usec() # 帧间隔包含该帧实际花在资源准备上的时间。
	if _last_tick > 0:
		_remaining = maxi(0, _remaining - (now - _last_tick))
	_last_tick = now
	if _remaining > 0:
		_show_seconds()
		_enter.queue_redraw()
		return
	set_process(false)
	_enter.text = Global.localization.text("startup.warning.enter", "我已阅读，进入游戏")
	_enter.disabled = false
	_enter.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_enter.focus_mode = Control.FOCUS_ALL
	_enter.grab_focus()

## 剩余不足一秒仍显示一秒，不出现可点击前的零秒状态。
func _show_seconds() -> void:
	var seconds := ceili(_remaining / 1_000_000.0) # 向上取整的真实剩余秒数。
	if seconds == _shown_seconds:
		return
	_shown_seconds = seconds
	_enter.text = Global.localization.format_text("startup.warning.wait", "请阅读提示  ·  {seconds} 秒", {"seconds": seconds})

## 先撤销按钮焦点和输入资格，再通知宿主，切场或重试都不会重复提交确认。
func _confirm() -> void:
	if _remaining > 0 or _enter.disabled:
		return
	_enter.disabled = true
	hide()
	queue_free()
	confirmed.emit()

## 正文、外框和点击范围使用同一变换，避开手机刘海和系统栏。
func _layout() -> void:
	var area := Global.mobile.safe_rect() # 使用视口逻辑像素，避免重复应用窗口拉伸。
	_page.scale = Vector2.ONE * minf(area.size.x / _page.size.x, area.size.y / _page.size.y)
	_page.position = area.get_center() - _page.size * _page.scale * 0.5

## 标题和序号用衬线体，正文及操作保持系统中文黑体。
func _build_text() -> void:
	var title := SystemFont.new() # 大标题用宋体，保留警告的庄重感。
	title.font_names = PackedStringArray(["Noto Serif CJK SC", "Songti SC", "SimSun", "serif"])
	title.font_weight = 700
	var serif := SystemFont.new() # 年龄与章节序号共用西文衬线体。
	serif.font_names = PackedStringArray(["Georgia", "Times New Roman", "serif"])
	var bold := _page.get_theme_default_font().duplicate() as SystemFont # 章节标题和按钮共用粗体。
	bold.font_weight = 700
	var age := serif.duplicate() as SystemFont # 建议年龄的数字使用粗体。
	age.font_weight = 700
	_enter.add_theme_font_override("font", bold)
	_label(Global.localization.text("startup.warning.title", "警 告"), Vector2(115, 49), 52, IVORY, title)
	_label("W A R N I N G", Vector2(267, 79), 14, GOLD, serif)
	_label(Global.localization.text("startup.warning.age", "建议年龄"), Vector2(503, 70), 16, IVORY)
	_label("16+", Vector2(580, 48), 44, GOLD, age)
	_section(1, 163, serif, bold, Global.localization.text("startup.warning.play_title", "玩法与时间投入"),
		Global.localization.text("startup.warning.play", "本作是《植物大战僵尸》同人游戏，融合塔防、养成与肉鸽玩法。\n新手引导仍在完善。若反感[b]长期养成[/b]或[b]反复刷关（肝）[/b]，请谨慎游玩。"))
	_section(2, 294, serif, bold, Global.localization.text("startup.warning.health_title", "光敏性癫痫与晕动症"),
		Global.localization.text("startup.warning.health", "画面闪烁、快速切换、旋转和镜头晃动可能诱发光敏性癫痫或晕动症。\n有相关病史者请先咨询医生。如感不适，请[b]立即停止游戏并就医[/b]。"))
	_section(3, 425, serif, bold, Global.localization.text("startup.warning.content_title", "敏感主题与画面"),
		Global.localization.text("startup.warning.content", "游戏涉及战争、成人话题和宗教元素，部分场景含有血腥画面。\n若感到心理不适，请及时向信任的人或专业心理医生寻求帮助。"))

## [param index] 为章号，[param top] 为章首纵坐标。[param serif] 排序号，[param bold] 排 [param title]。
## [param body] 以完整句子换行，保留系统字体差异的余量。
func _section(index: int, top: int, serif: Font, bold: Font, title: String, body: String) -> void:
	_label("%02d" % index, Vector2(54, top + 1), 22, GOLD, serif)
	_label(title, Vector2(100, top), 21, IVORY, bold)
	var paragraph := RichTextLabel.new() # 重点词与原句一起排版，避免独立标签错位。
	paragraph.position = Vector2(100, top + 38)
	paragraph.size.x = 582
	paragraph.fit_content = true
	paragraph.scroll_active = false
	paragraph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paragraph.add_theme_font_override("bold_font", bold)
	paragraph.bbcode_enabled = true
	paragraph.text = body
	_page.add_child(paragraph)

## 把 [param text] 放在版面 [param at]，以 [param pixels] 和 [param tint] 排版。
## [param font] 缺省时沿用阅读主题，标签不拦截触控。
func _label(text: String, at: Vector2, pixels: int, tint: Color, font: Font = null) -> void:
	var line := Label.new() # 保留真实文字控件供字体回退和辅助阅读使用。
	line.position = at
	line.text = text
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_size_override("font_size", pixels)
	line.add_theme_color_override("font_color", tint)
	if font != null:
		line.add_theme_font_override("font", font)
	_page.add_child(line)

## 警示标志、金属印线与菱形刻度均是静态矢量，阅读时不重绘整张页面。
func _draw_ornaments() -> void:
	_page.draw_polyline(PackedVector2Array([Vector2(56, 98), Vector2(78, 58),
		Vector2(100, 98), Vector2(56, 98)]), GOLD, 2.5, true)
	_page.draw_line(Vector2(78, 71), Vector2(78, 83), GOLD, 3.5, true)
	_page.draw_circle(Vector2(78, 90), 2.1, GOLD, true, -1, true)
	for y: int in [133, 550]: # 金线限定阅读区的上下界。
		_page.draw_line(Vector2(55, y), Vector2(669, y), Color(GOLD, 0.42), 1.0, true)
		_diamond(Vector2(55, y), Vector2(4, 3))
		_diamond(Vector2(669, y), Vector2(4, 3))
	_page.draw_arc(CENTER, RADIUS, 0, TAU, 192, GOLD, 1.4, true)
	_page.draw_arc(CENTER, RADIUS + 5, 0, TAU, 192, Color(GOLD, 0.48), 1.0, true)
	for quadrant: int in 4: # 圆弧在四方的菱花处断开。
		var angle := quadrant * PI * 0.5 # 每个象限的起点。
		_page.draw_arc(CENTER, RADIUS + 17, angle + 0.06, angle + PI * 0.5 - 0.06, 48, Color(GOLD, 0.55), 1.0, true)
		var span := Vector2(12, 5) if quadrant % 2 == 0 else Vector2(5, 12) # 沿径向拉长的菱形半轴。
		_diamond(CENTER + Vector2.from_angle(angle) * (RADIUS + 17), span)
	for i: int in 72: # 肖像外缘的短刻线。
		var ray := Vector2.from_angle(i * TAU / 72.0) # 等角分布，四方正位留给菱花。
		if i % 18 != 0:
			var tip := RADIUS + (14 if i % 3 == 0 else 11) # 每三道刻线加长一道。
			_page.draw_line(CENTER + ray * (RADIUS + 9), CENTER + ray * tip, Color(GOLD, 0.59), 1.0, true)

## 以 [param center] 为心、[param span] 为水平与垂直半轴印一枚菱花。
func _diamond(center: Vector2, span: Vector2) -> void:
	var x := Vector2(span.x, 0) # 水平半轴。
	var y := Vector2(0, span.y) # 垂直半轴。
	var points := PackedVector2Array([center - x, center - y, center + x, center + y]) # 实心印记与抗锯齿描边共用顶点。
	_page.draw_colored_polygon(points, GOLD)
	points.append(points[0])
	_page.draw_polyline(points, GOLD, 0.8, true)

## 锁定时金线只表示已阅读的比例；解锁后用内描边替代，不展示加载进度。
func _draw_button() -> void:
	if _remaining > 0:
		var extent := _enter.size.x * (1.0 - float(_remaining) / READ_USEC) # 以按钮宽度为满三秒。
		_enter.draw_rect(Rect2(0, _enter.size.y - 3, extent, 3), GOLD)
	else:
		_enter.draw_rect(Rect2(Vector2.ZERO, _enter.size).grow(-4), Color("805130"), false, 1.0)
