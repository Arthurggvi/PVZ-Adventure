## 第三姿态可见胸腹的同源清理底板：只覆盖胸腰四角，补闭合手臂分离后露出的遮挡空缺。
extends Node2D
const CORNERS:Array[String]=["chest_left","chest_right","waist_right","waist_left"]
var mat:ShaderMaterial # 公开给父导演，接入与身体相同的环境/热度参数。
var source_uvs:PackedVector2Array=PackedVector2Array() # 始终为原pose03的四个UV。
var _mesh:ArrayMesh
var _surface:MeshInstance2D

## root_asset_path为assets目录，poses沿用主身体已加载的姿态库，surface_shader为同一身体Shader。
func bind(root_asset_path:String,poses:Array,surface_shader:Shader)->void:
	z_index=8
	if is_instance_valid(_surface):_surface.queue_free()
	var path:String=root_asset_path.path_join("joe_pose_03_anchors.json")
	var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	var size:Vector2=Vector2(float(source.canvas[0]),float(source.canvas[1]))
	source_uvs.clear()
	for key:String in CORNERS:
		var pair:Array=source.anchors[key]
		source_uvs.append(Vector2(float(pair[0]),float(pair[1]))/size)
	mat=ShaderMaterial.new();mat.shader=surface_shader
	mat.set_shader_parameter("region",2.)
	mat.set_shader_parameter("pose_a",poses[3].texture);mat.set_shader_parameter("pose_b",poses[3].texture)
	# 主库的pose03 mask就是rig_regions_03，避免另建分区或篡改母图。
	mat.set_shader_parameter("regions_a",poses[3].mask);mat.set_shader_parameter("regions_b",poses[3].mask)
	mat.set_shader_parameter("blend",0.);mat.set_shader_parameter("opacity",1.)
	mat.set_shader_parameter("plain",true);mat.set_shader_parameter("death_age",-1.)
	_mesh=ArrayMesh.new();_surface=MeshInstance2D.new()
	_surface.name="VisibleChestUnderlay";_surface.mesh=_mesh;_surface.material=mat
	add_child(_surface)
	visible=false

## 当前local同名四角决定形体；world_anchors只供同一材质的世界光照，age为主爆后真实秒。
func sample(local_joints:Dictionary,world_anchors:Dictionary,age:float,plain:bool)->void:
	if mat==null:return
	visible=age<.02 # 包括裸动作模式：绝不填回已拆壳的缺口。
	if not visible:return
	var vertices:=PackedVector2Array()
	var second:=PackedFloat32Array()
	for index:int in range(CORNERS.size()):
		var key:String=CORNERS[index]
		if not local_joints.has(key):visible=false;return
		vertices.append(Vector2(local_joints[key]))
		second.append(source_uvs[index].x);second.append(source_uvs[index].y)
	var arrays:Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=source_uvs
	arrays[Mesh.ARRAY_CUSTOM0]=second;arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,0,2,3])
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_CUSTOM_RG_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mat.set_shader_parameter("plain",plain);mat.set_shader_parameter("death_age",-1. if plain else age)
	var chest:Vector2=world_anchors.get("chest",world_anchors.get("chest_core",to_global((vertices[0]+vertices[1])*.5)))
	var feet:Vector2=world_anchors.get("feet",world_anchors.get("deck",global_position))
	mat.set_shader_parameter("core",chest);mat.set_shader_parameter("foot",feet)
