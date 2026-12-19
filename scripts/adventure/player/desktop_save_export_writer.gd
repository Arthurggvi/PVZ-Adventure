## 桌面版原始存档写出器：先提交完整临时文件，再替换目标，永不触碰游戏原档。
extends RefCounted
class_name DesktopSaveExportWriter

## 计算 [param destination] 补齐扩展名后的绝对路径；拒绝游戏数据目录内的任何目标。
static func external_target(destination: String) -> String:
	var path: String = destination.replace("\\", "/") # 与系统选择器的 Windows 或 Unix 分隔符兼容。
	if path.is_empty() or not path.is_absolute_path() or path.contains("://") or path.begins_with("//?/") or path.begins_with("//./"):
		return ""
	if not path.to_lower().ends_with(".json"):
		path += ".json"
	path = path.simplify_path()
	var root: String = OS.get_user_data_dir().replace("\\", "/").simplify_path().trim_suffix("/").to_lower() # 保护当前安装的全部玩家及时间锚。
	var comparable: String = path.to_lower() # 保守处理桌面文件系统的大小写折叠。
	if comparable == root or comparable.begins_with(root + "/"):
		return ""
	return path

## 针对已选定的 [param target] 验证物理目录身份，拒绝链接、联接点与用户数据根的别名。
static func _has_external_parent(target: String) -> bool:
	var ancestor: String = target.get_base_dir() # 目标所在目录必须已经存在。
	var directory := DirAccess.open(ancestor) # 本次只沿选择路径向上检查，不枚举玩家文件。
	if directory == null or directory.is_link(target):
		return false
	var root: String = OS.get_user_data_dir() # 保留原始大小写，用于比较实际文件系统对象。
	while not ancestor.is_empty():
		if directory.is_link(ancestor) or directory.is_equivalent(ancestor, root):
			return false
		var parent: String = ancestor.get_base_dir() # 卷根的父路径可能仍为其自身。
		if parent == ancestor:
			break
		ancestor = parent
	return true

## 将 [param original] 的已捕获字节保存到 [param destination]；晋升失败时尝试恢复，无法恢复则保留旧副本。
static func write_snapshot(destination: String, original: PackedByteArray) -> bool:
	var target: String = external_target(destination) # 实际写入与 UI 使用同一最终目标。
	if target.is_empty() or original.is_empty() or not _has_external_parent(target):
		return false
	var nonce: String = Crypto.new().generate_random_bytes(16).hex_encode() # 两个本次专属名称均在目标目录内。
	if nonce.length() != 32:
		return false
	var temp: String = target + ".pvz-export-" + nonce + ".tmp" # 完整写入的候选副本。
	var previous: String = target + ".pvz-previous-" + nonce + ".tmp" # 保护对话框已获准覆盖的旧导出。
	if FileAccess.file_exists(temp) or FileAccess.file_exists(previous) or DirAccess.dir_exists_absolute(target):
		return false
	var output: FileAccess = FileAccess.open(temp, FileAccess.WRITE) # 只打开新临时文件。
	if output == null:
		return false
	output.store_buffer(original) # 保留原始 JSON 字节，绝不重新序列化。
	output.flush()
	var written_ok: bool = output.get_error() == OK # 校验写入成功，不将半成品暴露为存档。
	output.close()
	if not written_ok or FileAccess.get_file_as_bytes(temp) != original:
		DirAccess.remove_absolute(temp)
		return false
	if not FileAccess.file_exists(target):
		if DirAccess.rename_absolute(temp, target) == OK:
			return true
		DirAccess.remove_absolute(temp)
		return false
	# 用户在系统保存对话框确认覆盖时，先挪开已有目标；失败时恢复。
	if DirAccess.rename_absolute(target, previous) != OK:
		DirAccess.remove_absolute(temp)
		return false
	if DirAccess.rename_absolute(temp, target) == OK:
		DirAccess.remove_absolute(previous)
		return true
	DirAccess.rename_absolute(previous, target) # 写入失败后尝试恢复原有目标文件。
	DirAccess.remove_absolute(temp)
	return false
