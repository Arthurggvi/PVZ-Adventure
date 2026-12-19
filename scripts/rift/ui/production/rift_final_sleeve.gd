## 大厅纸套在终局的接纸动作。前后纸面分别压在路线相纸两侧。
extends RefCounted

## 原大厅撕封窗口的纸型，设计像素。
const PAPER := Rect2(-297,-325,594,650)
## 现有大厅图层，按需取得而不引入大厅入口脚本。
const ART := "res://assets/rift/ui/launch/"
## 静置角度和大小保留手放纸套的斜势。
const DESK_ANGLE := -.10
## 舞台右侧供相片和评分印件使用的坐标。
const DESK_CENTER := Vector2(1506,472)
## 同时容纳相纸和桌面刻印的实际纸厚尺寸。
const DESK_SCALE := .43

## 原图后幅和接触阴影。
var _rear: Control
## 原图前幅及独立撕封条。
var _face: Control
## 纸面图，发行资源缺图时仍保持同一开口尺寸。
var _front_art: Texture2D
## 纸套的内部背板。
var _back_art: Texture2D
## 封条的独立画稿。
var _top_art: Texture2D
## 原材质提供的软接触影。
var _shadow: Texture2D
## 开口比例，零为压住纸边。
var _open: float
## 收件时带有桌面冷光，回大厅时还原本来纸色。
var _ink: Color = Color("c3bfa8")

## [param stage] 路线固定坐标舞台，[param card] 放在同一纸套两层之间的相纸。
func mount(stage: Control, card: RiftRouteCard) -> void:
	_front_art = _texture("front")
	_back_art = _texture("back")
	_top_art = _texture("top")
	_shadow = _texture("shadow")
	if _shadow==null:
		_shadow = RiftRouteConfig.texture("shadow")
	_rear = Control.new()
	_face = Control.new()
	_rear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_rear)
	stage.move_child(_rear,card.get_index())
	stage.add_child(_face)
	_rear.draw.connect(_draw_rear)
	_face.draw.connect(_draw_face)
	slide_in(0.0)

## [param name] 大厅封套现有图层。兼容只含温室路线素材的较早资源包。
func _texture(name: String) -> Texture2D:
	var path: String = ART+name+".webp" # 资源不在入口预加载列表。
	return load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else null

## [param weight] 送入的归一化时间。以同一套纸型滑入再轻靠桌面。
func slide_in(weight: float) -> void:
	var coast: float = sin(weight*PI) # 越过上方窗口时轻轻回抬。
	var at: Vector2 = Vector2(2030,246).lerp(DESK_CENTER,weight)-Vector2(0,44*coast) # 来自大厅收到新封套的方向。
	_set_paper(at,lerpf(.11,DESK_ANGLE,weight),lerpf(.38,DESK_SCALE,weight),smoothstep(.03,.72,weight),smoothstep(0,.31,weight))

## [param weight] 收件进度。封条压下时仍保留原压纹。
func close(weight: float) -> void:
	_face.z_index = 2
	_set_paper(DESK_CENTER,DESK_ANGLE,DESK_SCALE,1.0-weight,1.0)

## 场景切换失败后在原纸套内恢复结算。
func reopen() -> void:
	_face.z_index = 0
	_set_paper(DESK_CENTER,DESK_ANGLE,DESK_SCALE,1.0,1.0)

## [param at] 大厅封套的当前位置，[param angle] 当前角度，[param factor] 当前大小，
## [param weight] 跨桌途中由结算受光过渡到大厅原纸色。
func hand_over(at: Vector2,angle: float,factor: float,weight: float) -> void:
	_ink = Color("c3bfa8").lerp(Color.WHITE,weight)
	_set_paper(at,angle,factor,0.0,1.0)
	_face.queue_redraw()
	_rear.queue_redraw()

## 结算印件出纸和收合时共享的开口坐标。
func mouth() -> Vector2:
	return DESK_CENTER+Vector2(0,-267*DESK_SCALE).rotated(DESK_ANGLE)

## [param at] 纸套中点，[param angle] 放在桌上的角度，[param factor] 设计比例，
## [param opened] 封条抬起比例，[param alpha] 镜头内的可见强度。
func _set_paper(at: Vector2, angle: float, factor: float, opened: float, alpha: float) -> void:
	for layer: Control in [_rear,_face]: # 两幅图一起动，相片只在两者之间穿过。
		layer.position = at
		layer.rotation = angle
		layer.scale = Vector2.ONE*factor
		layer.modulate.a = alpha
	if not is_equal_approx(_open,opened):
		_open = opened
		_face.queue_redraw()

## 背纸承担大部分厚度和联系人桌的阴影。
func _draw_rear() -> void:
	if _shadow!=null:
		_rear.draw_texture_rect(_shadow,PAPER.grow(55),false,Color(1,1,1,.74))
	if _back_art!=null:
		_rear.draw_texture_rect(_back_art,PAPER.grow(4),false,_ink)
	else:
		_rear.draw_rect(PAPER.grow(4),Color("b3aa89"))
		_rear.draw_rect(Rect2(-225,-211,450,443),Color("4b5342"))

## 原稿拱窗保留，让放好的旧相片从纸套内部透出来。
func _draw_face() -> void:
	var paper_tint: Color = _ink # 两段场景共用材质，以实际镜头受光着色。
	if _front_art!=null:
		var bottom := Rect2(-297,-266,594,591) # 顶边另画，使相片确实进到开口下层。
		_face.draw_texture_rect_region(_front_art,bottom,Rect2(0,59,594,591),paper_tint)
	else:
		for edge: Rect2 in [Rect2(-297,-266,77,527),Rect2(220,-266,77,527),Rect2(-220,209,440,116),Rect2(-297,261,594,64)]: # 行为一致的旧资源取景纸。
			_face.draw_rect(edge,paper_tint)
		_face.draw_rect(Rect2(-280,-249,560,557),Color("e2dbbf"),false,2)
	var lift: float = _open # 顶胶条张开只改变这块纸的高度和投影。
	var top: Rect2 = Rect2(-297,-325-lift*26,594,59) # 关闭时两幅完全相接。
	_face.draw_rect(Rect2(-289,-267,578,7+lift*13),Color("494534dc"),true)
	if _top_art!=null:
		_face.draw_texture_rect(_top_art,top,false,paper_tint)
	else:
		_face.draw_rect(top,paper_tint)
	_face.draw_line(top.position+Vector2(6,top.size.y),top.end-Vector2(6,0),Color("f4e7c4b0"),2.6,true)
