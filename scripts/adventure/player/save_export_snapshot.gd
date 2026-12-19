## 导出只发布已经确认提交的固定原字节；异步 Android 接收者不再引用可变主档。
extends RefCounted
class_name SaveExportSnapshot

## 私有导出目录沿用现有 FileProvider 的 user 数据根，不请求新权限。
const DIRECTORY: String = "user://export_snapshots"
## 每个导出最多 64 MiB；过大的档案保留原文件并返回失败。
const MAX_BYTES: int = 64 * 1024 * 1024
## 仅保留最近十六个不同导出；当前正在交付的副本始终保留。
const RETAIN_COUNT: int = 16

## 用 [param activity] 所属安装包的 AndroidX FileProvider 获得 [param path] 对应的内容 URI。
## 路径只接受 [method freeze_current_path] 返回的快照位置。缺少桥接或注册失败返回 [code]null[/code]。
## 此处不启动分享，接收者和只读授权仍由对应入口决定。
static func android_uri(activity: Variant, path: String) -> Variant:
	if not OS.has_feature("android") or activity == null or path.is_empty():
		return null
	if path.get_base_dir() != ProjectSettings.globalize_path(DIRECTORY) or not FileAccess.file_exists(path):
		return null
	var authority: String = str(activity.getPackageName()) + ".fileprovider" # 跟随标准导出模板的应用 ID。
	var provider := JavaClassWrapper.wrap("androidx.core.content.FileProvider") # 使用模板自带的共享目录声明。
	var file_class := JavaClassWrapper.wrap("java.io.File") # 路径已由快照服务转换为绝对路径。
	if provider == null or file_class == null:
		return null
	var uri: Variant = provider.getUriForFile(activity, authority, file_class.File(path)) # 只组装本次固定副本。
	return uri if JavaClassWrapper.get_exception() == null else null

## 先同步保存，再捕获可核对的固定字节；失败为空，不修改源档。
static func capture() -> Dictionary:
	if Global.save_service == null:
		return {}
	var path: String = Global.save_service.prepare_current_export_path() # 唯一正式保存入口。
	if path.is_empty():
		return {}
	var expected: String = Global.save_service.confirmed_digest() # 只认己方刚确认的提交。
	var input: FileAccess = FileAccess.open(path, FileAccess.READ) # 不创建缺失主档。
	if input == null or input.get_length() <= 0 or input.get_length() > MAX_BYTES:
		return {}
	var original: PackedByteArray = input.get_buffer(input.get_length()) # 一次读取完整来源。
	var valid: bool = input.get_error() == OK # 在关闭前检查真实读取错误。
	input.close()
	var hashing: HashingContext = HashingContext.new() # 原字节摘要与保存层使用相同算法。
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(original)
	if not valid or expected.is_empty() or hashing.finish().hex_encode() != expected:
		return {}
	return {"path": path, "bytes": original, "digest": expected}

## 将当前提交冻结为内容寻址的私有文件；同一摘要可以复用，绝不覆盖不同提交。
static func freeze_current_path() -> String:
	var captured: Dictionary = capture() # 捕获过程中若出现外部替换则直接拒绝。
	if captured.is_empty() or DirAccess.make_dir_recursive_absolute(DIRECTORY) != OK:
		return ""
	var target: String = DIRECTORY.path_join(str(captured.digest) + ".json") # 文件名不暴露玩家名。
	var original: PackedByteArray = captured.bytes # 不进行 JSON 再编码。
	if FileAccess.file_exists(target):
		return ProjectSettings.globalize_path(target) if FileAccess.get_file_as_bytes(target) == original else ""
	var pending: String = target + "." + Crypto.new().generate_random_bytes(16).hex_encode() + ".pending" # 独有候选。
	var output: FileAccess = FileAccess.open(pending, FileAccess.WRITE) # 仅写本次私有副本。
	if output == null:
		return ""
	output.store_buffer(original)
	output.flush()
	var written: bool = output.get_error() == OK # 提交前读回精确比对。
	output.close()
	if not written or FileAccess.get_file_as_bytes(pending) != original \
			or DirAccess.rename_absolute(pending, target) != OK:
		DirAccess.remove_absolute(pending)
		return ""
	_prune(target)
	return ProjectSettings.globalize_path(target)

## 清理本模块在私有目录生成的旧副本；[param current] 不删除，也不触碰正式存档或其他文件。
static func _prune(current: String) -> void:
	var directory: DirAccess = DirAccess.open(DIRECTORY) # 仅枚举本模块目录，不递归用户存档。
	if directory == null:
		return
	var snapshots: Array[String] = [] # 只接受本模块内容寻址文件名。
	for name: String in directory.get_files(): # 未识别文件和中断候选保留，不猜测其归属。
		if name.ends_with(".json") and SaveProfileIdentity.is_valid(name.get_basename()):
			snapshots.append(DIRECTORY.path_join(name))
	snapshots.sort_custom(func(left: String, right: String) -> bool:
		return FileAccess.get_modified_time(left) < FileAccess.get_modified_time(right)) # 文件年龄只用于缓存清理。
	var remaining: int = snapshots.size() # 删除失败时不谎称已释放空间。
	for path: String in snapshots: # 保留本次异步交接源，旧分享在十六次不同导出后可过期。
		if remaining <= RETAIN_COUNT:
			break
		if path != current and DirAccess.remove_absolute(path) == OK:
			remaining -= 1
