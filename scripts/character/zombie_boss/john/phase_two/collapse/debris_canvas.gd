## Batched original-art faces plus dimensional sides, rupture sparks and hot dust.
## Three instances of this renderer share one frame of projected debris data.
extends Node2D
const CollapseDepthProjection=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
const ART_SIZE:=Vector2(1536.,768.)
const Batch=preload("res://scripts/character/zombie_boss/john/aa_canvas_batch.gd")
var _batch:Batch=Batch.new()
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
	_batch.face(poly,tri,color)
func _texture_face(poly:PackedVector2Array,uv:PackedVector2Array,tri:PackedInt32Array,color:Color,tex:Texture2D)->void:
	_batch.face(poly,tri,color,tex,uv)

## [param r] 为本帧共享碎片记录；[param offset_z] 为原厚度面。
static func major_vertices(r:Dictionary,offset_z:float)->PackedVector2Array:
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
## Directional heat and fragments stream from a falling industrial mass,
## projected behind it in its own depth pass, never a circular burst.
func _falling_heat(r:Dictionary,alpha:float)->void:
	var flow:Vector2=r.flow
	if flow.length_squared()<.001:return
	var p:Vector2=r.pos
	var side:Vector2=flow.orthogonal()
	var size:float=float(r.scale)
	var age:float=float(r.age)
	var u:float=float(r.u)
	var gain:float=alpha*smoothstep(.08,.28,age)*(1.-smoothstep(.78,1.,u))
	# Place heat across the length of the actual falling deck, not a point
	# at its centre. Streaks remain behind the projected solid face.
	var row:Dictionary=r.row
	var span:float=clampf(Vector2(row.poly[1]-row.poly[0]).length()*.145,55.,100.)*size
	for j:int in range(5):
		var n:float=float(j-2)
		var length:float=(105.+36.*absf(n)+128.*smoothstep(.14,.65,u))*size
		var origin:Vector2=p+side*n*span
		var tail:Vector2=origin-flow*length+side*sin(age*4.1+n)*span*.22
		var width:float=(6.+4.*(1.-absf(n)*.25))*size
		var hot:=Color(1.,.32,.045,gain*.42)
		var poly:=PackedVector2Array([origin-side*width,origin+side*width,tail+side*width*.12,tail-side*width*.12])
		_batch.polygon(poly,PackedColorArray([hot,hot,Color(1.,.24,.04,0.),Color(1.,.24,.04,0.)]))
		_batch.line(tail.lerp(origin,.18),origin,Color(1.,.58,.12,gain*.73),maxf(.8,width*.34))
		_batch.line(tail.lerp(origin,.61),origin,Color(1.,.90,.52,gain*.88),maxf(.6,width*.12))
func _major(r:Dictionary,alpha:float)->void:
	var row:Dictionary=r.row
	if bool(r.get("surge",false)):_falling_heat(r,alpha)
	var face:PackedVector2Array=r.get("projected_face",PackedVector2Array()) # 正式合成器已共享投影。
	var back:PackedVector2Array=r.get("projected_back",PackedVector2Array()) # 与前面同帧的厚度面。
	if face.is_empty():face=major_vertices(r,0.) # 独立美术预览仍保留原入口。
	if back.is_empty():back=major_vertices(r,15.+float(int(row.id)%3)*7.)
	var heat:float=r.heat
	var tint:float=lerpf(.96,.72,smoothstep(.4,2.8,float(r.depth)))
	var c:=Color(tint+heat*.20,tint*.85+heat*.10,tint*.74,alpha)
	if bool(r.get("surge",false)):c=Color(tint+heat*.34,tint*.92+heat*.16,tint*.76,alpha)
	# Thick material face. Far sides are cooler, exposed rims carry furnace light.
	for i:int in range(face.size()):
		var k:int=(i+1)%face.size()
		var q:=PackedVector2Array([back[i],back[k],face[k],face[i]])
		if absf((q[1]-q[0]).cross(q[3]-q[0]))>0.04:
			_solid(q,PackedInt32Array([0,1,2,0,2,3]),Color(.23+heat*.28,.105+heat*.10,.065,alpha))
			_batch.line(back[i],back[k],Color(.67,.29,.105,alpha*.55),maxf(.6,float(r.scale)*2.0))
	if int(r.kind)==4:
		# Use the actual deck texture/alpha in a separate material batch.
		# A dark back face makes thick structural mass legible against the bright disk.
		var side_color:=Color(.19,.075,.032,alpha*.92)
		_solid(back,row.triangles,side_color)
		_texture_face(face,row.uv,row.triangles,c,deck_art)
		for j:int in range(face.size()):
			var k:int=(j+1)%face.size()
			var hot_edge:bool=bool(r.get("surge",false))
			_batch.line(face[j],face[k],Color(1.,.63 if hot_edge else .53,.24 if hot_edge else .18,alpha*(.58+heat*.32 if hot_edge else .38+heat*.33)),maxf(.8,float(r.scale)*(2.55 if hot_edge else 1.7)))
	else:_emit_face(face,row.uv,row.triangles,c)
	if r.hinged:
		var a:Vector2=row.hinge
		var b:Vector2=face[0]
		var hanging:float=smoothstep(.0,.9,float(r.age)/float(row.hold))
		var cable:=PackedVector2Array([a,a.lerp(b,.35)+Vector2(4.,8.)*hanging,a.lerp(b,.70)+Vector2(-5.,12.)*hanging,b])
		_batch.polyline_layers(cable,[Color(.11,.052,.038,alpha),Color(.78,.37,.13,alpha*.8)],[3.5,1.1])
		_halo(a,Vector2(24.,19.)*(.6+hanging),Color(1.,.40,.07,alpha*.80*hanging))
		for j:int in range(8):
			var seed:float=float(j)*29.7+floor(clock*11.)+float(row.id)
			var v:=Vector2.from_angle(CollapseDepthProjection.rand(seed)*TAU)
			_batch.line(a+v*5.,a+v*(12.+CollapseDepthProjection.rand(seed+1.)*37.)*hanging,Color(1.,.71,.27,alpha*.7*hanging),1.2)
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
	_batch.line(v[0],v[1],Color(1.,.43,.11,alpha*(.40+heat*.46)),maxf(.6,s*.12))
	if bool(r.get("surge",false)):
		var flow:Vector2=r.flow
		_batch.line(center-flow*s*3.1,center,Color(1.,.36,.08,alpha*.30),maxf(.7,s*.09))
		_batch.line(center-flow*s*1.5,center,Color(1.,.73,.25,alpha*.67),maxf(.6,s*.045))
func _halo(p:Vector2,size:Vector2,c:Color)->void:
	_batch.textured_rect(glow,Rect2(p-size,size*2.),c)
func _dust(r:Dictionary,alpha:float)->void:
	var p:Vector2=r.pos
	var s:float=maxf(1.,float(r.size)*float(r.scale))
	var heat:float=r.heat
	var direction:Vector2=r.direction
	if int(r.kind)==1:
		var len:float=(8.+s*1.8)*(1.+float(r.tide)*2.1)
		if bool(r.get("surge",false)):
			direction=r.flow;len*=1.65
		_batch.line(p-direction*len,p,Color(1.,.28+heat*.45,.055,alpha*.70),maxf(.75,s*.17))
		_batch.line(p-direction*len*.32,p,Color(1.,.84,.43,alpha*.75),maxf(.65,s*.07))
	else:
		_halo(p,Vector2.ONE*(s*1.8+5.),Color(.54,.21,.095,alpha*.18))
func _draw()->void:
	var started:int=Time.get_ticks_usec() if _fx_profile_enabled else 0
	if art==null:return
	_batch.begin(self)
	_pts.clear();_colors.clear();_idx.clear();_uv.clear();_count=0
	for r:Dictionary in records:
		var alpha:float=float(r.alpha)*_weight(r)
		if alpha<.008:continue
		if int(r.kind)==3 or int(r.kind)==4:_major(r,alpha)
		elif int(r.kind)==0:_shard(r,alpha)
	# One textured submission per depth layer (all source polygons and shards).
	if not _idx.is_empty():
		_batch.triangles(_pts,_idx,_colors,art,_uv)
	for r:Dictionary in records:
		var alpha:float=float(r.alpha)*_weight(r)
		if alpha<.008:continue
		if int(r.kind)==1 or int(r.kind)==2:_dust(r,alpha)
		elif int(r.kind)>=3 and float(r.tide)>.15:
			_halo(r.pos,Vector2.ONE*(12.+float(r.scale)*34.),Color(1.,.38,.09,alpha*float(r.tide)*.36))
	_batch.end()
	if _fx_profile_enabled:_record_fx_time(started)

## Optional scene-owned probe, active only in explicit benchmark runs.
var _fx_profile_enabled:bool="--profile-furnace-fx" in OS.get_cmdline_user_args()
func _record_fx_time(started:int)->void:
	var elapsed:int=Time.get_ticks_usec()-started
	var game:MainGameManager=Global.main_game
	if not is_instance_valid(game):return
	var director:Node=game.get_node_or_null("FurnaceDirector")
	if not is_instance_valid(director):return
	var profile:Node=director.get("_cpu_profile")
	if is_instance_valid(profile):profile.record(&"john_collapse_draw",elapsed)
