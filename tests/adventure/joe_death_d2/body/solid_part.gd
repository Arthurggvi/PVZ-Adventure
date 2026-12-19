## Native source plate with solid sidewalls, independent XYZ rotation, and bridge contact.
extends Node2D
var art:Texture2D
var hull:PackedVector2Array
var uv:PackedVector2Array
var order:PackedInt32Array
var source_id:String
var floor_y:float
var origin:Vector2
var v:Vector3
var spin:Vector3
var orientation:Vector3=Vector3.ZERO
var drift:Vector3=Vector3.ZERO
var thickness:float
var elapsed:float=0.
var heat:float=1.
var settled:bool=false
var touched:bool=false
var impact:float=-100.
func rnd(s:float)->float:return fposmod(sin(s*127.1+311.7)*43758.5453,1.)
func setup(r:Dictionary,rig:RefCounted,c:Vector2,amp:float,seed:float)->bool:
	source_id=r.id;art=rig.textures[r.layer]
	origin=rig.map_point(r.layer,Vector2(r.center[0],r.center[1]))
	global_position=origin;floor_y=rig.foot.y
	for xy:Array in r.points:
		var p:=Vector2(xy[0],xy[1]);uv.append(p);hull.append(rig.map_point(r.layer,p)-origin)
	order=Geometry2D.triangulate_polygon(hull)
	if order.is_empty():return false
	thickness=maxf(2.4,float(r.thickness)*rig.body.global_scale.x)
	var dir:Vector2=(origin-c).normalized()
	if dir.length_squared()<.01:dir=Vector2.LEFT
	dir=(dir*.62+Vector2(-.50,-.18)+Vector2.from_angle(seed*2.399)*.34).normalized()
	var speed:float=(140.+rnd(seed+4.)*170.)*amp
	var initial:Vector2=dir*speed+rig.velocity*.13
	v=Vector3(initial.x,initial.y-90.*amp,lerpf(-110.,210.,rnd(seed+6.)))
	spin=Vector3(lerpf(-7.,7.,rnd(seed+2.)),lerpf(-9.,9.,rnd(seed+5.)),lerpf(-9.,9.,rnd(seed+9.)))
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return true
func _support(rotation3:Basis)->float:
	var low:float=-1000.
	for p:Vector2 in hull:
		var q:Vector3=rotation3*Vector3(p.x,p.y,thickness*.5)
		low=maxf(low,q.y)
	return low
func advance(dt:float)->void:
	elapsed+=dt
	if not settled:
		var before:float=global_position.y
		v+=Vector3(-18.,510.,0.)*dt;v*=exp(-dt*.65)
		drift+=v*dt;orientation+=spin*dt;spin*=exp(-dt*.45)
		global_position=origin+Vector2(drift.x,drift.y)
		var low:float=_support(Basis.from_euler(orientation))
		if global_position.y+low>=floor_y and v.y>0.:
			drift.y=floor_y-low-origin.y;global_position.y=floor_y-low
			if not touched:impact=elapsed;touched=true
			v.y*=-.24;v.x*=.54;v.z*=.32;spin*=.49
			if absf(v.y)<21. and absf(v.x)<14.:
				settled=true;v=Vector3.ZERO;spin=Vector3.ZERO
	heat=exp(-elapsed*.82)
	queue_redraw()
func _draw()->void:
	if art==null:return
	var rot:=Basis.from_euler(orientation)
	var factor:float=1./maxf(.58,1.+drift.z/950.)
	var front:=PackedVector2Array();var back:=PackedVector2Array()
	for p:Vector2 in hull:
		var a:Vector3=rot*Vector3(p.x,p.y,-thickness*.5)
		var b:Vector3=rot*Vector3(p.x,p.y,thickness*.5)
		front.append(Vector2(a.x,a.y)*factor);back.append(Vector2(b.x,b.y)*factor)
	var normal:Vector3=rot*Vector3(0.,0.,-1.)
	var light:float=.26+.58*maxf(0.,normal.dot(Vector3(-.45,-.34,-.82).normalized()))+heat*.44
	var shadow_y:float=floor_y-global_position.y
	draw_set_transform(Vector2(0.,shadow_y),0.,Vector2(1.,.20))
	draw_circle(Vector2.ZERO,clampf(sqrt(float(hull.size()))*4.,5.,12.),Color(.008,.006,.012,.23/(1.+maxf(0.,shadow_y)*.015)))
	draw_set_transform(Vector2.ZERO)
	draw_colored_polygon(back,Color(.13+heat*.10,.11+heat*.15,.17+heat*.24))
	for i:int in range(hull.size()):
		var j:int=(i+1)%hull.size()
		var e:Vector2=hull[j]-hull[i]
		var n:Vector3=rot*Vector3(e.y,-e.x,0.).normalized()
		var k:float=.19+.62*absf(n.dot(Vector3(-.45,-.34,-.82)))
		draw_colored_polygon(PackedVector2Array([front[i],front[j],back[j],back[i]]),Color(k*.66+heat*.10,k*.72+heat*.19,k*.86+heat*.42))
		draw_line(front[i],front[j],Color(.49,.78,1.,heat*.88),1.0,true)
	if normal.z<=0.:
		var col:=Color(light,light*.97,light+heat*.23)
		for i:int in range(0,order.size(),3):
			var a:int=order[i];var b:int=order[i+1];var c:int=order[i+2]
			draw_polygon(PackedVector2Array([front[a],front[b],front[c]]),PackedColorArray([col,col,col]),PackedVector2Array([uv[a],uv[b],uv[c]]),art)
