## 狸狸子时装的收藏铭牌。只消费已持有时装的显示数据，选中时播放一次修订演出。
extends Control

## 复用背包的文字对齐与输入穿透。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 名字留在左上，装配状态紧靠名字的实际尾端。
const NAME_BOX := Rect2(30, 4, 290, 42)
## 正文左右对齐到铭牌内缘。
const CONTENT_LEFT: float = 30.0
const CONTENT_RIGHT: float = 724.0
## 玫红用于涂销和错帧，薄荷绿用于修订与收录确认。
const ROSE := Color("f587a8")
const MINT := Color("a1f4d9")
## 铭牌铜色倒角呼应角色窗外框。
const GOLD := Color("dbb982")

## 维持原时装名称，字距独立于正文。
var _title: Label
## 当前已装配时显示的小字。
var _equipped: Label
## 介绍的第一行原文。
var _question: Label
## 待划掉的那句话，宽度由实际字体决定。
var _draft: Label
## 展示修订后的梦想。
var _answer: Label
## 记住固定底板折角，动画只更新亮边与文字。
var _corners: PackedVector2Array
## 由面板持有的一次性揭示动画；切走时取消。
var _reveal: Tween
## 0 到 1 的揭示进度。稳定停留时没有逐帧刷新。
var _progress: float = 1.0

## 延续现有字体，给名字单独排字与阴影，并保持表面无输入。
func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	hide()
	_corners = PackedVector2Array([
		Vector2(0, 12), Vector2(12, 0), Vector2(size.x - 17.0, 0), Vector2(size.x, 17),
		Vector2(size.x, size.y - 11.0), size - Vector2(11, 0), Vector2(11, size.y), Vector2(0, size.y - 11.0)
	])
	_title = _letter("", NAME_BOX, 35, Color("f7f5d9"))
	var spaced := FontVariation.new() # 放宽名字的字距，让故障字影保留在笔画边缘。
	spaced.base_font = _title.get_theme_font("font")
	spaced.spacing_glyph = 3
	_title.add_theme_font_override("font", spaced)
	_equipped = _letter("已装备", Rect2(176, 13, 90, 25), 17, GOLD)
	_letter("隐藏角色 · 已收录", Rect2(565, 11, 161, 28), 19, Color("efddb6"))
	_question = _letter("", Rect2(CONTENT_LEFT, 52, CONTENT_RIGHT - CONTENT_LEFT, 29), 22, Color("c0caca"))
	_draft = _letter("", Rect2(CONTENT_LEFT, 82, CONTENT_RIGHT - CONTENT_LEFT, 32), 21, Color("b6a4af"))
	_draft.draw.connect(_draw_strike)
	_answer = _letter("", Rect2(CONTENT_LEFT, 82, CONTENT_RIGHT - CONTENT_LEFT, 32), 25, Color("ebfbe2"))

## 用 [param item] 的原名和自述更新铭牌，[param equipped] 只控制装配标识。
## 选中时播放一次，原地装卸刷新沿用当前进度。
func present(item: EquipmentDefinition, equipped: bool) -> void:
	var arriving: bool = not visible # 只有从其他格切入才重新播放。
	_title.text = item.display_name
	_equipped.position.x = NAME_BOX.position.x + _text_width(_title) + 16.0
	_equipped.visible = equipped
	var lines: PackedStringArray = item.description.split("\n", true, 1) # 简介的两行来自时装配置。
	var reply: String = lines[1] if lines.size() > 1 else "" # 单行自述也保留可读布局。
	var excerpt: String = item.description_strikethrough # 原话在答句开头才拆成单独排版。
	var has_draft: bool = not excerpt.is_empty() and reply.begins_with(excerpt) # 匹配失败时完整显示原答句。
	_question.text = lines[0]
	_draft.text = excerpt if has_draft else ""
	_draft.size.x = ceilf(_text_width(_draft)) + 4.0
	_answer.text = reply.trim_prefix(excerpt).strip_edges() if has_draft else reply
	_answer.position.x = _draft.position.x + _draft.size.x + 22.0 if has_draft else CONTENT_LEFT
	_answer.size.x = maxf(0.0, CONTENT_RIGHT - _answer.position.x)
	show()
	if arriving:
		_set_progress(0.0)
		_reveal = create_tween().set_ignore_time_scale(true)
		_reveal.tween_method(_set_progress, 0.0, 1.0, 0.86)

## 切换藏品时隐藏铭牌并停止在途动画。
func dismiss() -> void:
	if _reveal != null:
		_reveal.kill()
		_reveal = null
	hide()

## [param progress] 为本次揭示的 0 到 1，先划去草稿，再打出修订内容。
func _set_progress(progress: float) -> void:
	_progress = progress
	var typed: float = clampf((progress - 0.39) / 0.54, 0.0, 1.0) # 稳定时显示全部文字。
	_answer.visible_characters = roundi(_answer.text.length() * typed) if progress < 1.0 else -1
	_draft.queue_redraw()
	queue_redraw()

## 给 [param caption] 布置在 [param bounds]，使用 [param point_size] 字号及 [param ink] 颜色。
func _letter(caption: String, bounds: Rect2, point_size: int, ink: Color) -> Label:
	var label: Label = Art.label(self, caption, bounds.position, bounds.size, point_size, ink) # 与周边角色界面共用对齐。
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	return label

## 返回 [param label] 里现有文字的实际排版宽度，单位为界面设计像素。
func _text_width(label: Label) -> float:
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, label.get_theme_font_size("font_size")).x

## 绘制静止的倒角底板、收录印记与只在揭示时移动的高光。
func _draw() -> void:
	if _corners.is_empty():
		return
	var colors := PackedColorArray([Color("203037"), Color("26343b"), Color("342841"),
		Color("31243c"), Color("251e32"), Color("181a27"), Color("131e25"), Color("172326")]) # 让暖铜边围住冷色屏幕。
	draw_polygon(_corners, colors)
	var border: PackedVector2Array = _corners.duplicate() # 描线闭合，填色保持凸多边形。
	border.append(_corners[0])
	draw_polyline(border, GOLD, 2.0, true)
	draw_line(Vector2(18, 47), Vector2(size.x - 19.0, 47), Color(MINT, 0.32), 1.5, true)
	draw_rect(Rect2(14, 14, 3, 22), Color(MINT, 0.74))
	draw_rect(Rect2(19, 28, 3, 8), Color(ROSE, 0.79))
	draw_rect(Rect2(16, 59, 6, 3), Color(MINT, 0.82))
	for y: int in range(54, 119, 7): # 暗扫描纹压在正文下面。
		draw_rect(Rect2(8, y, size.x - 16.0, 1.0), Color(MINT, 0.052))
	_draw_collection_stamp()
	_draw_title_echo()
	var trace: float = smoothstep(0.38, 0.59, _progress) # 只有修订开始后才露出提示符。
	if not _draft.text.is_empty() and trace > 0.0:
		var point := Vector2(_answer.position.x - 16.0, 98.0) # 向新答案所指的像素箭头。
		draw_polyline(PackedVector2Array([point + Vector2(0, -4), point + Vector2(6, 0),
			point + Vector2(0, 4)]), Color(MINT, trace * 0.90), 2.0, true)

## 收录印沿用对勾图形，选中时有一次很短的刻印亮光。
func _draw_collection_stamp() -> void:
	var seal := Rect2(527, 9, 205, 32) # 覆盖右上标签，给左边的对勾留出方格。
	var glow: float = sin(smoothstep(0.05, 0.65, _progress) * PI) # 一次暗到亮，再稳定回底色。
	draw_rect(seal, Color("21272d").lerp(Color("365149"), glow * 0.72))
	draw_rect(seal, Color(GOLD, 0.58 + glow * 0.39), false, 1.5)
	var corners := PackedVector2Array([Vector2(538, 25), Vector2(547, 16), Vector2(556, 25),
		Vector2(547, 34), Vector2(538, 25)]) # 勾印的菱形轮廓。
	draw_polyline(corners, Color(GOLD, 0.90), 1.5, true)
	draw_polyline(PackedVector2Array([Vector2(543, 25), Vector2(546, 28), Vector2(552, 22)]), MINT, 2.0, true)

## 用同一套名字字形绘制玫红与薄荷余像，定格后保留细描边。
func _draw_title_echo() -> void:
	var font: Font = _title.get_theme_font("font") # 余像和主字共用字距。
	var point_size: int = _title.get_theme_font_size("font_size") # 保持字体的原始笔画宽度。
	var baseline: float = NAME_BOX.get_center().y + font.get_ascent(point_size) - font.get_height(point_size) * 0.5 # 对齐标签中线。
	var glitch: float = 1.0 - smoothstep(0.06, 0.43, _progress) # 大色差只发生在入场。
	var offset: float = 1.3 + (5.0 if floori(_progress * 14.0) % 2 == 0 else 2.0) * glitch # 离散阶梯产生错帧。
	draw_string(font, Vector2(NAME_BOX.position.x - offset, baseline), _title.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, point_size, Color(MINT, 0.24 + glitch * 0.32))
	draw_string(font, Vector2(NAME_BOX.position.x + offset, baseline + 1.0), _title.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, point_size, Color(ROSE, 0.48 + glitch * 0.33))

## 在草稿标签上层画真实删除线，缩小界面后仍可辨认。
func _draw_strike() -> void:
	var written: float = smoothstep(0.15, 0.52, _progress) # 从左至右扫过字面。
	if written <= 0.0 or _draft.text.is_empty():
		return
	var glyph: Rect2 = _draft.get_character_bounds(0) # 用实际字形行框定位笔划。
	if not glyph.has_area():
		return
	var x: float = (_draft.size.x - 4.0) * written # 终点停在草稿末尾，不压住修订内容。
	var y: float = glyph.get_center().y # 横穿正文中线。
	_draft.draw_line(Vector2(0, y + 1.0), Vector2(x, y - 1.0), ROSE, 2.75, true)
