## 引导墨迹的短时书写与拖放演示。所有几何使用真实目标的视口投影。
extends RefCounted

const GOLD := Color("e8cb91")
const DARK := Color("6c4c28")

## [param cue] 可绘制引导层，[param rects] 当前目标，[param age] 显影秒数，[param drag] 是否是拖放演示，[param step] 稳定身份。
static func draw(cue: Control,rects: Array[Rect2],age: float,drag: bool,step: String) -> void:
	for i: int in rects.size():
		var t: float=smoothstep(.035*i,.42+.035*i,age)
		var alpha: float=.95 if age>1.0 else smoothstep(0,.18,age)
		_frame(cue,rects[i],t,alpha)
	if rects.size()>=2 and drag:
		_gesture(cue,rects[0].get_center(),rects[1].get_center(),age,false)
	elif rects.size()==1 and step=="rift_lobby":
		var rect: Rect2=rects[0]
		_gesture(cue,rect.position+Vector2(rect.size.x*.12,rect.size.y*.17),rect.position+Vector2(rect.size.x*.88,rect.size.y*.17),age,true)

## 四角先收拢再沿物件边缘书写，使用二层暖墨和柔光，不盖住卡面。
static func _frame(cue: Control,area: Rect2,t: float,alpha: float) -> void:
	var rect: Rect2=area.grow(lerpf(16,5,t))
	var length: float=minf(29,minf(rect.size.x,rect.size.y)*.27)*t
	for side: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var corner: Vector2=rect.get_center()+rect.size*.5*side
		var line:=PackedVector2Array([corner-Vector2(side.x*length,0),corner,corner-Vector2(0,side.y*length)])
		cue.draw_polyline(line,Color(DARK,.34*alpha),7,true)
		cue.draw_polyline(line,Color(GOLD,.11*alpha),10,true)
		cue.draw_polyline(line,Color(GOLD,.92*alpha),2.5,true)

## 真实源/目的之间的弧线路径，指尖在起点停留、拿起、拖入、释放。
static func _gesture(cue: Control,a: Vector2,b: Vector2,age: float,swipe: bool) -> void:
	if age<.25: return
	var v: Vector2=b-a
	var arch: float=0.0 if swipe else clampf(v.length()*.18,18,90) # 滑动用直线，拖拽才显示弧高。
	var phase: float=clampf((age-.25)/1.85,0,1)
	var trace: float=smoothstep(.03,.66,phase)
	var show_alpha: float=1.0-.45*smoothstep(5.7,6.0,age)
	for i: int in 24:
		var u: float=float(i)/24.0
		if u>=trace: break
		var x: Vector2=_arc(a,b,u,arch)
		var y: Vector2=_arc(a,b,minf(trace,u+.023),arch)
		cue.draw_line(x,y,Color(DARK,.38*show_alpha),5,true)
		cue.draw_line(x,y,Color(GOLD,.88*show_alpha),2.5,true)
	var direction: Vector2=(b-_arc(a,b,.92,arch)).normalized()
	var arrow: float=smoothstep(.5,.78,phase)
	if arrow>0:
		cue.draw_polyline(PackedVector2Array([b-direction*16*arrow+direction.orthogonal()*8*arrow,b,b-direction*16*arrow-direction.orthogonal()*8*arrow]),Color(GOLD,.92*show_alpha),2.5,true)
	if age>=6.0: return
	# 两次短示范。落点停顿后自动收势，不无限循环。
	var repeat_time: float=age-.35 if age<3.1 else age-3.1
	var local: float=clampf(repeat_time/2.35,0,1)
	var move: float=smoothstep(.14,.77,local)
	var at: Vector2=_arc(a,b,move,arch)
	var opacity: float=smoothstep(0,.12,local)*(1.0-smoothstep(.84,1,local))
	var scale: float=1.0+.18*sin(move*PI)
	var finger: float=12*scale
	cue.draw_circle(at,finger+6,Color(DARK,.20*opacity),true,-1,true)
	cue.draw_circle(at,finger,Color(GOLD,.27*opacity),true,-1,true)
	cue.draw_arc(at,finger,0,TAU,32,Color(GOLD,.95*opacity),2.6,true)
	if local>.77 and local<.94:
		var ring: float=smoothstep(.77,.94,local)
		cue.draw_arc(b,14+22*ring,0,TAU,32,Color(GOLD,.78*(1-ring)),2,true)

static func _arc(a: Vector2,b: Vector2,t: float,height: float) -> Vector2:
	return a.lerp(b,t)+Vector2(0,-sin(t*PI)*height)
