## Fixed-budget event-driven fragments. Major structures never respawn.
extends RefCounted
const CollapseDepthProjection=preload("res://tests/adventure/john_phase2_preview/collapse/depth_projection.gd")
var _particles:Array[Dictionary]=[]
var _cap:int=76
var _max_live:int=0
var emitted:int=0
var dropped:int=0
var _serial:int=0
func setup(low:bool)->void:_cap=42 if low else 76
func _push(item:Dictionary)->void:
	if _particles.size()>=_cap:
		dropped+=1;return
	_particles.append(item);emitted+=1;_max_live=maxi(_max_live,_particles.size())
## Secondary pieces retain the material colour/texture of their source structure.
func release(row:Dictionary,t:float,full:bool)->void:
	var origin:Vector2=CollapseDepthProjection.release_center(row) if full else row.hinge
	var count:int=12 if full else 4
	for i:int in range(count):
		_serial+=1
		var s:float=float(_serial)*17.81+float(row.id)*41.
		var u:float=CollapseDepthProjection.rand(s)
		var kind:int=0 if i<count/2 else (1 if i%3!=0 else 2)
		var anchor:Vector2=row.poly[i%row.poly.size()].lerp(row.center,.35)
		_push({"birth":t+CollapseDepthProjection.rand(s+3.)*.32,"life":lerpf(2.8,5.4,u) if kind==0 else lerpf(1.4,3.6,u),
			"origin":origin+Vector2(CollapseDepthProjection.rand(s+1.)-.5,CollapseDepthProjection.rand(s+2.)-.5)*(38. if full else 12.),
			"depth":float(row.depth)+.05,"seed":s,"kind":kind,"side":float(row.handed),
			"source":anchor,"size":lerpf(11.,32.,u) if kind==0 else lerpf(5.,18.,u),"near":bool(row.near)})
## Continuous low-volume far-wall shedding from defined seams. No repeating whole building.
func shed(anchor:Vector2,t:float,seed:float,side:float)->void:
	for i:int in range(3):
		var s:float=seed+float(i)*7.1
		_push({"birth":t+float(i)*.12,"life":3.0+CollapseDepthProjection.rand(s)*2.4,
			"origin":anchor+Vector2(CollapseDepthProjection.rand(s+4.)-.5,CollapseDepthProjection.rand(s+8.)-.5)*28.,
			"depth":.64+CollapseDepthProjection.rand(s+2.)*.50,"seed":s,"kind":0 if i==0 else 1,"side":side,
			"source":anchor,"size":6.+CollapseDepthProjection.rand(s+6.)*11.,"near":false})
func collect(t:float,records:Array[Dictionary])->void:
	for i:int in range(_particles.size()-1,-1,-1):
		var p:Dictionary=_particles[i]
		var age:float=t-float(p.birth)
		if age>=float(p.life):_particles.remove_at(i);continue
		if age<0.:continue
		var r:Dictionary=CollapseDepthProjection.fall(p.origin,float(p.depth),age,float(p.life),float(p.side),float(p.seed))
		r.kind=p.kind;r.source=p.source;r.size=p.size;r.seed=p.seed
		r.roll=float(p.side)*(age*1.8+age*age*.29)+float(p.seed)
		r.alpha*=smoothstep(0.,.12,age)
		r.weights=CollapseDepthProjection.weights(r,bool(p.near))
		r.direction=(CollapseDepthProjection.HOLE-Vector2(r.pos)).normalized()
		records.append(r)
func report()->void:print("COLLAPSE_POOL peak=",_max_live," cap=",_cap," emitted=",emitted," dropped=",dropped)

