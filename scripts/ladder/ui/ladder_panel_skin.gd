## 天梯面板与战斗反馈沿用航海图的海青、暖金和暖白。
extends RefCounted

## 航海图提供颜色和原生控件皮肤。
const AtlasStyle = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 雾幕只修改当前天梯场景的统一遮幕。
const SeaFog = preload("res://shaders/ladder_sea_fog.gdshader")
## 遮幕原有时间保留在本场景，显示设置切换时完整恢复。
const CURTAIN_TIMING := &"ladder_curtain_timing"

## 面板逻辑尺寸，外层容器负责等比缩放。
const DESIGN := Vector2(1066, 600)
## 遮罩、凹槽和深色字沿用海图底衬。
const INK := AtlasStyle.SHELL
## 主板与地图情报栏使用同一底色。
const SURFACE := AtlasStyle.PANEL
## 标题和主要读数的暖白。
const CREAM := AtlasStyle.PAPER
## 次要正文和未开放说明的灰绿。
const MUTE := AtlasStyle.MUTED
## 当前层、成绩和积分沿用航线的暖金色。
const GOLD := AtlasStyle.BRASS
## 控件交互边缘使用比地图分隔线更亮的青灰。
const STEEL := Color("536c68")
## 已通关及尚可挑战的次数沿用航海图的薄荷色。
const MINT := AtlasStyle.MINT
## 低剩余时间、首领和失败反馈的暖色。
const ALERT := Color("f0ad89")

## 用海雾表现 [param transition] 的原有遮幕；[param disabled] 直接沿用项目的渐隐样式。
static func style_curtain(transition: Node, disabled: bool) -> void:
	if transition == null:
		return
	var curtain: ColorRect = transition.get_node_or_null("Curtain") # 往返沿用正式渲染屏障、资源加载和输入锁。
	if curtain == null:
		return
	if disabled:
		curtain.material = null
		if transition.has_meta(CURTAIN_TIMING):
			var original: Vector2 = transition.get_meta(CURTAIN_TIMING) # 仅恢复本实例原来的覆盖与揭幕时长。
			transition.cover_seconds = original.x
			transition.reveal_seconds = original.y
			transition.remove_meta(CURTAIN_TIMING)
		return
	if not transition.has_meta(CURTAIN_TIMING):
		transition.set_meta(CURTAIN_TIMING, Vector2(transition.cover_seconds, transition.reveal_seconds))
	var mist := ShaderMaterial.new() # 限于本场景，无屏幕拷贝和额外遮幕节点。
	mist.shader = SeaFog
	curtain.material = mist
	transition.cover_seconds = maxf(0.28, transition.cover_seconds)
	transition.reveal_seconds = maxf(0.49, transition.reveal_seconds)

## 将 [param seconds] 转成统一的分秒读数，秒位左补零。
static func minutes(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]

## 返回基于 [param base] 的正体字形，[param weight] 指定额外笔画粗细。
static func display_font(base: Font, weight: float = 0.65) -> FontVariation:
	var result := FontVariation.new() # 独立字形变体，避免改写字体源。
	result.base_font = base
	result.variation_embolden = weight
	return result

## 返回底色 [param fill]、描边 [param edge] 和圆角 [param radius] 对应的独立样式。
static func flat(fill: Color, edge: Color, radius: int = 7) -> StyleBoxFlat:
	var style := AtlasStyle.frame(fill, edge, radius) # 按天梯密度校准原图区内距。
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	return style

## 把 [param child] 放到 [param parent] 的 [param bounds]，保留原生命中和焦点。
static func place(parent: Node, child: Control, bounds: Rect2) -> void:
	parent.add_child(child)
	child.position = bounds.position
	child.size = bounds.size

## 在 [param parent] 的 [param bounds] 放置 [param text]；[param pixels]、[param color]、[param face] 控制字形。
static func label(parent: Node, bounds: Rect2, text: String, pixels: int, color: Color,
		face: Font = null) -> Label:
	var result := Label.new() # 展示层不拦按钮、滚轮或手势。
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result.text = text
	result.add_theme_font_size_override(&"font_size", pixels)
	result.add_theme_color_override(&"font_color", color)
	if face != null:
		result.add_theme_font_override(&"font", face)
	place(parent, result, bounds)
	return result

## 为 [param button] 移除矩形皮肤，由控件自己绘制轮廓并保留原生键盘和触屏事件。
static func custom_button(button: Button) -> void:
	var empty := StyleBoxEmpty.new() # 各态共享，全部按绘制几何呈现。
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"hover_pressed", &"focus"]: # 没有矩形覆盖层。
		button.add_theme_stylebox_override(state, empty)
	for signal_to_redraw: Signal in [button.mouse_entered, button.mouse_exited, button.focus_entered,
			button.focus_exited, button.button_down, button.button_up]: # 指针和焦点事件均更新纹饰。
		signal_to_redraw.connect(button.queue_redraw)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

## 在 [param parent] 的 [param bounds] 放置 [param key] 图标键，[param title] 用于提示和读屏。
static func icon_button(parent: Control, bounds: Rect2, key: StringName, title: String) -> Button:
	var button := AtlasStyle.button(parent, bounds, "") # 原生焦点、触屏和手柄确认共用热区。
	button.accessibility_name = title
	button.tooltip_text = title
	button.draw.connect(func() -> void:
		icon(button, key, (button.size - Vector2(21, 21)) * 0.5, 21,
			Color(MUTE, 0.46) if button.disabled else CREAM))
	return button

## 在 [param at] 画 [param key] 图形，以 [param edge] 缩放 24 像素基准，[param ink] 为前景色。
## [code]gem[/code] 表示天梯积分，缺图货品使用单独的 [code]crystal[/code]。
static func icon(canvas: CanvasItem, key: StringName, at: Vector2, edge: float, ink: Color) -> void:
	canvas.draw_set_transform(at, 0, Vector2.ONE * edge / 24.0)
	match key:
		&"up", &"down":
			var direction := -1.0 if key == &"up" else 1.0 # 箭头方向与楼层升降一致。
			canvas.draw_polyline(PackedVector2Array([Vector2(5, 12 - 4 * direction),
				Vector2(12, 12 + 3 * direction), Vector2(19, 12 - 4 * direction)]), ink, 2.0, true)
		&"back", &"forward":
			var direction := 1.0 if key == &"forward" else -1.0 # 返回和深入使用同形箭头。
			var tip := Vector2(12 + 7 * direction, 12) # 箭尖朝向当前导航目的地。
			canvas.draw_polyline(PackedVector2Array([Vector2(12, 5), tip, Vector2(12, 19)]), ink, 2.0, true)
			canvas.draw_line(Vector2(12 - 8 * direction, 12), tip, ink, 2.0, true)
		&"frontier":
			canvas.draw_arc(Vector2(12, 12), 8.0, 0, TAU, 28, ink, 1.5, true)
			canvas.draw_circle(Vector2(12, 12), 2.8, ink, true, -1, true)
			canvas.draw_line(Vector2(12, 1), Vector2(12, 5), ink, 1.5, true)
			canvas.draw_line(Vector2(12, 19), Vector2(12, 23), ink, 1.5, true)
		&"info":
			canvas.draw_arc(Vector2(12, 12), 10, 0, TAU, 36, ink, 1.4, true)
			canvas.draw_arc(Vector2(12, 9.3), 3.2, PI, TAU + 0.84, 24, ink, 1.8, true)
			canvas.draw_line(Vector2(14.1, 11.7), Vector2(12, 13.2), ink, 1.8, true)
			canvas.draw_line(Vector2(12, 13.2), Vector2(12, 14.3), ink, 1.8, true)
			canvas.draw_circle(Vector2(12, 17.3), 1, ink, true, -1, true)
		&"clock":
			canvas.draw_arc(Vector2(12, 12), 9, 0, TAU, 32, ink, 1.7, true)
			canvas.draw_polyline(PackedVector2Array([Vector2(12, 6), Vector2(12, 12), Vector2(16, 14)]),
				ink, 1.7, true)
		&"sun":
			canvas.draw_circle(Vector2(12, 12), 4.9, ink, true, -1, true)
			for index: int in 8: # 光芒取实战阳光标识的放射轮廓。
				var ray := Vector2.UP.rotated(index * TAU / 8.0) # 每条光芒从中心等距向外。
				canvas.draw_line(Vector2(12, 12) + ray * 7.5, Vector2(12, 12) + ray * 10.8, ink, 1.7, true)
		&"gem":
			_draw_points_seal(canvas, ink)
		&"crystal":
			var points := PackedVector2Array([Vector2(12, 1), Vector2(22, 9), Vector2(19, 18),
				Vector2(12, 23), Vector2(5, 18), Vector2(2, 9)]) # 晶石轮廓和折面。
			canvas.draw_colored_polygon(points, ink.darkened(0.25))
			points.append(points[0])
			canvas.draw_polyline(points, ink, 1.3, true)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(12, 2), Vector2(17, 10), Vector2(12, 20),
				Vector2(8, 10)]), ink.lightened(0.34))
		&"flag":
			canvas.draw_line(Vector2(5, 2), Vector2(5, 22), ink, 1.8, true)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(5, 4), Vector2(11, 3),
				Vector2(21, 6), Vector2(17, 10), Vector2(20, 14), Vector2(11, 11), Vector2(5, 12)]), ink)
		&"lock":
			canvas.draw_arc(Vector2(12, 8), 4.4, PI, TAU, 16, ink, 1.8, true)
			canvas.draw_line(Vector2(7.6, 8), Vector2(7.6, 11), ink, 1.8, true)
			canvas.draw_line(Vector2(16.4, 8), Vector2(16.4, 11), ink, 1.8, true)
			canvas.draw_rect(Rect2(5, 11, 14, 10), ink, false, 1.7)
			canvas.draw_circle(Vector2(12, 16), 1.2, ink, true, -1, true)
		&"cleared":
			canvas.draw_polyline(PackedVector2Array([Vector2(4.5, 12), Vector2(9.5, 17), Vector2(20, 7)]), ink, 2.2, true)
		&"boss":
			canvas.draw_circle(Vector2(12, 10.5), 9.1, ink, true, -1, true)
			canvas.draw_rect(Rect2(7.5, 15, 9, 6.5), ink)
			canvas.draw_circle(Vector2(8.2, 11.5), 2.55, INK, true, -1, true)
			canvas.draw_circle(Vector2(15.8, 11.5), 2.55, INK, true, -1, true)
			canvas.draw_line(Vector2(12, 17), Vector2(12, 21.5), INK, 1.4, true)
		&"tower":
			canvas.draw_polyline(PackedVector2Array([Vector2(5, 21), Vector2(19, 21), Vector2(16.5, 17),
				Vector2(15, 6), Vector2(9, 6), Vector2(7.5, 17), Vector2(5, 21)]), ink, 1.55, true)
			canvas.draw_arc(Vector2(12, 6), 3, PI, TAU, 16, ink, 1.45, true)
			canvas.draw_line(Vector2(12, 1), Vector2(12, 3), ink, 1.3, true)
			canvas.draw_polyline(PackedVector2Array([Vector2(8, 17.4), Vector2(16, 14.5),
				Vector2(8.5, 12), Vector2(15.5, 9.5)]), ink, 1.35, true)
		&"cup":
			canvas.draw_arc(Vector2(12, 7), 9.5, 0, PI, 24, ink, 1.7, true)
			canvas.draw_polyline(PackedVector2Array([Vector2(2.5, 7), Vector2(2.5, 4), Vector2(21.5, 4),
				Vector2(21.5, 7)]), ink, 1.7, true)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(6, 2), Vector2(18, 2), Vector2(17, 13),
				Vector2(12, 17), Vector2(7, 13)]), ink)
			canvas.draw_line(Vector2(12, 15), Vector2(12, 21), ink, 2.6, true)
			canvas.draw_line(Vector2(7, 22), Vector2(17, 22), ink, 1.8, true)
	canvas.draw_set_transform(Vector2.ZERO)

## 在 24 像素网格内用 [param ink] 绘制塔徽。保留调用者的透明度供战果与引导演出使用。
static func _draw_points_seal(canvas: CanvasItem, ink: Color) -> void:
	var bronze := Color(ink, 1.0) # 将色相和透明度分开，切面的亮暗不影响淡入。
	var rim := PackedVector2Array([Vector2(12, 0.75), Vector2(20, 5), Vector2(22.65, 12),
		Vector2(20, 19), Vector2(12, 23.25), Vector2(4, 19), Vector2(1.35, 12), Vector2(4, 5)]) # 铸造铜坯的八个切面。
	canvas.draw_polygon(rim, PackedColorArray([Color(bronze.lightened(0.65), ink.a), Color(bronze.lightened(0.20), ink.a),
		Color(bronze.darkened(0.31), ink.a), Color(bronze.darkened(0.48), ink.a),
		Color(bronze.darkened(0.21), ink.a), Color(bronze.darkened(0.36), ink.a),
		ink, Color(bronze.lightened(0.52), ink.a)]))
	var face := PackedVector2Array([Vector2(12, 3.2), Vector2(18.2, 6.6), Vector2(20.25, 12),
		Vector2(18.2, 17.4), Vector2(12, 20.8), Vector2(5.8, 17.4), Vector2(3.75, 12), Vector2(5.8, 6.6)]) # 深青釉面落在金属边之内。
	var teal := Color(Color("315451"), ink.a) # 上方釉面接亮，底部渐入深青。
	var dark := Color(Color("12272b"), ink.a) # 塔脚和金边保持足够对比。
	canvas.draw_polygon(face, PackedColorArray([teal, teal, Color(Color("22403f"), ink.a), dark, dark, dark, dark, teal]))
	rim.append(rim[0])
	canvas.draw_polyline(rim, Color(bronze.lightened(0.18), 0.82 * ink.a), 0.58, true)
	canvas.draw_polyline(PackedVector2Array([Vector2(2.2, 11.4), Vector2(4.5, 5.45), Vector2(12, 1.1), Vector2(17.7, 4.15)]),
		Color(bronze.lightened(0.83), 0.90 * ink.a), 0.75, true)
	var tower := PackedVector2Array([Vector2(7.5, 16.8), Vector2(9.0, 11), Vector2(8.5, 7.8),
		Vector2(10.25, 7.8), Vector2(10.25, 9.0), Vector2(11.2, 9.0), Vector2(11.2, 7.8), Vector2(12.8, 7.8),
		Vector2(12.8, 9.0), Vector2(13.75, 9.0), Vector2(13.75, 7.8), Vector2(15.5, 7.8),
		Vector2(15.0, 11), Vector2(16.5, 16.8)]) # 塔顶城垛在小尺寸下也保留轮廓。
	canvas.draw_colored_polygon(tower, Color(bronze.lightened(0.22), ink.a))
	canvas.draw_line(Vector2(7.05, 17.65), Vector2(16.95, 17.65), ink, 0.72, true)
	canvas.draw_line(Vector2(12, 13.5), Vector2(12, 16.8), dark, 1.35, true)
	canvas.draw_circle(Vector2(12, 5.4), 0.58, Color(bronze.lightened(0.60), ink.a), true, -1, true)

## [param canvas] 的左右栏由原生锚点分开，短边留白可给大界面使用。插画与触控区始终分别排版。
static func fit_mobile(canvas: Control) -> void:
	if not is_instance_valid(canvas):
		return
	var safe: Rect2 = Global.mobile.safe_rect(5) # 标题上方与翻页下方均已有留白。
	var zoom := minf(safe.size.x / 1040.0, safe.size.y / 568.0) # 只使用原画布内没有控件的边缘。
	zoom = minf(zoom, clampf(Global.mobile.ui_scale, 0.97, 1.07))
	canvas.size = Vector2(clampf(safe.size.x / zoom, DESIGN.x, 1260.0), DESIGN.y)
	canvas.scale = Vector2.ONE * zoom
	canvas.position = (safe.get_center() - canvas.size * zoom * 0.5).round()
