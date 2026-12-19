## 保持各原作独立的短时舞台；不会改变原生战斗时间或输入。
extends RefCounted

func ejected(v) -> void:
	if not v.event.state.has("pose"): return
	var t: float = maxf(0.0,v.event.elapsed-0.22)
	var alpha: float = smoothstep(0,0.16,t)*(1.0-smoothstep(3.70,4.05,t))
	v.draw_rect(Rect2(Vector2.ZERO,v.size),Color(0.008,0.013,0.027,alpha))
	for i: int in range(82):
		var depth: float = 0.5+float(i%5)*0.24
		var x: float = fposmod(float(i)*137.507-t*(16.0+depth*12.0),v.size.x)
		var y: float = fposmod(float(i)*83.381,v.size.y)
		v.draw_circle(Vector2(x,y),depth,Color(1,1,1,alpha*0.82))
	var pose = v.event.state.pose
	var u: float = clampf(t/3.28,0,1)
	var at := Vector2(lerpf(-100,v.size.x+130,u),v.size.y*0.47+sin(t*1.2)*14)
	pose.paint(v,at,1.45,t*1.95,Color(1,1,1,alpha),true)
	var label: String = str(v.event.state.name).replace("PeaShooter","Peashooter")
	var message: String = label+" was not the Impostor."
	var count: int = clampi(int((t-0.74)*24.0),0,message.length())
	v.centered_line(message.left(count),v.size.y*0.76,23,Color(1,1,1,alpha))

func pow(v) -> void:
	var t: float = v.event.elapsed
	var at: Vector2 = v.world(v.event.state.at)
	var u: float = clampf(t/0.92,0,1)
	# NES POW 真正的投掷物落地、消失及屏幕震动，不再覆盖三条通用黄线。
	if t<1.02:
		var pos: Vector2 = Vector2(lerpf(-65,at.x,u),at.y-240*sin(PI*u)-80*(1-u))
		v.shadow(Vector2(pos.x,at.y+24),20,0.22)
		v.sprite("pow",pos,Vector2.ONE*64,0)
	if t>=0.92 and t<1.15:
		var a: float = (1.0-(t-0.92)/0.23)*0.22
		v.draw_rect(Rect2(Vector2.ZERO,v.size),Color(1,1,1,a))

func capture(v) -> void:
	var t: float = v.event.elapsed
	var obj: Dictionary = v.event.objects[0]
	var at: Vector2 = v.world(v.event.state.at)
	if t<float(obj.due):
		if t<float(obj.born): return
		var u: float = clampf((t-float(obj.born))/(float(obj.due)-float(obj.born)),0,1)
		var p: Vector2 = v.world(obj.start.lerp(obj.p,u))-Vector2(0,sin(PI*u)*130)
		v.sprite("poke_native",p,Vector2.ONE*38,u*TAU,Color.WHITE,Rect2(0,0,16,16))
		return
	var age: float = t-float(obj.due)
	var phase: float = maxf(0,age-0.43)
	var state: Dictionary = v.event.state
	var pivot: Vector2 = at+Vector2(0,16)
	if age<0.43:
		var u: float = clampf(age/0.36,0,1)
		v.sprite("poke_open",pivot,Vector2.ONE*42)
		if state.has("caught_pose"):
			state.caught_pose.paint(v,at.lerp(pivot,u),v.scale_world()*maxf(0.02,1-u),0,Color(1,0.12,0.20,1-u*0.75),true)
		v.draw_circle(pivot,28.0*(1-u),Color(1,0.18,0.18,0.35*(1-u)))
		return
	var tilt: float = 0.0
	# 三次离散摇晃，中间停顿，不是连续正弦晃动。
	for stamp: float in [0.38,1.03,1.68]:
		var d: float = phase-stamp
		if d>=0 and d<0.29: tilt=sin(d/0.29*TAU)*0.32
	if v.event._step==0:
		var bounce: float = 0.0
		if phase<0.28: bounce=absf(sin(phase*TAU/0.28))*12*(1-phase/0.28)
		v.shadow(pivot+Vector2(0,20),14)
		v.sprite("poke_native",pivot-Vector2(0,bounce),Vector2.ONE*38,tilt,Color.WHITE,Rect2(0,0,16,16))
	elif state.get("won",false):
		v.sprite("poke_native",pivot,Vector2.ONE*38,0,Color.WHITE,Rect2(0,16,16,16))
		var end_age: float = maxf(0,t-float(state.get("resolved_at",t)))
		if end_age<0.65:
			for i: int in range(5):
				var a: float = TAU*i/5.0
				var p: Vector2 = pivot+Vector2.from_angle(a)*(18+end_age*66)
				_star(v,p,6.0,Color(1,0.9,0.28,1-end_age/0.65))
	else:
		if t-float(state.get("resolved_at",t))<0.35: v.sprite("poke_open",pivot,Vector2.ONE*42)

func _star(v, at: Vector2, r: float, tint: Color) -> void:
	var points := PackedVector2Array()
	for i: int in range(10):
		points.append(at+Vector2.from_angle(-PI*0.5+i*PI/5.0)*(r if i%2==0 else r*0.4))
	v.draw_colored_polygon(points,tint)

## VS 官方试玩版 vfx atlas 原始六层。相对直径取原图比例；分层旋转，破裂时按贴图切片散开。
func pentagram(v) -> void:
	var t: float = v.event.elapsed
	var at: Vector2 = v.world(v.event.state.at)
	var base: float = minf(v.size.x,v.size.y)*0.86
	var appear: float = smoothstep(0.0,0.58,t)
	var alpha: float = smoothstep(0.05,0.3,t)
	var tint := Color(0.70,0.35,1.0,alpha)
	var names: Array[String] = ["vs_outer0","vs_outer1","vs_outer2","vs_inner1","vs_inner2","vs_center"]
	var diam: Array[float] = [1.0,0.93,0.84,0.67,0.52,0.27]
	for i: int in range(names.size()):
		var tex: Texture2D = v.textures.get(names[i]) as Texture2D
		if tex==null: continue
		var width: float = base*diam[i]*appear
		var extent: Vector2 = Vector2(width,width*float(tex.get_height())/maxf(1.0,float(tex.get_width())))
		var angle: float = 0.0 if i==5 else t*(0.38 if i%2==0 else -0.47)
		if t<1.18:
			v.sprite(names[i],at,extent,angle,tint)
		elif t<1.85:
			var u: float = (t-1.18)/0.67
			_shatter(v,names[i],tex,at,extent,angle,u,tint)
	if t>=1.18 and t<1.38:
		v.draw_rect(Rect2(Vector2.ZERO,v.size),Color(0.91,0.82,1.0,0.52*(1-(t-1.18)/0.2)))

func _shatter(v, key: String, tex: Texture2D, at: Vector2, extent: Vector2, angle: float, u: float, tint: Color) -> void:
	var tile: Vector2 = tex.get_size()/4.0
	var dest: Vector2 = extent/4.0
	for y: int in range(4):
		for x: int in range(4):
			var offset := Vector2(x-1.5,y-1.5)
			var p: Vector2 = at+(offset*dest).rotated(angle)+offset.normalized()*u*180+Vector2(0,u*u*42)
			v.sprite(key,p,dest,angle+u*float(x-y)*0.8,Color(tint.r,tint.g,tint.b,1-u),Rect2(Vector2(x,y)*tile,tile))
