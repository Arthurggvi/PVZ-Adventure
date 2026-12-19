## 开发者控制台、框选删除：逐项反馈真正的提交，不使用静止字幕替代动作。
extends RefCounted
const INK := Color("#151926")
const MINT := Color("#9cf3cc")
const ROSE := Color("#fa92bc")
const IVORY := Color("#eff8e9")

func console(v) -> void:
	var t: float=v.event.elapsed
	var a: float=v.envelope(t,v.event.duration,0.26,0.36)
	var scale_factor: float=clampf(v.size.x/1066.0,0.65,1.35)
	var extent:=Vector2(400,148)*scale_factor
	var pos:=Vector2(v.size.x-extent.x-22,100)+(Vector2(0,-34)*(1.0-smoothstep(0,0.26,t)))
	var rect:=Rect2(pos,extent)
	v.card(Rect2(pos+Vector2(5,7),extent),Color(0,0,0,a*0.32),Color.TRANSPARENT)
	v.card(rect,Color(INK,a*0.94),Color(MINT,a*0.75))
	var head:=Rect2(pos,Vector2(extent.x,25*scale_factor))
	v.draw_rect(head,Color("#2a3b3c",a))
	for i: int in range(3): v.draw_circle(pos+Vector2(13+i*12,12)*scale_factor,3.1,Color([ROSE,Color("#f1c878"),MINT][i],a),true,-1,true)
	v.text_at("lilizi@world:~$  /  LIVE PATCH",pos+Vector2(56,17)*scale_factor,roundi(13*scale_factor),Color(MINT,a))
	var command: int=0
	for i: int in range(3):
		var y: float=pos.y+(49+i*24)*scale_factor
		if i<v.event.lines.size():
			var row: String=v.event.lines[i]
			v.text_at("✓",Vector2(pos.x+10,y),roundi(13*scale_factor),Color(MINT,a))
			v.text_at(row,Vector2(pos.x+30,y),roundi(13*scale_factor),Color(IVORY,a))
		elif i==v.event.lines.size() and i<v.event._commands.size():
			command=int(v.event._commands[i])
			var code: String=["sun.add(?)","sun.remove(?)","plants.shuffle()","zombies.backspace()","projectiles.reverse()","spawn_sun(100)"][command]
			var progress: float=clampf((t-(0.55+i*0.94-0.46))/0.46,0,1)
			v.text_at("> "+code.left(roundi(code.length()*progress))+"_",Vector2(pos.x+10,y),roundi(13*scale_factor),Color(MINT,a))
	var status: String="oh no." if v.event.lines.size()==3 else "EXECUTING"
	v.text_at(status,pos+Vector2(11,135)*scale_factor,roundi(13*scale_factor),Color(ROSE if status=="oh no." else MINT,a))
	var width: float=(extent.x-22)*float(v.event.lines.size())/3.0
	v.draw_rect(Rect2(pos+Vector2(11,extent.y-7),Vector2(width,2)),Color(MINT,a))

func deletion(v) -> void:
	var t: float=v.event.elapsed
	var f: Rect2=v.field()
	var a: float=v.envelope(t,v.event.duration)
	var scan: float=smoothstep(0.04,0.74,t)
	var rect:=Rect2(f.position,Vector2(f.size.x*scan,f.size.y))
	if t<1.25:
		v.draw_rect(rect,Color(0.20,0.54,1.0,0.12*a))
		v.corner_box(rect,Color("#acd8ff",a),14,2.0)
		var cursor: Vector2=rect.end+Vector2(3,3)
		v.draw_colored_polygon(PackedVector2Array([cursor,cursor+Vector2(0,23),cursor+Vector2(7,17),cursor+Vector2(15,20),cursor+Vector2(17,16),cursor+Vector2(9,12)]),Color(IVORY,a))
		for reference: WeakRef in v.event.selected:
			var actor: Character000Base=reference.get_ref() as Character000Base
			if not is_instance_valid(actor) or actor.is_death: continue
			var box: Rect2=v.actor_rect(actor).grow(5)
			if box.get_center().x>rect.end.x: continue
			v.draw_rect(box,Color(0.28,0.58,1.0,0.11*a))
			v.corner_box(box,Color("#b9ddff",a*0.94),8,1.7)
		if t>0.77:
			var confirm:=Rect2(f.get_center()-Vector2(136,40),Vector2(272,80))
			v.card(confirm,Color(INK,a*0.95),Color(ROSE,a))
			v.text_at("Delete %d objects?"%v.event.selected.size(),confirm.position+Vector2(136,27),19,Color(IVORY,a),true)
			var button:=Rect2(confirm.position+Vector2(85,39),Vector2(102,25))
			var press: float=smoothstep(1.08,1.25,t)
			v.draw_rect(button,Color("#a73d59",a*(0.68+0.32*press)))
			v.text_at("DELETE",button.get_center()+Vector2(0,6),14,Color(IVORY,a),true)
	for item: Dictionary in v.event.effects:
		if item.kind!=&"delete": continue
		_fragments(v,item,t)
	if t>=1.25:
		v.outlined("DELETED  %02d"%v.event.affected,Vector2(f.get_center().x,96),22,Color(ROSE,a))

## 被删除的真实分件离散碎裂。每次最多保留8个原姿势，其他只做短暂光标擦除。
func _fragments(v, item: Dictionary, t: float) -> void:
	var age: float=t-float(item.born)
	if age<0 or age>0.93: return
	var u: float=clampf(age/0.93,0,1)
	var at: Vector2=v.world(item.p)
	var opacity: float=1.0-smoothstep(0.12,0.93,age)
	if item.has("pose") and item.pose!=null:
		var pose=item.pose
		var factor: float=v.world_scale()
		var i: int=0
		for part in pose.parts:
			var axis: Vector2=Vector2.from_angle(float(i)*2.39996)
			var offset: Vector2=axis*(16.0+float(i%4)*9.0)*u+Vector2(0,u*u*49)
			var matrix: Transform2D=Transform2D((float(i%5)-2)*u*0.7,Vector2.ONE*factor*(1-0.35*u),0,at+offset)*part.pose
			v.draw_set_transform_matrix(matrix)
			v.draw_texture_rect_region(part.texture,part.rect,part.source,Color(1.0,0.86,0.93,opacity*part.opacity))
			i+=1
		v.draw_set_transform(Vector2.ZERO)
	for i: int in range(7):
		var angle: float=float(i)*2.39996+float(item.seed%7)
		var p: Vector2=at+Vector2.from_angle(angle)*(8+u*62)+Vector2(0,-25+u*u*28)
		v.draw_rect(Rect2(p,Vector2(2+float(i%3)*3,2)),Color(ROSE,opacity*0.78))
