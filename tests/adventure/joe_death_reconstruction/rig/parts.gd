## 固定区域网格池：姿态之间只旋转骨段并插值局部外形，不线性压缩整条手臂。
extends RefCounted
## 各区域的网格、双UV、材质与源骨架帧。
var rows:Array=[]
var materials:Array[ShaderMaterial]=[]
## [param owner]身体节点；[param data]离线骨段网格；[param shader]场景或裸动作材质。
func bind(owner:Node2D,data:Dictionary,shader:Shader)->void:
	var source_rows:Array=data.regions.duplicate() # 复用小腿骨框，靴子使用单独的源像素标签。
	for row:Dictionary in data.regions:
		if int(row.id) in [11,13]:
			var boot:Dictionary=row.duplicate(true)
			boot.id=14 if int(row.id)==11 else 15;source_rows.append(boot)
	for row:Dictionary in source_rows:
		if int(row.id) not in [4,5,6,7,10,11,12,13,14,15]:continue # 机械臂和完整腿甲使用刚性骨段。
		var node:=MeshInstance2D.new() # 一个区域一个固定节点。
		var mesh:=ArrayMesh.new() # 固定网格资源。
		var mat:=ShaderMaterial.new() # 区域独立参数。
		mat.shader=shader;mat.set_shader_parameter("region",float(row.id))
		node.mesh=mesh;node.material=mat
		node.z_index={6:7,7:13,4:11,5:14,10:9,11:9,12:7,13:7,14:9,15:7}.get(int(row.id),0)
		owner.add_child(node);materials.append(mat)
		var uvs:Array=[] # 每个源姿态的原图采样，不进行运行时读回。
		for points:Array in row.uvs:uvs.append(_vectors(points))
		rows.append({"id":int(row.id),"mesh":mesh,"mat":mat,"units":_vectors(row.units),"uvs":uvs,"frames":row.frames,"bones":row.bones,"indices":PackedInt32Array(row.indices)})
## [param list]JSON二维坐标转换为连续向量数组。
func _vectors(list:Array)->PackedVector2Array:
	var result:=PackedVector2Array() # 输出数组。
	for p:Array in list:result.append(Vector2(float(p[0]),float(p[1])))
	return result
## [param phase]统一姿态；[param bank]源图；[param joints]当前分段骨架。
func update(phase:Dictionary,bank:Array,joints:Dictionary,world:Dictionary,age:float,plain:bool,energy:float)->void:
	var a:int=int(phase.a) # 当前源姿态。
	var b:int=int(phase.b) # 目标源姿态。
	var q:float=float(phase.q) # 局部形体插值。
	var skin:int=4 # 同一机械部件贯穿全程，不随姿态切换图案。
	for row:Dictionary in rows:
		var first:String=row.bones[0] # 当前骨段起点。
		var last:String=row.bones[1] # 当前骨段末点。
		var start:Vector2=joints[first] # 当前起点本地坐标。
		var axis:Vector2=joints[last]-start # 当前骨轴。
		var source_axis:Vector2=bank[skin].anchors[last]-bank[skin].anchors[first] # 可见铰接轴，允许独立校正踝圈。
		var source_length:float=source_axis.length() # 源投影长度。
		var length_ratio:float=axis.length()/maxf(source_length,.01) # IK造成的合法投影修正。
		var box_a:Array=row.frames[skin].bounds # 起始形体边界。
		var box_b:Array=row.frames[skin].bounds # 目标形体边界。
		var box:=Vector4(lerpf(box_a[0],box_b[0],q),lerpf(box_a[1],box_b[1],q),lerpf(box_a[2],box_b[2],q),lerpf(box_a[3],box_b[3],q)) # 沿骨轴的局部矩形。
		var vertices:=PackedVector2Array() # 同一连续骨段上的顶点。
		var second:=PackedFloat32Array() # CUSTOM0要求浮点数组，不能转字节数组。
		var uv_b:PackedVector2Array=row.uvs[skin] # 第二姿态UV。
		var frame:Dictionary=row.frames[skin] # 原始UV网格使用的固定坐标架。
		var source_origin:=Vector2(frame.origin[0],frame.origin[1]) # 从旧坐标架精确还原源像素。
		for i:int in range(row.units.size()):
			var unit:Vector2=row.units[i] # 一致的0到1网格坐标。
			var local:=Vector2(lerpf(box.x,box.z,unit.x),lerpf(box.y,box.w,unit.y))
			var rest:Vector2=source_origin+local.rotated(float(frame.angle)) # 原图对应的真实本地源点。
			var bone_local:Vector2=(rest-bank[skin].anchors[first]).rotated(-source_axis.angle())
			bone_local.x*=length_ratio # 沿校正后的轴重建投影，不混用旧UV边框轴。
			var point:Vector2=start+bone_local.rotated(axis.angle())
			if int(row.id)>=14:
				var side:String="near" if int(row.id)==14 else "far" # 鞋绕真实踝圈旋转，尺寸固定。
				var original:Vector2=bank[skin].anchors[side+"_forefoot"]-bank[skin].anchors[side+"_heel"]
				var posed:Vector2=joints[side+"_forefoot"]-joints[side+"_heel"]
				point=joints[last]+(rest-bank[skin].anchors[last]).rotated(posed.angle()-original.angle())
			vertices.append(point)
			second.append(uv_b[i].x);second.append(uv_b[i].y)
		var arrays:Array=[] # Godot固定通道。
		arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=row.uvs[skin]
		arrays[Mesh.ARRAY_CUSTOM0]=second;arrays[Mesh.ARRAY_INDEX]=row.indices
		row.mesh.clear_surfaces()
		row.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_CUSTOM_RG_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		var mat:ShaderMaterial=row.mat # 当前表面材质。
		mat.set_shader_parameter("pose_a",bank[skin].texture);mat.set_shader_parameter("pose_b",bank[skin].texture)
		mat.set_shader_parameter("regions_a",bank[skin].mask);mat.set_shader_parameter("regions_b",bank[skin].mask)
		mat.set_shader_parameter("blend",0.);mat.set_shader_parameter("plain",plain);mat.set_shader_parameter("heat",energy)
		mat.set_shader_parameter("core",world.chest);mat.set_shader_parameter("foot",world.feet)
		mat.set_shader_parameter("death_age",-1. if plain else age)
