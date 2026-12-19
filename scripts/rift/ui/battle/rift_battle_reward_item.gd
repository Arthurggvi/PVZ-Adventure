## 回执的单个物件热区。阳光与经验压成金属记号，实物牌和书使用原 3D 展陈。
extends RiftBattleToken
class_name RiftBattleRewardItem

## 实际可检视的装备、货币或计数。
var _facts: Dictionary
## 价值以金属压印和数字出现。
var _metric: bool = false
## 已在场景上方画出了实体，热区无需重复插画。
var _physical: bool = false
## 暖铜或变动的负号配色。
var _accent: Color

## [param facts] 已存物件和金额，[param metric] 是否使用入账珠位，[param physical] 是否已有实物。
func setup(facts: Dictionary, metric: bool = false, physical: bool = false) -> void:
	_facts = facts
	_metric = metric
	_physical = physical
	_accent = Color("e9ba8d") if bool(facts.get("negative",false)) else Color("dfc793")
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var body: String = str(facts.get("body","")) if (facts.get("detail",{}) as Dictionary).is_empty() else "" # 复用实际卡读签，无需双份描述。
	configure({"uid":str(facts.uid),"kind":"receipt","title":str(facts.title),"body":body,
		"detail":facts.get("detail",{}),"draggable":false},0)
	accessibility_name = str(facts.title)+" "+str(facts.get("caption",""))
	pressed.connect(_timeout)
	if metric and str(facts.glyph) in ["economy","capacity"]:
		var glyph := RiftAssemblyGlyph.icon(self,str(facts.glyph),42) # 沿用 HUD 对阳光与容量的同一图案。
		glyph.tint = _accent
		glyph.size = Vector2(42,42)
		glyph.position = Vector2(19,22)

## 只画实物接触线或有厚度的压印；沿原按钮焦点边缘照亮。
func _draw() -> void:
	if _facts.is_empty():
		return
	var hot: bool = is_hovered() or has_focus() # 悬停只抬亮物件本身。
	var ink: Color = _accent.lightened(0.17) if hot else _accent # 不改变真实金额。
	if _metric:
		_medallion(Vector2(40,43), 31, ink)
		match str(_facts.glyph):
			"stars":
				_star(Vector2(40,42), 18, ink)
			"coin":
				draw_arc(Vector2(40,42),15,0,TAU,40,ink,2.7,true)
				draw_line(Vector2(40,31),Vector2(40,53),ink,2.2,true)
		_value(str(_facts.caption),Vector2(88,12),maxf(20.0,size.x-90.0),35,ink,false)
		return
	if not _physical:
		_medallion(Vector2(size.x*0.5,size.y*0.48), minf(82.0,size.x*0.36),ink)
		RiftBattleSkin.picture(self,Rect2(Vector2(size.x*0.5-50,size.y*0.48-50),Vector2(100,100)),_facts.get("icon") as Texture2D)
	if hot:
		draw_line(Vector2(16,size.y-2),Vector2(size.x-16,size.y-2),Color(ink,0.68),2.0,true)
	if not str(_facts.get("caption","")).is_empty():
		_value(str(_facts.caption),Vector2(5,size.y-31),size.x-10,22,ink,true)

## [param center] 徽记在托座上的局部中心，[param radius] 盘沿半径，[param ink] 铜面高光。
func _medallion(center: Vector2, radius: float, ink: Color) -> void:
	draw_circle(center+Vector2(2,8),radius+5,Color("10100986"),true,-1,true)
	draw_circle(center+Vector2(0,3),radius,Color("59462c"),true,-1,true)
	draw_circle(center,radius,Color("262c1e"),true,-1,true)
	draw_arc(center,radius-1,0,TAU,52,Color(ink,0.63),2.3,true)
	draw_arc(center-Vector2(0,1),radius-5,deg_to_rad(210),deg_to_rad(333),24,Color(ink,0.35),1.2,true)

## [param center] 经验印记中心，[param radius] 外点宽度，[param ink] 受光颜色。
func _star(center: Vector2, radius: float, ink: Color) -> void:
	var points := PackedVector2Array() # 刻花八角纹，跟牌面成长星同语义。
	for index: int in 8:
		points.append(center+Vector2.UP.rotated(index*PI*0.25)*radius*(1.0 if index%2==0 else 0.32))
	draw_colored_polygon(points,ink)

## [param value] 实际读数，[param at] 行起点，[param width] 最大宽度，[param pixels] 目标字号。
## [param ink] 文字墨色，[param centered] 是否居中于这件实物。
func _value(value: String, at: Vector2, width: float, pixels: int, ink: Color, centered: bool) -> void:
	var face: Font = get_theme_default_font() # 与路线工具的数字一致。
	var widest: float = face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x # 独立量出长余额。
	var px: int = maxi(14,floori(pixels*minf(1.0,width/maxf(1.0,widest)))) # 高层的大数仍完整。
	draw_string(face,at+Vector2(0,face.get_ascent(px)),value,HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT,
		width,px,ink)
