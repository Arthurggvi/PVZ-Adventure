## Physically-inspired dielectric breakdown: persistent 3D channel graph.
## A bounded branching topology is generated once per discharge, not per frame.
## Leaders travel forward; a conducting path is illuminated by the return stroke.
extends RefCounted

const TriangleCache=preload("triangle_pool.gd")
var pool:RefCounted=TriangleCache.new()
var vertices:=PackedVector2Array()
var uv:=PackedVector2Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()
var catalog:Dictionary={}
var segment_count:int=0
var view_projection:Callable

func clear()->void:
	vertices.clear();uv.clear();colors.clear();indices.clear();segment_count=0

func project(p:Vector3)->Vector2:
	var d:float=1./maxf(.62,1.+p.z/950.)
	return Vector2(600.,330.)+(Vector2(p.x+p.z*.18,p.y-p.z*.28)-Vector2(600.,330.))*d

## The correlated displacement is progressively resolved at smaller scales.
## Coordinates are normalized to the source-target chord; endpoints stay exact.
func _subdivide(a:Vector3,b:Vector3,levels:int,rough:float,rng:RandomNumberGenerator)->PackedVector3Array:
	var points:=PackedVector3Array([a,b])
	for level:int in range(levels):
		var next:=PackedVector3Array()
		var size:float=rough*pow(.53,float(level))
		for i:int in range(points.size()-1):
			var p:Vector3=points[i];var q:Vector3=points[i+1]
			var mid:Vector3=p.lerp(q,rng.randf_range(.43,.57))
			mid.y+=rng.randf_range(-size,size);mid.z+=rng.randf_range(-size,size)
			next.append(p);next.append(mid)
		next.append(points[-1]);points=next
	return points

func _network(seed:int)->Array[Dictionary]:
	if catalog.has(seed):return catalog[seed]
	var rng:=RandomNumberGenerator.new();rng.seed=seed*13581+7291
	var main:PackedVector3Array=_subdivide(Vector3.ZERO,Vector3.RIGHT,5,.085,rng)
	var result:Array[Dictionary]=[{"points":main,"power":1.,"birth":0.,"branch":false}]
	var count:int=5+rng.randi_range(0,3)
	for j:int in range(count):
		var k:int=rng.randi_range(4,27)
		var start:Vector3=main[k]
		var span:float=rng.randf_range(.08,.24)
		var sign_y:float=1. if rng.randf()>.5 else -1.
		var tip:=start+Vector3(minf(span,.99-start.x),sign_y*rng.randf_range(.07,.25),rng.randf_range(-.18,.18))
		var branch:PackedVector3Array=_subdivide(start,tip,3,.045,rng)
		var strength:float=rng.randf_range(.18,.49)
		result.append({"points":branch,"power":strength,"birth":start.x,"branch":true})
		if j%2==0:
			var root:Vector3=branch[4]
			var end:Vector3=root+Vector3(minf(.095,1.-root.x),sign_y*.055,rng.randf_range(-.09,.09))
			result.append({"points":_subdivide(root,end,2,.022,rng),"power":strength*.36,"birth":root.x,"branch":true})
	# Only finite deterministic route/event seeds are cached. No per-frame allocation of graph topology.
	if catalog.size()>384:catalog.clear()
	catalog[seed]=result
	return result

func _world(p:Vector3,a:Vector3,b:Vector3,depth:float,t:float,seed:float)->Vector3:
	var delta:Vector3=b-a
	var xy:=Vector2(delta.x,delta.y)
	var n:Vector2=xy.normalized().orthogonal()
	if n.length_squared()<.001:n=Vector2.UP
	var span:float=maxf(28.,xy.length())
	var end_weight:float=sin(PI*clampf(p.x,0.,1.))
	var flow:float=sin(p.x*9.-t*5.2+seed)*2.8*end_weight
	return a+delta*p.x+Vector3(n.x*(span*p.y+flow),n.y*(span*p.y+flow),
		span*p.z+depth*end_weight)

## Electrical age is in cinematic seconds, deliberately slowed for legibility.
## It describes a single leader/return/decay pulse, not a moving solid line.
func arc(a:Vector3,b:Vector3,age:float,power:float,seed:int,depth:float,clock:float)->void:
	if age<0. or age>.54 or power<.006 or a.distance_to(b)<3.:return
	var length:float=a.distance_to(b)
	var leader_time:float=clampf(length/6800.,.025,.13)
	var back_time:float=leader_time*.62+.012
	var main_born:float=leader_time+back_time
	var base:float=clampf(power,0.,1.6)
	var records:Array[Dictionary]=_network(seed)
	for r:Dictionary in records:
		var ps:PackedVector3Array=r.points
		var strength:float=r.power
		var branch:bool=r.branch
		var pts:=PackedVector2Array();var radiance:=PackedFloat32Array();var widths:=PackedFloat32Array()
		for i:int in range(ps.size()):
			var p:Vector3=ps[i]
			var u:float=clampf(p.x,0.,1.)
			var born:float=u*leader_time
			if branch:born=float(r.birth)*leader_time+(float(i)/maxf(1.,ps.size()-1.))*.045
			var ret:float=leader_time+(1.-u)*back_time
			if branch:ret=main_born+.017+float(i)*.003
			var weak:float=.13*smoothstep(born,born+.016,age)*exp(-maxf(0.,age-born)*6.)
			var pulse:float=0.
			if age>=ret:
				var a0:float=age-ret
				pulse=exp(-a0*20.)*.94+exp(-pow((a0-.088)/.029,2.))*.22
			var k:float=base*strength*(weak+pulse)*(1.-smoothstep(.28,.53,age))
			if branch:k*=lerpf(1.,.18,pow(float(i)/maxf(1.,ps.size()-1.),1.2))
			var p3:Vector3=_world(p,a,b,depth,clock,float(seed)*.71)
			var d:float=1./maxf(.62,1.+p3.z/950.)
			pts.append(view_projection.call(p3) if view_projection.is_valid() else project(p3));radiance.append(k)
			# A tiny hot filament in a much wider, low optical-depth ionized gas.
			# Main/core radius is subpixel-to-2px; halo never becomes an opaque colored tube.
			var spread:float=(5.8+11.5*sqrt(base)*sqrt(strength))*d
			spread*=.80+.20*sin(float(i)*1.7+float(seed))
			widths.append(maxf(2.,spread))
		_strip(pts,radiance,widths,float(seed),strength)

func _strip(p:PackedVector2Array,rad:PackedFloat32Array,widths:PackedFloat32Array,seed:float,strength:float)->void:
	if p.size()<2:return
	var max_power:float=0.
	for q:float in rad:max_power=maxf(max_power,q)
	if max_power<.004:return
	var base:int=vertices.size()
	for i:int in range(p.size()):
		var tangent:Vector2=(p[mini(i+1,p.size()-1)]-p[maxi(i-1,0)]).normalized()
		var side:Vector2=tangent.orthogonal()
		if side.length_squared()<.01:side=Vector2.UP
		var radius:float=widths[i]
		var gain:float=clampf(rad[i]*.55,0.,1.)
		for k:int in range(3):
			vertices.append(p[i]+side*radius*(float(k)-1.))
			uv.append(Vector2(float(i)/maxf(1.,p.size()-1.),float(k)*.5))
			colors.append(Color(gain,fposmod(seed*.137,1.),strength,1.))
		if i>0:
			var j:int=base+(i-1)*3
			for k:int in range(2):indices.append_array(PackedInt32Array([j+k,j+k+3,j+k+1,j+k+1,j+k+3,j+k+4]))
			if rad[i]>.004 or rad[i-1]>.004:segment_count+=1

## Motion-integrated emission from a hot fragment, distinct from a discharge.
func streak(a:Vector2,b:Vector2,power:float,width:float,seed:float)->void:
	if power<.003:return
	var p:=PackedVector2Array([a,a.lerp(b,.55),b])
	var v:=PackedFloat32Array([0.,power*.45,power])
	var w:=PackedFloat32Array([width*.55,width,width])
	_strip(p,v,w,seed,.20)

## Visible charge transport uses the persistent dielectric channel.
## The head travels toward Joe; light fades behind it, never jumps to the target.
func transport(a:Vector3,b:Vector3,phase:float,power:float,seed:int,depth:float,clock:float)->void:
	if power<.01:return
	var path:PackedVector3Array=_network(seed)[0].points
	var points:=PackedVector2Array();var gain:=PackedFloat32Array();var widths:=PackedFloat32Array()
	for i:int in range(path.size()):
		var p:Vector3=path[i]
		var u:float=clampf(p.x,0.,1.)
		var lag:float=phase-u
		var wake:float=exp(-maxf(0.,lag)*8.) if lag>=0. else exp(-pow(lag/.035,2.))
		wake*=smoothstep(.015,.10,phase)*(1.-smoothstep(1.,1.14,phase))
		var hot:float=wake*power
		var pt:Vector3=_world(p,a,b,depth,clock,float(seed)*.71)
		points.append(view_projection.call(pt) if view_projection.is_valid() else project(pt))
		gain.append(hot);widths.append(7.5+11.*sqrt(clampf(hot,0.,1.)))
	_strip(points,gain,widths,float(seed),.82)

func flush(node:CanvasItem)->void:
	if not indices.is_empty():
		pool.submit(node,indices,vertices,colors,uv)
