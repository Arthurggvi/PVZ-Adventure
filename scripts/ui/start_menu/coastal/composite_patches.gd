## 把三处陆地风和一组有遮挡顺序的港口绘制放入同一张原生像素图集。
extends RefCounted

## 着色器在原全景四边形上选择当前上游或局部合成结果。
const DISPLAY_SHADER := preload("res://shaders/ui/main_menu/composite_patches.gdshader")
## 前树、后树、棚布各占一块；着色器的第四块留给港口。
const WIND_COUNT := 3
## 平移按 16 像素对齐，保留原三角形在光栅分组内的插值相位。
const RASTER_ALIGNMENT := 16

## 上游受光或入口高亮纹理的完整原画尺寸。
var canvas_size := Vector2i.ZERO
## 图集视口的实际尺寸，未通过布局校验时为零。
var size := Vector2i.ZERO
## 各块在母图中的半开像素范围，含供双线性过滤读取的一圈原画。
var regions: Array[Rect2i] = []
## 与 [member regions] 一一对应的图集左上角，单位为整像素。
var origins: Array[Vector2i] = []

## [param canvas] 是上游原画尺寸，[param wind] 依次描述三个风区。
## [param harbor]、[param boat]、[param dock] 共占一块，保留水面、船和码头的原绘制顺序。
## 成功时发布四块布局。缺失、越界、保护边相交或排布没有节省像素时清空布局并返回 false。
func configure(canvas: Vector2i, wind: Array[Rect2], harbor: Rect2, boat: Rect2, dock: Rect2) -> bool:
	canvas_size = Vector2i.ZERO
	size = Vector2i.ZERO
	regions.clear()
	origins.clear()
	if canvas.x < 2 or canvas.y < 2 or wind.size() != WIND_COUNT:
		return false
	var canvas_bounds := Rect2i(Vector2i.ZERO, canvas) # 引擎边缘夹取只作用于原画的四条外边。
	var effects: Array[Rect2] = wind.duplicate() # 各绘制项先分别校验，以免合并隐藏缺失的港口数据。
	effects.append_array([harbor, boat, dock])
	for effect: Rect2 in effects: # 每项都必须有可绘制的有限原画范围。
		if not effect.is_finite() or not effect.has_area() or not Rect2(canvas_bounds).encloses(effect):
			return false
	effects.resize(WIND_COUNT)
	effects.append(harbor.merge(boat).merge(dock))
	var boxes: Array[Rect2i] = [] # 全部通过后才交给构图方。
	for effect: Rect2 in effects: # 向外取整以包含原几何的全部纹素中心。
		var first := Vector2i(effect.position.floor()) # 可能有覆盖的首个像素。
		var end_pixel := Vector2i(effect.end.ceil()) # 半开范围的末端。
		var box := Rect2i(first, end_pixel - first).grow(1).intersection(canvas_bounds) # 在原画边缘截断采样保护圈。
		for other: Rect2i in boxes: # 保护圈只允许读取属于本块的底板或绘制结果。
			if box.intersects(other):
				return false
		boxes.append(box)
	var placements: Array[Vector2i] = [] # 第一行港口，第二行前树，最后一行并排放后树与棚布。
	placements.resize(boxes.size())
	var port := boxes[WIND_COUNT] # 同行保留水面、船和码头的遮挡顺序。
	placements[WIND_COUNT] = _aligned_origin(Vector2i.ZERO, port.position)
	placements[0] = _aligned_origin(Vector2i(0, placements[WIND_COUNT].y + port.size.y), boxes[0].position)
	var last_row := placements[0].y + boxes[0].size.y # 末行各自对齐到原画光栅相位。
	placements[1] = _aligned_origin(Vector2i(0, last_row), boxes[1].position)
	placements[2] = _aligned_origin(Vector2i(placements[1].x + boxes[1].size.x, last_row), boxes[2].position)
	var used := Vector2i.ZERO # 各块右下角的最大坐标。
	for index: int in boxes.size(): # 计入行首和块之间的对齐间隙。
		used = used.max(placements[index] + boxes[index].size)
	var extent := Vector2i(nearest_po2(used.x), nearest_po2(used.y)) # 二次幂除法不再舍入规范化图集 UV。
	var max_side := maxi(canvas.x, canvas.y) # 保证设备现有全景纹理已覆盖所需的最长边。
	if maxi(extent.x, extent.y) > max_side or extent.x * extent.y >= canvas.x * canvas.y:
		return false
	canvas_size = canvas
	size = extent
	regions = boxes
	origins = placements
	return true

## 在 [param minimum] 右下方选取与母图 [param source] 的整像素平移能被光栅对齐值整除的最近位置。
static func _aligned_origin(minimum: Vector2i, source: Vector2i) -> Vector2i:
	return minimum + Vector2i(posmod(source.x - minimum.x, RASTER_ALIGNMENT), posmod(source.y - minimum.y, RASTER_ALIGNMENT))

## 返回全景四边形 [param art] 使用的局部显示材质，[param atlas_texture] 提供原生像素的动效。
## 只在 [method configure] 成功且节点入树后调用，以继承实际视口的过滤设置。
func make_display_material(art: TextureRect, atlas_texture: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new() # 每个显示节点独立保有图集和其过滤设置。
	material.shader = DISPLAY_SHADER
	var centers := PackedVector4Array() # 每块首、尾可安全双线性采样的纹素中心。
	var offsets := PackedVector2Array() # 从母图到图集的整像素平移。
	for index: int in regions.size(): # 与着色器中的四块顺序一致。
		var box := regions[index] # 原画中包含一圈保护像素的矩形。
		centers.append(Vector4(box.position.x + 0.5, box.position.y + 0.5, box.end.x - 0.5, box.end.y - 0.5))
		offsets.append(Vector2(origins[index] - box.position))
	material.set_shader_parameter("patch_atlas", atlas_texture)
	material.set_shader_parameter("canvas_pixels", Vector2(canvas_size))
	material.set_shader_parameter("atlas_pixels", Vector2(size))
	material.set_shader_parameter("patch_centers", centers)
	material.set_shader_parameter("patch_offsets", offsets)
	var nearest := _uses_nearest(art) # 最近邻直接取整，只有双线性显示需要原画两轴的采样相位。
	material.set_shader_parameter("nearest_display", nearest)
	if not nearest:
		material.set_shader_parameter("phase_x", _phase_strip(Vector2i(canvas_size.x, 1)))
		material.set_shader_parameter("phase_y", _phase_strip(Vector2i(1, canvas_size.y)))
	return material

## 为 [param dimensions] 指定的单行或单列生成交替的 0、255。两条 R8 仅占原画宽加高字节，由显示材质持有。
static func _phase_strip(dimensions: Vector2i) -> ImageTexture:
	var texels := PackedByteArray() # 单通道每个纹素一字节，黑白相邻形成单位线性斜坡。
	texels.resize(maxi(dimensions.x, dimensions.y))
	for index: int in texels.size(): # 每个字节都显式由母图纹素奇偶决定。
		texels[index] = (index & 1) * 255
	var strip := Image.create_from_data(dimensions.x, dimensions.y, false, Image.FORMAT_R8, texels) # 只创建基础 mip 层。
	return ImageTexture.create_from_image(strip)

## [param art] 的底图由引擎按节点设置过滤。图集采样器在绑定时跟随相同的最近邻或双线性选择。
static func _uses_nearest(art: TextureRect) -> bool:
	var item: CanvasItem = art # 沿 CanvasItem 的过滤继承链查找显式选择。
	while item != null:
		if item.texture_filter != CanvasItem.TEXTURE_FILTER_PARENT_NODE:
			return item.texture_filter in [CanvasItem.TEXTURE_FILTER_NEAREST, CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS,
				CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC]
		if item.top_level:
			break
		item = item.get_parent() as CanvasItem
	var filter_mode := int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")) # 未入树时使用项目默认值。
	if art.is_inside_tree():
		filter_mode = art.get_viewport().canvas_item_default_texture_filter
	return filter_mode in [Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST, Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST_WITH_MIPMAPS]
