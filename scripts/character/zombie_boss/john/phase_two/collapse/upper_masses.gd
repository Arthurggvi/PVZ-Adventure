## High-altitude masses from above the camera's field of view.
## These are distinct upper industrial decks, not rebuilt versions of the fallen wall cuts.
extends RefCounted
const ProjectDepth=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
var rows:Array[Dictionary]=[]
var _released:Dictionary={}
const SURGE_ORIGIN:float=40.93
var surge:bool=false
var _interval:float=1.72
var _last_live_index:int=-1
var live_events:int=0
var live_peak:int=0
var live_visible_frames:int=0
var live_frames:int=0
var last_origin:Vector2=Vector2.ZERO
var _last_log_time:float=-100.
var _peak:int=0
var _frames:int=0
var _depth_transitions:Vector3i=Vector3i.ZERO
var _live_rows:Dictionary={}
func setup()->void:
	# Exact source footprints cut out of the authored bridge image; no new illustration.
	# The shafts above the visible map use the same industrial construction/material.
	var variants:Array[Dictionary]=[
		{"t":2.2,"x":360.,"y":-140.,"scale":1.12,"side":-1.,"roll":-.12,"life":6.4,"src":Rect2(250,132,650,104)},
		{"t":8.3,"x":1250.,"y":-180.,"scale":1.25,"side":1.,"roll":.36,"life":6.5,"src":Rect2(720,261,553,103)},
		{"t":14.7,"x":245.,"y":-150.,"scale":1.30,"side":-1.,"roll":-.47,"life":6.9,"src":Rect2(270,386,555,101)},
		{"t":21.1,"x":1290.,"y":-170.,"scale":1.18,"side":1.,"roll":.27,"life":6.8,"src":Rect2(655,512,645,106)},
		{"t":27.4,"x":390.,"y":-165.,"scale":1.34,"side":-1.,"roll":-.24,"life":7.0,"src":Rect2(236,265,700,91)},
		{"t":33.8,"x":1280.,"y":-160.,"scale":1.10,"side":1.,"roll":.42,"life":6.7,"src":Rect2(500,389,728,95)},
		{"t":40.2,"x":410.,"y":-165.,"scale":1.21,"side":-1.,"roll":-.31,"life":7.0,"src":Rect2(230,516,710,94)},
		{"t":46.7,"x":980.,"y":-190.,"scale":1.20,"side":1.,"roll":.15,"life":6.8,"src":Rect2(660,135,650,95)},
		{"t":53.3,"x":390.,"y":-140.,"scale":1.28,"side":-1.,"roll":-.46,"life":7.1,"src":Rect2(260,130,635,101)},
		{"t":59.5,"x":1130.,"y":-180.,"scale":1.14,"side":1.,"roll":.29,"life":6.8,"src":Rect2(690,516,631,93)},
		{"t":66.2,"x":570.,"y":-180.,"scale":1.16,"side":-1.,"roll":-.25,"life":6.8,"src":Rect2(280,386,690,96)},
		{"t":72.1,"x":1100.,"y":-180.,"scale":1.18,"side":1.,"roll":.33,"life":7.0,"src":Rect2(510,265,720,96)}
	]
	for i:int in range(variants.size()):
		var v:Dictionary=variants[i]
		var src:Rect2=v.src
		var vertices:=PackedVector2Array([src.position+Vector2(12,0),src.position+Vector2(src.size.x-18,0),
			src.end-Vector2(0,src.size.y*.72),src.end-Vector2(24,0),src.position+Vector2(9,src.size.y),src.position+Vector2(0,src.size.y*.32)])
		var uv:=PackedVector2Array()
		for p: Vector2 in vertices: # 保持碎片轮廓，采样下移 80 像素后的平台美术。
			uv.append((p + Vector2(0.0, 80.0)) / Vector2(1536.0, 768.0))
		var centre:Vector2=src.get_center()
		rows.append({"id":i+100,"start":v.t,"origin":Vector2(v.x,v.y),"center":centre,"poly":vertices,
			"uv":uv,"triangles":Geometry2D.triangulate_polygon(vertices),"handed":v.side,
			"life":v.life,"roll":v.roll,"magnify":v.scale,"depth":.025,"near":true,"name":"upper_span_%02d"%i})
## The finite original sequence remains immutable until handover.
## Absolute event indices allow bounded reconstruction after a late save load;
## the same intact structure is never regenerated inside the visible scene.
func enable_surge(age:float,low:bool)->void:
	if surge:return
	surge=true;_interval=2.25 if low else 1.72
	_last_live_index=floori((age-SURGE_ORIGIN)/_interval)-1
	print("COLLAPSE_SURGE_UPPER interval=",_interval," age=",age)

func _live_row(index:int)->Dictionary:
	var template:Dictionary=rows[index%rows.size()]
	var row:Dictionary=template.duplicate()
	var seed:float=1000.+float(index)*23.77
	var hand:float=-1. if index%2==0 else 1.
	var wide:bool=index%3==0
	row.id=1000+index;row.name="deep_shaft_span_%d"%index
	row.start=SURGE_ORIGIN+float(index)*_interval+.12+ProjectDepth.rand(seed)*.20
	# New structures arrive from offscreen shafts, at distinct side/height
	# and size. Only source material is shared, not the intact wall cuts.
	var x:float=lerpf(145.,430.,ProjectDepth.rand(seed+3.)) if hand<0. else lerpf(1110.,1390.,ProjectDepth.rand(seed+3.))
	row.origin=Vector2(x,-100.-ProjectDepth.rand(seed+4.)*115.)
	row.handed=hand;row.roll=hand*(.16+ProjectDepth.rand(seed+6.)*.35)
	row.magnify=lerpf(1.15,1.48,ProjectDepth.rand(seed+8.)) if wide else lerpf(.66,1.08,ProjectDepth.rand(seed+8.))
	row.life=lerpf(4.80,6.15,ProjectDepth.rand(seed+5.))
	row.surge=true;row.depth=.025
	return row

func collect(age:float,records:Array[Dictionary],render_now:bool=true)->void:
	var count:int=0;var live_count:int=0;var visible_count:int=0
	var active:Array[Dictionary]=[]
	for row:Dictionary in rows:
		if surge and float(row.start)>=SURGE_ORIGIN:continue
		if age>=float(row.start) and age<float(row.start)+float(row.life):active.append(row)
	if surge:
		var latest:int=maxi(-1,floori((age-SURGE_ORIGIN)/_interval))
		for key:int in _live_rows.keys():
			if key<latest-5:_live_rows.erase(key)
		for index:int in range(maxi(0,latest-5),latest+1):
			if not _live_rows.has(index):_live_rows[index]=_live_row(index)
			var row:Dictionary=_live_rows[index]
			var t:float=age-float(row.start)
			if t<0. or t>=float(row.life):continue
			active.append(row)
			if index>_last_live_index:
				_last_live_index=index
				live_events+=1;last_origin=row.origin
				print("COLLAPSE_SURGE_FALL id=",row.id," age=",age," interval=",_interval," width=",row.magnify*Vector2(row.poly[1]-row.poly[0]).length())
	for row:Dictionary in active:
		var t:float=age-float(row.start)
		var is_surge:bool=bool(row.get("surge",false))
		if not is_surge and not _released.has(row.id):
			_released[row.id]=true
			print("COLLAPSE_UPPER_MASS id=",row.id," origin=",row.origin," width=",Vector2(row.poly[1]-row.poly[0]).length())
		if not render_now:continue
		var u:float=t/float(row.life)
		var r:Dictionary=ProjectDepth.fall(row.origin,float(row.depth),t,float(row.life),float(row.handed),float(row.id)*8.17)
		# A longer vertical drop in the first second: scale still comes from depth.
		# Angular momentum is deliberately slow for this large mass.
		r.scale*=float(row.magnify)
		var fall_window:float=minf(t,1.65)
		var settle:float=1.-smoothstep(1.65,3.25,t)
		r.pos+=Vector2(float(row.handed)*24.*fall_window,82.*fall_window*fall_window)*settle
		if is_surge:
			# Keep upper-deck masses in their near-side shaft long enough to see
			# the actual free fall. Only then merge into the native deep orbit.
			# Position, depth and direction use the same eased handover.
			var blend:float=smoothstep(1.25,2.45,t)
			var close:Vector2=Vector2(row.origin)+Vector2(-float(row.handed)*(12.*t+9.*t*t),120.*t+82.*t*t)
			r.pos=close.lerp(Vector2(r.pos),blend)
			var close_depth:float=.025+.065*t+.035*t*t
			r.depth=lerpf(close_depth,float(r.depth),blend)
			r.scale=ProjectDepth.perspective(float(r.depth))/ProjectDepth.perspective(float(row.depth))*float(row.magnify)
		r.roll=float(row.roll)+float(row.handed)*(.23*t+.10*t*t)
		r.pitch=.42*sin(t*.94+float(row.id)) * smoothstep(0.,.65,t)
		r.yaw=.54*sin(t*.83+float(row.id)*.4)*smoothstep(0.,.65,t)
		r.hinged=false;r.row=row;r.kind=4
		r.heat=.23+.77*smoothstep(.42,.93,u)
		r.alpha*=smoothstep(0.,.08,t)
		if is_surge:
			r.heat=maxf(float(r.heat),.52+.43*smoothstep(.40,.9,u))
			r.surge=true
			r.direction=(ProjectDepth.HOLE-Vector2(r.pos)).normalized()
			r.flow=(Vector2(0.,1.).lerp(Vector2(r.direction),smoothstep(1.25,2.70,t))).normalized()
			live_count+=1
			if Rect2(-130.,-45.,1796.,848.).has_point(r.pos) and float(r.alpha)>.15:visible_count+=1
		# The near face is physically above the upper deck initially. It transitions
		# behind the real platform early; no large structure is drawn across the lanes.
		var near:float=(1.-smoothstep(.14,.91,float(r.depth))) if is_surge else (1.-smoothstep(.10,.85,float(r.depth)))
		var far:float=smoothstep(.85,2.4,float(r.depth))
		r.weights=Vector3((1.-near)*far,1.-far*.82,near)
		for i:int in range(3):
			if r.weights[i]>.10:_depth_transitions[i]+=1
		records.append(r);count+=1;_frames+=1
	_peak=maxi(_peak,count)
	if surge and render_now:
		live_peak=maxi(live_peak,live_count)
		live_frames+=1
		if visible_count>0:live_visible_frames+=1
func report()->void:
	print("COLLAPSE_UPPER_VERIFY spawned=",_released.size()," peak=",_peak," depth_samples=",_depth_transitions)
	if surge:
		print("COLLAPSE_SURGE_VERIFY events=",live_events," peak=",live_peak,
			" visible_samples=",live_visible_frames," samples=",live_frames)
	# Reporting on a prematurely cancelled cinematic must never abort cleanup.


