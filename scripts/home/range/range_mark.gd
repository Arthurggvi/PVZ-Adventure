## 家园入口和战场共用的木质花靶。全部图形由本地几何绘制，命中只影响画面。
extends Node2D

## 随靶插入场地的木架，入口和面板徽记不画底座。
var on_stand := false
## 最后一次命中的回弹，连续命中均从同一角度回正。
var _bounce: Tween

## [param parent] 持有标记。[param center] 是靶心坐标，[param radius] 是外缘半径，[param standing] 指示是否显示脚架。
static func place(parent: Node, center: Vector2, radius: float, standing := false) -> Node2D:
	var mark := new() # 位置相对于按钮、面板或受击实体。
	mark.position = center
	mark.scale = Vector2.ONE * (radius / 32.0)
	mark.on_stand = standing
	parent.add_child(mark)
	return mark

## 木架下端靠近实体脚点，环纹使用靶心的局部坐标。
func _draw() -> void:
	var edge := Color("#33291e") # 木料外轮廓。
	var gold := Color("#edb964") # 镶边、固定铆钉和木架的亮面。
	if on_stand:
		draw_set_transform(Vector2(0, 43), 0, Vector2(1, .23))
		draw_circle(Vector2.ZERO, 32, Color(0.025, .085, .1, .4))
		draw_set_transform(Vector2.ZERO)
		for side: int in [-1, 1]: # 两根略呈八字的木脚。
			var foot := Vector2(19 * side, 42) # 下端略过草地阴影。
			draw_line(Vector2.ZERO, foot, edge, 10, true)
			draw_line(Vector2.ZERO, foot, Color("#a76239"), 6, true)
			draw_line(Vector2(2, 0), foot + Vector2(2, 0), gold, 1.7, true)
	draw_circle(Vector2(0, 2), 32, edge, true, -1, true)
	draw_circle(Vector2.ZERO, 32, Color("#72482c"), true, -1, true)
	draw_circle(Vector2(0, -1), 30.5, gold, true, -1, true)
	draw_circle(Vector2.ZERO, 27, Color("#87382d"), true, -1, true)
	for ring: int in range(4): # 红白相间的烤漆层。
		var tint := Color("#fff1c9") if ring % 2 == 0 else Color("#d95543") # 深色底上仍易分辨。
		draw_circle(Vector2.ZERO, 25 - 6 * ring, tint, true, -1, true)
	draw_arc(Vector2(0, -1), 29, 3.55, 5.08, 16, Color("#fff2ac"), 2.4, true)
	draw_circle(Vector2(-2, -2), 1.8, Color("#ffc184"), true, -1, true)
	if on_stand:
		for side: int in [-1, 1]: # 铆钉避开红白环。
			draw_circle(Vector2(28.5 * side, 0), 1.6, edge, true, -1, true)

## 压缩后的小幅回弹与本场暂停、倍速同步。
func impact() -> void:
	if is_instance_valid(_bounce):
		_bounce.kill()
	rotation = .13
	self_modulate = Color(1.48, 1.36, 1.12)
	_bounce = create_tween().set_parallel()
	_bounce.tween_property(self, "rotation", 0.0, .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bounce.tween_property(self, "self_modulate", Color.WHITE, .16)
