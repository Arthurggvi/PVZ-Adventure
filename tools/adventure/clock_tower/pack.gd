## 仅在离线空工程运行。把米制截面编码为 Godot 原生网格库，不触发游戏工程全量导入。
extends SceneTree

## 读取本轮暂存流，依次还原位置、法线、材质及索引。输出只包含可实例化的共享网格。
func _init() -> void:
	var input := FileAccess.open("res://parts.bin", FileAccess.READ) # 当前离线构建目录的部件流。
	var bank := MeshLibrary.new() # 随关卡释放的共享网格容器。
	var count := input.get_32() # 名称与网格对数。
	for part: int in range(count): # 各部件没有对运行时脚本的依赖。
		var length := input.get_32() # 构件名的 ASCII 字节数。
		var vertices := input.get_32() # 已焊接顶点数。
		var elements := input.get_32() # 三角形索引数。
		var title := input.get_buffer(length).get_string_from_ascii() # 运行时使用的部件名。
		var arrays := [] # 按引擎槽位放置扁平缓冲。
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = input.get_buffer(vertices * 12).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = input.get_buffer(vertices * 12).to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV] = input.get_buffer(vertices * 8).to_vector2_array()
		arrays[Mesh.ARRAY_INDEX] = input.get_buffer(elements * 4).to_int32_array()
		var mesh := ArrayMesh.new() # 每个构件仅一份表面。
		mesh.resource_name = title
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if mesh.get_surface_count() != 1:
			quit(1)
			return
		bank.create_item(part)
		bank.set_item_name(part, title)
		bank.set_item_mesh(part, mesh)
	input.close()
	if FileAccess.file_exists("res://intaglio.gd"):
		var intaglio := load("res://intaglio.gd") as Script # 仅贵金属件有刻深和体密度，普通机械构件保持原表。
		bank.set_meta(&"letters",intaglio.plate())
		bank.set_meta(&"density",intaglio.density())
	quit(ResourceSaver.save(bank, "res://mechanism.res", ResourceSaver.FLAG_COMPRESS))
