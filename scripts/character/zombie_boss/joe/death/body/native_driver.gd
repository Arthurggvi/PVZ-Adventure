## Death drives the actual native body. No second character and no alpha handoff.
extends RefCounted
const ROOT="res://scripts/character/zombie_boss/joe/death/"
const ART="res://assets/adventure/zombies/joe/"
const Score=preload(ROOT+"score.gd")
const BODY=preload(ROOT+"body/native_death_body.gdshader")
const LIMB=preload(ROOT+"body/native_death_limb.gdshader")
const FEET=Vector2(205.,592.)
## 原连续变形网格的静态拓扑；按既有画质选择，不再在死亡帧重建。
const FullMesh=preload("death_mesh_full.res")
const LowMesh=preload("death_mesh_low.res")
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
var art_retired:bool=false
var last:float
var velocity:Vector2=Vector2.ZERO
var last_chest:Vector2
var low:bool=false
func bind(actor:Node2D,p2:bool,assets:Dictionary,reduced:bool)->bool:
	body=actor;final=p2;low=reduced or OS.has_feature("mobile");foot=body.global_position;start_clock=float(body.get("_clock"))
	native_rect=body.get("_parent")
	prepared=assets.duplicate()
	for path:String in body.resource_paths(&"voltage"):
		if not prepared.get(path) is Texture2D:return false
	for key:String in ["parent","left_upper","left_fore","right_upper","right_fore"]:
		if not _mask(key) is Texture2D:return false
	# 仅创建不可见的网格。原身体的材质及姿态继续由死亡入口采样。
	var material:ShaderMaterial=body.get("_body")
	mats.parent=material
	mesh=MeshInstance2D.new();mesh.name="ContinuousNativeSurface";mesh.position=native_rect.position
	mesh.z_index=native_rect.z_index;mesh.material=material;mesh.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mesh.mesh=_geometry();mesh.hide();body.add_child(mesh)
	textures.parent=prepared[ART+"open_parent.png"]
	print("D2_NATIVE_BIND exact_original_actor=",body.get_instance_id()," height=",body.get("body_height"))
	return true
func _mask(key:String)->Texture2D:
	return prepared.get(ROOT+"body/"+key+"_mask.png") as Texture2D
## 两套资源仅由本死亡脚本引用；各演员共享不可变拓扑，变形仍由自己的原材质驱动。
func _geometry()->ArrayMesh:
	return LowMesh if low else FullMesh
func begin()->bool:
	if active:return true
	active=true;start_clock=float(body.get("_clock"))
	baseline_energy=float(body.get("_body").get_shader_parameter("energy"))
	# 原材质对象及供电租约必须连续；只有正式提交才替换shader。
	var material:ShaderMaterial=mats.parent
	var params:Dictionary={}
	for u:Dictionary in material.shader.get_shader_uniform_list():
		var value:Variant=material.get_shader_parameter(u.name)
		if value!=null:params[u.name]=value
	material.shader=BODY
	for key:String in params:material.set_shader_parameter(key,params[key])
	material.set_shader_parameter("fracture_map",_mask("parent"))
	if not body.select(&"voltage",prepared):return false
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
	prepared.clear()
	return true
func _deform(p:Vector2)->Vector2:
	var hip:=Vector2(153.,270.)
	var u:Vector2=hip+(p-hip).rotated(float(pose.torso)*(1.-smoothstep(240.,340.,p.y)))
	var neck:Vector2=hip+(Vector2(174.,87.)-hip).rotated(float(pose.torso))
	u=u.lerp(neck+(u-neck).rotated(float(pose.head)),1.-smoothstep(60.,115.,p.y))
	u+=Vector2(pose.pelvis)*maxf(1.-smoothstep(240.,340.,p.y),1.-smoothstep(325.,575.,p.y))
	var shoe:float=smoothstep(375.,545.,p.y)*smoothstep(167.,205.,p.x)*(1.-float(pose.collapse))
	u.x+=float(pose.step)*16.*shoe;u.y-=sin(float(pose.step)*PI)*9.*shoe
	var tail:float=smoothstep(280.,503.,p.y)*smoothstep(32.,104.,absf(p.x-171.)) # 位移从腰后挂点逐渐传到衣角，避开两条腿。
	var flap:float=smoothstep(115.,245.,p.x) # 近侧和远侧衣片的受风深度。
	var phase:float=(p.y-280.)*.021-float(pose.clock)*5.4+flap*1.8 # 衣褶下传，两片下摆错开回弹。
	var wind:float=pose.cloth_wind*tail # 挂点处为零，风力只作用于自由衣料。
	u.x+=wind*(.44+.40*sin(phase)+.12*sin(phase*1.67+flap))
	u.y-=wind*(.15+.25*flap+.19*cos(phase))
	return u
func sample(t:float,p:Dictionary)->void:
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
	var shaft:float=t*1.5+maxf(0.,t-float(p.compress_at))*2.2+maxf(0.,t-float(p.launch))*2.6 # 连续累计的双环转轴相位，压缩及喷发后逐次提速。
	m.set_shader_parameter("governor",Vector3(shaft,maxf(float(p.pinch),float(p.hush)),maxf(float(p.jet),float(p.burst))))
	var arm:Dictionary=body.get("_arms")
	for side:String in ["left","right"]:
		var r:Dictionary=arm[side]
		r.upper.position=_deform(r.shoulder)-FEET
		r.upper.rotation=deg_to_rad(float(pose[side]))+float(pose.torso)
		r.fore.rotation=deg_to_rad(float(pose.le if side=="left" else pose.re))
		r.upper.visible=float(pose.mix)>.01 and age<1.42
		r.us.modulate.a=smoothstep(.015,.55,float(pose.mix))
		r.fs.modulate.a=r.us.modulate.a
		# 近侧前臂从胸前掠过，远侧臂由肩甲与躯干遮挡。
		r.fore.z_index=2 if side=="right" else 0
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
	var reflected_wall:float=clampf(float(p.column)*.87+float(p.burst),0.,1.)*(1.-float(p.hush)) # 按同一堵能量墙的负载给躯干和四肢打逆光。
	for mat:ShaderMaterial in mats.values():
		mat.set_shader_parameter("clock",pose.clock);mat.set_shader_parameter("energy",pose.energy)
		mat.set_shader_parameter("strain",pose.strain);mat.set_shader_parameter("body_feet",foot)
		mat.set_shader_parameter("body_world_height",body.global_scale.y*580.)
		mat.set_shader_parameter("overload_heat",p.load*(1.-smoothstep(.05,.35,age)))
		mat.set_shader_parameter("death_age",age);mat.set_shader_parameter("cut_groups",cuts)
		mat.set_shader_parameter("strike_ink",p.strike_ink)
		mat.set_shader_parameter("wall_light",reflected_wall)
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

## Source coordinates remain valid until the last ash record is mapped.
## Afterwards all surviving metal plates own their own original art. Do not
## keep the invisible parent mesh, fracture masks or flow maps until stage exit.
func retire_art()->void:
	if not destroyed or art_retired:return
	art_retired=true
	if is_instance_valid(mesh):
		mesh.mesh=null;mesh.queue_free();mesh=null
	for key:String in mats:
		var material:ShaderMaterial=mats[key]
		if material==null:continue
		material.set_shader_parameter("fracture_map",null)
		if key=="parent":
			for parameter:String in ["idle_art","active_art","flow_map","distances"]:
				material.set_shader_parameter(parameter,null)
	for sprite:Sprite2D in sprites.values():
		if is_instance_valid(sprite):sprite.texture=null
	textures.clear();sprites.clear();prepared.clear()
	print("JOE_D3_SOURCE_ART_RETIRED")
