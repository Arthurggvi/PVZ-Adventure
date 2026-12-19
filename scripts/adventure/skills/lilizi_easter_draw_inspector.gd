## 真正碰撞器和字符战场的实时演出。注册表在低频刷新，位置及HP实时读取。
extends RefCounted
const INK := Color("#0f1919")
const MINT := Color("#9df4bc")
const ROSE := Color("#ff91b3")
const GOLD := Color("#f7d681")

func debug(v) -> void:
	var t: float=v.event.elapsed
	var a: float=v.envelope(t,v.event.duration,0.25,0.35)
	var f: Rect2=v.field()
	var reveal: float=smoothstep(0,0.48,t)
	var scan_x: float=f.position.x+f.size.x*reveal
	if reveal<1:
		v.draw_rect(Rect2(scan_x-14,f.position.y,28,f.size.y),Color(MINT,0.08*a))
		v.draw_line(Vector2(scan_x,f.position.y),Vector2(scan_x,f.end.y),Color(MINT,a),2)
	var count: int=0
	var inspected: Character000Base
	for reference: WeakRef in v.actors:
		var actor: Character000Base=reference.get_ref() as Character000Base
		if not is_instance_valid(actor) or actor.is_death: continue
		var box: Rect2=v.actor_rect(actor)
		if box.get_center().x>scan_x: continue
		var color: Color=MINT if actor is Plant000Base else ROSE
		if not is_instance_valid(actor.hurt_box_component): continue
		var area: Area2D=actor.hurt_box_component.hurt_box_real
		if not is_instance_valid(area): continue
		for owner: int in area.get_shape_owners():
			if area.is_shape_owner_disabled(owner): continue
			var pose: Transform2D=area.get_global_transform_with_canvas()*area.shape_owner_get_transform(owner)
			for i: int in range(area.shape_owner_get_shape_count(owner)):
				var shape: Shape2D=area.shape_owner_get_shape(owner,i)
				if shape==null: continue
				var rect: Rect2=shape.get_rect()
				var points:=PackedVector2Array([pose*rect.position,pose*Vector2(rect.end.x,rect.position.y),pose*rect.end,pose*Vector2(rect.position.x,rect.end.y)])
				v.draw_colored_polygon(points,Color(color,a*0.12))
				points.append(points[0])
				v.draw_polyline(points,Color(color,a*0.82),1.2,true)
		var point: Vector2=box.get_center()
		v.draw_line(point-Vector2(5,0),point+Vector2(5,0),Color(color,a))
		v.draw_line(point-Vector2(0,5),point+Vector2(0,5),Color(color,a))
		v.outlined("%02d"%count,box.position-Vector2(-5,3),10,Color(color,a),false)
		if inspected==null or count==int(t*1.8)%maxi(1,v.actors.size()): inspected=actor
		count+=1
	var panel:=Rect2(v.size.x-214,98,198,86)
	v.card(panel,Color(INK,a*0.94),Color(MINT,a*0.70))
	v.text_at("LIVE INSPECTOR",panel.position+Vector2(10,17),14,Color(MINT,a))
	v.text_at("COLLIDERS: %03d"%count,panel.position+Vector2(10,35),11,Color(MINT,a*0.9))
	if is_instance_valid(inspected):
		var box: Rect2=v.actor_rect(inspected).grow(7)
		v.corner_box(box,Color(GOLD,a),10,2)
		var label: String=str(inspected.name).left(22)
		v.text_at(label,panel.position+Vector2(10,53),11,Color(GOLD,a))
		v.text_at("HP:%d  ROW:%d"%[int(inspected.hp_component.curr_hp),inspected.lane+1],panel.position+Vector2(10,70),11,Color(MINT,a))
		v.draw_line(box.get_center(),panel.position+Vector2(0,53),Color(GOLD,a*0.28),1,true)

func ascii(v) -> void:
	var t: float=v.event.elapsed
	var f: Rect2=v.field().grow(3).intersection(Rect2(Vector2.ZERO,v.size))
	if not f.has_area(): return
	var width: float=f.size.x*smoothstep(0,0.50,t)*(1-smoothstep(v.event.duration-0.44,v.event.duration,t))
	var reveal:=Rect2(f.position,Vector2(width,f.size.y))
	if width<1: return
	v.draw_rect(reveal,Color("#101c18"))
	for reference: WeakRef in v.cells:
		var cell: PlantCell=reference.get_ref() as PlantCell
		if not is_instance_valid(cell): continue
		var rect: Rect2=cell.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,cell.size)
		rect=rect.intersection(reveal)
		if not rect.has_area(): continue
		v.draw_rect(rect,Color("#315743"),false,0.8)
		if rect.size.x>15:
			v.text_at("%02d"%cell.row_col.y,rect.position+Vector2(4,11),9,Color("#4f8064"))
	for reference: WeakRef in v.actors:
		var actor: Character000Base=reference.get_ref() as Character000Base
		if not is_instance_valid(actor) or actor.is_death: continue
		var point: Vector2=actor.get_global_transform_with_canvas().origin-Vector2(0,20)
		if not reveal.has_point(point): continue
		var letter: String="P" if actor is Plant000Base else ("B" if actor is ZB000Base else "Z")
		var color: Color=MINT if actor is Plant000Base else ROSE
		v.text_at("["+letter+"]",point,21,color,true)
		v.text_at(str(actor.hp_component.curr_hp),point+Vector2(0,14),10,color,true)
		var bar:=Rect2(point+Vector2(-13,19),Vector2(26,2))
		v.draw_rect(bar,Color("#30453e"))
		v.draw_rect(Rect2(bar.position,Vector2(bar.size.x*actor.hp_component.living_health_fraction(),2)),color)
	for reference: ProjectileRuntime.Handle in v.bullets:
		var at: Vector2 = reference.canvas_position() # 由当前原生或集中执行者提供实际坐标。
		if not at.is_finite(): continue
		if reveal.has_point(at): v.text_at("*",at,14,GOLD,true)
	for reference: WeakRef in v.suns:
		var sun: Sun=reference.get_ref() as Sun
		if not is_instance_valid(sun) or sun.collected: continue
		var at: Vector2=sun.get_global_transform_with_canvas().origin
		if reveal.has_point(at): v.text_at("$",at,19,GOLD,true)
	# CRT低透明扫描纹理，保持文字清楚；不采样屏幕。
	for y: int in range(roundi(reveal.position.y),roundi(reveal.end.y),6):
		v.draw_line(Vector2(reveal.position.x,y),Vector2(reveal.end.x,y),Color(0.4,0.9,0.55,0.035),1)
	v.draw_line(Vector2(reveal.end.x,reveal.position.y),Vector2(reveal.end.x,reveal.end.y),MINT,2)
	if width>250:
		v.draw_rect(Rect2(f.position,Vector2(minf(width,250),23)),Color("#254234"))
		v.text_at("DEV BUILD  /  render=ASCII",f.position+Vector2(8,16),12,MINT)
