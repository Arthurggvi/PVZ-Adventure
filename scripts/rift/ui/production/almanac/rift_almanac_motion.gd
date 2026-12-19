## 图鉴的短动效。只驱动画面，页面宿主负责输入和节点生命周期。
extends RefCounted

## [param host] 全页，用透明度和大厅共用木桌。[param surface] 内容层，[param card_grid] 首屏卡面。
## [param entering] 是否展开。收起从实际画面继续，支持入场途中返回。
static func page(host: Control, surface: Control, card_grid: Control, entering: bool) -> Tween:
	var motion: Tween = _parallel(host) # 木桌先交接，界面文字错开显隐。
	if entering:
		host.modulate.a = 0.0
		surface.modulate.a = 0.0
		surface.position.y = 12.0
		card_grid.modulate.a = 0.0
		motion.tween_property(host, "modulate:a", 1.0, .20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		motion.tween_property(surface, "modulate:a", 1.0, .19).set_delay(.10).set_trans(Tween.TRANS_SINE)
		motion.tween_property(surface, "position:y", 0.0, .23).set_delay(.06)
		motion.tween_property(card_grid, "modulate:a", 1.0, .17).set_delay(.12)
	else:
		motion.tween_property(surface, "modulate:a", 0.0, .14).set_trans(Tween.TRANS_SINE)
		motion.tween_property(surface, "position:y", 9.0, .20)
		motion.tween_property(host, "modulate:a", 0.0, .17).set_delay(.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return motion

## [param host] 当前图鉴，[param incoming] 新页，[param outgoing] 离场页。
## [param origin] 网格静止坐标，[param travel] 本次短移位，单位为设计像素。
static func grid(host: Control, incoming: Control, outgoing: Control, origin: Vector2, travel: Vector2) -> Tween:
	incoming.position = origin + travel
	incoming.modulate.a = 0.0
	var motion: Tween = _parallel(host) # 两页有短重叠，桌面不会露出空档。
	motion.tween_property(incoming, "position", origin, .22)
	motion.tween_property(incoming, "modulate:a", 1.0, .17).set_delay(.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(outgoing, "position", origin - travel * .55, .22)
	motion.tween_property(outgoing, "modulate:a", 0.0, .17).set_trans(Tween.TRANS_SINE)
	return motion

## [param host] 当前图鉴，[param marker] 分类高亮，[param target_x] 目标分类的设计坐标。
static func tab(host: Control, marker: Control, target_x: float) -> Tween:
	var motion: Tween = _parallel(host) # 连续选中时从高亮当前的位置继续。
	motion.tween_property(marker, "position:x", target_x, .22)
	return motion

## [param host] 当前图鉴，[param veil] 调暗层，[param paper] 以页面中心作轴的纸页层。
## [param source_offset] 所选卡方向的短位移，[param opening] 是否展开。
static func detail(host: Control, veil: Control, paper: Control, source_offset: Vector2, opening: bool) -> Tween:
	var small: Vector2 = Vector2.ONE * .955 # 纸页仍保持接近正常阅读尺寸。
	var tilt: float = clampf(source_offset.x / 1200.0, -.026, .026) # 轻微侧倾呼应纸卡。
	if opening:
		veil.modulate.a = 0.0
		paper.modulate.a = 0.0
		paper.position = source_offset
		paper.scale = small
		paper.rotation = tilt
	var duration: float = .27 if opening else .19 # 真实秒数。
	var motion: Tween = _parallel(host) # 动效被打断时延续当前透明度和姿势。
	motion.set_ease(Tween.EASE_OUT if opening else Tween.EASE_IN)
	motion.tween_property(veil, "modulate:a", 1.0 if opening else 0.0, .18 if opening else .15).set_delay(0.0 if opening else .04).set_trans(Tween.TRANS_SINE)
	motion.tween_property(paper, "modulate:a", 1.0 if opening else 0.0, .17 if opening else .14).set_delay(.035 if opening else 0.0).set_trans(Tween.TRANS_SINE)
	motion.tween_property(paper, "position", Vector2.ZERO if opening else source_offset, duration)
	motion.tween_property(paper, "scale", Vector2.ONE if opening else small, duration)
	motion.tween_property(paper, "rotation", 0.0 if opening else tilt, duration)
	return motion

## [param host] 动效归属的节点。脱树或销毁时不继续处理交接。
static func _parallel(host: Control) -> Tween:
	return host.create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
