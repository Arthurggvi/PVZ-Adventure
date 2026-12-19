## 真正发生的战场行为拥有自己的节拍和视觉语法。
extends RefCounted
const INK := Color("#171d29")
const IVORY := Color("#f8f1dc")
const GOLD := Color("#f5cb74")
const MINT := Color("#a0f4cb")
const ROSE := Color("#f88caf")

## 下班：工牌盖章、全体打卡和先恢复的一方；不假装移动实际没有移动的植物。
func strike(v) -> void:
	var t: float=v.event.elapsed
	var a: float=v.envelope(t,v.event.duration)
	var board: Rect2=v.field()
	var pos:=Vector2(board.get_center().x-105,board.position.y+14)
	var stamp: float=1.0-smoothstep(0.03,0.33,t)
	var lift: float=sin(stamp*PI)*16.0
	v.draw_set_transform(pos+Vector2(105,28-lift),-0.11*stamp,Vector2.ONE*(1.0+0.33*stamp))
	v.card(Rect2(-105,-28,210,56),Color("#e9d9b1")*Color(1,1,1,a),Color("#704738")*Color(1,1,1,a),5)
	v.text_at("TIME CLOCK",Vector2(0,-8),11,Color(INK,a),true)
	v.text_at("OFF DUTY" if v.event.lines.is_empty() else "BACK TO WORK",Vector2(0,15),22,Color("#a64238",a),true)
	v.draw_set_transform(Vector2.ZERO)
	var shown: int=0
	for lease: Dictionary in v.event._leases:
		if shown>=28: break
		var actor: Character000Base=lease.ref.get_ref() as Character000Base
		if not is_instance_valid(actor) or actor.is_death: continue
		var resumed: bool=not v.event.lines.is_empty() and bool(lease.plant)==(v.event.lines[0]=="PLANTS CHANGED THEIR MIND")
		var point: Vector2=v.actor_rect(actor).get_center()+Vector2(0,-36)
		var u: float=smoothstep(0.12+float(shown%5)*0.045,0.45+float(shown%5)*0.045,t)
		var c: Color=MINT if resumed else GOLD
		var p: Vector2=point+Vector2(0,-sin(t*2.5+shown)*3.0-(1-u)*14)
		v.draw_circle(p,9.0*u,Color(INK,0.80*a*u),true,-1,true)
		v.draw_arc(p,8.5*u,0,TAU,18,Color(c,a*u),1.2,true)
		if resumed:
			v.draw_polyline(PackedVector2Array([p+Vector2(-4,0),p+Vector2(-1,4),p+Vector2(5,-4)]),Color(c,a*u),2.0,true)
		else:
			v.draw_line(p,p+Vector2(0,-5),Color(c,a*u),1.5,true)
			v.draw_line(p,p+Vector2(4,0),Color(c,a*u),1.5,true)
		shown+=1

## 税务局：每笔扣款从真实阳光栏飞往纳税植物，落地变为收据。不存在虚构扣费。
func tax(v) -> void:
	var t: float=v.event.elapsed
	var a: float=v.envelope(t,v.event.duration)
	var panel:=Rect2(v.size.x-201,88,185,63)
	v.card(panel,Color("#362b1b",0.93*a),Color(GOLD,0.78*a),5)
	v.text_at("SUN REVENUE OFFICE",panel.position+Vector2(11,16),12,Color(GOLD,a))
	v.text_at("-%d SUN"%v.event.affected,panel.position+Vector2(11,43),25,Color(IVORY,a))
	var records: Dictionary=v.event._tax._records if v.event._tax!=null else {}
	for record: Dictionary in records.values():
		var plant: Plant000Base=record.plant.get_ref() as Plant000Base
		if not is_instance_valid(plant) or plant.is_death: continue
		var at: Vector2=v.actor_rect(plant).get_center()+Vector2(0,-38)
		v.draw_rect(Rect2(at-Vector2(15,0),Vector2(30,13)),Color("#52362a",a*0.85))
		v.text_at("%d"%int(record.cash),at+Vector2(0,10),10,Color(GOLD,a),true)
	for item: Dictionary in v.event.effects:
		if item.kind!=&"tax": continue
		var age: float=t-float(item.born)
		if age<0 or age>1.05: continue
		var u: float=clampf(age/0.50,0,1)
		var start: Vector2=item.get("hud",Vector2(100,65))
		var end: Vector2=v.world(item.p)-Vector2(0,36)
		for i: int in range(3):
			var q: float=clampf(u-float(i)*0.10,0,1)
			var at: Vector2=start.lerp(end,smoothstep(0,1,q))+Vector2(0,-sin(PI*q)*50)
			_coin(v,at,8.0-1.3*i,Color(GOLD,(1.0-smoothstep(0.48,0.65,age))*a))
		var fade: float=smoothstep(0.40,0.56,age)*(1-smoothstep(0.84,1.05,age))
		v.outlined("-%d"%int(item.amount),end+Vector2(0,-20*maxf(0,age-0.45)),17,Color(ROSE,fade))

func _coin(v, at: Vector2, r: float, tint: Color) -> void:
	if tint.a<=0: return
	v.draw_circle(at,r+1,Color("#71532d",tint.a),true,-1,true)
	v.draw_circle(at,r,tint,true,-1,true)
	v.draw_arc(at,r-2,0,TAU,16,Color("#fff1ad",tint.a),1.2,true)
	for i: int in range(6):
		var axis: Vector2=Vector2.from_angle(i*TAU/6.0)
		v.draw_line(at+axis*(r+2),at+axis*(r+4),tint,1.2,true)

## 迁徙：从已成功提交的源格到目的格画出手绘尘迹；原株本体使用现有姿态偏移滑行。
func moves(v) -> void:
	var t: float=v.event.elapsed
	for item: Dictionary in v.event.effects:
		if item.kind not in [&"move",&"retreat"]: continue
		var age: float=t-float(item.born)
		if age<0 or age>=0.76: continue
		var u: float=clampf(age/0.76,0,1)
		var a: Vector2=v.world(item.p)
		var b: Vector2=v.world(item.get("to",item.p+Vector2(76,0)))
		var axis: Vector2=(b-a).normalized()
		var alpha: float=(1-u)*(1-u)
		var head: Vector2=a.lerp(b,smoothstep(0,0.48,age))
		for i: int in range(3):
			var offset: Vector2=axis.orthogonal()*float(i-1)*5.0
			var tail: Vector2=head-axis*(9+12*i)
			v.draw_line(tail+offset,head+offset,Color(IVORY,alpha*0.75),1.6,true)
		for i: int in range(8):
			var angle: float=float(i)*2.39996
			var p: Vector2=a+axis*u*24+Vector2(cos(angle)*24,sin(angle)*9)*u
			v.draw_circle(p,2.2+float(i%3)*1.4,Color(0.76,0.68,0.51,alpha*0.56),true,-1,true)
		v.corner_box(Rect2(b-Vector2(21,16),Vector2(42,22)),Color(MINT,alpha*0.85),8,1.4)
	if v.event.kind==&"migration":
		var a: float=v.envelope(t,v.event.duration)
		v.outlined("RELOCATING  /  %02d"%v.event.affected,Vector2(v.size.x*0.5,93),18,Color(IVORY,a))
