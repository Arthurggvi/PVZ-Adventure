## 将 drift_streets.py 生成的交错顶点打包为一份压缩场景，运行时无需重建模型。
## 用 DRIFT_WORK 指向构筑脚本的临时目录，工程根下执行 Godot --headless --script 本文件。
extends SceneTree

## 正式街景与车厢共用一份资源。
const SCENE := "res://assets/adventure/midnight_city/world3d/drift_streets.scn"

## 每面四个顶点，每个顶点三维位置、RGBA8、两组 UV，共 32 字节。
const STRIDE := 32


## 可选的 DRIFT_R11_ZIP 指向美术源包。取八组人物与独立浮饰生成游戏纹理，不解包 PSD 或存档。
func _pack_cast() -> Error:
	var archive := OS.get_environment("DRIFT_R11_ZIP") # 离线源包位置。
	if archive.is_empty():
		return OK
	var zip := ZIPReader.new() # 只按资源名读取。
	var result := zip.open(archive) # 源包不可用时保留现有游戏图集。
	if result != OK:
		return result
	var roles := ["01_提拉米苏", "02_新春小璐", "08_园丁", "07_米露", "03_钟表匠", "05_伊芙", "06_泡泡", "04_死神"] # 第 36 至 43 槽。
	var atlas := Image.create(4096, 1536, false, Image.FORMAT_RGBA8) # 上部保留原卡构图，下部独立存放透明浮饰。
	for i: int in range(roles.size()): # 沿水平方向依次排入人物层。
		var src := Image.new() # 只保留当前角色的解码缓冲。
		result = src.load_png_from_buffer(zip.read_file("02_分层与字标/%s/人物.png" % roles[i]))
		if result != OK:
			zip.close()
			return result
		src.convert(Image.FORMAT_RGBA8)
		src.resize(512, 1152, Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(src, Rect2i(0, 0, 512, 1152), Vector2i(i * 512, 0))
		var detail := "02_分层与字标/%s/浮饰.png" % roles[i] # 部分卡面没有独立浮饰。
		if zip.file_exists(detail):
			result = src.load_png_from_buffer(zip.read_file(detail))
			if result != OK:
				zip.close()
				return result
			src.convert(Image.FORMAT_RGBA8)
			src.resize(512, 384, Image.INTERPOLATE_LANCZOS)
			atlas.blit_rect(src, Rect2i(0, 0, 512, 384), Vector2i(i * 512, 1152))
	zip.close()
	return atlas.save_webp("res://assets/adventure/midnight_city/world3d/drift_cast.webp", true, .97)


## 仅在源数据完整时保存场景。
func _initialize() -> void:
	if _pack_cast() != OK:
		quit(1)
		return
	var path := OS.get_environment("DRIFT_WORK").path_join("streets.bin") # 工程外临时顶点流。
	var file := FileAccess.open(path, FileAccess.READ) # 只读，避免修改生成源。
	if file == null:
		quit(1)
		return
	var root_node := Node3D.new() # 装配原点。
	root_node.name = "Drift"
	var roads := FileAccess.get_file_as_bytes(path.get_base_dir().path_join("guides.bin")) # 四区、每区两条近路。
	if roads.size() != 512 * 8 * 16:
		root_node.free()
		quit(1)
		return
	root_node.set_meta(&"drift_curves", roads)
	while file.get_position() < file.get_length():
		var label := file.get_buffer(16).get_string_from_ascii() # 地段或列车的名称。
		var size := file.get_32() # 当前网格字节长度。
		assert(size % (STRIDE * 4) == 0 and size <= file.get_length() - file.get_position())
		var node := MeshInstance3D.new() # 每段一个批次。
		node.name = label
		node.mesh = _read_mesh(file.get_buffer(size))
		node.layers = 2
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_node.add_child(node)
		node.owner = root_node
	var packed := PackedScene.new() # 引擎原生压缩资源。
	var error := packed.pack(root_node) # 先检查节点归属。
	if error == OK:
		error = ResourceSaver.save(packed, SCENE, ResourceSaver.FLAG_COMPRESS)
	print("Drift segments ", root_node.get_child_count(), " packed ", error)
	root_node.free()
	quit(error)


## 从 [param data] 拆出独立的几何、颜色、材质属性和三角面索引。
func _read_mesh(data: PackedByteArray) -> ArrayMesh:
	var verts := PackedVector3Array() # 世界米制坐标。
	var colors := PackedColorArray() # 表面颜色。
	var uv := PackedVector2Array() # 面内纹理坐标。
	var tags := PackedVector2Array() # 材质类别与能量。
	var indices := PackedInt32Array() # 两个三角形共用四个顶点。
	for offset: int in range(0, data.size(), STRIDE): # 单顶点字节位置。
		verts.append(Vector3(data.decode_float(offset), data.decode_float(offset + 4), data.decode_float(offset + 8)))
		colors.append(Color8(data[offset + 12], data[offset + 13], data[offset + 14]))
		uv.append(Vector2(data.decode_float(offset + 16), data.decode_float(offset + 20)))
		tags.append(Vector2(data.decode_float(offset + 24), data.decode_float(offset + 28)))
	for i: int in range(0, verts.size(), 4): # 每面首顶点。
		indices.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))
	var arrays := [] # 不生成无用的骨骼和法线缓冲。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = tags
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new() # 由单个发光材质绘制。
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
