extends RefCounted
## 菜单输入资源的唯一加载入口：正式运行读原生资源，制作目录可读原始像素。
## 受光纹理保留原 RGB，未使用的 alpha 储存同坐标、同采样方式的灰度场。
const RELIGHT_ALPHA_SOURCES := {
	"working_base.png": "maps/spill.png",
	"maps/controls.png": "finish_maps/base_group_emission.png",
}
## 工作目录或res包路径，不持有全局玩家状态。
var root := ""
## 逻辑输入名到原生Texture2D资源的显式映射。
var catalog: Dictionary = {}
## 局部纹理的原画像素矩形；制作源缺清单时使用全画布，正式包不读取像素。
var regions: Dictionary = {}
## 四组接收光共用单浮点图集的布局；旧原生包及制作源使用空字典。
var receiver_atlas: Dictionary = {}
## 权威母图尺寸，原画坐标不随局部资源的物理尺寸改变。
const CANVAS_SIZE := Vector2i(1672, 941)
## 每宿主只加载一次相同贴图；宿主释放时随引用归零。
var cache: Dictionary = {}

## [param folder] 为制作或正式资源根目录；缺失或无效目录返回空字典。
static func read_catalog(folder: String) -> Dictionary:
	var path := folder.path_join("texture_catalog.json") # 制作源可没有运行期映射。
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) # 正式映射必须是对象。
	return parsed if parsed is Dictionary else {}

## [param folder] 和 [param key] 定位制作 PNG。预览与发布共用通道布局；尺寸不匹配时返回空值。
static func load_source_image(folder: String, key: String) -> Image:
	var color := Image.load_from_file(folder.path_join(key)) # 普通 RGB、灰度和预乘 PNG 保持原格式。
	var mask_key: String = RELIGHT_ALPHA_SOURCES.get(key, "") # 只有两个受光输入拥有可复用通道。
	if mask_key.is_empty() or color == null or color.is_empty():
		return color
	var mask := Image.load_from_file(folder.path_join(mask_key)) # 旧材质读取灰度场的 R 分量。
	if mask == null or mask.is_empty() or mask.get_size() != color.get_size():
		push_error("城镇受光蒙版缺失或尺寸不一致：" + mask_key)
		return null
	color.convert(Image.FORMAT_RGBA8)
	mask.convert(Image.FORMAT_RGBA8)
	var pixels := color.get_data() # 原 RGB 字节保持不变。
	var mask_pixels := mask.get_data() # 只复制 R 字节，保留旧材质的采样语义。
	for red_offset: int in range(0, pixels.size(), 4): # 对应同一像素的 RGBA 起始字节。
		pixels[red_offset + 3] = mask_pixels[red_offset]
	return Image.create_from_data(color.get_width(), color.get_height(), false, Image.FORMAT_RGBA8, pixels)

## [param folder] 包含config和可选texture_catalog.json；设置后不可换根复用旧缓存。
func configure(folder: String) -> void:
	root=folder.trim_suffix("/")
	cache.clear()
	catalog=read_catalog(root)
	regions.clear()
	receiver_atlas = {}
	var region_path: String = root.path_join("config/texture_regions.json") # 与资源包同时离线发布。
	if not catalog.is_empty() and FileAccess.file_exists(region_path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(region_path))
		assert(data is Dictionary and int(data.get("schema_version",0)) in [1, 2])
		if int(data.schema_version) == 2:
			receiver_atlas = data.receiver_atlas
		var dimensions: Array = data.get("canvas",[]) # JSON 数字为浮点，显式转换整数尺寸。
		assert(dimensions.size()==2 and Vector2i(int(dimensions[0]),int(dimensions[1]))==CANVAS_SIZE)
		for key: String in data.regions:
			var values: Array = data.regions[key] # [x,y,w,h] 为整数源像素。
			var rect := Rect2i(int(values[0]),int(values[1]),int(values[2]),int(values[3]))
			assert(catalog.has(key) and rect.has_area() and Rect2i(Vector2i.ZERO,CANVAS_SIZE).encloses(rect),key)
			regions[key] = rect
	assert(not root.begins_with("res://") or not catalog.is_empty(),"Runtime menu pack missing catalog")

## [param path] 为逻辑图片路径，返回已缓存Texture2D；无额外颜色转换。
func texture(path: String) -> Texture2D:
	if cache.has(path):
		return cache[path]
	var key := path.trim_prefix(root+"/") # 相对母图工作根的稳定名称。
	var result: Texture2D # 正式资源或制作侧原始图片。
	if not catalog.is_empty():
		assert(catalog.has(key),"Menu asset absent: "+key)
		result=load(root.path_join(catalog[key])) as Texture2D
	else:
		var source := load_source_image(root, key) # 制作预览按正式发布布局读取 PNG。
		assert(source!=null and not source.is_empty(),path)
		result=ImageTexture.create_from_image(source)
	assert(result!=null,path)
	cache[path]=result
	return result

## [param path] 为小端RGBA32F原始场；正式包已无损转换为原生ImageTexture。
func floating(path: String, size: Vector2i) -> Texture2D:
	if not catalog.is_empty() or cache.has(path):
		return texture(path)
	var bytes := FileAccess.get_file_as_bytes(path) # 保留32位浮点与透明预乘值。
	assert(bytes.size()==size.x*size.y*16,path)
	var image := Image.create_from_data(size.x,size.y,false,Image.FORMAT_RGBAF,bytes) # 数值不是sRGB颜色。
	var result := ImageTexture.create_from_image(image) # 同一纹理供多个材质共享。
	cache[path]=result
	return result

## [param material] 的 [param uniform] 对应逻辑资源 [param path]；采样坐标始终是母图UV。
## 全图制作目录使用单位变换；正式裁切包只传递实际区域及原格式纹理。
func bind_region(material: ShaderMaterial, uniform: String, path: String) -> void:
	var key: String = path.trim_prefix(root+"/") # 与发布清单一致的逻辑身份。
	var rect: Rect2i = regions.get(key,Rect2i(Vector2i.ZERO,CANVAS_SIZE))
	var image: Texture2D = floating(path,CANVAS_SIZE) if path.ends_with(".rgba32f") else texture(path)
	assert(image != null and image.get_size() == Vector2(rect.size), key+" region size mismatch")
	_bind_image_region(material, uniform, image, rect)

## 给 [param material] 的 [param uniform] 绑定原生 [param image]，采样域由原画矩形 [param rect] 决定。
func _bind_image_region(material: ShaderMaterial, uniform: String, image: Texture2D, rect: Rect2i) -> void:
	material.set_shader_parameter(uniform,image)
	var origin: Vector2 = Vector2(rect.position)/Vector2(CANVAS_SIZE) # 原画归一化起点。
	var span: Vector2 = Vector2(rect.size)/Vector2(CANVAS_SIZE) # 原画归一化跨度。
	material.set_shader_parameter(uniform+"_region",Vector4(origin.x,origin.y,span.x,span.y))

## 向 [param material] 绑定 [param path] 的四组接收光，旧 RGBA 与新图集共用一个采样器。
func bind_receiver(material: ShaderMaterial, path: String) -> void:
	if receiver_atlas.is_empty():
		material.set_shader_parameter("receiver_source_size",Vector2i.ZERO)
		bind_region(material,"local_receiver_data",path)
		return
	var key := path.trim_prefix(root+"/") # 原生图集仍沿用制作源的逻辑名。
	var rect: Rect2i = regions[key] # 旧 RGBA 场的母图采样范围，包括原先的 clamp 边界。
	var image := texture(path) # 物理上只有一个 R32F 图集。
	var atlas_size: Array = receiver_atlas["size"] # 资源尺寸核对在绑定时进行，不会读回像素。
	assert(image.get_size() == Vector2(atlas_size[0], atlas_size[1]), key+" atlas size mismatch")
	_bind_image_region(material,"local_receiver_data",image,rect)
	material.set_shader_parameter("receiver_source_size",rect.size)
	var channels: Array = receiver_atlas.channels # RGBA 顺序，每项为旧局部矩形和新图集起点。
	assert(channels.size() == 4, key)
	for index: int in channels.size(): # 四组布局只在绑定材质时传一次。
		var values: Array = channels[index] # [x,y,w,h,dest_x,dest_y] 均以整数像素计量。
		var suffix := str(index) # 着色器为每个通道公开定名的整数 uniform。
		material.set_shader_parameter("receiver_rect_"+suffix,Vector4i(int(values[0]),int(values[1]),int(values[2]),int(values[3])))
		material.set_shader_parameter("receiver_origin_"+suffix,Vector2i(int(values[4]),int(values[5])))
