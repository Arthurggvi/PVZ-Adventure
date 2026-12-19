## 原生乔关节和脚底锁定，仅在预览使用独立破坏材质。
extends RefCounted
const ROOT="res://tests/adventure/joe_death_blast_preview/"
const ART="res://assets/adventure/zombies/joe/"
const Score=preload(ROOT+"score.gd")
const Body=preload(ROOT+"body.gdshader")
const Limb=preload(ROOT+"limb.gdshader")
var body:Node2D
var mats:Dictionary={}
var sprites:Dictionary={}
var textures:Dictionary={}
var prepared:Dictionary={}
var anchors:Dictionary={}
var pose:Dictionary={}
var cuts:Vector4=Vector4.ZERO
var cut_times:Dictionary={}
var main_at:float
var stage_two:bool
var disk:Texture2D
var foot:Vector2
var destroyed:bool=false
func bind(native:Node2D,tex:Texture2D,p2:bool)->void:
	body=native;disk=tex;stage_two=p2;main_at=Score.main_time(p2);foot=body.global_position
	# 只读取正式原画及已存在的 idle→open 配准数据。
	for path:String in body.resource_paths(&"voltage"):prepared[path]=load(path)
	assert(body.select(&"voltage",prepared))
	var old:ShaderMaterial=body.get("_body")
	var mat:ShaderMaterial=_new_mat(Body,"parent")
	for u:Dictionary in old.shader.get_shader_uniform_list():
		var value:Variant=old.get_shader_parameter(u.name)
		if value!=null:mat.set_shader_parameter(u.name,value)
	body.set("_body",mat);body.get("_parent").material=mat
	textures.parent=prepared[ART+"open_parent.png"]
	for side:String in ["left","right"]:
		var a:Dictionary=body.get("_arms")[side]
		for part:String in ["upper","fore"]:
			var key:String=side+"_"+part
			var sprite:Sprite2D=a.us if part=="upper" else a.fs
			sprites[key]=sprite;textures[key]=sprite.texture
			sprite.material=_new_mat(Limb,key)
	body.get("_aura").hide()
	body.sample(0.,0.)
	print("JOE_BLAST_RIG native_source=true feet=",foot," fracture_materials=",mats.size())
func _new_mat(shader:Shader,key:String)->ShaderMaterial:
	var mat:=ShaderMaterial.new();mat.shader=shader
	var im:Image=Image.load_from_file(ProjectSettings.globalize_path(ROOT+key+"_cut.png"))
	assert(im!=null and not im.is_empty())
	mat.set_shader_parameter("fracture_map",ImageTexture.create_from_image(im))
	mat.set_shader_parameter("furnace_disk",disk);mat.set_shader_parameter("has_furnace",disk!=null)
	mats[key]=mat;return mat
func release(group:int,t:float)->void:
	if group>=1 and group<=4 and not cut_times.has(group):cut_times[group]=t
func sample(t:float)->void:
	pose=Score.pose(t,stage_two)
	# 不弯腿、不旋转身体、不缩放身体；动作来自上身发力和爆炸反冲。
	body.global_position=foot
	body.sample(.72,t)
	body.state=pose.duplicate()
	var mat:ShaderMaterial=mats.parent
	for key:String in ["lean","sink","cloth"]:mat.set_shader_parameter(key,pose[key])
	mat.set_shader_parameter("pose_mix",pose.mix)
	var arms:Dictionary=body.get("_arms")
	for side:String in ["left","right"]:
		var part:Dictionary=arms[side]
		part.upper.position=body.call("_bend",part.shoulder,float(pose.lean),float(pose.sink))
		part.upper.rotation=deg_to_rad(float(pose[side]))+float(pose.lean)*.4
		part.fore.rotation=deg_to_rad(float(pose.le if side=="left" else pose.re))
		part.upper.visible=float(pose.mix)>.015
		anchors[side+"_shoulder"]=part.upper.global_position
		anchors[side+"_elbow"]=part.fore.global_position
		anchors[side+"_hand"]=part.fore.to_global((Vector2(22.,154.) if side=="left" else Vector2(352.,112.))-part.elbow)
	anchors.chest=map_point("parent",Vector2(143.,181.)/Vector2(400.,600.))
	anchors.neck=map_point("parent",Vector2(221.,84.)/Vector2(400.,600.))
	anchors.pelvis=map_point("parent",Vector2(158.,280.)/Vector2(400.,600.))
	anchors.feet=foot
	for group:int in cut_times:cuts[group-1]=smoothstep(float(cut_times[group]),float(cut_times[group])+.055,t)
	var a:float=t-main_at
	# 同一爆炸时间和源图像素遮罩销毁本体，不是隐去一张完整贴图。
	for m:ShaderMaterial in mats.values():
		m.set_shader_parameter("cuts",cuts)
		m.set_shader_parameter("destruction",a if a>=0. else -1.)
		m.set_shader_parameter("internal_heat",float(pose.heat))
		m.set_shader_parameter("clock",t);m.set_shader_parameter("energy",minf(.9,float(pose.energy)))
		m.set_shader_parameter("strain",0.);m.set_shader_parameter("body_feet",foot)
		m.set_shader_parameter("body_world_height",body.global_scale.y*580.)
	body.get("_aura").hide()
	if a>.27:
		body.hide()
		if not destroyed:destroyed=true;print("JOE_BLAST_BODY_DESTROYED at=",t," scale_unchanged=",body.scale)
func map_point(layer:String,uv:Vector2)->Vector2:
	if layer=="parent":
		return body.to_global(body.call("_bend",uv*Vector2(400.,600.),float(pose.get("lean",0.)),float(pose.get("sink",0.))))
	var s:Sprite2D=sprites[layer]
	return s.to_global(uv*Vector2(s.texture.get_size()))
func illuminate(sources:Array[Vector4],em:Dictionary)->void:
	var data:Array[Vector4]=sources.slice(0,4)
	var count:int=data.size()
	while data.size()<4:data.append(Vector4.ZERO)
	for mat:ShaderMaterial in mats.values():
		mat.set_shader_parameter("light_count",count);mat.set_shader_parameter("light_sources",data)
		for key:String in em:mat.set_shader_parameter(key,em[key])
