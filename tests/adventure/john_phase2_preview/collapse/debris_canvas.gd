## Batched original-art faces plus dimensional sides, rupture sparks and hot dust.
## Three instances of this renderer share one frame of projected debris data.
extends Node2D
const CollapseDepthProjection=preload("res://tests/adventure/john_phase2_preview/collapse/depth_projection.gd")
const ART_SIZE:=Vector2(1536.,768.)
var art:Texture2D
var deck_art:Texture2D
var glow:GradientTexture2D
var records:Array[Dictionary]=[]
var channel:int=0
var clock:float=0.
var _pts:=PackedVector2Array()
var _uv:=PackedVector2Array()
var _colors:=PackedColorArray()
var _idx:=PackedInt32Array()
var _count:int=0

func setup(source:Texture2D,pass_index:int,deck:Texture2D)->void:
	art=source;deck_art=deck;channel=pass_index
	var grad:=Gradient.new()
	grad.offsets=PackedFloat32Array([0.,.25,.62,1.])
	grad.colors=PackedColorArray([Color(1,1,1,.9),Color(1,1,1,.54),Color(1,1,1,.12),Color(1,1,1,0)])
	glow=GradientTexture2D.new();glow.gradient=grad;glow.width=64;glow.height=64
	glow.fill=GradientTexture2D.FILL_RADIAL;glow.fill_from=Vector2(.5,.5);glow.fill_to=Vector2(1.,.5)
func present(items:Array[Dictionary],t:float)->void:
	records=items;clock=t;queue_redraw()
func _weight(r:Dictionary)->float:return float(r.weights[channel])
func _emit_face(poly:PackedVector2Array,uvs:PackedVector2Array,tri:PackedInt32Array,color:Color)->void:
	var offset:int=_pts.size()
	_pts.append_array(poly);_uv.append_array(uvs)
	for j:int in range(poly.size()):_colors.append(color)
	for i:int in tri:_idx.append(offset+i)
	_count+=1

## CollapseDepthProjection a physical rectangular-thickness cross section with camera foreshortening.
## Draw stable source triangles. Deformed quads need not remain convex, so
## never ask the renderer to re-triangulate them after perspective/tidal strain.
func _solid(poly:PackedVector2Array,tri:PackedInt32Array,color:Color)->void:
	var colors:=PackedColorArray()
	for i:int in range(poly.size()):colors.append(color)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),tri,poly,colors,
		PackedVector2Array(),PackedInt32Array(),PackedFloat32Array())
func _texture_face(poly:PackedVector2Array,uv:PackedVector2Array,tri:PackedInt32Array,color:Color,tex:Texture2D)->void:
	var colors:=PackedColorArray()
	for i:int in range(poly.size()):colors.append(color)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),tri,poly,colors,uv,
		PackedInt32Array(),PackedFloat32Array(),tex.get_rid())

func _major_vertices(r:Dictionary,offset_z:float)->PackedVector2Array:
	var row:Dictionary=r.row
	var result:=PackedVector2Array()
	var basis:=Basis.from_euler(Vector3(float(r.pitch),float(r.yaw),0.))
	var toward:Vector2=(CollapseDepthProjection.HOLE-Vector2(r.pos)).normalized()
	var angle:float=r.roll
	for point:Vector2 in row.poly:
		var off:Vector2=point-row.center
		var v:Vector3=basis*Vector3(off.x,off.y,offset_z)
		var proj:float=1./maxf(.65,1.+v.z*.0020*float(r.scale))
		var q:Vector2=Vector2(v.x,v.y).rotated(angle)*float(r.scale)*proj
		# The late tidal strain stretches along the capture direction, not the screen x-axis.
		q+=toward*q.dot(toward)*float(r.tide)*2.6
		result.append(Vector2(r.pos)+q)
	return result
func _major(r:Dictionary,alpha:float)->void:
	var row:Dictionary=r.row
	var face:PackedVector2Array=_major_vertices(r,0.)
	var back:PackedVector2Array=_major_vertices(r,15.+float(int(row.id)%3)*7.)
	var heat:float=r.heat
	var tint:float=lerpf(.96,.72,smoothstep(.4,2.8,float(r.depth)))
	var c:=Color(tint+heat*.20,tint*.85+heat*.10,tint*.74,alpha)
	# Thick material face. Far sides are cooler, exposed rims carry furnace light.
	for i:int in range(face.size()):
		var k:int=(i+1)%face.size()
		var q:=PackedVector2Array([back[i],back[k],face[k],face[i]])
		if absf((q[1]-q[0]).cross(q[3]-q[0]))>0.04:
			_solid(q,PackedInt32Array([0,1,2,0,2,3]),Color(.23+heat*.28,.105+heat*.10,.065,alpha))
			draw_line(back[i],back[k],Color(.67,.29,.105,alpha*.55),maxf(.6,float(r.scale)*2.0),true)
	if int(r.kind)==4:
		# Use the actual deck texture/alpha in a separate material batch.
		# A dark back face makes thick structural mass legible against the bright disk.
		var side_color:=Color(.19,.075,.032,alpha*.92)
		_solid(back,row.triangles,side_color)
		_texture_face(face,row.uv,row.triangles,c,deck_art)
		for j:int in range(face.size()):
			var k:int=(j+1)%face.size()
			draw_line(face[j],face[k],Color(1.,.53,.18,alpha*(.38+heat*.33)),maxf(.8,float(r.scale)*1.7),true)
	else:_emit_face(face,row.uv,row.triangles,c)
	if r.hinged:
		var a:Vector2=row.hinge
		var b:Vector2=face[0]
		var hanging:float=smoothstep(.0,.9,float(r.age)/float(row.hold))
		var cable:=PackedVector2Array([a,a.lerp(b,.35)+Vector2(4.,8.)*hanging,a.lerp(b,.70)+Vector2(-5.,12.)*hanging,b])
		draw_polyline(cable,Color(.11,.052,.038,alpha),3.5,true)
		draw_polyline(cable,Color(.78,.37,.13,alpha*.8),1.1,true)
		_halo(a,Vector2(24.,19.)*(.6+hanging),Color(1.,.40,.07,alpha*.80*hanging))
		for j:int in range(8):
			var seed:float=float(j)*29.7+floor(clock*11.)+float(row.id)
			var v:=Vector2.from_angle(CollapseDepthProjection.rand(seed)*TAU)
			draw_line(a+v*5.,a+v*(12.+CollapseDepthProjection.rand(seed+1.)*37.)*hanging,Color(1.,.71,.27,alpha*.7*hanging),1.2,true)
func _shard(r:Dictionary,alpha:float)->void:
	var center:Vector2=r.pos
	var s:float=maxf(1.0,float(r.size)*float(r.scale))
	var direction:Vector2=r.direction
	var along:Vector2=Vector2.from_angle(float(r.roll))*s
	var side:Vector2=along.orthogonal()*.43
	var stretch:float=1.+float(r.tide)*2.8
	along+=direction*along.dot(direction)*(stretch-1.)
	var src:Vector2=r.source
	var radius:float=float(r.size)*.60
	var v:=PackedVector2Array([center-along-side,center+along-side*.6,center+along*.7+side,center-along*.8+side*.9])
	var uv:=PackedVector2Array([(src+Vector2(-radius,-radius*.7))/ART_SIZE,(src+Vector2(radius,-radius*.7))/ART_SIZE,
		(src+Vector2(radius,radius*.7))/ART_SIZE,(src+Vector2(-radius,radius*.7))/ART_SIZE])
	var heat:float=r.heat
	_emit_face(v,uv,PackedInt32Array([0,1,2,0,2,3]),Color(.88+heat*.12,.65+heat*.18,.48,alpha))
	draw_line(v[0],v[1],Color(1.,.43,.11,alpha*(.40+heat*.46)),maxf(.6,s*.12),true)
func _halo(p:Vector2,size:Vector2,c:Color)->void:
	draw_texture_rect(glow,Rect2(p-size,size*2.),false,c)
func _dust(r:Dictionary,alpha:float)->void:
	var p:Vector2=r.pos
	var s:float=maxf(1.,float(r.size)*float(r.scale))
	var heat:float=r.heat
	var direction:Vector2=r.direction
	if int(r.kind)==1:
		var len:float=(8.+s*1.8)*(1.+float(r.tide)*2.1)
		draw_line(p-direction*len,p,Color(1.,.28+heat*.45,.055,alpha*.70),maxf(.75,s*.17),true)
		draw_line(p-direction*len*.32,p,Color(1.,.84,.43,alpha*.75),maxf(.65,s*.07),true)
	else:
		_halo(p,Vector2.ONE*(s*1.8+5.),Color(.54,.21,.095,alpha*.18))
func _draw()->void:
	if art==null:return
	_pts.clear();_colors.clear();_idx.clear();_uv.clear();_count=0
	for r:Dictionary in records:
		var alpha:float=float(r.alpha)*_weight(r)
		if alpha<.008:continue
		if int(r.kind)==3 or int(r.kind)==4:_major(r,alpha)
		elif int(r.kind)==0:_shard(r,alpha)
	# One textured submission per depth layer (all source polygons and shards).
	if not _idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),_idx,_pts,_colors,_uv,
			PackedInt32Array(),PackedFloat32Array(),art.get_rid())
	for r:Dictionary in records:
		var alpha:float=float(r.alpha)*_weight(r)
		if alpha<.008:continue
		if int(r.kind)==1 or int(r.kind)==2:_dust(r,alpha)
		elif int(r.kind)>=3 and float(r.tide)>.15:
			_halo(r.pos,Vector2.ONE*(12.+float(r.scale)*34.),Color(1.,.38,.09,alpha*float(r.tide)*.36))

