## 手册共用视觉标记。动作、选择、数量与状态均使用固定的纸印语言。
extends RefCounted
const INK:=Color("40382a")
const GOOD:=Color("315e38")
const BAD:=Color("a04435")
const GOLD:=Color("a87925")
const PALE:=Color("85714e")

static func panel(d,rect: Rect2,active: bool=false) -> void:
	d.draw_rect(rect,Color(GOOD,.10) if active else Color(INK,.045))
	d.draw_rect(rect,Color(GOOD,.88) if active else Color(PALE,.38),false,3 if active else 1.5,true)

static func tick(d,at: Vector2,edge: float=18.0,alpha: float=1.0) -> void:
	d.draw_polyline(PackedVector2Array([at+Vector2(-.85,-.03)*edge,at+Vector2(-.22,.63)*edge,at+Vector2(.90,-.72)*edge]),Color(GOOD,alpha),maxf(4,edge*.23),true)

static func cross(d,at: Vector2,edge: float=18.0,alpha: float=1.0) -> void:
	for direction: Vector2 in [Vector2(1,1),Vector2(1,-1)]:
		d.draw_line(at-direction*edge*.7,at+direction*edge*.7,Color(BAD,alpha),maxf(4,edge*.23),true)

static func sun(d,at: Vector2,edge: float=34.0,alpha: float=1.0) -> void:
	for i: int in 12:
		var direction:=Vector2.from_angle(i*TAU/12)
		d.draw_line(at+direction*edge*.76,at+direction*edge,Color(GOLD,alpha),maxf(2,edge*.10),true)
	d.draw_circle(at,edge*.63,Color("e7b743",alpha),true,-1,true)
	d.draw_circle(at,edge*.63,Color(GOLD,alpha),false,2,true)

static func heart(d,at: Vector2,edge: float=32.0,filled: bool=true) -> void:
	var ink: Color=BAD if filled else Color(PALE,.32)
	d.draw_circle(at+Vector2(-.30,-.18)*edge,edge*.45,ink,true,-1,true)
	d.draw_circle(at+Vector2(.30,-.18)*edge,edge*.45,ink,true,-1,true)
	d.draw_colored_polygon(PackedVector2Array([at+Vector2(-.73,-.05)*edge,at+Vector2(.73,-.05)*edge,at+Vector2(0,.87)*edge]),ink)

static func diamond(d,at: Vector2,edge: float=20.0,filled: bool=true,ink: Color=GOOD) -> void:
	var points:=PackedVector2Array([at+Vector2.UP*edge,at+Vector2.RIGHT*edge,at+Vector2.DOWN*edge,at+Vector2.LEFT*edge])
	d.draw_colored_polygon(points,Color(ink,.84) if filled else Color(PALE,.12))
	points.append(points[0])
	d.draw_polyline(points,Color(ink,.85) if filled else Color(PALE,.55),2,true)

static func star(d,at: Vector2,edge: float=24.0,filled: bool=true) -> void:
	var points:=PackedVector2Array()
	for i: int in 10:
		points.append(at+Vector2.UP.rotated(i*PI/5)*edge*(1.0 if i%2==0 else .46))
	if filled: d.draw_colored_polygon(points,Color("e4b84d"))
	points.append(points[0])
	d.draw_polyline(points,Color(GOLD,.95 if filled else .5),2,true)

static func pointer(d,at: Vector2,scale: float=1.0) -> void:
	var points:=PackedVector2Array([Vector2(0,0),Vector2(5,42),Vector2(14,30),Vector2(24,45),Vector2(32,39),Vector2(22,25),Vector2(39,24)])
	for index: int in points.size(): points[index]=at+points[index]*scale
	d.draw_colored_polygon(points,Color("f8eacc"))
	points.append(points[0])
	d.draw_polyline(points,INK,2.5*scale,true)

static func bar(d,rect: Rect2,fraction: float,ink: Color=GOOD) -> void:
	d.draw_rect(rect,Color(PALE,.20))
	d.draw_rect(Rect2(rect.position,Vector2(rect.size.x*clampf(fraction,0,1),rect.size.y)),ink)
	d.draw_rect(rect,Color(PALE,.68),false,2,true)

static func button(d,at: Vector2,label: String,active: bool) -> void:
	var rect:=Rect2(at-Vector2(112,33),Vector2(224,66))
	d.draw_rect(rect,GOOD if active else Color(PALE,.20))
	d.draw_rect(rect,GOOD if active else PALE,false,2,true)
	d.words(label,at+Vector2(0,12),32,Color("f8eacc") if active else INK)

static func crown(d,at: Vector2,edge: float) -> void:
	var points:=PackedVector2Array([at+Vector2(-1,-.45)*edge,at+Vector2(-.46,.05)*edge,at+Vector2(0,-.82)*edge,at+Vector2(.46,.05)*edge,at+Vector2(1,-.45)*edge,at+Vector2(.68,.62)*edge,at+Vector2(-.68,.62)*edge])
	d.draw_colored_polygon(points,Color("e5bc5f"))
	points.append(points[0])
	d.draw_polyline(points,GOLD,2.5,true)
