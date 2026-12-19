## 所有独立彩蛋共用坐标与短时回执；不持有场景快照、不采样屏幕。
extends Control
const INK := Color("#171d29")
const IVORY := Color("#f8f1dc")
const MINT := Color("#a0f4cb")
const ROSE := Color("#f88caf")
const GOLD := Color("#f5cb74")
var event: Node
var font: Font = ThemeDB.fallback_font
var actors: Array[WeakRef] = []
var cells: Array[WeakRef] = []
## 当前画布中可见弹体的弱身份，换形仍代表同一发。
var bullets: Array[ProjectileRuntime.Handle] = []
var suns: Array[WeakRef] = []
var _world_field: Rect2=Rect2()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()

## 低频更新真实对象引用；运动帧只读取位置，不重新查询或遍历场景。
func refresh() -> void:
	if not is_instance_valid(event) or not event.context.is_active(): return
	_world_field=BoardQueries.bounds(event.context.board.cells())
	if event.kind not in [&"debug",&"ascii"]: return
	actors.clear()
	var roster: Array[Character000Base] = []
	roster.assign(CharacterSkillTargetQuery.friendly_plants(event.context))
	roster.append_array(event.context.hostile_targets(true,false,false))
	for actor: Character000Base in roster:
		if actors.size()>=80: break
		if is_instance_valid(actor): actors.append(weakref(actor))
	if cells.is_empty():
		for cell: PlantCell in event.context.board.cells(): cells.append(weakref(cell))
	if event.kind != &"ascii": return
	bullets.clear()
	suns.clear()
	bullets = ProjectileRuntime.visible_handles(event.context.game.bullets, 96)
	for child: Node in event.context.game.suns.get_children():
		if suns.size()>=24: break
		if child is Sun and not child.collected: suns.append(weakref(child))

func world(at: Vector2) -> Vector2:
	return event.context.game.get_canvas_transform()*at

func world_scale() -> float:
	return event.context.game.get_canvas_transform().x.length()

func field() -> Rect2:
	return (event.context.game.get_canvas_transform()*_world_field).intersection(Rect2(Vector2.ZERO,size))

func actor_rect(actor: Character000Base) -> Rect2:
	var at: Vector2 = actor.get_global_transform_with_canvas().origin
	var box := Rect2(at-Vector2(28,56)*world_scale(),Vector2(56,64)*world_scale())
	if not is_instance_valid(actor.hurt_box_component): return box
	var area: Area2D = actor.hurt_box_component.hurt_box_real
	if not is_instance_valid(area): return box
	var result := Rect2()
	for owner: int in area.get_shape_owners():
		if area.is_shape_owner_disabled(owner): continue
		var pose: Transform2D = area.get_global_transform_with_canvas()*area.shape_owner_get_transform(owner)
		for i: int in range(area.shape_owner_get_shape_count(owner)):
			var shape: Shape2D = area.shape_owner_get_shape(owner,i)
			if shape==null: continue
			var rect: Rect2 = pose*shape.get_rect()
			result = rect if not result.has_area() else result.merge(rect)
	return result if result.has_area() else box

func text_at(value: String, at: Vector2, px: int, color: Color, align_center: bool = false) -> void:
	var point: Vector2 = at
	if align_center: point.x-=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*0.5
	draw_string(font,point,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func outlined(value: String, at: Vector2, px: int, color: Color, center: bool = true) -> void:
	var point: Vector2 = at
	if center: point.x-=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*0.5
	draw_string_outline(font,point,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,Color(INK,color.a*0.94))
	draw_string(font,point,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func envelope(t: float, end: float, enter: float = 0.18, leave: float = 0.26) -> float:
	return smoothstep(0.0,enter,t)*(1.0-smoothstep(end-leave,end,t))

func corner_box(rect: Rect2, color: Color, span: float = 9.0, stroke: float = 1.8) -> void:
	var a: Vector2=rect.position
	var b: Vector2=Vector2(rect.end.x,rect.position.y)
	var c: Vector2=rect.end
	var d: Vector2=Vector2(rect.position.x,rect.end.y)
	for pair: Array in [[a,Vector2.RIGHT,Vector2.DOWN],[b,Vector2.LEFT,Vector2.DOWN],[c,Vector2.LEFT,Vector2.UP],[d,Vector2.RIGHT,Vector2.UP]]:
		draw_line(pair[0],pair[0]+pair[1]*span,color,stroke,true)
		draw_line(pair[0],pair[0]+pair[2]*span,color,stroke,true)

func arrow(from: Vector2,to: Vector2,color: Color, stroke: float = 2.0) -> void:
	var axis: Vector2=(to-from).normalized()
	draw_line(from,to,color,stroke,true)
	draw_colored_polygon(PackedVector2Array([to,to-axis*9.0+axis.orthogonal()*4.5,to-axis*9.0-axis.orthogonal()*4.5]),color)

func card(rect: Rect2, fill: Color, border: Color, cut: float = 9.0) -> void:
	var a: Vector2=rect.position
	var b: Vector2=rect.end
	var points:=PackedVector2Array([a+Vector2(cut,0),Vector2(b.x-cut,a.y),Vector2(b.x,a.y+cut),b-Vector2(0,cut),b-Vector2(cut,0),Vector2(a.x+cut,b.y),Vector2(a.x,b.y-cut),a+Vector2(0,cut)])
	draw_colored_polygon(points,fill)
	points.append(points[0])
	draw_polyline(points,border,1.3,true)
