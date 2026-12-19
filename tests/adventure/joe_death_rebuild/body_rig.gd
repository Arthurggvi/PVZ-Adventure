## 独立死亡蒙皮。保留原始裁片和纹理；使用固定足底的双骨链和肩肘刚性裁片。
extends Node2D

const Timeline=preload("res://tests/adventure/joe_death_rebuild/timeline.gd")
const Surface=preload("res://scripts/character/zombie_boss/joe/joe_surface_shadow.gd")
const Capture=preload("res://tests/adventure/joe_death_rebuild/body_capture.gd")
const ShaderBody=preload("res://tests/adventure/joe_death_rebuild/body.gdshader")
const ROOT:="res://assets/adventure/zombies/joe/"
const FEET:=Vector2(205.,592.)
const ANKLE:=Vector2(187.,548.)
const KNEE:=Vector2(180.,405.)
const HIP:=Vector2(151.,270.)
const NECK:=Vector2(178.,87.)
const CHEST:=Vector2(143.,181.)
const HEAD:=Vector2(172.,47.)

var actor:MeshInstance2D
var geometry:ArrayMesh
var rest:=PackedVector2Array()
var vertices:=PackedVector2Array()
var arms:Dictionary={}
var mats:Array[ShaderMaterial]=[]
var shadow:Node2D
var base:Vector2
var feet:Vector2
var stage_two:bool
var anchors:Dictionary={}
var state:Dictionary={}
var new_knee:Vector2
var new_hip:Vector2
var new_neck:Vector2
var route:Capture
var capture_time:float
var route_origin:Vector2
var capture_scale:Vector2
var depth:float=0.
var alpha:float=1.
var stretch:float=0.
var clock:float=0.

## 从正式身体获取世界比例；新节点不附着原战斗脚本。
func bind(native:Node2D,board:Sprite2D,disk:Texture2D,p2:bool)->void:
	stage_two=p2;base=native.global_scale;feet=native.global_position
	global_position=feet;global_scale=base;z_index=3950
	capture_time=7.4 if p2 else 4.15
	shadow=Surface.new();add_child(shadow);shadow.z_index=-3
	# 父体用原有无手臂裁片，绝不在完整立绘上再叠机械臂。
	actor=MeshInstance2D.new();add_child(actor);actor.z_index=1
	actor.texture=load(ROOT+"open_parent.png") as Texture2D
	actor.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	actor.material=_material(board,disk)
	mats[0].set_shader_parameter("is_parent",true)
	_build_mesh()
	var meta:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"art.json")).parts
	for side:String in ["left","right"]:
		var upper:Dictionary=meta["open_"+side+"_upper"]
		var fore:Dictionary=meta["open_"+side+"_fore"]
		var a:=Node2D.new();var b:=Node2D.new()
		add_child(a);a.add_child(b);a.z_index=-1 if side=="left" else 2
		var shoulder:=Vector2(upper.pivot[0],upper.pivot[1])
		var elbow:=Vector2(fore.pivot[0],fore.pivot[1])
		b.position=elbow-shoulder
		var us:=_piece(upper,shoulder,board,disk);a.add_child(us)
		var fs:=_piece(fore,elbow,board,disk);b.add_child(fs)
		arms[side]={"upper":a,"fore":b,"shoulder":shoulder,"elbow":elbow}
	print("JOE_REBUILD_RIG scale=",base," mesh_vertices=",rest.size()," rigid_limbs=",arms.size()*2," planted_feet=true")
	sample(0.)

func _material(board:Sprite2D,disk:Texture2D)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=ShaderBody
	var inv:Transform2D=board.global_transform.affine_inverse()
	m.set_shader_parameter("board_x",inv.x);m.set_shader_parameter("board_y",inv.y)
	m.set_shader_parameter("board_origin",inv.origin);m.set_shader_parameter("platform_tex",board.get("platform_texture"))
	m.set_shader_parameter("furnace_disk",disk);m.set_shader_parameter("has_furnace",disk!=null)
	mats.append(m);return m

func _piece(part:Dictionary,pivot:Vector2,board:Sprite2D,disk:Texture2D)->Sprite2D:
	var s:=Sprite2D.new()
	s.texture=load(ROOT+String(part.file)) as Texture2D;s.centered=false
	s.position=Vector2(part.origin[0],part.origin[1])-pivot
	s.scale=Vector2.ONE/1.6;s.material=_material(board,disk)
	s.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return s

## 64×96网格使膝部、颈部、衣料的蒙皮边缘充分细分。
func _build_mesh()->void:
	var cols:int=65;var rows:int=97
	var uv:=PackedVector2Array();var indices:=PackedInt32Array()
	rest.resize(cols*rows);vertices.resize(cols*rows);uv.resize(cols*rows)
	for y:int in range(rows):
		for x:int in range(cols):
			var k:int=y*cols+x
			var p:=Vector2(float(x)/float(cols-1),float(y)/float(rows-1))
			uv[k]=p;rest[k]=p*Vector2(400.,600.);vertices[k]=rest[k]-FEET
			if x<cols-1 and y<rows-1:indices.append_array(PackedInt32Array([k,k+1,k+cols,k+1,k+cols+1,k+cols]))
	var arr:Array=[];arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vertices;arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_INDEX]=indices
	geometry=ArrayMesh.new();geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	actor.mesh=geometry

func _upper(q:Vector2)->Vector2:
	return new_hip+(q-HIP).rotated(float(state.torso))

## 保持胫骨、大腿的段长；鞋底不跟着上身平移。头颈和外套各自有权重。
func _warp(q:Vector2)->Vector2:
	var shin:Vector2=ANKLE+(q-ANKLE).rotated(float(state.shin))
	var thigh:Vector2=new_knee+(q-KNEE).rotated(float(state.thigh))
	var leg:Vector2=thigh.lerp(shin,smoothstep(386.,427.,q.y))
	leg=leg.lerp(q,smoothstep(528.,558.,q.y))
	var upper:Vector2=_upper(q)
	var p:Vector2=leg.lerp(upper,1.-smoothstep(250.,300.,q.y))
	var head:Vector2=new_neck+(upper-new_neck).rotated(float(state.head))
	p=p.lerp(head,1.-smoothstep(70.,117.,q.y))
	# 下摆跟着骨盆而非硬拉在鞋底，衣缘的惯性和弯折独立于关节。
	var cloth_mask:float=smoothstep(273.,350.,q.y)*maxf(smoothstep(214.,282.,q.x),1.-smoothstep(83.,126.,q.x))
	var hem:float=smoothstep(300.,480.,q.y)
	var cloth:Vector2=q+(new_hip-HIP)*(1.-.16*hem)
	cloth.x+=float(state.cloth)*hem*(.35+.65*smoothstep(190.,330.,q.x))
	cloth.x-=17.*hem*absf(float(state.thigh))
	cloth.y=minf(584.,cloth.y+hem*10.*absf(float(state.torso)))
	p=p.lerp(cloth,cloth_mask)
	return p-FEET

func sample(t:float)->void:
	clock=t
	state=Timeline.sample(minf(t,capture_time),stage_two)
	new_knee=ANKLE+(KNEE-ANKLE).rotated(float(state.shin))
	new_hip=new_knee+(HIP-KNEE).rotated(float(state.thigh))
	new_neck=_upper(NECK)
	global_position=feet-Vector2(0.,float(state.lift))
	global_scale=base
	depth=0.;alpha=1.;stretch=0.
	var chest_local:Vector2=_warp(CHEST)
	if t>=capture_time:
		if route==null:
			route=Capture.new();route_origin=to_global(chest_local)
			route.setup(route_origin,Vector2(-48.,16.),1.15,0.,1)
			capture_scale=base
		var length:float=2.65 if stage_two else 2.75
		var age:float=(t-capture_time)*route.life/length
		var s:Dictionary=route.sample(age)
		depth=float(s.depth);alpha=float(s.alpha);stretch=float(s.tide)
		var sc:float=float(s.scale)
		global_scale=capture_scale*sc
		global_position=Vector2(s.pos)-chest_local*global_scale
		# 不旋转整个人；只让衣料和骨架整体顺应潮汐拉力。
	shadow.visible=t<capture_time and float(state.lift)<5.
	for k:int in range(rest.size()):
		var v:Vector2=_warp(rest[k])
		if stretch>.0:
			var axis:Vector2=(Vector2(890.88,330.24)-global_position).normalized()
			var dv:Vector2=v-chest_local
			v+=axis*dv.dot(axis)*stretch*.34
		vertices[k]=v
	geometry.surface_update_vertex_region(0,0,vertices.to_byte_array())
	for side:String in ["left","right"]:
		var a:Dictionary=arms[side]
		a.upper.position=_warp(a.shoulder)
		a.upper.rotation=deg_to_rad(float(state[side]))+float(state.torso)
		a.fore.rotation=deg_to_rad(float(state.le if side=="left" else state.re))
		anchors[side+"_shoulder"]=a.upper.global_position
		anchors[side+"_elbow"]=a.fore.global_position
		var hand:Vector2=Vector2(22.,154.) if side=="left" else Vector2(340.,113.)
		anchors[side+"_hand"]=a.fore.to_global(hand-a.elbow)
	anchors.chest=to_global(chest_local);anchors.head=to_global(_warp(HEAD));anchors.feet=global_position
	anchors.pelvis=to_global(new_hip-FEET);anchors.knee=to_global(new_knee-FEET)
	visible=alpha>.012

func light(sources:Array[Vector4],em:Dictionary={}) ->void:
	var data:Array[Vector4]=sources.slice(0,4);var count:int=data.size()
	while data.size()<4:data.append(Vector4.ZERO)
	for i:int in range(data.size()):data[i].w*=.36
	for mat:ShaderMaterial in mats:
		mat.set_shader_parameter("clock",clock);mat.set_shader_parameter("energy",minf(.95,float(state.power)*.48))
		mat.set_shader_parameter("crack_amount",smoothstep(5.28,5.52,clock) if stage_two else .26*smoothstep(2.64,2.80,clock))
		mat.set_shader_parameter("strain",0.);mat.set_shader_parameter("power_off",float(state.off))
		mat.set_shader_parameter("body_feet",global_position);mat.set_shader_parameter("body_world_height",580.*global_scale.y)
		mat.set_shader_parameter("light_count",count);mat.set_shader_parameter("light_sources",data)
		mat.set_shader_parameter("depth",depth);mat.set_shader_parameter("opacity",alpha)
		mat.set_shader_parameter("centre",anchors.chest)
		mat.set_shader_parameter("sink_axis",(Vector2(890.88,330.24)-Vector2(anchors.chest)).normalized())
		for key:String in em:mat.set_shader_parameter(key,em[key])
