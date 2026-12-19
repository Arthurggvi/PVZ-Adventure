## V9 structural disaster director. Absolute, one-shot events, not modulo-based scenery.
extends RefCounted
const Catalog=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/structural_catalog.gd")
const CollapseDepthProjection=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
const CollapseDebrisPool=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/debris_pool.gd")
const Composite=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/collapse_compositor.gd")
const UpperMass=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/upper_masses.gd")
var upper:UpperMass=UpperMass.new()
const SEAMS: Array[Vector2]=[Vector2(316.,454.),Vector2(491.,125.),Vector2(643.,552.),Vector2(1046.,578.),Vector2(1263.,340.),Vector2(1374.,574.),Vector2(766.,656.),Vector2(216.,366.)]
var h
var board:Sprite2D
var catalog:Catalog=Catalog.new()
var pool:CollapseDebrisPool=CollapseDebrisPool.new()
var composite:Composite=Composite.new()
var cuts:=PackedFloat32Array()
var started:Dictionary={}
var detached:Dictionary={}
var _next_shed:float=.6
var _last_quake:float=-100.
var _quake_direction:Vector2=Vector2.DOWN
var _quake_index:int=0
var _shed_index:int=0
var _peak_major:int=0
var _min_depth:float=INF
var _max_depth:float=0.
var _depth_seen:=Vector3i.ZERO
var _clock:float=0.
var _pulse:float=0.
var _low:bool=false
var _last_report:float=-1.
var _late_quake:float=75.6
var _active:bool=false
var surge:bool=false
var _last_upper_events:int=0
var _surge_shed_count:int=0
var _surge_quakes:int=0
var _surge_peak_records:int=0
const SURGE_SEAMS:Array[Vector2]=[Vector2(180.,58.),Vector2(1370.,82.),Vector2(272.,265.),Vector2(1265.,340.),Vector2(310.,456.),Vector2(1350.,530.),Vector2(610.,124.),Vector2(1110.,210.),Vector2(370.,617.),Vector2(1260.,667.)]
func enable_surge(age:float)->void:
	if surge:return
	surge=true;upper.enable_surge(age,_low)
	_next_shed=age+.12
	print("COLLAPSE_SURGE_BEGIN age=",age," low=",_low)


func bind(host:Node)->void:
	h=host
	board=h.game.get_node("CanvasLayerBG/BoardArt")
	_low=OS.has_feature("mobile") or Global.config_service.optional_rendering_disabled
	catalog.setup(board.texture);pool.setup(_low);upper.setup()
	cuts.resize(catalog.records.size());cuts.fill(0.)
	composite.bind(h.game,board,catalog,_low)
func _audio(kind:int,point:Vector2)->void:
	var a:Node=h.furnace.get("_audio") as Node
	if is_instance_valid(a):a.call("on_contact",kind,board.to_global(point))
func _quake(t:float,source:Vector2)->void:
	if surge and t-_last_quake<1.7:return
	_last_quake=t
	_quake_index+=1
	if surge:_surge_quakes+=1
	_quake_direction=Vector2(signf(source.x-CollapseDepthProjection.HOLE.x)*.40,1.).normalized()
	print("COLLAPSE_QUAKE index=",_quake_index," t=",t," source=",source)
	if h.has_method("on_structural_quake"):h.on_structural_quake(_quake_direction)
func _release(row:Dictionary,t:float)->void:
	detached[row.id]=true
	pool.release(row,t,true)
	_audio(0,row.hinge);_audio(2,row.hinge)
	_quake(t,row.hinge)
	print("COLLAPSE_DETACH id=",row.id," name=",row.name," t=",t," depth=",row.depth)
func advance(t:float,failure:float)->void:
	if t<h.IMPACT:return
	_active=true;_clock=t
	var age:float=t-h.IMPACT
	var records:Array[Dictionary]=[]
	var render_now:bool=composite.needs_geometry(t)
	var live_major:int=0
	for row:Dictionary in catalog.records:
		var local:float=age-float(row.start)
		if local<0.:continue
		if not started.has(row.id):
			started[row.id]=true;pool.release(row,t,false);_audio(2,row.hinge)
			print("COLLAPSE_HINGE id=",row.id," name=",row.name," t=",t)
		cuts[int(row.id)]=smoothstep(0.,.36,local)
		if local>=float(row.hold) and not detached.has(row.id):_release(row,t)
		if local>=float(row.hold)+float(row.life):continue
		live_major+=1
		if not render_now:continue
		var r:Dictionary=CollapseDepthProjection.major(row,local)
		r.row=row;r.kind=3;r.weights=CollapseDepthProjection.weights(r,bool(row.near))
		# Large source polygons preserve their location and angle until the hinge fails.
		records.append(r)
		_min_depth=minf(_min_depth,float(r.depth));_max_depth=maxf(_max_depth,float(r.depth))
		for i:int in range(3):
			if r.weights[i]>.08:_depth_seen[i]+=1
	_peak_major=maxi(_peak_major,live_major)
	if age>=_next_shed:
		var s:float=float(_shed_index)*23.17+19.
		if surge:
			var point:Vector2=SURGE_SEAMS[_shed_index%SURGE_SEAMS.size()]
			pool.surge_shed(point,t,s,-1. if point.x<CollapseDepthProjection.HOLE.x else 1.)
			_surge_shed_count+=1
			_next_shed=age+lerpf(.54,.79,CollapseDepthProjection.rand(s+2.)) if _low else age+lerpf(.31,.52,CollapseDepthProjection.rand(s+2.))
		else:
			var point:Vector2=SEAMS[_shed_index%SEAMS.size()]
			pool.shed(point,t,s,-1. if point.x<CollapseDepthProjection.HOLE.x else 1.)
			_next_shed=age+lerpf(.75,1.55,CollapseDepthProjection.rand(s+2.))
		_shed_index+=1
	# Retain the original finite sequence and its late fallback in the intro.
	# Sustained quakes are triggered by actual new falling structures, not timers
	# divorced from visible events.
	if not surge and age>=_late_quake:
		var source:Vector2=SEAMS[_quake_index%SEAMS.size()]
		_quake(t,source);_audio(0,source);pool.shed(source,t,age*19.,1.)
		_late_quake=age+6.5
	upper.collect(age,records,render_now)
	if surge and upper.live_events>_last_upper_events:
		_last_upper_events=upper.live_events
		var origin:Vector2=upper.last_origin
		var seam:=Vector2(origin.x,95.)
		pool.surge_shed(seam,t,age*17.1,-1. if origin.x<CollapseDepthProjection.HOLE.x else 1.,true)
		# Do not stack abrupt shakes or drown the Boss's own skill sound.
		if t-_last_quake>=2.65:
			_quake(t,seam);_audio(0,seam);_audio(2,seam)
	pool.collect(t,records,render_now)
	if render_now:
		if surge:_surge_peak_records=maxi(_surge_peak_records,records.size())
		records.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.depth)>float(b.depth))
	var q:float=t-_last_quake
	_pulse=sin(q*TAU*6.2)*exp(-q*5.2)*(1.-smoothstep(.38,.66,q)) if q>=0. and q<.66 else 0.
	# Independent depth phase. The battle platform is not translated relative to actors.
	var strength:float=smoothstep(0.,1.1,age)*clampf(failure,0.,1.)
	var far_shift:=Vector2(sin(age*3.1)*5.5+sin(age*7.3)*1.1,cos(age*2.5)*4.8)*strength+_quake_direction*_pulse*7.
	var mid_shift:=Vector2(sin(age*4.2+.8)*2.4,cos(age*3.0+1.4)*2.2)*strength+_quake_direction*_pulse*3.
	if surge:
		far_shift*=1.32;mid_shift*=1.18
	composite.update(t,records,cuts,far_shift,mid_shift,absf(_pulse)*.8)
func camera_impulse(zoom:Vector2)->Vector2:
	# Keep the approved initial shock sequence untouched. Merge with existing native tremor.
	if not _active or _clock<h.EARTH_END:return Vector2.ZERO
	var native:float=h.cam.offset.length()*zoom.x
	var budget:float=maxf(0.,3.8-native)
	var p:Vector2=_quake_direction*_pulse*budget
	return p/zoom
func align()->void:
	composite.align()
func report()->void:
	pool.report()
	upper.report()
	if surge:print("COLLAPSE_SURGE_SUMMARY shedding=",_surge_shed_count," quakes=",_surge_quakes," peak_records=",_surge_peak_records)
	print("COLLAPSE_VERIFY started=",started.size()," detached=",detached.size()," quake=",_quake_index,
		" max_major=",_peak_major," depth_min=",_min_depth," depth_max=",_max_depth," depth_samples=",_depth_seen,
		" permanent_cuts=",cuts)

func cleanup()->void:
	composite.cleanup()
	h=null

