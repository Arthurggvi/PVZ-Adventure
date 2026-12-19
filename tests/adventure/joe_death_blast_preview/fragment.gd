## 带厚度的源原画金属板碎片，使用独立三维角动量和桥面碰撞。
extends Node2D
var art:Texture2D
var outline:PackedVector2Array
var tex_uv:PackedVector2Array
var triangles:PackedInt32Array
var velocity:Vector3
var drift:Vector3
var angles:Vector3=Vector3.ZERO
var omega:Vector3
var thickness:float
var life:float
var age:float=0.
var origin:Vector2
var floors:PackedFloat32Array
var heat:float=1.
var rand_id:float
var landed:bool=false
func setup(row:Dictionary,rig:RefCounted,centre:Vector2,axis:Vector2,amp:float,seed:float,ground:PackedFloat32Array)->bool:
	rand_id=seed;art=rig.textures[row.layer];floors=ground
	var centre_uv:=Vector2(row.center[0],row.center[1])
	origin=rig.map_point(row.layer,centre_uv);global_position=origin
	for xy:Array in row.points:
		var uv:=Vector2(xy[0],xy[1])
		tex_uv.append(uv);outline.append(rig.map_point(row.layer,uv)-origin)
	triangles=Geometry2D.triangulate_polygon(outline)
	if triangles.is_empty():return false
	var extent:float=0.
	for q:Vector2 in outline:extent=maxf(extent,q.length())
	thickness=maxf(2.8,float(row.thickness)*rig.body.global_scale.x*1.22)
	var outward:Vector2=(origin-centre).normalized()
	if outward.length_squared()<.01:outward=axis
	var n:Vector2=(outward*.72+axis*.54+Vector2.from_angle(seed*2.399)*.43).normalized()
	var v:float=lerpf(675.,260.,clampf(extent/27.,0.,1.))*amp
	velocity=Vector3(n.x*v,n.y*v-70.*amp,(_rand(seed+6.)-.5)*330.*amp)
	omega=Vector3((_rand(seed+3.)-.5)*17.,(_rand(seed+8.)-.5)*22.,(_rand(seed+9.)-.5)*19.)
	life=1.75+_rand(seed+12.)*.90
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	z_index=3963
	return true
func _rand(s:float)->float:return fposmod(sin(s*127.1+311.7)*43758.5453,1.)
func advance(delta:float)->void:
	age+=delta
	if age>=life:queue_free();return
	var before:Vector2=global_position
	velocity+=Vector3(-30.,530.,0.)*delta
	velocity*=exp(-.46*delta)
	drift+=velocity*delta
	global_position=origin+Vector2(drift.x,drift.y)
	angles+=omega*delta;omega*=exp(-.65*delta)
	# 对真实桥面接触后反弹，不向黑洞牵引。
	if velocity.y>0. and global_position.x>0. and global_position.x<1170.:
		for floor_y:float in floors:
			if before.y<floor_y-4. and global_position.y>=floor_y-4.:
				drift.y=floor_y-4.-origin.y;global_position.y=floor_y-4.
				velocity.y*=-.32;velocity.x*=.60;omega*=.55
				landed=absf(velocity.y)<35.
				break
	heat=exp(-age*3.9);queue_redraw()
func _draw()->void:
	if art==null or age>=life:return
	var rotation3:=Basis.from_euler(angles)
	var fade:float=1.-smoothstep(life-.34,life,age)
	var factor:float=1./maxf(.56,1.+drift.z/900.)
	var face_a:=PackedVector2Array();var face_b:=PackedVector2Array()
	for p:Vector2 in outline:
		var a:Vector3=rotation3*Vector3(p.x,p.y,-thickness*.5)
		var b:Vector3=rotation3*Vector3(p.x,p.y,thickness*.5)
		face_a.append(Vector2(a.x,a.y)*factor);face_b.append(Vector2(b.x,b.y)*factor)
	var normal:Vector3=rotation3*Vector3(0.,0.,-1.)
	var lit:float=.39+.61*maxf(0.,normal.dot(Vector3(-.40,-.5,-.76).normalized()))
	# 背板和每条侧壁有实体厚度和不同反光，不翻成一张纸片。
	var tint:=Color(.32+heat*.26,.26+heat*.09,.23+heat*.055,fade)
	draw_colored_polygon(face_b,tint)
	for i:int in range(outline.size()):
		var j:int=(i+1)%outline.size()
		var edge:Vector2=outline[j]-outline[i]
		var nn:Vector3=rotation3*Vector3(edge.y,-edge.x,0.).normalized()
		var k:float=.25+.65*absf(nn.dot(Vector3(-.4,-.5,-.76)))
		var quad:=PackedVector2Array([face_a[i],face_a[j],face_b[j],face_b[i]])
		draw_colored_polygon(quad,Color(k*.81+heat*.24,k*.70+heat*.075,k*.64,fade))
		draw_line(face_a[i],face_a[j],Color(.96,.70,.36,fade*heat*.86),.95,true)
	if normal.z<.04:
		var color:=Color(lit+heat*.42,lit*.89+heat*.15,lit*.79+heat*.04,fade)
		for i:int in range(0,triangles.size(),3):
			var a:int=triangles[i];var b:int=triangles[i+1];var c:int=triangles[i+2]
			draw_polygon(PackedVector2Array([face_a[a],face_a[b],face_a[c]]),PackedColorArray([color,color,color]),
				PackedVector2Array([tex_uv[a],tex_uv[b],tex_uv[c]]),art)
