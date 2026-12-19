## 图鉴网格的一张索引卡。锁定牌仅绘制轮廓和锁，不能获得焦点。
extends Button

## 1440×810 设计画幅中的卡片尺寸。
const EXTENT: Vector2 = Vector2(158, 140)
## 解锁肖像的静止高度，单位为设计像素。
const PORTRAIT_TOP: float = 8.0

## 只移动肖像；文字、边框和点击区域保持稳定。
var _portrait: TextureRect
## 连续悬停或按压从肖像当前高度继续。
var _hover_motion: Tween

## [param entry] 目录预览；只持有本页所需的小图。
func setup(entry: Dictionary) -> void:
	var unlocked: bool = bool(entry.unlocked) # 锁定项没有正文入口。
	custom_minimum_size = EXTENT
	disabled = not unlocked
	focus_mode = Control.FOCUS_ALL if unlocked else Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
	accessibility_name = "" if unlocked else Global.localization.revision_text("ui.rift.ui.production.almanac.rift_almanac_tile.setup", "未解锁")
	add_theme_stylebox_override("normal", RiftAssemblyTheme.flat(Color("#292d22f0"), Color("#ac9b686d"), 6))
	add_theme_stylebox_override("hover", RiftAssemblyTheme.flat(Color("#414334f7"), Color("#d6bd8ab5"), 6))
	add_theme_stylebox_override("pressed", RiftAssemblyTheme.flat(Color("#20251af8"), Color("#cfaf79c2"), 6))
	add_theme_stylebox_override("disabled", RiftAssemblyTheme.flat(Color("#181d15e8"), Color("#a69a6a41"), 6))
	var focus := RiftAssemblyTheme.flat(Color.TRANSPARENT, Color("e0c28b"), 7) # 键盘焦点外移两像素。
	focus.draw_center = false
	focus.set_expand_margin_all(2)
	add_theme_stylebox_override("focus", focus)
	_portrait = RiftUiArt.picture(self, str(entry.art), Vector2(102, 94))
	_portrait.texture = _portrait.texture if _portrait.texture != null else RiftUiArt.texture("card_back")
	_portrait.modulate = Color.WHITE if unlocked else Color(.13, .14, .11, .88)
	_portrait.position = Vector2(28, PORTRAIT_TOP if unlocked else 23.0)
	_portrait.size = _portrait.custom_minimum_size
	if unlocked:
		var caption: Label = RiftUiStyle.label(self, "", 22, Color("f1e6cd")) # 一行正名，效果留给点击后的纸页。
		if Global.mobile.enabled:
			caption.add_theme_font_size_override("font_size",Global.mobile.font_size(22,24,27))
		caption.position = Vector2(7, 99 if Global.mobile.enabled else 106)
		caption.size = Vector2(144, 28)
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.text = str(entry.name)
		mouse_entered.connect(_nudge.bind(-4.0, .13))
		mouse_exited.connect(_nudge.bind(0.0, .15))
		button_down.connect(_nudge.bind(1.5, .07))
		button_up.connect(_release_portrait)
	else:
		var lock := Control.new() # 居中的小锁盖在肖像轮廓上。
		lock.position = EXTENT * .5
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lock)
		lock.draw.connect(_draw_lock.bind(lock))

## 松手后按实际鼠标位置还原肖像，用于鼠标、触摸及键盘共用的按钮。
func _release_portrait() -> void:
	_nudge(-4.0 if is_hovered() else 0.0, .13)

## [param distance] 相对静止高度的短位移，[param seconds] 真实时间。
func _nudge(distance: float, seconds: float) -> void:
	if _hover_motion != null and _hover_motion.is_valid():
		_hover_motion.kill()
	_hover_motion = create_tween().set_ignore_time_scale(true)
	_hover_motion.tween_property(_portrait, "position:y", PORTRAIT_TOP + distance, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## [param lock] 锁的前景层。线条在小窗口中保持独立可辨。
func _draw_lock(lock: Control) -> void:
	var ink: Color = Color("b0a486") # 与图鉴纸边同色的金属轮廓。
	lock.draw_circle(Vector2.ZERO, 20, Color("#10140edc"), true, -1.0, true)
	lock.draw_arc(Vector2(0, -2), 5.2, PI, TAU, 18, ink, 1.65, true)
	lock.draw_rect(Rect2(-8, -2, 16, 12), ink, false, 1.65, true)
	lock.draw_circle(Vector2(0, 4), 1.25, ink, true, -1.0, true)
