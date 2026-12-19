extends SceneTree
## 离线无损发布原生贴图包：只读已批准源像素，正式运行无需Python或原始RGBA文件。

## 与制作预览共用原始 PNG 读取和 Alpha 通道布局。
const AssetStore = preload("../../../../scripts/ui/start_menu/coastal/asset_store.gd")
## 离线将告示栏入画，运行版沿用原有受光视口。
const Noticeboard = preload("noticeboard_bake.gd")

## 待最小离线工程启动后再开始读写本次发布清单。
func _initialize() -> void:
	_publish.call_deferred()

## 核对实际重开的 [param texture] 与批准的 [param image]。尺寸、格式和完整字节均一致才返回真。
func _matches(texture: Texture2D, image: Image) -> bool:
	var saved := texture.get_image() if texture != null else null # 从原生资源读回，无颜色转换。
	return saved != null and saved.get_format() == image.get_format() and saved.get_size() == image.get_size() and saved.get_data() == image.get_data()

## 逐项保存并重开纹理，通过原始字节核对后写出运行时布局与验收结果。
func _publish() -> void:
	var request_path: String=OS.get_cmdline_user_args()[0] # 显式发布清单，不扫描用户文件。
	var request: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(request_path)) # 源/目标/所需资源。
	DirAccess.make_dir_recursive_absolute(str(request.output).path_join("textures"))
	var catalog := {} # 逻辑名到原生资源名。
	var native_source: bool = bool(request.get("native_source",false)) # 迁移现有无损正式包时复用原生源。
	var old_catalog: Dictionary = AssetStore.read_catalog(str(request.source)) if native_source else {}
	var regions: Dictionary = request.get("texture_regions",{}) # 同一离线扫描器生成的裁切范围。
	var packed_inputs: Dictionary = request.get("packed_inputs", {}) # 已逐位还原核对的 RG8 蒙版和 R32F 图集。
	var receiver_atlas: Dictionary = request.get("receiver_atlas", {}) # 相对旧接收场采样域的通道布局。
	var installed_root: String = request.get("installed_pack", "") # 正式增量发布时可核对现有纹理。
	var installed_catalog: Dictionary = AssetStore.read_catalog(installed_root) if not installed_root.is_empty() else {}
	var notice: Dictionary = request.get("noticeboard", {}) # 局部发布可独立于海滨母图。
	var board: Image = Image.load_from_file(notice.file) if not notice.is_empty() else null # 木栏与报纸画片。
	var shadow: Image = Image.load_from_file(notice.shadow_file) if not notice.is_empty() else null # 带透明边缘的地面投影画片。
	if not notice.is_empty() and (board == null or board.is_empty() or shadow == null or shadow.is_empty()):
		push_error("无法读取告示栏或地面投影画片")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(str(request.output).path_join("config"))
	var evidence: Array[Dictionary]=[] # 每份保存重开检查结果。
	for logical: String in request.files: # 制作源清单包含打包后合并到 Alpha 的技术场。
		if logical in AssetStore.RELIGHT_ALPHA_SOURCES.values():
			continue
		var source: String=str(request.source).path_join(logical) # 输入母图或技术场。
		var image: Image # 原尺寸和原数值，不重新生成图片。
		if packed_inputs.has(logical):
			var packed: Dictionary = packed_inputs[logical] # 只在离线发布期间存在的紧凑原始字节。
			var dimensions: Array = packed["size"] # 物理纹理尺寸与源画幅的矩形分开记录。
			var pixels := FileAccess.get_file_as_bytes(packed.file) # 原始两字节 RG 或四字节单浮点。
			assert(packed.format in ["RG8", "RF"], logical)
			var format := Image.FORMAT_RG8 if packed.format == "RG8" else Image.FORMAT_RF # Godot 的单浮点原生格式为 RF。
			image = Image.create_from_data(int(dimensions[0]), int(dimensions[1]), false, format, pixels)
		elif native_source:
			var original: Texture2D = ResourceLoader.load(str(request.source).path_join(old_catalog[logical]),"Texture2D",ResourceLoader.CACHE_MODE_IGNORE)
			assert(original != null, logical)
			image = original.get_image()
		elif logical.ends_with(".rgba32f"):
			var bytes := FileAccess.get_file_as_bytes(source) # 小端float32 H×W×RGBA。
			assert(bytes.size()==1672*941*16,source)
			image=Image.create_from_data(1672,941,false,Image.FORMAT_RGBAF,bytes)
		else:
			image=AssetStore.load_source_image(str(request.source), logical)
		assert(image!=null and not image.is_empty(),source)
		if board != null and logical in Noticeboard.ALBEDO_KEYS:
			var shadow_origin := Vector2i(int(notice.shadow_origin[0]), int(notice.shadow_origin[1])) # 投影在母图上的合成位置。
			var board_origin := Vector2i(int(notice.origin[0]), int(notice.origin[1])) # 木栏覆盖投影及柱脚交界。
			Noticeboard.paint(image, shadow, shadow_origin)
			Noticeboard.paint(image, board, board_origin)
		var original_size: Vector2i = image.get_size() # 保留原格式，仅裁去不采样的外围。
		var original_format: int = image.get_format()
		if regions.has(logical) and not packed_inputs.has(logical):
			var values: Array = regions[logical]
			var rect := Rect2i(int(values[0]),int(values[1]),int(values[2]),int(values[3]))
			assert(Rect2i(Vector2i.ZERO,original_size).encloses(rect) and rect.has_area(),logical)
			image = image.get_region(rect)
			assert(image.get_format()==original_format,logical)
		var name := "textures/"+logical.replace("/","__").replace(".","_")+".res" # 不依赖工作目录名称。
		var destination: String=str(request.output).path_join(name)
		var existing: Texture2D # 格式与字节未变时沿用已发布资源。
		if installed_catalog.get(logical) == name and FileAccess.file_exists(installed_root.path_join(name)):
			existing = ResourceLoader.load(installed_root.path_join(name),"Texture2D",ResourceLoader.CACHE_MODE_IGNORE)
		if not _matches(existing, image):
			var texture := ImageTexture.create_from_image(image) # 只序列化新增或实际变化的纹理。
			var save_error := ResourceSaver.save(texture,destination,ResourceSaver.FLAG_COMPRESS) # 写盘失败时不能发布清单。
			if save_error != OK:
				push_error(destination + ": " + error_string(save_error))
				quit(1)
				return
			var reread: Texture2D=ResourceLoader.load(destination,"Texture2D",ResourceLoader.CACHE_MODE_IGNORE) # 绕过缓存重开新文件。
			if not _matches(reread, image):
				push_error("原生贴图重开后的格式、尺寸或字节不符：" + logical)
				quit(1)
				return
		catalog[logical]=name
		evidence.append({"input":logical,"format":image.get_format(),"size":[image.get_width(),image.get_height()],"pixels_equal":true})
	var output := FileAccess.open(str(request.output).path_join("texture_catalog.json"),FileAccess.WRITE)
	output.store_string(JSON.stringify(catalog,"  "))
	output.close()
	output=FileAccess.open(str(request.output).path_join("config/texture_regions.json"),FileAccess.WRITE)
	var layout := {"schema_version":1,"canvas":[1672,941],"regions":regions} # 旧原生包继续使用单一矩形。
	if not receiver_atlas.is_empty():
		layout.schema_version = 2
		layout.receiver_atlas = receiver_atlas
	output.store_string(JSON.stringify(layout,"  "))
	output.close()
	output=FileAccess.open(str(request.report),FileAccess.WRITE)
	output.store_string(JSON.stringify({"texture_count":evidence.size(),"entries":evidence,"lossy_conversion":false},"  "))
	output.close()
	print("NATIVE_MENU_PACK_OK "+str(evidence.size()))
	quit(0)
