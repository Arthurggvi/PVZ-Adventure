## 离线从项目家具模型渲染透明目录图集，命令行分隔符后的参数是输出 PNG 路径。
extends SceneTree

## 等待渲染树就绪后在独立视口生成图集。
func _initialize() -> void:
	call_deferred("_render_catalog")

## 用统一光照和等比取景逐个绘制正式家具。必须使用图形渲染器。
func _render_catalog() -> void:
	var arguments := OS.get_cmdline_user_args() # 在调用方选定的独立路径生成可检查的图集。
	if DisplayServer.get_name() == "headless" or arguments.is_empty() or arguments[0].get_extension().to_lower() != "png":
		push_error("需要图形渲染器和一个 PNG 输出路径。")
		quit(1)
		return
	var workshop := "--workshop" in arguments # 三件特殊家具单独烘焙，沿用大格清晰度。
	var collection := "--collection" in arguments and not workshop # 原图集与新藏品图集均可独立重建。
	var cell := HomeDecorCatalog.COLLECTION_ART_CELL if collection else HomeDecorCatalog.ART_CELL # 逻辑单格像素。
	var columns := HomeDecorCatalog.COLLECTION_ART_COLUMNS if collection else HomeDecorCatalog.ART_COLUMNS # 固定列布局。
	var viewport := SubViewport.new() # 仅持有当前绘制家具的透明视口。
	viewport.size = Vector2i(cell, cell)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var stage := Node3D.new() # 一组重复使用的摄影棚节点。
	viewport.add_child(stage)
	var world := WorldEnvironment.new() # 隔离照明环境。
	var lighting := Environment.new() # 统一环境光保留浅色布料与陶瓷细节。
	lighting.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	lighting.ambient_light_color = Color("#ebecff")
	lighting.ambient_light_energy = .52
	world.environment = lighting
	stage.add_child(world)
	var key := DirectionalLight3D.new() # 偏暖的主光照出家具与原纹理。
	key.rotation_degrees = Vector3(-49.0, -29.0, 0.0)
	key.light_color = Color("#fff0db")
	key.light_energy = .83
	key.shadow_enabled = true
	stage.add_child(key)
	var fill := DirectionalLight3D.new() # 较弱的冷色辅光提亮侧面。
	fill.rotation_degrees = Vector3(-35.0, 142.0, 0.0)
	fill.light_color = Color("#d2e2fe")
	fill.light_energy = .34
	stage.add_child(fill)
	var camera := Camera3D.new() # 正交镜头保持目录比例。
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(camera)
	camera.make_current()

	var catalog := HomeDecorCatalog.Collection.ASSETS if collection else HomeDecorCatalog.BASE_ASSETS # 绘制顺序与抽屉卡片索引一致。
	if workshop:
		catalog = HomeDecorCatalog.Workshop.ASSETS
		columns = catalog.size()
	var library := HomeFurnitureSet.new(Callable()) # 使用正式游戏同一套惰性资源入口。
	var atlas := Image.create_empty(cell * columns, cell * ceili(float(catalog.size()) / columns), false, Image.FORMAT_RGBA8) # 剩余格保持透明。
	var index := 0 # 下一张家具的行列索引。
	for id: StringName in catalog: # 按可领取身份逐项绘制。
		var definition := library.definition(id) # 包含正式模型和原交互配置。
		if definition == null or definition.model == null:
			push_error("目录缺少正式模型 " + String(id))
			quit(1)
			return
		var asset: Dictionary = catalog[id] # 米制包络用于独立取景。
		var target := Vector3.UP * float(asset.height) * .5 # 相机围绕模型垂直中心构图。
		var model := definition.model.instantiate() as Node3D # 每次只将一种家具放入视口。
		stage.add_child(model)
		model.scale = definition.model_scale
		camera.position = target + Vector3(3.5, 3., 5.)
		camera.look_at(target)
		var extents := Vector2.ZERO # 模型包络在正交镜头中的覆盖范围。
		for x: float in [-asset.size.x * .5, asset.size.x * .5]: # 枚举完整包络的八个角。
			for y: float in [-asset.height * .5, asset.height * .5]: # 上下两侧的高度偏移。
				for z: float in [-asset.size.y * .5, asset.size.y * .5]: # 前后两侧的深度偏移。
					var rotated := camera.basis.inverse() * Vector3(x, y, z) # 将角点投影到相机右侧与上侧。
					extents = extents.max(Vector2(absf(rotated.x), absf(rotated.y)))
		camera.size = maxf(extents.x, extents.y) * 2.32
		for unused: int in 4: # 等候新模型完成渲染。
			await RenderingServer.frame_post_draw
		var rendered := viewport.get_texture().get_image() # 保留模型预览和透明背景。
		rendered.convert(Image.FORMAT_RGBA8)
		atlas.blit_rect(rendered, Rect2i(0, 0, cell, cell), Vector2i(index % columns, floori(float(index) / columns)) * cell)
		stage.remove_child(model)
		model.free()
		index += 1
	if atlas.save_png(arguments[0]) != OK:
		quit(1)
		return
	print("CATALOG_ART ", index, " ", atlas.get_size())
	quit()
