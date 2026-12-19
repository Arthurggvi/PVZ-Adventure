## Articulated elevated metro: one schedule per line, each bogie sampled
## on the rail centreline, each car aligned to its own two bogie positions.
## All render halves and shutter samples share the same physical pose.
extends RefCounted

const Layout := preload("res://scripts/adventure/midnight_city/foreground_precinct_layout.gd")
const SPLIT_Z: float = -80.0
const CAR_OFFSET: float = 3.49
const AXLE_OFFSET: float = 1.86
const CAR_HALF: float = 3.33
var _groups: Array[Dictionary] = []
var _routes: Array[Dictionary] = []
var _overhead: Array[Dictionary] = []
var _lamps: Array[Dictionary] = []
var _active: int = 0

func _vec(v: Array) -> Vector3:
	return Vector3(float(v[0]),float(v[1]),float(v[2]))

func _schedule(length: float,central: bool) -> Array[Dictionary]:
	var ends: Array[float]=[8.2]
	if central:ends.append(length*.5)
	ends.append(length-8.2)
	var sequence: Array[float]=ends.duplicate()
	for i: int in range(ends.size()-2,-1,-1):sequence.append(ends[i])
	var result: Array[Dictionary]=[]
	for i: int in range(sequence.size()-1):
		var a: float=sequence[i]
		var b: float=sequence[i+1]
		var hold: float=2.8 if central and absf(a-length*.5)<.1 else 2.6
		var direction: float=signf(b-a)
		result.append({"a":a,"b":a,"duration":hold,"direction":direction})
		# Preserve a finite acceleration and independent service time.
		result.append({"a":a,"b":b,"duration":maxf(4.,absf(b-a)/12.0),"direction":direction})
	return result

func configure() -> void:
	_routes.clear()
	for data: Dictionary in Layout.ROUTES:
		var points:=PackedVector3Array()
		var distances:=PackedFloat32Array()
		for point: Array in data["points"]:points.append(_vec(point))
		for d: float in data["dist"]:distances.append(d)
		var schedule:=_schedule(float(data["length"]),bool(data["central"]))
		var total:=0.0
		for leg: Dictionary in schedule:total+=float(leg["duration"])
		_routes.append({"id":data["id"],"points":points,"dist":distances,
			"schedule":schedule,"cycle":total,"phase":float(data["phase"])})

func _pair(part: Node3D,mesh: Mesh,materials: Array,label: String) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D]=[]
	for i: int in range(2):
		var node:=MeshInstance3D.new()
		node.name=label+("_Far" if i==0 else "_Near")
		node.mesh=mesh
		node.material_override=materials[i]
		node.layers=2 if i==0 else 8
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=85.0
		node.set_meta("physical_velocity_mps",Vector3.ZERO)
		node.set_meta("physical_yaw_rate",0.0)
		part.add_child(node)
		nodes.append(node)
	return nodes

## The four meshes share the same material family, with only head/tail and
## complementary clip variants. There are no per-frame resource allocations.
func build(part: Node3D,meshes: Dictionary,front: Array,rear: Array,glass: Array) -> void:
	for route: Dictionary in _routes:
		var cars: Array[Dictionary]=[]
		for sign_value: float in [-1.,1.]:
			var id: String="Rail_"+String(route["id"])+"_"+str(int(sign_value))
			var bogies: Array=[]
			for j: int in range(2):
				bogies.append(_pair(part,meshes[Layout.TRAIN_BOGIE],rear,id+"_Axle"+str(j)))
			cars.append({"sign":sign_value,"body":_pair(part,meshes[Layout.TRAIN_BODY],rear,id+"_Body"),
				"glass":_pair(part,meshes[Layout.TRAIN_GLASS],glass,id+"_Glass"),"bogies":bogies})
		_groups.append({"part":part,"route":route,"cars":cars,
			"joint":_pair(part,meshes[Layout.TRAIN_JOINT],rear,"Rail_"+String(route["id"])+"_Joint"),
			"front":front,"rear":rear})
	advance(0.0)

func _sample(route: Dictionary,s: float) -> Dictionary:
	var points: PackedVector3Array=route["points"]
	var distances: PackedFloat32Array=route["dist"]
	s=clampf(s,0.,distances[-1])
	var lo:=0
	var hi:=distances.size()-1
	while hi-lo>1:
		var mid: int=(lo+hi)>>1
		if distances[mid]<=s:lo=mid
		else:hi=mid
	var q:=clampf((s-distances[lo])/maxf(.0001,distances[hi]-distances[lo]),0.,1.)
	var tangent: Vector3=(points[mini(hi+1,points.size()-1)]-points[maxi(lo-1,0)]).normalized()
	return {"p":points[lo].lerp(points[hi],q),"direction":tangent}

func _motion(route: Dictionary,clock: float) -> Dictionary:
	var time:=fposmod(clock+float(route["phase"]),float(route["cycle"]))
	var schedule: Array=route["schedule"]
	for leg: Dictionary in schedule:
		var d: float=leg["duration"]
		if time<=d:
			var u:=clampf(time/d,0.,1.)
			var a: float=leg["a"]
			var b: float=leg["b"]
			return {"s":lerpf(a,b,u*u*(3.-2.*u)),"rate":(b-a)*6.*u*(1.-u)/d,
				"direction":leg["direction"]}
		time-=d
	return {"s":schedule[0]["a"],"rate":0.,"direction":schedule[0]["direction"]}

func _car_pose(route: Dictionary,s: float,sign_value: float) -> Dictionary:
	var center:=s+sign_value*CAR_OFFSET
	var a:=_sample(route,center-AXLE_OFFSET)
	var b:=_sample(route,center+AXLE_OFFSET)
	var p: Vector3=((a["p"] as Vector3)+(b["p"] as Vector3))*.5
	var t: Vector3=((b["p"] as Vector3)-(a["p"] as Vector3)).normalized()*sign_value
	return {"p":p,"direction":t,"axles":[a,b]}

func _yaw(t: Vector3) -> float:
	return atan2(-t.z,t.x)

func _apply(nodes: Array,part: Node3D,p: Vector3,t: Vector3,velocity: Vector3,
	yaw_rate: float,half_length: float,half_width: float,scale_x: float=1.0,materials: Array=[]) -> void:
	var active:=absf(part.position.x+p.x)<220.
	var angle:=_yaw(t)
	var extent_z:=absf(t.z)*half_length+absf(t.x)*half_width+.65
	for i: int in range(2):
		var node: MeshInstance3D=nodes[i]
		node.visible=active and (p.z-extent_z<SPLIT_Z if i==0 else p.z+extent_z>=SPLIT_Z)
		if not active and node.has_meta("pose_initialized"):continue
		node.position=p
		node.set_meta("pose_initialized",true)
		node.rotation.y=angle
		node.scale.x=scale_x
		node.set_meta("physical_velocity_mps",velocity)
		node.set_meta("physical_yaw_rate",yaw_rate)
		if not materials.is_empty() and node.material_override!=materials[i]:
			node.material_override=materials[i]

func advance(clock: float) -> void:
	_overhead.clear()
	_lamps.clear()
	_active=0
	var states: Dictionary={}
	for route: Dictionary in _routes:states[route["id"]]=_motion(route,clock)
	for group: Dictionary in _groups:
		var part: Node3D=group["part"]
		var route: Dictionary=group["route"]
		var state: Dictionary=states[route["id"]]
		var s: float=state["s"]
		var rate: float=state["rate"]
		var moving:=_sample(route,s)
		var train_center: Vector3=moving["p"]
		var close:=absf(part.position.x+train_center.x)<220.
		if close:_active+=1
		var ends: Array[Vector3]=[]
		for car: Dictionary in group["cars"]:
			var sign_value: float=car["sign"]
			var pose:=_car_pose(route,s,sign_value)
			var p: Vector3=pose["p"]
			var t: Vector3=pose["direction"]
			var future:=_car_pose(route,s+rate*.01,sign_value)
			var velocity:=((future["p"] as Vector3)-p)*100.
			var yaw_rate:=angle_difference(_yaw(t),_yaw(future["direction"]))*100.
			var materials: Array=group["front"] if sign_value==float(state["direction"]) else group["rear"]
			_apply(car["body"],part,p,t,velocity,yaw_rate,CAR_HALF,1.43,1.,materials)
			_apply(car["glass"],part,p,t,velocity,yaw_rate,CAR_HALF,1.43)
			var axles: Array=pose["axles"]
			for j: int in range(2):
				var a: Dictionary=axles[j]
				var ap: Vector3=a["p"]
				var tangent: Vector3=a["direction"]
				_apply(car["bogies"][j],part,ap,tangent,tangent*rate,0.,.68,1.0)
			ends.append(p-t*3.30)
			if close:
				var world_p:=part.global_position+p
				# A tight underbody projection; only the actual moving cars
				# contribute extra shadow beyond the static track.
				_overhead.append({"p":Vector2(world_p.x,world_p.z),"axis":Vector2(t.x,t.z),
					"half":Vector2(3.28,1.37),"bottom":p.y+.39,"strength":.34})
				# Physical cabin window on the side facing the road.
				var n:=Vector3(-t.z,0.,t.x)
				if n.z>0.:n=-n
				var lamp:=world_p+n*1.40+Vector3.UP*2.25
				var d:=lamp.distance_to(Vector3(-2.,2.,-55.))
				if d<42.:
					_lamps.append({"pos":lamp,"fade":1.-smoothstep(20.,42.,d),"distance":d,"normal":n})
		var axis: Vector3=(ends[1]-ends[0]).normalized()
		if axis.length_squared()<.001:axis=moving["direction"]
		var gap:=maxf(.055,ends[0].distance_to(ends[1]))
		_apply(group["joint"],part,(ends[0]+ends[1])*.5,axis,(moving["direction"] as Vector3)*rate,
			0.,gap*.5,.82,gap)

func overhead() -> Array[Dictionary]:
	return _overhead

func nearest_light() -> Dictionary:
	var result: Dictionary={}
	var best:=INF
	for lamp: Dictionary in _lamps:
		if float(lamp["distance"])<best:
			best=lamp["distance"]
			result=lamp
	return result

func diagnostics() -> Dictionary:
	return {"routes":_routes.size(),"instances":_groups.size(),"visible":_active,
		"independent_bogies":4,"assets":Layout.COUNTS}

func release() -> void:
	_groups.clear()
	_routes.clear()
	_overhead.clear()
	_lamps.clear()
