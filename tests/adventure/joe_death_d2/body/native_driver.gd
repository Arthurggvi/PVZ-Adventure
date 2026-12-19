## Death drives the actual native body. No second character and no alpha handoff.
extends RefCounted
const ROOT="res://tests/adventure/joe_death_d2/"
const ART="res://assets/adventure/zombies/joe/"
const Score=preload(ROOT+"score.gd")
const BODY=preload(ROOT+"body/native_death_body.gdshader")
const LIMB=preload(ROOT+"body/native_death_limb.gdshader")
const FEET=Vector2(205.,592.)
var body:Node2D
var mesh:MeshInstance2D
var native_rect:ColorRect
var textures:Dictionary={}
var sprites:Dictionary={}
var mats:Dictionary={}
var prepared:Dictionary={}
var pose:Dictionary={}
var anchors:Dictionary={}
var cuts:Vector4=Vector4.ZERO
var start_clock:float
var foot:Vector2
var final:bool
var baseline_energy:float=.08
var active:bool=false
var destroyed:bool=false
var last:float
var velocity:Vector2=Vector2.ZERO
var last_chest:Vector2
func bind(actor:Node2D,p2:bool)->void:
	body=actor;final=p2;foot=body.global_position;start_clock=float(body.get("_clock"))
	native_rect=body.get("_parent")
	for path:String in body.resource_paths(&"voltage"):prepared[path]=load(path)
	# Material identity is preserved, including the native authority's lease.
	var material:ShaderMaterial=body.get("_body")
	var params:Dictionary={}
	for u:Dictionary in material.shader.get_shader_uniform_list():
		var value:Variant=material.get_shader_parameter(u.name)
		if value!=null:params[u.name]=value
	material.shader=BODY
	for key:String in params:material.set_shader_parameter(key,params[key])
	material.set_shader_parameter("fracture_map",_mask("parent"))
	mats.parent=material
	mesh=MeshInstance2D.new();mesh.name="ContinuousNativeSurface";mesh.position=native_rect.position
	mesh.z_index=native_rect.z_index;mesh.material=material;mesh.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mesh.mesh=_geometry();body.add_child(mesh);mesh.hide()
	textures.parent=prepared[ART+"open_parent.png"]
	print("D2_NATIVE_BIND exact_original_actor=",body.get_instance_id()," height=",body.get("body_height"))
func _mask(key:String)->Texture2D:
	return ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(ROOT+"body/"+key+"_mask.png")))
func _geometry()->ArrayMesh:
	var points:=PackedVector2Array();var uv:=PackedVector2Array();var indices:=PackedInt32Array()
	var w:int=61;var h:int=91
	for y:int in range(h):
		for x:int in range(w):
			var p:=Vector2(float(x)/(w-1),float(y)/(h-1))
			uv.append(p);points.append(p*Vector2(400.,600.))
			if x<w-1 and y<h-1:
				var i:int=y*w+x;indices.append_array(PackedInt32Array([i,i+1,i+w,i+1,i+w+1,i+w]))
	var a:Array=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=points;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_INDEX]=indices
	var out:=ArrayMesh.new();out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	return out
func begin()->void:
	if active:return
	active=true;start_clock=float(body.get("_clock"))
	baseline_energy=float(body.get("_body").get_shader_parameter("energy"))
	assert(body.select(&"voltage",prepared))
	body.sample(0.,start_clock)
	# Native parent geometry has exact UV/positions at zero deformation.
	native_rect.hide();mesh.show()
	var arms:Dictionary=body.get("_arms")
	for side:String in ["left","right"]:
		var r:Dictionary=arms[side]
		for k:String in ["upper","fore"]:
			var key:String=side+"_"+k
			var s:Sprite2D=r.us if k=="upper" else r.fs
			sprites[key]=s;textures[key]=s.texture
			var old:ShaderMaterial=body.get("_limb")
			var m:ShaderMaterial=old.duplicate()
			var saved:Dictionary={}
			for u:Dictionary in old.shader.get_shader_uniform_list():
				var value:Variant=old.get_shader_parameter(u.name)
				if value!=null:saved[u.name]=value
			m.shader=LIMB
			for name:String in saved:m.set_shader_parameter(name,saved[name])
			m.set_shader_parameter("fracture_map",_mask(key));s.material=m;mats[key]=m
	last_chest=body.anchors.chest
	print("D2_NATIVE_TAKEOVER actor=",body.get_instance_id()," source_morph=true same_material=true")
func _deform(p:Vector2)->Vector2:
	var hip:=Vector2(153.,270.)
	var u:Vector2=hip+(p-hip).rotated(float(pose.torso)*(1.-smoothstep(240.,340.,p.y)))
	var neck:Vector2=hip+(Vector2(174.,87.)-hip).rotated(float(pose.torso))
	u=u.lerp(neck+(u-neck).rotated(float(pose.head)),1.-smoothstep(60.,115.,p.y))
	u+=Vector2(pose.pelvis)*maxf(1.-smoothstep(240.,340.,p.y),1.-smoothstep(325.,575.,p.y))
	var shoe:float=smoothstep(375.,545.,p.y)*smoothstep(167.,205.,p.x)*(1.-float(pose.collapse))
	u.x+=float(pose.step)*16.*shoe;u.y-=sin(float(pose.step)*PI)*9.*shoe
	var fabric:float=smoothstep(278.,378.,p.y)*smoothstep(32.,89.,absf(p.x-171.))
	var wind:float=pose.cloth_wind
	u.x+=fabric*wind*(.57+.43*sin(p.y*.026-float(pose.clock)*7.))
	u.y-=fabric*wind*.24*sin(p.y*.034-float(pose.clock)*6.)
	return u
func sample(t:float)->void:
	if not active:return
	pose=Score.body(t,final);pose.clock=start_clock+t
	pose.energy=lerpf(baseline_energy,float(pose.energy),smoothstep(0.,.60,t))
	var age:float=t-Score.main(final)
	pose.collapse=smoothstep(0.,.65,age)
	body.state=pose
	var m:ShaderMaterial=mats.parent
	m.set_shader_parameter("pose_mix",pose.mix)
	m.set_shader_parameter("lean",0.);m.set_shader_parameter("sink",0.);m.set_shader_parameter("cloth",pose.cloth)
	m.set_shader_parameter("torso_turn",pose.torso);m.set_shader_parameter("head_turn",pose.head)
	m.set_shader_parameter("pelvis_shift",pose.pelvis);m.set_shader_parameter("step_open",pose.step)
	m.set_shader_parameter("wind_force",pose.cloth_wind);m.set_shader_parameter("motion_clock",pose.clock);m.set_shader_parameter("collapse",pose.collapse)
	var arm:Dictionary=body.get("_arms")
	for side:String in ["left","right"]:
		var r:Dictionary=arm[side]
		r.upper.position=_deform(r.shoulder)-FEET
		r.upper.rotation=deg_to_rad(float(pose[side]))+float(pose.torso)
		r.fore.rotation=deg_to_rad(float(pose.le if side=="left" else pose.re))
		r.upper.visible=float(pose.mix)>.01 and age<1.42
		anchors[side+"_shoulder"]=r.upper.global_position
		anchors[side+"_elbow"]=r.fore.global_position
		anchors[side+"_hand"]=r.fore.to_global((Vector2(22.,154.) if side=="left" else Vector2(352.,112.))-r.elbow)
		anchors[side+"_active"]=r.upper.visible
	anchors.chest=body.to_global(_deform(Vector2(143.,181.))-FEET)
	anchors.head=body.to_global(_deform(Vector2(172.,47.))-FEET)
	anchors.neck=body.to_global(_deform(Vector2(219.,80.))-FEET)
	anchors.pelvis=body.to_global(_deform(Vector2(153.,270.))-FEET)
	anchors.feet=foot;body.anchors=anchors
	if t>last:velocity=(Vector2(anchors.chest)-last_chest)/maxf(.001,t-last)
	last=t;last_chest=anchors.chest
	var p:Dictionary=Score.state(t,final)
	for mat:ShaderMaterial in mats.values():
		mat.set_shader_parameter("clock",pose.clock);mat.set_shader_parameter("energy",pose.energy)
		mat.set_shader_parameter("strain",pose.strain);mat.set_shader_parameter("body_feet",foot)
		mat.set_shader_parameter("body_world_height",body.global_scale.y*580.)
		mat.set_shader_parameter("overload_heat",p.load*(1.-smoothstep(.05,.35,age)))
		mat.set_shader_parameter("death_age",age);mat.set_shader_parameter("cut_groups",cuts)
	body.get("_aura").hide()
	if age>=1.50 and not destroyed:
		destroyed=true;mesh.hide();body.hide();print("D2_NATIVE_EROSION_COMPLETE at=",t)
func cut(group:int)->void:
	if group>0 and group<=4:cuts[group-1]=1.
func map_point(key:String,uv:Vector2)->Vector2:
	if key=="parent":return body.to_global(_deform(uv*Vector2(400.,600.))-FEET)
	var s:Sprite2D=sprites[key]
	return s.to_global(uv*Vector2(s.texture.get_size()))
func lighting(data:Array[Vector4],env:Dictionary,disk:Texture2D)->void:
	var lights:Array[Vector4]=data.slice(0,4);var count:int=lights.size()
	while lights.size()<4:lights.append(Vector4.ZERO)
	for mat:ShaderMaterial in mats.values():
		mat.set_shader_parameter("light_count",count);mat.set_shader_parameter("light_sources",lights)
		mat.set_shader_parameter("furnace_disk",disk);mat.set_shader_parameter("has_furnace",disk!=null)
		for key:String in env:mat.set_shader_parameter(key,env[key])
