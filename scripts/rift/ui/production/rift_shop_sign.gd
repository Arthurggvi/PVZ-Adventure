## 柜台前沿的小木牌，黄铜图案分别标明补货、回收与订购。
extends Button

## 当前小木牌所代表的营业动作。
var mark: String

## [param key] 营业动作，[param caption] 牌上实价或动作词，[param intent] 操作入口。滚圆牌面与命中区一致。
func setup(key: String,caption: String,intent: Callable) -> void:
	mark=key
	text=caption
	alignment=HORIZONTAL_ALIGNMENT_RIGHT
	custom_minimum_size=Vector2(174 if key=="refresh" else 104,46)
	if Global.mobile.enabled:
		custom_minimum_size = Vector2(227 if key=="refresh" else 140,68)
	add_theme_font_size_override("font_size",Global.mobile.font_size(20,24,28))
	RiftCommercePlate.attach(self)
	for style: String in ["normal","hover","pressed","disabled","focus","hover_pressed"]: # 衬片和按钮各自保持原生边距。
		var inset:=StyleBoxEmpty.new() # 为熟悉的铜色动作图记保留固定宽度。
		inset.content_margin_right=13
		inset.content_margin_left=40
		add_theme_stylebox_override(style,inset)
	add_theme_color_override("font_color",Color("#ffebbc"))
	tooltip_text={"refresh":"刷新未售商品","sell":"出售库存中的卡牌或附魔书","order":"订购已有基座品种"}[key]
	pressed.connect(intent)

## 在原生文字左侧绘制黄铜标识；位于图案内部的刻线无需每帧更新。
func _draw() -> void:
	var ink:=Color("#a69476") if disabled else Color("#e7c88d") # 失效时保留轮廓，降低明暗反差。
	var center:=Vector2(27,size.y*.5) # 标记使用同一圆心，不随金额字符数移动。
	match mark:
		"refresh":
			draw_arc(center,10,-2.75,1.75,15,ink,3,true)
			draw_polyline(PackedVector2Array([center+Vector2(-11,-10),center+Vector2(-10,-4),center+Vector2(-4,-7)]),ink,3,true)
		"sell":
			draw_circle(center+Vector2(0,2),10,ink)
			draw_arc(center+Vector2(0,2),7,0,TAU,18,Color("#725537"),1.6,true)
			draw_line(center+Vector2(0,-2),center+Vector2(0,6),Color("#725537"),2,true)
		"order":
			draw_polyline(PackedVector2Array([center+Vector2(-8,-11),center+Vector2(8,-11),center+Vector2(8,10),center+Vector2(-8,10),center+Vector2(-8,-11)]),ink,2.5,true)
			draw_line(center+Vector2(-4,-4),center+Vector2(4,-4),ink,2,true)
			draw_line(center+Vector2(-4,2),center+Vector2(2,2),ink,2,true)
