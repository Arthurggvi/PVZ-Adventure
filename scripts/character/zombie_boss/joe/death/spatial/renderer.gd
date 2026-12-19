## Two exact depth integrals in one side-by-side render target, with a shared
## real perspective camera. Each tile retains the original resolution/samples.
extends Node
const RadiativeShader=preload("radiative_volume.gdshader")
const ReliefProjection=preload("relief_projection.gd")
const Relief=preload("relief_stage.gd")
const UNIT:float=.01
const FOV:float=43.
var views:Array[SubViewport]=[]
var cameras:Array[Camera3D]=[]
var roots:Array[Node3D]=[]
var volumes:Array[MeshInstance3D]=[]
var mats:Array[ShaderMaterial]=[]
var board:Sprite2D
var dimensions:Vector2
var projection:Dictionary={}
var active:bool=false
var resolution_scale:float=.84
var max_pixels:float=895.*504.
var ray_samples:int=64
var proxy_meshes:Array[BoxMesh]=[]
var active_mesh:int=-1
var peak_size:Vector2i=Vector2i(2,2)
var retired:bool=false
var _target_allocated:bool=false
var _retired_at:float=-1.
var mobile_budget:bool=false
var quality_tier:int=0
var slow_time:float=0.
var _last_wall_usec:int=0
var _slow_frames:int=0
var atlas:Texture2D
var projector:ReliefProjection=ReliefProjection.new()
var relief:Relief
var _used_relief:bool=false
var source_depth:float
var source_foot:Vector2

func bind(b:Sprite2D,game:MainGameManager,foot:Vector2,density:Texture2D,final:bool,host:ZB000Base,low:bool,defer_relief:bool=false)->void:
	board=b;source_foot=foot;source_depth=projector.deck_depth(foot.y)
	_configure_quality(low)
	dimensions=get_viewport().get_visible_rect().size
	atlas=density
	if views.is_empty():
		_create_target()
	else:
		# The warmed viewport is the same scene-local target, not a copy.
		for mat:ShaderMaterial in mats:
			mat.set_shader_parameter("density_atlas",atlas)
			mat.set_shader_parameter("sample_count",ray_samples)
		var desired:Vector2i=_size()
		desired.x*=2
		if views[0].size!=desired:views[0].size=desired
	if final and not defer_relief:bind_relief(game,host,low)
	print("D2_RADIATIVE_BIND volumes=",volumes.size()," targets=",views.size()," samples=",ray_samples," render_size=",_size()," packed_depth=true")

func _configure_quality(low:bool)->void:
	var mobile:bool=OS.has_feature("mobile");mobile_budget=mobile or low
	max_pixels=895.*504.;ray_samples=64
	# Keep the true two-depth perspective volume but bound mobile fragment work.
	if low:
		max_pixels=384.*216. if mobile else 640.*360.
		ray_samples=24 if mobile else 40
	elif mobile:
		max_pixels=512.*288.;ray_samples=32

func _create_target()->void:
	# 三种固定包围体分别覆盖胸口收束、顶冠和外涌的斜环、整场主爆。
	for size:Vector3 in [Vector3(900.,900.,900.),Vector3(2440.,1910.,1700.),Vector3(7200.,4400.,4300.)]:
		var cube:=BoxMesh.new();cube.size=size;proxy_meshes.append(cube)
	# The two half-fields need simultaneous textures but not independent worlds,
	# cameras, or render passes. Use the same pixel lattice, not a downsample.
	var v:=SubViewport.new();v.name="VolumeDepthAtlas"
	var tile:Vector2i=_size()
	v.size=Vector2i(tile.x*2,tile.y);v.transparent_bg=true;v.own_world_3d=true
	v.positional_shadow_atlas_size=0 # Unshaded emission has no shadow casters.
	v.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(v);views.append(v)
	var root:=Node3D.new();v.add_child(root);roots.append(root)
	var c:=Camera3D.new();v.add_child(c);c.fov=FOV;c.near=.03;c.far=120.
	c.keep_aspect=Camera3D.KEEP_HEIGHT;c.current=true;cameras.append(c)
	for i:int in range(2):
		var a:=MeshInstance3D.new();root.add_child(a);volumes.append(a)
		a.mesh=proxy_meshes[0];a.hide()
		a.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m:=ShaderMaterial.new();m.shader=RadiativeShader
		m.set_shader_parameter("rear",i==0);m.set_shader_parameter("packed_depth",true)
		m.set_shader_parameter("density_atlas",atlas)
		m.set_shader_parameter("sample_count",ray_samples)
		a.material_override=m;mats.append(m)
	# The first allocation remains scene-local even during inactive cue intervals.

## The reveal barrier has completed a real draw. Stop all work, retain the same
## framebuffer and materials for handover, and reset presentation-only accounting.
func finish_warm()->void:
	active=false
	views[0].render_target_update_mode=SubViewport.UPDATE_DISABLED
	for volume:MeshInstance3D in volumes:volume.hide()
	peak_size=Vector2i(2,2);_target_allocated=false
	_last_wall_usec=0;_slow_frames=0;slow_time=0.
	projection.clear()

func bind_relief(game:MainGameManager,host:ZB000Base,low:bool)->void:
	_used_relief=true
	relief=Relief.new();add_child(relief);relief.bind(game,board,projector,host,source_foot,low or OS.has_feature("mobile"))

func _size()->Vector2i:
	var scale:float=minf(resolution_scale,sqrt(max_pixels/maxf(1.,dimensions.x*dimensions.y)))
	return Vector2i(maxi(2,roundi(dimensions.x*scale)),maxi(2,roundi(dimensions.y*scale)))

func _basis(canvas:Transform2D)->Transform3D:
	var x:=Vector3(canvas.x.x,-canvas.x.y,0.)*UNIT
	var y:=Vector3(-canvas.y.x,canvas.y.y,0.)*UNIT
	var z:=Vector3(0.,0.,(canvas.x.length()+canvas.y.length())*.5*UNIT)
	var o:=Vector3(canvas.origin.x-dimensions.x*.5,dimensions.y*.5-canvas.origin.y,0.)*UNIT
	return Transform3D(Basis(x,y,z),o)

func _plane_extent(b:Basis,distance:float,tan_half:float,aspect:float)->float:
	var eye:Vector3=b.z*distance
	var ratio:float=1.
	for x:float in [-1.,1.]:
		for y:float in [-1.,1.]:
			var ray:Vector3=b*Vector3(x*tan_half*aspect,y*tan_half,-1.)
			if absf(ray.z)<.001:continue
			var hit:Vector3=eye-ray*(eye.z/ray.z)
			ratio=maxf(ratio,maxf(absf(hit.x)/(dimensions.x*UNIT*.5),absf(hit.y)/(dimensions.y*UNIT*.5)))
	return ratio

func sample(q:Dictionary,core:Vector2,source:Vector2,lens:Vector4)->void:
	var vp:Viewport=get_viewport()
	dimensions=vp.get_visible_rect().size
	var canvas:Transform2D=vp.get_canvas_transform()
	var trans:Transform3D=_basis(canvas)
	var wide:float=clampf(lens.w,0.,1.) # 统一的广角权重，中性及局部镜头保持原视角。
	var vertical_fov:float=lerpf(FOV,68.,wide) # 实体相机与桥面投影共用的垂直视角（度）。
	var tan_half:float=tan(deg_to_rad(vertical_fov*.5))
	var aspect:float=dimensions.x/dimensions.y
	var pitch:float=lens.x;var yaw:float=lens.y
	var axis:=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var camera_basis:Basis=Basis.looking_at(-axis,Vector3.UP)
	var distance:float=dimensions.y*UNIT*.5/tan_half*maxf(.72,lens.z)
	var extent:float=_plane_extent(camera_basis,distance,tan_half,aspect) # 斜视时中性平面的画幅补偿。
	distance/=lerpf(extent,minf(extent,1.08),wide) # 广角横扫保持在前排桥板外。
	var eye:Vector3=camera_basis.z*distance
	var angle_active:bool=absf(pitch)+absf(yaw)>.0002 or absf(lens.z-1.)>.0002 or wide>.0002
	projector.bind(canvas,dimensions,eye,camera_basis,tan_half,angle_active)
	var source_transform:Transform3D=projector.volume_transform(trans,source_depth)
	if not retired:
		roots[0].transform=source_transform
		cameras[0].fov=vertical_fov
		cameras[0].transform=Transform3D(camera_basis,eye)
		
	var inv:Transform2D=canvas.affine_inverse()
	var projected:Vector2=projector.screen(source,source_depth)/dimensions
	projection={"eye":eye,"right":camera_basis.x,"up":camera_basis.y,"back":camera_basis.z,
		"tan_half":tan_half,"plane_size":dimensions*UNIT,"aspect":aspect,"subject":projected,
		"uv_x":inv.x*dimensions.x,"uv_y":inv.y*dimensions.y,"uv_origin":inv.origin}
	var a:float=q.age
	var charge:bool=(float(q.draw)>.002 or float(q.compression)>.002) and float(q.launch_age)<.18
	var tearing:bool=(float(q.launch_age)>=0. and float(q.launch_age)<1.2) or float(q.column)>.002 # 破裂锋可在后续辐射充满前先通过。
	active=not retired and (charge or tearing or float(q.final_charge)>.002 and a<.02 or (a>=0. and a<3.65))
	if not retired:
		var sz:Vector2i=_size()
		var mode:int=2 if a>=0. else (1 if tearing else 0)
		if active and sz.x*sz.y>peak_size.x*peak_size.y:peak_size=sz
		var target_size:=Vector2i(sz.x*2,sz.y)
		# A quiet cue disables rendering; it does not destroy/reallocate the atlas.
		if active and views[0].size!=target_size:views[0].size=target_size
		views[0].render_target_update_mode=SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
		_target_allocated=_target_allocated or active
		for i:int in 2:
			if active and active_mesh!=mode:volumes[i].mesh=proxy_meshes[mode]
			volumes[i].visible=active
			volumes[i].position=Vector3(core.x,-core.y,0.) if a<0. else Vector3(source.x,-source.y,0.)
			if active:
				for key:String in ["age","column","hush","compression","pinch","fissure","launch_age","jet","final_charge","stress"]:
					mats[i].set_shader_parameter(key,q[key])
				mats[i].set_shader_parameter("clock",q.t)
				mats[i].set_shader_parameter("draw_amount",q.draw)
				mats[i].set_shader_parameter("reach_fraction",q.reach)
				mats[i].set_shader_parameter("scope",1. if q.final else .64)
		active_mesh=mode

	if is_instance_valid(relief):relief.sample(float(q.t),core,float(q.launch_age),float(q.age))

func render_arc(p:Vector3)->Vector2:
	if is_instance_valid(relief):return relief.arc_point(p,source_foot)
	var f:float=1./maxf(.62,1.+p.z/950.)
	return Vector2(600.,330.)+(Vector2(p.x+p.z*.18,p.y-p.z*.28)-Vector2(600.,330.))*f
## 只在移动端/低画质连续慢帧时降一档，避免逐帧改变显存分配。
func observe_frame(_delta:float)->void:
	var now:int=Time.get_ticks_usec()
	var wall:float=float(now-_last_wall_usec)*.000001 if _last_wall_usec>0 else 0.
	_last_wall_usec=now
	if not active or quality_tier>=2:return
	# Use wall time, not scaled combat delta. Adapt only after sustained slow render frames.
	if wall>.032:_slow_frames+=1;slow_time+=minf(wall,.15)
	else:_slow_frames=maxi(0,_slow_frames-1);slow_time=maxf(0.,slow_time-wall*.6)
	if _slow_frames<8 or slow_time<.28:return
	slow_time=0.;_slow_frames=0;quality_tier+=1
	max_pixels=maxf(384.*216.,max_pixels*.70)
	ray_samples=maxi(24,ray_samples-8)
	for mat:ShaderMaterial in mats:mat.set_shader_parameter("sample_count",ray_samples)
	print("JOE_D3_VOLUME_BUDGET tier=",quality_tier," samples=",ray_samples," pixel_cap=",max_pixels)

## Caller first detaches the sampler lease from the optical compositor. The
## stage's perspective and arc projection still run until their own last cue.
func retire_volume(clock:float)->void:
	if retired:return
	retired=true;active=false;_retired_at=clock
	for mat:ShaderMaterial in mats:mat.set_shader_parameter("density_atlas",null)
	for view:SubViewport in views:
		if is_instance_valid(view):
			view.render_target_update_mode=SubViewport.UPDATE_DISABLED
			view.queue_free()
	views.clear();roots.clear();cameras.clear();volumes.clear();mats.clear()
	proxy_meshes.clear();atlas=null
	if _target_allocated:print("JOE_D3_VOLUME_RETIRED time=",clock," per_tile=",peak_size)

func retire_relief()->void:
	if not is_instance_valid(relief):return
	relief.cleanup();relief.queue_free();relief=null
	print("JOE_D3_RELIEF_RETIRED")

func render_report()->Dictionary:
	return {"ray_samples":ray_samples,"peak_size":peak_size,"viewports":1,"depth_tiles":2,"relief":_used_relief,"resident_relief":is_instance_valid(relief),"adaptive_tier":quality_tier,"volume_retired_at":_retired_at,"resident_targets":views.size()}
func cleanup()->void:
	retire_volume(-1.)
	retire_relief()

func texture()->Texture2D:
	return views[0].get_texture() if not views.is_empty() else null

func platform()->Texture2D:return board.get("platform_texture")
