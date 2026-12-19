## 连续全幅皮肤网格：共享顶点通过GPU混合13骨段，避免分割切口和逐帧重建。
extends RefCounted
var materials:Array[ShaderMaterial]=[] # 与原生环境共享的唯一身体材质。
var node:MeshInstance2D # 固定身体节点。
var meshes:Array[ArrayMesh]=[] # 五个静态源网格。
var weights:Array=[] # 源像素的完整骨段归属。
var bones:Array=[] # 语义骨轴端点，与离线ID严格一致。
var mat:ShaderMaterial # 身体表面和蒙皮参数。
var current:int=-1 # 当前清晰皮肤索引。
## [param owner]身体根；[param data]资产元数据；[param shader]带原生受光的表面。
func bind(owner:Node2D,data:Dictionary,shader:Shader,bank:Array)->void:
	mat=ShaderMaterial.new();mat.shader=shader;mat.set_shader_parameter("skinned",true);mat.set_shader_parameter("remove_arms",true)
	materials.append(mat);node=MeshInstance2D.new();node.material=mat;node.z_index=10;owner.add_child(node)
	for row:Dictionary in data.regions:bones.append(row.bones)
	var root:String=owner.get_script().resource_path.get_base_dir()+"/../assets/" # 已授权源资产目录。
	for i:int in range(data.poses.size()):
		var row:Dictionary=data.poses[i] # 当前源图和精确像素到本地变换。
		var size:=Vector2(row.size[0],row.size[1]) # 原图画布尺寸。
		var columns:int=int(ceil(size.x/8.)) # 8源像素网格，保留原图轮廓。
		var rows:int=int(ceil(size.y/8.)) # 纵向网格数量。
		var offset:=Vector2(row.image_to_local.offset[0],row.image_to_local.offset[1]) # 原脚点基准。
		var scale_value:float=float(row.image_to_local.scale) # 原始比例。
		var vertices:=PackedVector2Array();var uv:=PackedVector2Array();var indices:=PackedInt32Array() # 静态网格通道。
		for y:int in range(rows+1):
			for x:int in range(columns+1):
				var point:=Vector2(float(x)/columns,float(y)/rows) # 完整纹理UV。
				uv.append(point);vertices.append(point*size*scale_value+offset)
		for y:int in range(rows):
			for x:int in range(columns):
				var first:int=y*(columns+1)+x # 共享顶点的左上角。
				var below:int=first+columns+1 # 共享顶点的左下角。
				indices.append_array(PackedInt32Array([first,first+1,below,first+1,below+1,below]))
		var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX) # 一次性上传静态网格。
		arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_INDEX]=indices
		var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);meshes.append(mesh)
		var packs:Array[Texture2D]=[] # 四张RGBA记录十三骨段的连续归一化权重。
		for pack:int in range(4):
			var image:Image=Image.load_from_file(root+"skin_pack_%02d_%d.png"%[i,pack])
			packs.append(ImageTexture.create_from_image(image))
		weights.append(packs)
## [param phase]动作区间；[param joints]当前骨架；[param world]当前光照锚点。
func update(phase:Dictionary,bank:Array,joints:Dictionary,world:Dictionary,age:float,plain:bool,energy:float)->void:
	var skin:int=4 # 全程同一套真实表面；姿态库只驱动骨架，禁止整身换页。
	if skin!=current:
		current=skin;node.mesh=meshes[skin]
		mat.set_shader_parameter("pose_a",bank[skin].texture);mat.set_shader_parameter("pose_b",bank[skin].texture)
		for pack:int in range(4):mat.set_shader_parameter("skin_pack_"+str(pack),weights[skin][pack])
		mat.set_shader_parameter("regions_a",bank[skin].mask);mat.set_shader_parameter("regions_b",bank[skin].mask)
		mat.set_shader_parameter("blend",0.)
	var packed:Array[Vector4]=[] # 每骨两行仿射矩阵，只有26个GPU常量每帧更新。
	for names:Array in bones:
		var first:String=names[0];var last:String=names[1] # 当前骨轴的名称。
		var source:Vector2=bank[skin].anchors[first] # 源骨起点。
		var source_axis:Vector2=bank[skin].anchors[last]-source # 源骨轴。
		var start:Vector2=joints[first] # 当前骨起点。
		var axis:Vector2=joints[last]-start # 当前骨轴。
		var ratio:float=axis.length()/maxf(source_axis.length(),.001) # 仅沿骨轴调整投影长度。
		var target:=Transform2D(Vector2.from_angle(axis.angle())*ratio,Vector2.from_angle(axis.angle()+PI*.5),start) # 保留截面厚度。
		var rest:=Transform2D(source_axis.angle(),source) # 源骨坐标系。
		var transform:Transform2D=target*rest.affine_inverse() # 源本地像素到当前本地位置。
		packed.append(Vector4(transform.x.x,transform.y.x,transform.origin.x,0.))
		packed.append(Vector4(transform.x.y,transform.y.y,transform.origin.y,0.))
	mat.set_shader_parameter("bone_rows",packed);mat.set_shader_parameter("plain",plain)
	mat.set_shader_parameter("core",world.chest);mat.set_shader_parameter("foot",world.feet)
	mat.set_shader_parameter("heat",energy);mat.set_shader_parameter("death_age",-1. if plain else age)
