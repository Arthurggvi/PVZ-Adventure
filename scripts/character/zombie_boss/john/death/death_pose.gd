## Shared death rig. Original texture and native mesh, no baked frame atlas.
extends Node2D
const MeshPose=preload("res://scripts/character/zombie_boss/john/mesh_pose.gd")
const BodyShader=preload("res://scripts/character/zombie_boss/john/death/death_ash_body.gdshader")
const ROOT="res://assets/adventure/zombies/john/"
const ART:=Vector2(500.,550.)
const Morph=preload("res://scripts/character/zombie_boss/john/death/landing_morph.gd")
var morph:Morph=Morph.new()
const AIR_CONTACT:float=.82
var airborne:bool=false
var _snapshot:MeshInstance2D
var _source_scale:Vector2=Vector2.ONE
var _land_native:bool=false
var mesh:MeshPose
var frozen:Node2D
var material_body:ShaderMaterial
var base:PackedVector2Array
var uv:PackedVector2Array
var core:Vector2
var face:Vector2
var hands:PackedVector2Array
var foot:Vector2
var energy:float=0.
var _origin:Vector2
var _source_exact:bool=false
var _air_height:float=0.
const Deformation=preload("res://scripts/character/zombie_boss/john/death/death_deformation.gd")
## 身体、镜头、料流与音轨共用的正式长版重拍。
const Charge=preload("charge_score.gd")
var _deformation:Deformation=Deformation.new()

## Scene-specific preparation is preferred; non-Furnace fixtures retain their original fallback.
static func death_asset(assets:Dictionary,path:String)->Resource:
	var prepared:Resource=assets.get(path)
	return prepared if prepared!=null else load(path)

## Freeze every actually visible source layer before the native runtime cancels it.
func _freeze_mesh(src:MeshInstance2D)->void:
	if not is_instance_valid(src) or not src.is_visible_in_tree() or src.mesh==null:return
	var arr:Array=src.snapshot_arrays() if src is MeshPose else src.mesh.surface_get_arrays(0)
	var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	var n:=MeshInstance2D.new();n.mesh=m;n.texture=src.texture;n.texture_filter=src.texture_filter
	if src.material!=null:
		n.material=src.material.duplicate()
		var captured:ShaderMaterial=n.material as ShaderMaterial
		if captured!=null:
			captured.set_shader_parameter("erasure",0.)
			captured.set_shader_parameter("blackout",0.)
	frozen.add_child(n);n.global_transform=src.global_transform;n.self_modulate=src.self_modulate
	if src is MeshPose:_snapshot=n
func _freeze_inverse(src:ColorRect)->void:
	if not is_instance_valid(src) or not src.is_visible_in_tree() or src.material==null:return
	var n:=ColorRect.new();n.size=src.size;n.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var mat:ShaderMaterial=src.material.duplicate()
	for pair:Array in [["_map_image","coordinates"],["_mix_image","handover"]]:
		var im:Image=src.get(pair[0]) as Image
		if im!=null:mat.set_shader_parameter(pair[1],ImageTexture.create_from_image(im))
	n.material=mat;frozen.add_child(n)
	var tr:Transform2D=src.get_global_transform()
	n.position=frozen.to_local(tr.origin);n.scale=tr.get_scale()/frozen.global_scale;n.rotation=tr.get_rotation()-frozen.global_rotation
	n.self_modulate=src.self_modulate
func _freeze_transition(src:Node2D)->void:
	if not is_instance_valid(src) or not src.is_visible_in_tree():return
	for part:Polygon2D in src.layers:
		if not part.is_visible_in_tree():continue
		var n:=Polygon2D.new();n.polygon=part.polygon;n.uv=part.uv;n.vertex_colors=part.vertex_colors;n.texture=part.texture
		if part.material!=null:n.material=part.material.duplicate()
		frozen.add_child(n);n.global_transform=part.global_transform;n.self_modulate=part.self_modulate
func setup(boss:ZB000Base,p:Node2D,disk:Texture2D,cinematic:Node,assets:Dictionary={})->bool:
	_origin=boss.global_position;global_position=_origin;scale=p.global_scale
	z_index=3900
	frozen=Node2D.new();add_child(frozen)
	var source:MeshInstance2D=p._mesh
	var bank:RefCounted=p._lifecycle.idle
	if is_instance_valid(cinematic) and is_instance_valid(cinematic.actor):
		var a:Node2D=cinematic.actor
		source=a.pose;bank=a.bank
		_freeze_mesh(a.pose);_freeze_mesh(a.near_arm)
		_freeze_inverse(cinematic.motion.inverse);_freeze_transition(cinematic.motion.transition)
	else:
		_freeze_mesh(source)
		_freeze_inverse(p._extended.get("_pose") as ColorRect)
		_freeze_transition(p._transition)
	_air_height=maxf(0.,-source.position.y) if is_instance_valid(source) and source.visible else 0.
	airborne=_air_height>15.
	var active_bank:RefCounted=source.bank if source is MeshPose and source.bank!=null else bank
	mesh=MeshPose.new();mesh.bank=active_bank;add_child(mesh)
	mesh.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if active_bank!=null and active_bank.resource(ROOT+"stomp_land.res")!=null and active_bank.resource(ROOT+"land.webp")!=null and not active_bank.bytes(ROOT+"stomp_land.res").is_empty():
		mesh.select_clip("stomp_land","land");mesh.sample(0.);_land_native=true
	else:
		mesh.texture=death_asset(assets,ROOT+"land.webp")
		var ratio:float=float(mesh.texture.get_width())/float(mesh.texture.get_height())
		# Build the same scaled source topology directly, instead of uploading twice.
		mesh._build_mesh(41,37,ratio)
	base=mesh.vertices.duplicate()
	var arr:Array=mesh.snapshot_arrays();uv=arr[Mesh.ARRAY_TEX_UV]
	_deformation.configure(uv,mesh.anchor(Vector2(.65,.93)),mesh.anchor(Vector2(.191,.314)))
	if is_instance_valid(_snapshot):morph.bind(source,_snapshot,mesh,airborne)
	# Retain only the native geometry/texture; no resource bank needed after death cancels it.
	mesh.raw=PackedByteArray();mesh.base=PackedFloat32Array();mesh.clip=null;mesh.bank=null
	material_body=ShaderMaterial.new();material_body.shader=BodyShader
	material_body.set_shader_parameter("furnace_enabled",disk!=null);material_body.set_shader_parameter("furnace_disk",disk)
	# This effect never separates the arm; stand_mask is only sampled with cut_arm=0.
	material_body.set_shader_parameter("stand_mask",death_asset(assets,ROOT+"stand_mask.webp"))
	material_body.set_shader_parameter("ash_field",death_asset(assets,"res://scripts/character/zombie_boss/john/death/ash_field.res"))
	mesh.material=material_body
	mesh.self_modulate.a=1. if frozen.get_child_count()==0 else 0.
	mesh.position=Vector2(0.,-_air_height)
	print("JOHN_DEATH_POSE_CAPTURE source=",p.action," layers=",frozen.get_child_count()," land_native=",_land_native," registered=",morph.valid," air=",_air_height)
	return true
## The original crouched pose already has a planted boot and a supporting hand.
## Animate the heavy upper body against those fixed contact points.
func _impact_response(t:float,cue:float,amplitude:float)->float:
	var a:float=t-cue
	if a<0.:return 0.
	# A fast compression, followed by decaying rebound and a second settling overshoot.
	return amplitude*sin(a*18.)*exp(-a*5.5)
## [param t] 为原生动作时间，[param phase_two] 提高过载强度；[param wall_time] 为正式长蓄力的实秒，缺省沿用短演出。
func _compression_at(t:float)->float:
	var comp:float=_impact_response(t,AIR_CONTACT,1.18) if airborne else 0.
	comp+=_impact_response(t,2.28,.55)+_impact_response(t,3.65,.81)
	return comp

## At the authored impact, rise, descend, pressure and effort have ended.
## Use the same CPU deformation and verify the complete mesh at commit.
func impact_vertices()->PackedVector2Array:
	return _deformation.sample(base,Charge.CLIP_HIT,_compression_at(Charge.CLIP_HIT),0.,0.,Vector4.ZERO)

func sample(t:float,phase_two:bool,wall_time:float=-1.)->void:
	var u:float=clampf(t/AIR_CONTACT,0.,1.)
	var travel:float=.10*u+.90*pow(u,2.45)
	var air:float=_air_height*(1.-travel) if airborne else 0.
	var morph_amount:float=smoothstep(.21,.79,t) if airborne else smoothstep(.15,1.98,t)
	var blend:float=smoothstep(.73,.82,t) if airborne else smoothstep(.65,1.98,t)
	var source_alpha:float=1.-smoothstep(.79,.88,t) if airborne else 1.-blend
	var descend:float=0. if airborne else 1.-smoothstep(.20,2.15,t)
	var comp:float=_compression_at(t)
	var rise:float=smoothstep(2.36,3.02,t)*(1.-smoothstep(3.02,3.65,t))
	var pressure:float=smoothstep(3.8,6.15,t)*(1.-smoothstep(6.30,6.62,t))
	mesh.position=Vector2(0.,-air)
	if frozen.get_child_count()>0 and source_alpha>.001:
		frozen.show();frozen.modulate.a=source_alpha;mesh.self_modulate.a=blend
		if morph.valid:
			frozen.position=Vector2.ZERO
			morph.sample(morph_amount,_air_height-air if airborne else 0.,-.045*sin(u*PI) if airborne else 0.)
		else:
			frozen.position=Vector2(-9.*morph_amount,_air_height-air+34.*morph_amount)
	else:
		frozen.hide();mesh.self_modulate.a=1.
	var effort:=Vector4.ZERO # 实际着地后，四个通道同时驱动网格铰点与甲片掠光。
	if wall_time>Charge.DRAW and wall_time<Charge.PIN:
		effort.x=smoothstep(4.12,5.99,wall_time)*(1.-smoothstep(7.29,8.34,wall_time)) # 掌根钉住桥板，主动把胸架从近侧料流旁撑起。
		effort.y=smoothstep(Charge.SHEAR-.44,Charge.SHEAR,wall_time)*(1.-smoothstep(7.36,8.08,wall_time)) # 腕甲向内骤切，绷停后回弹。
		effort.z=smoothstep(8.52,Charge.SHOULDER,wall_time)*(1.-smoothstep(10.26,11.67,wall_time)) # 对侧卷流拖着远肩与悬空手向胸晶扫入。
		var last_push:float=smoothstep(10.86,11.88,wall_time)*(1.-smoothstep(Charge.BREAK-.28,Charge.BREAK,wall_time)) # 肩背最后一次试图把上身撑离核心。
		var fail:float=smoothstep(Charge.BREAK-.28,Charge.BREAK+.01,wall_time)*(1.-smoothstep(13.73,Charge.PIN-.03,wall_time)) # 腕肘突然失力，保持片刻才在静止前沉回原跪姿。
		effort.w=last_push-.78*fail
		effort*=1. if phase_two else .86
	var vertices:PackedVector2Array=_deformation.sample(base,t,comp,rise+descend*.72,pressure,effort)
	mesh.vertices=vertices;mesh.surface.surface_update_vertex_region(0,0,vertices.to_byte_array())
	# During flight read the moving actual air-source anchors; the ground contact
	# effect uses a separately locked deck coordinate, never the falling body.
	core=to_global(mesh.anchor(Vector2(.48,.59)));face=to_global(mesh.anchor(Vector2(.42,.45)))
	hands=PackedVector2Array([to_global(mesh.anchor(Vector2(.08,.52))),to_global(mesh.anchor(Vector2(.65,.93)))])
	foot=to_global(mesh.anchor(Vector2(.23,.95))-mesh.position)
	if morph.valid and blend<1.:
		core=morph.point(1).lerp(core,blend);face=morph.point(0).lerp(face,blend)
		hands=PackedVector2Array([morph.point(4).lerp(hands[0],blend),morph.point(5).lerp(hands[1],blend)])
	energy=(.22 if not phase_two else .95)*(1.-smoothstep(.5,3.6,t))+.95*pressure
	var critical:float=smoothstep(5.95,6.44,t)
	# 脸部保护区包住眉骨、机械目镜和下颚，眼光仍落在原画的独眼镜片。
	material_body.set_shader_parameter("face_uv",Vector2(.416,.470))
	material_body.set_shader_parameter("eye_uv",Vector2(.42,.45))
	material_body.set_shader_parameter("core_uv",Vector2(.48,.59))
	material_body.set_shader_parameter("clock",t);material_body.set_shader_parameter("overload",energy)
	material_body.set_shader_parameter("joint_effort",effort)
	material_body.set_shader_parameter("energy",energy*.62);material_body.set_shader_parameter("blackout",critical*.87)
	material_body.set_shader_parameter("erasure",0.)
	material_body.set_shader_parameter("light_power",energy*.31+critical*.08+maxf(comp,0.)*.12)
	material_body.set_shader_parameter("light_center",mesh.anchor(Vector2(.48,.59)));material_body.set_shader_parameter("light_radius",100.)

## Do not replace the body at the blast. Preserve the exact final mesh while
## the synchronized source mask burns away and the independent armour exits.
func disintegrate(age:float,phase_two:bool)->void:
	material_body.set_shader_parameter("ash_age",age)
	material_body.set_shader_parameter("ash_overdrive",1. if phase_two else 0.)
	material_body.set_shader_parameter("clock",6.65+age)
	# 爆光落在金属棱线；身体与熄灭的胸晶仍有暗面，留出装甲分离的对比。
	material_body.set_shader_parameter("blackout",.87)
	material_body.set_shader_parameter("light_power",.17*exp(-age*5.))
	if age>=1.08:hide()
