## 死亡演出专用三角网格缓存。保持实际顶点、颜色及UV不变，
## 仅更新已分配的GPU缓冲，避免 Compatibility 每次重绘申请新几何。
extends RefCounted
## Godot 4.7 的实际格式：2D位置两个 float32；RGBA8 + UV float32×2。
## 初始化时仍通过 RenderingServer 查询布局，拒绝不支持的格式。
var mesh:ArrayMesh
var capacity:int=0
var index_capacity:int=0
var previous_count:int=0
var attribute_stride:int=12
var color_offset:int=0
var uv_offset:int=4
var peak_vertices:int=0
var rebuilds:int=0

func _reserve(required:int,index_count:int)->bool:
	if required<=capacity and index_count<=index_capacity:return true
	# 仅在高水位增长时扩容，固定两倍边界；16bit索引足够覆盖主场。
	var size:int=maxi(256,capacity)
	while size<required or size*4<index_count:size*=2
	if size>32768:return false
	var v:=PackedVector2Array();v.resize(size)
	var c:=PackedColorArray();c.resize(size)
	var u:=PackedVector2Array();u.resize(size)
	var ix:=PackedInt32Array();ix.resize(size*6)
	var data:Array=[];data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=v;data[Mesh.ARRAY_COLOR]=c
	data[Mesh.ARRAY_TEX_UV]=u;data[Mesh.ARRAY_INDEX]=ix
	var next:=ArrayMesh.new()
	next.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	next.custom_aabb=AABB(Vector3(-4096.,-4096.,-1.),Vector3(8192.,8192.,2.))
	var format:int=next.surface_get_format(0)
	if RenderingServer.mesh_surface_get_format_vertex_stride(format,size)!=8:return false
	attribute_stride=RenderingServer.mesh_surface_get_format_attribute_stride(format,size)
	color_offset=RenderingServer.mesh_surface_get_format_offset(format,size,Mesh.ARRAY_COLOR)
	uv_offset=RenderingServer.mesh_surface_get_format_offset(format,size,Mesh.ARRAY_TEX_UV)
	if attribute_stride<12 or color_offset+4>attribute_stride or uv_offset+8>attribute_stride:return false
	mesh=next;capacity=size;index_capacity=ix.size();previous_count=0;rebuilds+=1
	return true

## [param indices]保留原始几何拓扑；[param vertices]和[ param colors]保持原演出采样。
## 空白索引退化为同一顶点，不产生残影。
func submit(node:CanvasItem,indices:PackedInt32Array,vertices:PackedVector2Array,colors:PackedColorArray,uv:PackedVector2Array=PackedVector2Array())->void:
	if indices.is_empty():return
	if not _reserve(vertices.size(),indices.size()):
		# 非预期格式仍保留原表现，避免少数平台完全看不到电弧。
		RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(),indices,vertices,colors,uv)
		return
	var position:PackedByteArray=vertices.to_byte_array()
	if position.size()!=vertices.size()*8:
		RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(),indices,vertices,colors,uv)
		return
	var attributes:=PackedByteArray();attributes.resize(vertices.size()*attribute_stride)
	for i:int in range(vertices.size()):
		# 颜色使用与原始 ArrayMesh 相同的RGBA8量化。
		var p:int=i*attribute_stride
		var col:Color=colors[i] if i<colors.size() else Color.WHITE
		attributes[p+color_offset]=roundi(clampf(col.r,0.,1.)*255.)
		attributes[p+color_offset+1]=roundi(clampf(col.g,0.,1.)*255.)
		attributes[p+color_offset+2]=roundi(clampf(col.b,0.,1.)*255.)
		attributes[p+color_offset+3]=roundi(clampf(col.a,0.,1.)*255.)
		if i<uv.size():
			attributes.encode_float(p+uv_offset,uv[i].x);attributes.encode_float(p+uv_offset+4,uv[i].y)
	var index_bytes:=PackedByteArray();index_bytes.resize(maxi(indices.size(),previous_count)*2)
	for i:int in range(indices.size()):index_bytes.encode_u16(i*2,indices[i])
	var rid:RID=mesh.get_rid()
	RenderingServer.mesh_surface_update_vertex_region(rid,0,0,position)
	RenderingServer.mesh_surface_update_attribute_region(rid,0,0,attributes)
	RenderingServer.mesh_surface_update_index_region(rid,0,0,index_bytes)
	previous_count=indices.size();peak_vertices=maxi(peak_vertices,vertices.size())
	node.draw_mesh(mesh,null)
