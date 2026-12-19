## 家园种子入库提示。一枚种荚配一条短缎带，轮换已保存的奖励，整棵控件树均不参与命中。
extends Control

## 与种荚品质签相同的字体。
const FONT := preload("res://assets/fonts/方正少儿_GBK.ttf")
## 手绘缎带，中心留给游戏本地化文字。
const RIBBON := preload("res://assets/home/ui/rewards/seed_ribbon.png")
## 种荚及其右侧文字间隙，单位为界面像素。
const TEXT_LEFT := 56.
## 右端留给缎带折角的宽度。
const TAIL := 19.
## 奖杯投影之外的额外安全距离，包含指尖、光晕和抛物动画的移动余量。
const CLEARANCE := 28.
## 在单次结算中只创建一组文字与一枚可见种荚。
var _plant := Label.new()
## 当前种子的实际数量。
var _amount := Label.new()
## 家园库存的品质名及对应色。
var _rank := Label.new()
## 写盘成功后的去向说明。
var _status := Label.new()
## 只在多种入库时显示轮换序号。
var _page := Label.new()
## 整批入库只使用一条时间轴。领奖中断轮换后不允许下一页再次淡入。
var _timeline: Tween
## 与战场共用的种荚画芯，换页时释放前一枚。
var _packet: Node2D
## 跨画布投影时使用真实的奖杯按钮。续战确认没有奖杯。
var _trophy: BaseButton


## [param rows] 为已合并的非空库存，[param make_packet] 按物种及品质创建种荚。
## [param trophy] 是需要避让的实际按钮；预览依真实时间依次展示，在暂停中也能淡出。
func present(rows: Array[Dictionary], make_packet: Callable, trophy: BaseButton) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_trophy = trophy
	_label(_plant, 18, Color("#fff2cc"))
	_label(_amount, 17, Color("#ffda83"))
	_label(_rank, 13, Color.WHITE)
	_label(_status, 13, Color("#c1dbc0"))
	_label(_page, 12, Color("#bdd1b1"))
	for counter: Label in [_amount, _page]: # 数字使用完整字高，中文字体的西文数字在小尺寸下过小。
		counter.add_theme_font_override("font", ThemeDB.fallback_font)
	_status.text = "·  " + Global.localization.revision_text("ui.adventure.ui.boss_seed_presentation.show_victory", "已存入家园")
	_page.visible = rows.size() > 1
	_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_page.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var inventory := load("res://scripts/adventure/ui/inventory_data.gd") as GDScript # 读取与背包一致的本地化植物名。
	var width := 180. # 按整批最宽的内容定宽，切换时保持位置和轮廓不动。
	_timeline = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	modulate.a = 0.
	for index: int in rows.size(): # 只保存文字和库存身份，到展示时才加载插画。
		var entry := rows[index] # 单份已确认的种子，包括同品质的合并数量。
		var title: String = inventory.plant_name(entry.plant) # 使用物种名，无需再次写入“种子奖励”。
		var quantity := "×%d" % entry.count # 数量与植物名处于同一行。
		var rank := HomeDisplayText.quality_name(entry.quality) # 品质和家园仓库保持一致。
		var number := "%d/%d" % [index + 1, rows.size()] if _page.visible else "" # 多份时标明当前项。
		var top := _width(_plant, title) + 12. + _width(_amount, quantity) # 首行名称和数量。
		var bottom := _width(_rank, rank) + 8. + _width(_status, _status.text) # 品质和入库状态。
		if _page.visible:
			bottom += 12. + _width(_page, number)
		width = maxf(width, TEXT_LEFT + maxf(top, bottom) + TAIL)
		_timeline.tween_callback(_show_entry.bind(make_packet, entry, title, quantity, rank, number))
		_timeline.tween_property(self, "modulate:a", 1., .17).set_trans(Tween.TRANS_SINE)
		_timeline.tween_interval(3.6 if rows.size() == 1 else 2.35)
		_timeline.tween_property(self, "modulate:a", 0., .16)
	_timeline.tween_callback(queue_free)
	size = Vector2(minf(280., width), 56.)
	get_viewport().size_changed.connect(_layout)
	_layout()
	set_process(is_instance_valid(trophy))
	if is_instance_valid(trophy):
		trophy.pressed.connect(_dismiss, CONNECT_ONE_SHOT)


## 点击奖杯后从当前透明度退场，避免白屏时抢先显示下一份奖励。
func _dismiss() -> void:
	_timeline.kill()
	set_process(false)
	var fade := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true) # 快速点击时也从当前位置淡出。
	fade.tween_property(self, "modulate:a", 0., .16)
	fade.tween_callback(queue_free)


## 为 [param label] 配置字号 [param pixels] 和字色 [param ink]。文本只在指定单行范围内显示。
func _label(label: Label, pixels: int, ink: Color) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_color_override("font_shadow_color", Color("#0b1613c0"))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(label)


## 返回 [param label] 以当前字号显示 [param text] 的自然宽度，向上取整以免裁掉末字。
func _width(label: Label, text: String) -> float:
	return ceilf(label.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x)


## 用 [param make_packet] 显示 [param entry] 的真实种荚，填入名称 [param title] 和数量 [param quantity]。
## [param rank] 为本地化品质名，[param number] 在单项入库时为空。
func _show_entry(make_packet: Callable, entry: Dictionary, title: String, quantity: String, rank: String, number: String) -> void:
	if is_instance_valid(_packet):
		_packet.queue_free()
	_packet = make_packet.call(entry.plant, entry.quality)
	_packet.position = Vector2(25., 56.)
	_packet.scale = Vector2.ONE * .78
	add_child(_packet)
	_rank.add_theme_color_override("font_color", HomePlantingRules.QUALITY_COLORS[entry.quality - 1])
	var right := size.x - TAIL # 文字区右边界。
	var count_width := _width(_amount, quantity) + 1. # 数量始终完整，超长名称优先收略。
	var rank_width := _width(_rank, rank) + 1. # 保留品质名称及分隔符。
	var page_width := _width(_page, number) + 1. if _page.visible else 0. # 单项时让出序号空间。
	_line(_plant, title, TEXT_LEFT, 7., right - count_width - 6.)
	_line(_amount, quantity, right - count_width, 7., right)
	_line(_rank, rank, TEXT_LEFT, 27., TEXT_LEFT + rank_width)
	_line(_status, _status.text, TEXT_LEFT + rank_width + 6., 27., right - page_width)
	_line(_page, number, right - page_width, 27., right)


## [param label] 在 [param left] 到 [param right] 之间的 [param top] 高度单行显示 [param text]。
func _line(label: Label, text: String, left: float, top: float, right: float) -> void:
	label.text = text
	label.position = Vector2(left, top)
	label.size = Vector2(maxf(right - left, 0.), 22.)


## 续战时贴近确认窗下沿，领奖时避开卡槽和奖杯，视口外沿留出一圈间距。
func _layout() -> void:
	var room := get_canvas_transform().affine_inverse() * get_viewport_rect().grow(-14.) # 统一为回执所在画布的坐标。
	scale = Vector2.ONE * minf(1., room.size.x / size.x)
	if is_instance_valid(_trophy):
		position = Vector2(room.end.x - size.x * scale.x, room.position.y + minf(82., room.size.y * .15)).round()
		_avoid_trophy()
	else:
		position = Vector2(room.get_center().x - size.x * scale.x * .5, room.end.y - size.y * scale.y - 24.).round()


## [param _delta] 不参与计时。奖杯抛出和镜头移动期间，仅发生相交时才改变停靠位置。
func _process(_delta: float) -> void:
	if not is_instance_valid(_trophy) or _trophy.disabled:
		set_process(false)
		return
	_avoid_trophy()


## 先把独立画布的按钮投影到本层，再从空闲角落中选一个。不会在奖杯移开后跳回原位。
func _avoid_trophy() -> void:
	var inverse := get_canvas_transform().affine_inverse() # 战斗画布和界面画布的相机变换不同。
	var occupied := (inverse * _trophy.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _trophy.size)).grow(CLEARANCE) # 含点击容差的完整范围。
	var extent := size * scale # 当前可见缎带的逻辑像素范围。
	if not occupied.intersects(Rect2(position, extent)):
		return
	var room := inverse * get_viewport_rect().grow(-14.) # 避免接触窗口边缘。
	for y: float in [position.y, room.end.y - extent.y - 36., room.position.y]: # 优先横向让位，其次换到战场下沿。
		for x: float in [room.position.x, room.end.x - extent.x]: # 只选完整露出的角落。
			var candidate := Rect2(Vector2(x, y).round(), extent) # 避让时瞬移，不能横穿奖杯。
			if room.encloses(candidate) and not occupied.intersects(candidate):
				position = candidate.position
				return


## 原画四周有透明留白，只取织带区域。使用比例坐标适配各平台的贴图导入尺寸。
func _draw() -> void:
	var pixels := RIBBON.get_size() # 当前设备的实际导入分辨率。
	var source := Rect2(pixels * Vector2(.024, .265), pixels * Vector2(.952, .47)) # 保留包边与右侧鱼尾。
	draw_texture_rect_region(RIBBON, Rect2(21., 1., size.x - 21., size.y - 2.), source)
