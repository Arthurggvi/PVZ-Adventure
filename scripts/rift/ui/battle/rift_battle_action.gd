## 无底角位工具。图标保持固定热区，名称和说明只在查看时出现。
extends RiftBattleToken
class_name RiftBattleAction

## 操作图标身份。
var glyph: String="bag"
## 所有图标共享的线条色。
var ink: Color=RiftBattleSkin.TEXT

## 重配操作时可移除的原回调。
var _action: Callable
## 每个节点只安装一次动效。
var _feedback_bound: bool = false

## 无参数。继承物件输入互斥，静止工具不铺背景。
func _ready() -> void:
	super()
	flat=false
	add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	add_theme_stylebox_override("hover",RiftBattleSkin.panel(Color(.12,.18,.14,.60),Color.TRANSPARENT,0))
	add_theme_stylebox_override("pressed",RiftBattleSkin.panel(Color(.06,.11,.08,.78),Color.TRANSPARENT,0))

## [param key] 图标，[param action] 点击回调；不承载玩法逻辑。
func setup(key: String,action: Callable) -> void:
	glyph=key
	if key=="play":
		ink=RiftBattleSkin.LIGHT
		add_theme_stylebox_override("normal",RiftBattleSkin.panel(RiftBattleSkin.MOSS,Color("70825b"),0))
		add_theme_stylebox_override("hover",RiftBattleSkin.panel(RiftBattleSkin.MOSS.lightened(0.1),RiftBattleSkin.COPPER,0))
		add_theme_stylebox_override("pressed",RiftBattleSkin.panel(RiftBattleSkin.MOSS.darkened(0.1),RiftBattleSkin.COPPER,0))
	custom_minimum_size=Vector2(42,42)
	data["uid"]=key
	data["kind"]="action"
	data["draggable"]=false
	if _action.is_valid() and pressed.is_connected(_action): pressed.disconnect(_action)
	_action=action
	if action.is_valid(): pressed.connect(action)
	if not _feedback_bound:
		_feedback_bound=true
		RiftUiFeedback.bind_button(self)
		resized.connect(queue_redraw)

## [param title] 操作名称，[param body] 可随战况更新的说明。只改显示数据，保留宿主禁用态。
func set_hint(title: String,body: String) -> void:
	data["title"]=title
	data["body"]=body
	accessibility_name=title
	accessibility_description=body

## 无参数。记录宿主当前的开战/卸下可用态，长按结束后恢复至该状态。
func _down() -> void:
	if not _holding: data["disabled"]=disabled
	super()

## 原生图标由按钮居中绘制；无贴图工具沿用既有的手绘线稿。
func _draw() -> void:
	if icon != null:
		return
	var center: Vector2=size*0.5 # 实际热区中心。
	var tint: Color=ink if not disabled else Color("746f5f") # 禁用仍保留轮廓。
	if has_focus(): draw_rect(Rect2(Vector2(3,3),size-Vector2(6,6)),RiftBattleSkin.COPPER,false,1.0)
	match glyph:
		"play": draw_colored_polygon(PackedVector2Array([center+Vector2(-6,-10),center+Vector2(11,0),center+Vector2(-6,10)]),tint)
		"close":
			draw_line(center-Vector2(7,7),center+Vector2(7,7),tint,1.7,true)
			draw_line(center+Vector2(-7,7),center+Vector2(7,-7),tint,1.7,true)
		"back":
			draw_polyline(PackedVector2Array([center+Vector2(-1,-8),center+Vector2(-9,0),center+Vector2(-1,8)]),tint,1.7,true)
			draw_line(center+Vector2(-9,0),center+Vector2(10,0),tint,1.7,true)
		"unload":
			draw_polyline(PackedVector2Array([center+Vector2(-10,2),center+Vector2(-10,10),center+Vector2(10,10),center+Vector2(10,2)]),tint,1.6,true)
			draw_line(center+Vector2(0,4),center+Vector2(0,-10),tint,1.7,true)
			draw_polyline(PackedVector2Array([center+Vector2(-5,-5),center+Vector2(0,-10),center+Vector2(5,-5)]),tint,1.7,true)
		"retry":
			draw_arc(center,10,-PI*.75,PI*.92,24,tint,1.7,true)
			draw_colored_polygon(PackedVector2Array([center+Vector2(-12,-7),center+Vector2(-3,-8),center+Vector2(-9,0)]),tint)
		"eye":
			draw_polyline(PackedVector2Array([center+Vector2(-13,0),center+Vector2(-7,-7),center+Vector2(7,-7),center+Vector2(13,0),center+Vector2(7,7),center+Vector2(-7,7),center+Vector2(-13,0)]),tint,1.5,true)
			draw_circle(center,3.5,tint)
		_:
			draw_rect(Rect2(center-Vector2(10,5),Vector2(20,17)),tint,false,1.5)
			draw_arc(center+Vector2(0,-5),5,PI,TAU,18,tint,1.5,true)
			draw_polyline(PackedVector2Array([center+Vector2(-10,-4),center+Vector2(0,3),center+Vector2(10,-4)]),tint,1.5,true)
			draw_line(center+Vector2(0,2),center+Vector2(0,7),tint,2,true)
