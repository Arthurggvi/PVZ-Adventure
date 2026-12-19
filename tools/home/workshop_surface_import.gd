## 工作台主网格和可动零件共用顶点色，避免导入器为首个表面复用无顶点色的材质。
@tool
extends "res://tools/home/starter_surface_import.gd"

## 沿用家园斜视过滤，开启 [param scene] 所有着色表面的顶点色后返回同一模型。
func _post_import(scene: Node) -> Object:
	super._post_import(scene)
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false): # 包括各自具有枢轴的零件。
		for index: int in part.mesh.get_surface_count(): # 玻璃和烤漆同样需要保留原有颜色。
			var finish := part.get_active_material(index) as StandardMaterial3D # glTF 原材质，不替换模型的共享图集。
			if finish != null:
				finish.vertex_color_use_as_albedo = true
	return scene
