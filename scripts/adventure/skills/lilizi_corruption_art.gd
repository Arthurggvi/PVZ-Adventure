## 单次重编译的世界演出，扫描带只在真实提交后经过战场。
## 全程不采样屏幕，渐隐后回收整层，不持有战斗实体。
extends CanvasLayer

## 独立绘制终端、故障包和扫描切口的控件。
class GlitchSurface extends Control:
	## 战场基准画幅，与 Cut-in 等比对齐。
	const DESIGN_SIZE := Vector2(1066.0, 600.0)
	## 从起手到清理画布的上限，单位为有效战斗秒。
	const DURATION: float = 2.55
	## 底边终端位于异常提示与战场金币栏之间。
	const TERMINAL := Rect2(646.0, 532.0, 260.0, 59.0)
	## 同屏故障包数量，每包只绘制几块几何和少量短字。
	const LANES: int = 13
	## 每次终端最多绘制的编译格数。
	const SEGMENTS: int = 14
	## 乱码字样只用于扫描余势，与真实异常提示独立。
	const PACKETS: Array[String] = ["0x??", "NaN", "404", "%#?!"]
	## 终端、撕裂和色散沿用幕布配色。
	const INK := Color("161525")
	const MINT := Color("91f3cf")
	const ROSE := Color("ff77aa")
	const IVORY := Color("edffed")

	## 起手后的有效战斗秒数，沿用本画布的继承暂停模式。
	var _elapsed: float = 0.0
	## 实际结算回调抵达的时刻。负值表示仍在起手。
	var _contact_at: float = -1.0
	## 结算是否成功，供状态文字和扫描使用。
	var _committed: bool = false

	## 接入全屏画布，放行原有战场操作。
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	## [param committed] 是原有事务的返回值；仅暴露给显示状态。
	func show_result(committed: bool) -> void:
		_contact_at = _elapsed
		_committed = committed
		queue_redraw()

	## [param delta] 是同一战场时钟的帧间隔；达到绘制上限后释放画布和所有指令。
	func _process(delta: float) -> void:
		_elapsed += delta
		if _elapsed >= DURATION:
			get_parent().queue_free()
			return
		queue_redraw()

	## 以等比画幅渲染角落终端，真实提交后再叠加小范围扫描。
	func _draw() -> void:
		var fit: float = minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y) # 任意画幅保留边角留白。
		if fit <= 0.0:
			return
		var origin: Vector2 = (size - DESIGN_SIZE * fit) * 0.5 # 设计坐标在横竖方向居中。
		draw_set_transform(origin, 0.0, Vector2.ONE * fit)
		var age: float = _elapsed - _contact_at # 正负判定交给结算标记，扫描只读取实际结算后的秒数。
		var fade: float = smoothstep(0.06, 0.22, _elapsed) * (1.0 - smoothstep(1.91, DURATION, _elapsed)) # 故障清除时逐渐露回场地。
		if _contact_at >= 0.0 and not _committed:
			fade *= 1.0 - smoothstep(0.22, 0.64, age)
		if _committed and age < 1.12:
			_draw_transfer(age, fade)
		if _contact_at >= 0.0:
			var terminal_fade: float = fade * smoothstep(0.12, 0.32, age) # 等立绘开始撤出再亮起角落终端。
			if terminal_fade > 0.0:
				_draw_terminal(age, terminal_fade)

	## [param age] 从真实结算计时；[param fade] 限制故障条与残余乱码的透明度。
	## 扫描从先露出的右侧开始，薄亮边后只留离散尾迹。
	func _draw_transfer(age: float, fade: float) -> void:
		var sweep: float = clampf(age / 0.90, 0.0, 1.0) # 扫过一次就消隐。
		var x: float = lerpf(1023.0, 46.0, ease(sweep, 1.25)) # 右至左承接 Cut-in 退场。
		var strength: float = fade * smoothstep(0.0, 0.14, age) * (1.0 - smoothstep(0.70, 1.12, age)) # 局部亮芯的包络。
		var beat: int = floori(age * 11.0) # 错帧以低频离散节拍刷新位置。
		var font: Font = ThemeDB.fallback_font # 短乱码仅使用可移植的引擎字体。
		draw_rect(Rect2(x - 5.0, 121.0, 34.0, 332.0), Color(MINT, 0.09 * strength))
		draw_rect(Rect2(x, 116.0, 2.0, 342.0), Color(MINT, 0.86 * strength))
		draw_rect(Rect2(x + 8.0, 122.0, 2.0, 331.0), Color(ROSE, 0.58 * strength))
		draw_rect(Rect2(x - 12.0, 116.0, 31.0, 2.0), Color(IVORY, 0.78 * strength))
		draw_rect(Rect2(x - 12.0, 457.0, 31.0, 2.0), Color(IVORY, 0.78 * strength))
		for lane: int in range(LANES): # 每条扫描道仅绘制一个故障包。
			var key: int = (lane * 7 + beat * 3) % 11 # 固定图形种子，不接触战斗随机数。
			var y: float = 129.0 + lane * 26.0 # 错位道覆盖草坪高度，避开卡槽。
			var chip: float = x + float(key - 5) * 7.0 # 主切口两侧的横向偏移。
			var trail: float = 21.0 + key * 8.0 # 像素块在主切口右侧拖出不同长度。
			draw_rect(Rect2(chip - 12.0, y, trail, 7.0), Color(INK, 0.57 * strength))
			draw_rect(Rect2(chip, y + 1.0, trail * 0.54, 2.0), Color(MINT, 0.76 * strength))
			draw_rect(Rect2(chip + 7.0, y + 5.0, trail, 2.0), Color(ROSE, 0.62 * strength))
			if lane % 4 == 1:
				var glyph: String = PACKETS[((lane >> 2) + (beat >> 1)) % PACKETS.size()] # 只有三个扫描道携带文本。
				var label_position := Vector2(chip + 28.0, y - 4.0) # 文字悬在主切口后，避免遮住整格。
				draw_string_outline(font, label_position, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(INK, strength))
				draw_string(font, label_position, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(IVORY, 0.91 * strength))

	## [param age] 是回调抵达后的秒数；[param fade] 为角落终端的可见度。
	## 成功后重载进度走满，取消时只显示终止信息。
	func _draw_terminal(age: float, fade: float) -> void:
		var progress: float = smoothstep(0.0, 0.44, age) if _committed else 0.0 # 完成回执后的终端进度。
		var caption: String = "BUILD OK*" if _committed else "BUILD ABORTED" # 主行显示实际提交结果。
		var detail: String = "HALTED" # 取消时保留一条简短说明。
		if _committed:
			detail = "* PROBABLY." if age > 0.47 else "RELOADING WORLD"
		var signal_color: Color = MINT if _committed else ROSE # 失败仍使用故障色。
		var corner: Vector2 = TERMINAL.position # 全部标记以终端的左上角为局部原点。
		var font: Font = ThemeDB.fallback_font # 状态文字对所有设备保持可读。
		draw_rect(Rect2(corner + Vector2(4, 4), TERMINAL.size), Color(INK, 0.33 * fade))
		draw_rect(TERMINAL, Color(INK, 0.88 * fade))
		draw_rect(TERMINAL, Color(signal_color, 0.53 * fade), false, 1.0)
		draw_rect(Rect2(corner, Vector2(3.0, TERMINAL.size.y)), Color(signal_color, 0.92 * fade))
		draw_rect(Rect2(corner + Vector2(196, 14), Vector2(32, 2)), Color(signal_color, 0.47 * fade))
		draw_rect(Rect2(corner + Vector2(235, 13), Vector2(11, 5)), Color(ROSE, 0.62 * fade))
		draw_string(font, corner + Vector2(13, 24), "> " + caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(IVORY, fade))
		draw_string(font, corner + Vector2(13, 44), detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(signal_color, 0.87 * fade))
		for index: int in range(SEGMENTS): # 保留每格窄间距，短宽结合模拟终端进度。
			var fill: float = clampf(progress * SEGMENTS - index, 0.0, 1.0) # 单格允许部分填充。
			var cell: Vector2 = corner + Vector2(13.0 + index * 17.0, 51.0) # 进度格铺满终端底边。
			draw_rect(Rect2(cell, Vector2(14.0, 3.0)), Color(MINT, 0.20 * fade))
			draw_rect(Rect2(cell, Vector2(14.0 * fill, 3.0)), Color(signal_color, 0.85 * fade))

## 同一画布内的纯显示控件，接收一次结算回执。
var _surface: GlitchSurface

## 提醒战场本次编译已结束；[param committed] 与原有提交结果一致。
func show_result(committed: bool) -> void:
	_surface.show_result(committed)

## 只在正式施放期间实例化，仍处于通用角色 Cut-in 的下层。
func _ready() -> void:
	layer = 68
	_surface = GlitchSurface.new()
	add_child(_surface)
