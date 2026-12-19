@tool
## 仅对家园 GLB 设定斜视过滤与地坪的受光方式。
extends EditorScenePostImport

## [param scene] 是导入后的家园模型树，返回可保存的导入场景。
func _post_import(scene: Node) -> Object:
	var panels := scene.find_children("*", "MeshInstance3D", true, false) # 聚合建筑面和陈设网格。
	if scene is MeshInstance3D:
		panels.append(scene)
	for panel: MeshInstance3D in panels: # 地板仍接收墙与家具的阴影。
		if panel.name in [&"FloorOak", &"EntryTiles"] or panel.name.ends_with("InteriorFinish") \
				or String(panel.name).contains("ReverseFinish"):
			panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for index: int in panel.mesh.get_surface_count(): # 同一资产可共享导入材质，不改游戏全局采样。
			var finish := panel.get_active_material(index) as StandardMaterial3D # glTF 的可着色材质。
			if finish != null:
				finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return scene
