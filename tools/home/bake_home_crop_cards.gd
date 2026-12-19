## 将卡牌目录的既有静态姿态离线裁切为家园 PNG；命令行分隔符后传入输出目录。
extends SceneTree

## 留出少量安全边距，用于预览中相距较远的部件。
const FRAME := 512
## 输出图像最长边；家园特写能看清原卡面细节。
const EDGE := 192
## 贴图透明边缘用裁切材质检测，边距容许线性采样。
const PAD := 3


## 图形后端和游戏 Autoload 就绪后按物种烘焙。
func _initialize() -> void:
	call_deferred("_bake")


## 每次只渲染一个没有卡框、战斗角色和交互脚本的静态预览。
func _bake() -> void:
	var arguments := OS.get_cmdline_user_args() # 外部空目录，可在纳入项目文件之前察看。
	if DisplayServer.get_name() == "headless" or arguments.size() != 1:
		push_error("需要图形渲染器和一个目录。")
		quit(1)
		return
	var bake_path := arguments[0] # PNG 输出目录，调用端负责决定何时更新项目素材。
	if DirAccess.make_dir_recursive_absolute(bake_path) != OK:
		push_error("无法建立输出目录 " + bake_path)
		quit(1)
		return
	var cards := root.get_node(^"AllCards") # 唯一的静态卡面入口。
	var viewport := SubViewport.new() # 只存在于此次离线烘焙中。
	viewport.size = Vector2i.ONE * FRAME
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var saved := 0 # 已输出的有效植物图数量。
	var missing := PackedInt32Array() # 没有可用静态图的身份须显式报告。
	for reference: ResourceCardReference in cards.get_references(ResourceCardReference.CardType.Plant): # 按权威目录顺序检查全部植物。
		var species := reference.content_id # 与正式种子存档共同使用的物种编号。
		if not PlantCardInstance.is_plant_type(species) or species == CharacterRegistry.PlantType.P039MariGold:
			continue
		var preview: Node2D = cards.create_static_preview(reference) # 保留原卡片的手绘姿态与局部层级。
		if preview == null:
			missing.append(species)
			continue
		preview.transform = Transform2D.IDENTITY
		viewport.add_child(preview)
		var bounds := _sprite_bounds(preview) # 以原图内容测量缩放，预防宽大植株被裁掉。
		if bounds.has_area():
			var scale_factor := (FRAME - 48.0) / maxf(bounds.size.x, bounds.size.y) # 取景保留各轴高宽比。
			preview.scale = Vector2.ONE * scale_factor
			preview.position = Vector2.ONE * (FRAME * .5) - bounds.get_center() * scale_factor
			for draw: int in 2: # 等待视口接纳新节点和相机空间。
				await RenderingServer.frame_post_draw
			var art := viewport.get_texture().get_image() # GPU 合成结果保留真实轮廓。
			art.convert(Image.FORMAT_RGBA8)
			if _save_crop(art, bake_path.path_join("%d.png" % species)):
				saved += 1
			else:
				missing.append(species)
		else:
			missing.append(species)
		viewport.remove_child(preview)
		preview.free()
	print("HOME_CROP_ART  saved=", saved, "  missing=", missing)
	quit(0 if missing.is_empty() and saved > 0 else 1)


## 合并 [param preview] 的可见精灵四角，保留经过旋转和非等比缩放后的完整包络。
func _sprite_bounds(preview: Node2D) -> Rect2:
	var bounds := Rect2() # 尚未看见第一个实际图像时保持空包络。
	for child: Node in preview.find_children("*", "Sprite2D", true, false): # 卡牌美术仅由精灵及其变换容器组成。
		var sprite := child as Sprite2D # 单个图像部件，可能隐藏眼帧或其他备用绘制状态。
		if sprite.texture == null or not sprite.is_visible_in_tree():
			continue
		var rect := sprite.get_rect() # 原图矩形，Sprite2D 已折入区域和居中设置。
		var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)] # 各轴极值可能落在任意一角。
		var part := Rect2(sprite.global_transform * corners[0], Vector2.ZERO) # 由第一点开始，避免把原点误计为图像。
		for corner: Vector2 in corners: # 所有角转换至仅含预览树的画布坐标。
			part = part.expand(sprite.global_transform * corner)
		bounds = part if not bounds.has_area() else bounds.merge(part)
	return bounds


## 从 [param art] 剪出可见像素，按比例缩小并保存至 [param path]；空图和写入失败返回 false。
func _save_crop(art: Image, path: String) -> bool:
	var used := art.get_used_rect() # 已排除卡框，只剩植株与其透明边缘。
	if not used.has_area():
		return false
	var crop := art.get_region(used) # 独立于视口释放的 RGBA 图像。
	var fit := float(EDGE - PAD * 2) / float(maxi(used.size.x, used.size.y)) # 最长边统一，短边以原比例保存。
	crop.resize(maxi(1, roundi(used.size.x * fit)), maxi(1, roundi(used.size.y * fit)), Image.INTERPOLATE_LANCZOS)
	var padded := Image.create_empty(crop.get_width() + PAD * 2, crop.get_height() + PAD * 2, false, Image.FORMAT_RGBA8) # 过滤采样不接触图像边界。
	padded.blit_rect(crop, Rect2i(Vector2i.ZERO, crop.get_size()), Vector2i.ONE * PAD)
	# 透明视口对源 RGB 做了混合，先恢复半透明像素的原亮度再扩边。
	for y: int in padded.get_height(): # 纵向遍历裁切后的贴图。
		for x: int in padded.get_width(): # 横向校正抗锯齿边缘。
			var pixel := padded.get_pixel(x, y) # 保留精灵绘制结果的原 Alpha。
			if pixel.a > .001 and pixel.a < .999:
				padded.set_pixel(x, y, Color(minf(pixel.r / pixel.a, 1.0), minf(pixel.g / pixel.a, 1.0), minf(pixel.b / pixel.a, 1.0), pixel.a))
	padded.fix_alpha_edges()
	return padded.save_png(path) == OK
