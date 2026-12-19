## 一次性外观语义比较：实际读取全部资源存储字段与逐轨逐关键帧值，不用计数代替内容。
extends RefCounted

## 差异明细有界，但差异总数和完整内容遍历不会提前截断。
const MAX_ERRORS: int = 32
## 只排除资源身份/保存位置；名称、局部化和动画全部语义仍比较。
const IDENTITY: Array[StringName] = [&"resource_path", &"resource_scene_unique_id"]
## 报告只保存统计、SHA和前32条差异，不保存整套动画载荷。
var report: Dictionary = {"passed": false, "fields": 0, "animations": 0, "tracks": 0, "keys": 0, "textures": 0, "mismatch_count": 0, "errors": []}
## 已完整展开的资源对，避免共享资源重复展开和循环引用。
var _seen: Dictionary = {}
## 两侧独立内容摘要；逐字段更新，不使用资源实例ID或JSON浮点格式。
var _left_hash: HashingContext = HashingContext.new()
## 候选内容摘要，比较结束后才输出。
var _right_hash: HashingContext = HashingContext.new()
## 树外原型仅用于把资源中可能存在的节点引用规范化为相对路径。
var _left_root: Node
## 对应的新路径原型，整个比较期间由入口保留。
var _right_root: Node

## [param original]/[param candidate]分别来自两条真实准备路径；[param left]/[param right]仍在树外。
func compare(original: AdventureZombieTierArt.PreparedAppearance, candidate: AdventureZombieTierArt.PreparedAppearance, left: Node, right: Node) -> Dictionary:
	_left_root = left; _right_root = right
	_left_hash.start(HashingContext.HASH_SHA256); _right_hash.start(HashingContext.HASH_SHA256)
	_value(original.has_tier_art, candidate.has_tier_art, "appearance/has_tier_art")
	_value(original.properties, candidate.properties, "appearance/properties")
	_value(original.libraries, candidate.libraries, "appearance/libraries")
	_value(original._land_rig_libraries, candidate._land_rig_libraries, "appearance/land_libraries")
	_nodes(left, right)
	report.original_sha256 = _left_hash.finish().hex_encode(); report.candidate_sha256 = _right_hash.finish().hex_encode()
	report.passed = int(report.mismatch_count) == 0 and int(report.animations) > 0 and int(report.keys) > 0
	_left_root = null; _right_root = null
	return report

## [param left]/[param right]是实际值，[param path]定位到属性或关键帧；不修改输入容器。
func _value(left: Variant, right: Variant, path: String) -> void:
	if typeof(left) != typeof(right): _scalar(typeof(left), typeof(right), path + "/type"); return
	if left is Dictionary:
		_scalar(_dictionary_type(left), _dictionary_type(right), path + "/dictionary_type")
		var keys: Array = left.keys() # 排序副本只消除字典插入顺序差异，键类型仍完整保留。
		var other: Array = right.keys() # 候选字典独立键表。
		keys.sort_custom(_key_before); other.sort_custom(_key_before)
		_value(keys, other, path + "/keys")
		for key: Variant in keys: # 所有共同键继续比较，即使其他键已经不同。
			if right.has(key): _value(left[key], right[key], path + "/" + str(key))
	elif left is Array:
		_scalar(_array_type(left), _array_type(right), path + "/array_type")
		_scalar(left.size(), right.size(), path + "/size")
		for index: int in mini(left.size(), right.size()): _value(left[index], right[index], path + "/" + str(index)) # 原数组次序。
	elif left is Object:
		if not is_instance_valid(left) or not is_instance_valid(right): _scalar(is_instance_valid(left), is_instance_valid(right), path + "/valid"); return
		if left.get_class() != right.get_class(): _scalar(left.get_class(), right.get_class(), path + "/class"); return
		if left is Texture2D: report.textures += 1; _value(_texture(left), _texture(right), path)
		elif left is Script: _scalar(left.resource_path, right.resource_path, path + "/script_source")
		elif left is Node: _scalar(_node_reference(left, _left_root), _node_reference(right, _right_root), path + "/node")
		elif left is Resource: _resource(left, right, path)
		else: _error(path, "unsupported object", left.get_class())
	else: _scalar(left, right, path)

## [param left]/[param right]不包含对象，比较其原生Variant字节，保留全部数值精度和类型。
func _scalar(left: Variant, right: Variant, path: String) -> void:
	var a: PackedByteArray = var_to_bytes(left) # 原生二进制值，避免JSON四舍五入。
	var b: PackedByteArray = var_to_bytes(right) # 候选原生二进制值。
	var label: PackedByteArray = var_to_bytes(path) # 摘要包含字段边界与路径。
	_left_hash.update(label); _left_hash.update(a); _right_hash.update(label); _right_hash.update(b)
	report.fields += 1
	if a != b: _error(path, str(left).left(180), str(right).left(180))

## [param path]、[param original]和[param candidate]仅保存简短诊断，不倾倒资源内容。
func _error(path: String, original: String, candidate: String) -> void:
	report.mismatch_count += 1
	if report.errors.size() < MAX_ERRORS: report.errors.append({"path": path, "original": original, "candidate": candidate})

## [param left]/[param right]仅用于键表稳定排序，源字典不被重新排列。
func _key_before(left: Variant, right: Variant) -> bool:
	return str(typeof(left)) + ":" + str(left) < str(typeof(right)) + ":" + str(right)

## [param value]的类型约束也属语义；脚本仅按同一原始路径标识。
func _array_type(value: Array) -> Array:
	var script: Script = value.get_typed_script() as Script # 数组元素的脚本类，可能为空。
	return [value.get_typed_builtin(), value.get_typed_class_name(), script.resource_path if script != null else "", value.is_read_only()]

## [param value]同时保留键和值的类型约束，避免无类型容器蒙混通过。
func _dictionary_type(value: Dictionary) -> Array:
	var key_script: Script = value.get_typed_key_script() as Script # 键脚本类。
	var value_script: Script = value.get_typed_value_script() as Script # 值脚本类。
	return [value.get_typed_key_builtin(), value.get_typed_key_class_name(), key_script.resource_path if key_script != null else "", value.get_typed_value_builtin(), value.get_typed_value_class_name(), value_script.resource_path if value_script != null else "", value.is_read_only()]

## [param resource]读取引擎实际存储字段，涵盖动画压缩页、曲线手柄、事件、音效和标记等数据。
func _stored(resource: Resource) -> Dictionary:
	var result: Dictionary = {} # 当前单个资源的字段引用表，不深复制动画或图片。
	for property: Dictionary in resource.get_property_list(): # 只读引擎序列化接口。
		var name: StringName = property.name # 保存位置与生成ID不属于动画行为。
		if (int(property.usage) & PROPERTY_USAGE_STORAGE) != 0 and not IDENTITY.has(name): result[name] = resource.get(name)
	return result

## [param left]/[param right]是资源实物；只读共享源和候选，摘要不使用资源ID。
func _resource(left: Resource, right: Resource, path: String) -> void:
	var pair: String = "%d:%d" % [left.get_instance_id(), right.get_instance_id()] # 仅作本次递归去重，不进入相等判断或摘要。
	if _seen.has(pair): return
	_seen[pair] = true
	if left is AnimationLibrary:
		var source: AnimationLibrary = left as AnimationLibrary # 调用方已核对两侧资源类相同。
		var candidate: AnimationLibrary = right as AnimationLibrary # 显式类型避免Resource基类上的动态方法警告。
		_value(source.get_animation_list(), candidate.get_animation_list(), path + "/clips")
		for clip: StringName in source.get_animation_list(): # 每个片段读取真实Animation，不只对比名称。
			if candidate.has_animation(clip): _resource(source.get_animation(clip), candidate.get_animation(clip), path + "/" + String(clip))
	_value(_stored(left), _stored(right), path + "/storage")
	if left is Animation: _animation(left as Animation, right as Animation, path)

## [param left]/[param right]除完整存储字段外，再显式读取全部轨道与key，便于精确定位差异。
func _animation(left: Animation, right: Animation, path: String) -> void:
	report.animations += 1
	_value([left.length, left.loop_mode, left.step, left.capture_included], [right.length, right.loop_mode, right.step, right.capture_included], path + "/playback")
	_scalar(left.get_track_count(), right.get_track_count(), path + "/track_count")
	for track: int in mini(left.get_track_count(), right.get_track_count()): # 轨道次序属于动画语义，不排序。
		var target: String = path + "/track/" + str(track) # 统一诊断路径。
		report.tracks += 1
		_value(_track(left, track), _track(right, track), target + "/metadata")
		_scalar(left.track_get_key_count(track), right.track_get_key_count(track), target + "/key_count")
		for key: int in mini(left.track_get_key_count(track), right.track_get_key_count(track)): # 所有值和原精度时间。
			report.keys += 1
			_value([left.track_get_key_time(track, key), left.track_get_key_transition(track, key), left.track_get_key_value(track, key)], [right.track_get_key_time(track, key), right.track_get_key_transition(track, key), right.track_get_key_value(track, key)], target + "/key/" + str(key))

## [param animation]和[param track]读取原轨道属性；类型专属其余数据已在storage完整检查。
func _track(animation: Animation, track: int) -> Array:
	var result: Array = [animation.track_get_type(track), animation.track_get_path(track), animation.track_get_interpolation_type(track), animation.track_get_interpolation_loop_wrap(track), animation.track_is_enabled(track), animation.track_is_imported(track), animation.track_is_compressed(track)] # 不省略禁用轨或压缩标记。
	if animation.track_get_type(track) == Animation.TYPE_VALUE: result.append(animation.value_track_get_update_mode(track))
	return result

## [param texture]按原来源/region/margin/filter规范化；不读取像素，不拿新代理ID比较。
func _texture(texture: Texture2D) -> Dictionary:
	if texture is AtlasTexture:
		return {"atlas": _texture(texture.atlas) if texture.atlas != null else {}, "region": texture.region, "margin": texture.margin, "filter_clip": texture.filter_clip, "size": texture.get_size()}
	if texture.resource_path.is_empty(): _error("texture/source", "nonempty original source path", texture.get_class())
	return {"source": texture.resource_path, "class": texture.get_class(), "size": texture.get_size()}

## [param node]仅按[param root]内部路径规范化；外部对象显式失败，不能误当等价资源。
func _node_reference(node: Node, root: Node) -> String:
	if node != root and not root.is_ancestor_of(node): _error("node/reference", "prototype descendant", node.get_class()); return "external"
	return String(root.get_path_to(node)) + ":" + node.get_class()

## [param left]/[param right]逐节点检查实际已绑定精灵和全部播放器，覆盖缓存中没有替换的原片段。
func _nodes(left: Node, right: Node) -> void:
	var path: String = "bound/" + String(_left_root.get_path_to(left)) # 真正应用后的演员路径。
	_value([left.name, left.get_class(), left.get_child_count()], [right.name, right.get_class(), right.get_child_count()], path + "/node")
	if left is Sprite2D and right is Sprite2D: _value(left.texture, right.texture, path + "/texture")
	if left is AnimationPlayer and right is AnimationPlayer:
		_value(left.get_animation_library_list(), right.get_animation_library_list(), path + "/library_names")
		for name: StringName in left.get_animation_library_list(): # 未换图库也实际展开比较。
			if right.has_animation_library(name): _resource(left.get_animation_library(name), right.get_animation_library(name), path + "/library/" + String(name))
	for index: int in mini(left.get_child_count(), right.get_child_count()): _nodes(left.get_child(index), right.get_child(index)) # 同源场景子节点保持原顺序。
