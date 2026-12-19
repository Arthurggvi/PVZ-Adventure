## 开发期离线编译。读取原版六个动画、当前导入纹理和原外套绑定；不修改源素材。
## Godot图形进程运行；生成资源由白爵士场景静态引用，正式包排除此工具。
extends SceneTree

const Appearance = preload("res://scripts/character/zombie_boss/white_duke/white_duke_appearance.gd")
const ART := "res://assets/adventure/zombies/white_duke/"
const ANIMATION := "res://animation/character/zombie/009_zombie_jackson/Zombie_Jackson_"
const CLIPS: Array[String] = ["armraise", "death", "eat", "moonwalk", "point", "walk"]
const OUTPUT := ART + "appearance.tres"
const HAND_TRACK := "Zombie_Jackson_innerarm_hand:texture"

func _initialize() -> void:
	call_deferred("_bake")

## 仅接受显式离线编译请求，隔离user://并使用真实纹理导入结果。
func _bake() -> void:
	assert("--bake" in OS.get_cmdline_user_args())
	assert(OS.get_user_data_dir().contains("white-duke-bake"))
	assert(DisplayServer.get_name() != "headless")
	var appearance := Appearance.new()
	var binding_path: String = ART + "coat_binding.json"
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(binding_path))
	_record_source(appearance, binding_path)
	for original: Dictionary in config["phase_slots"]:
		var row: Dictionary = original.duplicate()
		row["texture"] = _texture(appearance, String(row["resource"]))
		appearance.coat_slots.append(row)
	_read_parts(appearance, 1)
	_read_parts(appearance, 2)
	appearance.hat = _texture(appearance, ART + "accessories/fedora_white.png")
	appearance.glasses_one = _texture(appearance, ART + "accessories/glasses_p1.png")
	appearance.glasses_two = _texture(appearance, ART + "accessories/glasses_p2.png")
	for name: String in CLIPS:
		var path: String = ANIMATION + name + ".tres"
		_record_source(appearance, path)
		var clip: Animation = load(path) as Animation
		assert(clip != null)
		for track: int in range(clip.get_track_count()):
			if not String(clip.track_get_path(track)).contains(HAND_TRACK):
				continue
			for key: int in range(clip.track_get_key_count(track)):
				var source: Texture2D = clip.track_get_key_value(track, key) as Texture2D
				if source == null or appearance.hands_one.has(source.resource_path):
					continue
				_record_source(appearance, source.resource_path)
				_record_source(appearance, source.resource_path + ".import")
				appearance.hands_one[source.resource_path] = _recolor(source, false)
				appearance.hands_two[source.resource_path] = _recolor(source, true)
	assert(not appearance.hands_one.is_empty())
	assert(ResourceSaver.save(appearance, OUTPUT) == OK)
	# 使用真实序列化读取，验证全部RGBA8字节、大小、阶段引用与来源身份。
	var restored: Appearance = ResourceLoader.load(OUTPUT, "", ResourceLoader.CACHE_MODE_IGNORE) as Appearance
	assert(restored != null and restored.source_hashes == appearance.source_hashes)
	var bytes: int = 0
	for path: String in appearance.hands_one:
		for phase_two: bool in [false, true]:
			var before: Image = appearance.hand_texture(path, phase_two).get_image()
			var after: Image = restored.hand_texture(path, phase_two).get_image()
			assert(before.get_size() == after.get_size() and before.get_format() == after.get_format())
			assert(before.get_data() == after.get_data())
			bytes += before.get_data().size()
	print("WHITE_DUKE_APPEARANCE_BAKE_PASS hands=",appearance.hands_one.size()," raw_bytes=",bytes," sources=",appearance.source_hashes.size())
	quit(0)

## 通过原目录与真实文件名收集身体分件；原二阶段缺省仍回用一阶段。
func _read_parts(appearance: Appearance, phase: int) -> void:
	var root: String = ART + "native/phase_%d/" % phase
	var files: PackedStringArray = DirAccess.get_files_at(root)
	files.sort()
	for name: String in files:
		if not name.ends_with(".png"):
			continue
		var texture: Texture2D = _texture(appearance, root + name)
		if phase == 1:
			appearance.parts_one[StringName(name.get_basename())] = texture
		else:
			appearance.parts_two[StringName(name.get_basename())] = texture

## [param path] 是源资产原路径；保存原Texture2D引用，不二次绘制或再压缩身体图。
func _texture(appearance: Appearance, path: String) -> Texture2D:
	_record_source(appearance, path)
	_record_source(appearance, path + ".import")
	var texture: Texture2D = load(path) as Texture2D
	assert(texture != null, path)
	return texture

## 开发期来源指纹，防止源图或动画改变后继续使用陈旧手势或外套绑定。
func _record_source(appearance: Appearance, path: String) -> void:
	assert(FileAccess.file_exists(path), path)
	appearance.source_hashes[path] = FileAccess.get_sha256(path)

## 与原WhiteDukeVisual._hand_texture逐像素一致；输入为导入后的图像，保留alpha边缘处理。
static func _recolor(source: Texture2D, phase_two: bool) -> ImageTexture:
	var image: Image = source.get_image()
	assert(image != null and not image.is_empty())
	image.convert(Image.FORMAT_RGBA8)
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var c: Color = image.get_pixel(x, y)
			var v: float = maxf(c.r, maxf(c.g, c.b))
			if c.a < .06 or v <= .18:
				continue
			if phase_two:
				c = Color(.42+.52*v,.035+.15*v,.045+.13*v,c.a)
			elif c.g >= c.r*.90 and c.g > c.b*1.02:
				c = Color(.54+.42*v,.54+.40*v,.52+.39*v,c.a)
			image.set_pixel(x, y, c)
	return ImageTexture.create_from_image(image)
