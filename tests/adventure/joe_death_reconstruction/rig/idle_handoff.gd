## 源待机原图与正式Idle逐像素相同；只在接管窗口启用源0的连续骨架。
extends Node2D
const ROOT="res://tests/adventure/joe_death_reconstruction/"
var actor:Node2D
var native:Node2D
var source:MeshInstance2D
var surface:ShaderMaterial
var correction:Transform2D
var start_time:float
func bind(body:Node2D,original:Node2D)->void:
	actor=body;native=original
	var bank:Array=body.poses
	var skin:RefCounted=body.parts
	source=MeshInstance2D.new()
	source.mesh=skin.meshes[0];source.texture=bank[0].texture
	source.z_index=10
	source.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	surface=ShaderMaterial.new();surface.shader=body.render_shader
	surface.set_shader_parameter("skinned",true)
	surface.set_shader_parameter("remove_arms",false)
	surface.set_shader_parameter("pose_a",native.get("_idle"))
	surface.set_shader_parameter("pose_b",native.get("_idle"))
	surface.set_shader_parameter("regions_a",bank[0].mask)
	surface.set_shader_parameter("regions_b",bank[0].mask)
	for i:int in range(4):surface.set_shader_parameter("skin_pack_"+str(i),skin.weights[0][i])
	source.material=surface;add_child(source)
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"assets/pose_meshes.json"))
	var meta:Dictionary=data.poses[0].image_to_local
	var base:float=meta.scale
	var old_offset:=Vector2(meta.offset[0],meta.offset[1])
	var native_units:float=400./640.
	# 精确校正源0预览网格与原生父体的画布、脚点与世界尺度。
	var target:Transform2D=actor.global_transform.affine_inverse()*native.global_transform
	var map:=Transform2D(Vector2.RIGHT*native_units/base,Vector2.DOWN*native_units/base,-Vector2(205.,592.)-old_offset*native_units/base)
	correction=target*map
	hide()
	print("JOE_V7_IDLE_SOURCE_EXACT correction=",correction)
func sample(t:float)->void:
	if t<0.:
		hide();actor.hide();native.sample(0.,t+2.);return
	var bank:Array=actor.poses
	var blend:float=smoothstep(.04,.78,t)
	var transfer:float=smoothstep(.25,.78,t)
	actor.show();visible=transfer<.999
	if not visible:
		for mat:ShaderMaterial in actor.materials:mat.set_shader_parameter("handoff_role",0.)
		return
	var rest:Dictionary=bank[0].anchors
	var matrices:Array[Vector4]=[]
	# 源0每个骨段从自身真实位置进入新死亡骨架；不对整图做位置/角度插值。
	for names:Array in actor.parts.bones:
		var first:String=names[0];var last:String=names[1]
		var a:Vector2=rest[first];var ab:Vector2=rest[last]-a
		var b:Vector2=actor.to_local(actor.anchors[first]);var bb:Vector2=actor.to_local(actor.anchors[last])-b
		var angle:float=lerp_angle(ab.angle(),bb.angle(),blend)
		var axis:Vector2=Vector2.from_angle(angle)*lerpf(ab.length(),bb.length(),blend)
		var target:=Transform2D(axis/maxf(ab.length(),.001),Vector2.from_angle(angle+PI*.5),a.lerp(b,blend))
		var rest_frame:=Transform2D(ab.angle(),a)
		var m:Transform2D=target*rest_frame.affine_inverse()
		matrices.append(Vector4(m.x.x,m.y.x,m.origin.x,0.))
		matrices.append(Vector4(m.x.y,m.y.y,m.origin.y,0.))
	source.transform=correction.interpolate_with(Transform2D.IDENTITY,blend)
	surface.set_shader_parameter("bone_rows",matrices)
	surface.set_shader_parameter("core",actor.anchors.chest)
	surface.set_shader_parameter("foot",actor.anchors.feet)
	surface.set_shader_parameter("heat",float(actor.state.energy))
	surface.set_shader_parameter("handoff_role",-1.)
	surface.set_shader_parameter("handoff",transfer)
	for mat:ShaderMaterial in actor.materials:
		mat.set_shader_parameter("handoff_role",1.)
		mat.set_shader_parameter("handoff",transfer)
