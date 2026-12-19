## 调度使用的原画绘制和采样包络，来源为正式包的离线蒙版及 UV 扫描。
extends RefCounted

## 各组动态窗光的非零区域，均以母图像素为单位。
var window_lights: Array[Rect2] = []
## 包含线性过滤及最大位移余量的树冠和棚布区域。
var wind: Array[Rect2] = []
## 海面、补底及引导的合并绘制范围。
var harbor: Rect2
## 只在港口所有有效采样与树冠/棚布无交叠时共享一个视口。
var share_wind_and_harbor := false

## [param folder] 为资源根，[param size] 为原画尺寸；[param motion] 提供水面位移上界。
## [param foreground_left] 为港口活动船和固定前景可能覆盖的最左像素。
## 缺少离线包络的旧制作目录沿用全图范围和单独的风视口。
func configure(folder: String, size: Vector2i, motion: Dictionary, foreground_left: float) -> void:
	var canvas := Rect2(Vector2.ZERO, Vector2(size)) # 与旧工具共用全图回退尺寸。
	harbor = canvas
	var path := folder.path_join("config/render_regions.json") # 不读取任何纹理像素。
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) # 发布端写入的坐标约定。
	if not data is Dictionary or data.get("schema_version") != 1:
		return
	var dimensions: Variant = data.get("canvas") # Godot 的 JSON 数字为浮点，先转换成原画尺寸。
	if not dimensions is Array or dimensions.size() != 2 or Vector2i(int(dimensions[0]), int(dimensions[1])) != size:
		return
	var light_bounds := _regions(data.get("window_lights"), canvas) # 三张灯组场的联合支持。
	var wind_bounds := _regions(data.get("wind"), canvas) # 风的目的像素范围。
	var harbor_bounds := _regions([data.get("harbor")], canvas) # 海面及其他港口影响的源像素范围。
	if light_bounds.is_empty() or wind_bounds.is_empty() or harbor_bounds.is_empty():
		return
	window_lights = light_bounds
	wind = wind_bounds
	var padding := ceilf(absf(float(motion.limits.max_water_displacement_px))) + 2.0 # 先补位移，再补双线性采样边缘。
	harbor = harbor_bounds[0].grow(padding).intersection(canvas)
	var leftmost := minf(harbor.position.x - padding, float(data.get("harbor_input_min_x", 0.0)) - 2.0) # 包括补图、船旗、码头的取光来源。
	leftmost = minf(leftmost, foreground_left)
	share_wind_and_harbor = leftmost > 0.0
	for bounds: Rect2 in wind: # 港口覆盖范围和有效输入都在最右侧树冠之外。
		share_wind_and_harbor = share_wind_and_harbor and bounds.end.x <= leftmost

## 将 [param values] 的 [x,y,w,h] 包络转换为 [param canvas] 内的非空矩形。
static func _regions(values: Variant, canvas: Rect2) -> Array[Rect2]:
	var result: Array[Rect2] = [] # 任一越界矩形都拒绝局部化。
	if not values is Array:
		return result
	for entry: Variant in values: # 发布端只记录整数像素。
		if not entry is Array or entry.size() != 4:
			return []
		var bounds := Rect2(float(entry[0]), float(entry[1]), float(entry[2]), float(entry[3])) # 宽高不包括末端像素。
		if not bounds.has_area() or not canvas.encloses(bounds):
			return []
		result.append(bounds)
	return result

## [param size] 指定母图尺寸，[param parent] 是消费方，[param label] 供绘制诊断使用。
static func make_view(size: Vector2i, parent: Node, label: String) -> SubViewport:
	var view := SubViewport.new() # 统一随宿主析构。
	view.name = label
	view.size = size
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(view)
	return view

## 把 [param texture] 绘入 [param view] 的 [param bounds]；空范围表示整个画布。
static func artwork(view: SubViewport, texture: Texture2D, bounds := Rect2()) -> TextureRect:
	var rect := TextureRect.new() # 全图底板或需要局部 UV 的港口前景。
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.position = bounds.position
	rect.size = bounds.size if bounds.has_area() else Vector2(view.size)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.add_child(rect)
	return rect

## [param bounds] 指定 [param view] 中的绘制像素；[param texture] 和 [param material] 仍使用完整母图 UV。
static func region(view: SubViewport, texture: Texture2D, bounds: Rect2, material: ShaderMaterial) -> Sprite2D:
	var rect := Sprite2D.new() # region_rect 只收窄光栅范围，不限制 shader 的全图采样。
	rect.texture = texture
	rect.centered = false
	rect.region_enabled = true
	rect.region_rect = bounds
	rect.position = bounds.position
	rect.material = material
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.add_child(rect)
	return rect
