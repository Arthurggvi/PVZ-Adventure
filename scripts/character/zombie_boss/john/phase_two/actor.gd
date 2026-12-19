## 仅演出原型：使用正式角色的压缩动作网格，叠加可分离的过载形变。
extends Node2D

const MeshPose = preload("res://scripts/character/zombie_boss/john/mesh_pose.gd")
const Motion = preload("res://scripts/character/zombie_boss/john/motion_data.gd")
const ROOT = "res://assets/adventure/zombies/john/"
const BODY = preload("res://scripts/character/zombie_boss/john/phase_two/overload_body.gdshader")
const ECHO = preload("res://scripts/character/zombie_boss/john/phase_two/echo.gdshader")
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/echo_depth.gd")

## Production action preparation owns all decoded resource leases.
var bank: RefCounted
var pose: MeshPose
var mat: ShaderMaterial
var near_arm: MeshInstance2D
var arm_mat: ShaderMaterial
var energy: float = 0.0
var core: Vector2
var face: Vector2
var wrist: Vector2
var shoulders: PackedVector2Array = PackedVector2Array()
var echoes: Array[Dictionary] = []
var actual_pose: String = "idle"
var _last_clip: String = ""
var _last_t: float = 0.0
var grief:float=0.
var _blend_vertices:PackedVector2Array=PackedVector2Array()
var _blend_start:float=-10.
var _last_art:String=""
const PoseCache=preload("res://scripts/character/zombie_boss/john/phase_two/pose_cache.gd")
var _pose_cache:PoseCache=PoseCache.new()

func setup(disk: Texture2D, prepared: RefCounted) -> void:
	bank=prepared
	pose = MeshPose.new()
	pose.bank = bank
	pose.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat = ShaderMaterial.new(); mat.shader = BODY
	mat.set_shader_parameter("furnace_enabled",disk!=null)
	mat.set_shader_parameter("furnace_disk",disk)
	pose.material = mat
	add_child(pose)
	mat.set_shader_parameter("stand_mask",bank.resource(ROOT+"stand_mask.webp"))
	near_arm=MeshInstance2D.new(); near_arm.z_index=2; near_arm.texture_filter=pose.texture_filter
	arm_mat=mat.duplicate() as ShaderMaterial; arm_mat.set_shader_parameter("arm_only",true)
	near_arm.material=arm_mat; add_child(near_arm); near_arm.hide()
	pose.select_clip("idle","stand")
	pose.sample(0.0)
	scale = Vector2.ONE * 310.0 / 550.0
	z_index = 3900

## [param grab] 近侧机械臂向胸部折叠；[param perspective] 仅表现层的局部拟透视。
func sample(t: float, clip: String, seconds: float, grab: float, overload: float, perspective: float, recoil: float, height: float = 0.0) -> void:
	actual_pose = clip; energy = overload
	var art: String = "stand"
	match clip:
		"stomp_air": art = "air"
		"stomp_land": art = "land"
		"stellar": art = "charge"
	if _last_clip!=clip and _last_art==art and not pose.vertices.is_empty():
		_blend_vertices=pose.vertices.duplicate();_blend_start=t
	elif _last_art!=art:_blend_vertices.clear()
	pose.select_clip(clip,art)
	# 每帧从原始姿态取样，禁止在上一帧已形变的顶点上累积。
	var fps:float=float(pose.clip.fps)
	var frame:float=clampf(seconds*fps,0.,float(pose.clip.frame_count-1))
	pose.vertices=_pose_cache.interpolated(pose,frame)
	# The buffer will be deformed; force other native drivers to request their own raw frame.
	pose.frame_index=-1
	pose.position = Vector2(0,-height)
	var c: int = int(pose.get("_columns"))
	var r: int = int(pose.get("_rows"))
	var head_uv := Vector2(.39,.26)
	var core_uv := Vector2(.44,.45)
	var hand_uv := Vector2(.84,.65)
	var shoulder_uv := Vector2(.72,.37)
	if clip == "stellar":
		head_uv=Vector2(.407,.326); core_uv=Vector2(.48,.51); hand_uv=Vector2(.072,.415); shoulder_uv=Vector2(.70,.31)
	elif clip == "stomp_land":
		head_uv=Vector2(.43,.40); core_uv=Vector2(.45,.52); hand_uv=Vector2(.73,.83); shoulder_uv=Vector2(.73,.38)
	elif clip == "stomp_air":
		head_uv=Vector2(.43,.28); core_uv=Vector2(.47,.43); hand_uv=Vector2(.85,.26); shoulder_uv=Vector2(.74,.24)
	var pivot: Vector2 = pose.anchor(shoulder_uv)-pose.position
	var original_hand: Vector2 = pose.anchor(hand_uv)-pose.position
	var desired: Vector2 = pose.anchor(core_uv)-pose.position+Vector2(25,16)
	var turn: float = wrapf((desired-pivot).angle()-(original_hand-pivot).angle(),-PI,PI)
	var pulse: float = sin(t*31.0+sin(t*8.7))*overload
	var pulse2: float = sin(t*51.0+sin(t*13.9))*overload
	# Exact authored deformation; evaluate static UV weights only when topology changes.
	var weights:PackedVector3Array=_pose_cache.weights(c,r,head_uv)
	var head_delta:=Vector2(pulse*8.+pulse2*4.+grief*9.,pulse2*6.+grief*19.)
	var torso_delta:=Vector2(recoil*27.,overload*sin(t*9.1)*5.+grief*8.)
	var blending:bool=_blend_vertices.size()==pose.vertices.size() and t-_blend_start<.48
	var blend_weight:float=smoothstep(0.,.48,t-_blend_start)
	for i:int in pose.vertices.size():
		var w:Vector3=weights[i]
		var v:Vector2=pose.vertices[i]+head_delta*w.x+torso_delta*w.y-Vector2(0.,w.z*perspective*17.)
		v.x*=1.+perspective*(.20*w.z-.12*(1.-w.z))
		v.y*=1.-perspective*.055*w.z
		if blending:v=_blend_vertices[i].lerp(v,blend_weight)
		pose.vertices[i]=v
	pose.surface.surface_update_vertex_region(0,0,pose.vertices.to_byte_array())
	# 原始分区：近臂刚性旋转，躯干原姿态保留，不再拉伸衣摆。
	var gripping: bool=grab>.001 and art=="stand"
	var arm_weight: float=smoothstep(0.,.04,grab) if gripping else 0.
	var arm_scale: float=lerpf(1.0,clampf((desired-pivot).length()/maxf(1.,(original_hand-pivot).length()),.80,1.18),grab)
	near_arm.visible=gripping
	if gripping:
		near_arm.mesh=pose.surface;near_arm.texture=pose.texture
		var rot:=Transform2D(turn*grab,Vector2.ZERO).scaled(Vector2.ONE*arm_scale)
		rot.origin=pivot-rot*pivot+pose.position;near_arm.transform=rot
	var materials:Array[ShaderMaterial]=[mat]
	if gripping:materials.append(arm_mat)
	for material: ShaderMaterial in materials:
		material.set_shader_parameter("clock",t)
		material.set_shader_parameter("energy",.24+overload*1.8)
		material.set_shader_parameter("overload",overload)
		material.set_shader_parameter("face_uv",head_uv)
		material.set_shader_parameter("core_uv",core_uv)
		material.set_shader_parameter("eye_uv",head_uv)
		material.set_shader_parameter("light_power",overload*.55)
		material.set_shader_parameter("light_center",pose.anchor(core_uv))
		material.set_shader_parameter("light_radius",60.0)
		material.set_shader_parameter("cut_arm",arm_weight)
	core=to_global(pose.anchor(core_uv))
	face=to_global(pose.anchor(head_uv))
	wrist=to_global(near_arm.transform*(pose.anchor(hand_uv)-pose.position)) if gripping else to_global(pose.anchor(hand_uv))
	shoulders=PackedVector2Array([to_global(pose.anchor(Vector2(.23,.16))),to_global(pose.anchor(Vector2(.74,.14)))])
	_last_clip=clip; _last_t=t; _last_art=art

## 固定世界位置的真实网格快照；共用原始贴图，不生成截图或新纹理。
func echo(parent: Node, t: float, life: float, strength: float, shift: Vector2=Vector2.ZERO) -> void:
	var arrays:Array=pose.snapshot_arrays()
	var copy := ArrayMesh.new()
	copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node := MeshInstance2D.new()
	node.mesh=copy; node.texture=pose.texture; node.texture_filter=pose.texture_filter
	var material := ShaderMaterial.new(); material.shader=ECHO
	material.set_shader_parameter("strength",strength)
	node.material=material
	parent.add_child(node)
	node.global_transform=pose.global_transform
	node.global_position+=shift
	Depth.place(node,self)
	echoes.append({"node":node,"birth":t,"life":life,"strength":strength})

func advance_echoes(t: float) -> void:
	for i: int in range(echoes.size()-1,-1,-1):
		var record: Dictionary=echoes[i]
		var age: float=(t-float(record.birth))/float(record.life)
		var node: MeshInstance2D=record.node
		if age>=1.0:
			node.queue_free();echoes.remove_at(i);continue
		node.material.set_shader_parameter("age",age)
		node.material.set_shader_parameter("clock",t)

func clear_echoes() -> void:
	for record: Dictionary in echoes:
		if is_instance_valid(record.node): record.node.queue_free()
	echoes.clear()

