## 供既有隔离故障案例使用。候选路径现在独有，改为占用备份晋升位置以制造真实 IO 拒绝。
extends RefCounted

## 暂存 [param backup] 原副本后用同名目录阻止文件晋升；只接受已有案例的 user:// 目录。
static func install(backup: String) -> bool:
	if not backup.begins_with("user://") or DirAccess.dir_exists_absolute(backup) or FileAccess.file_exists(backup + ".fixture"):
		return false
	if FileAccess.file_exists(backup) and DirAccess.rename_absolute(backup, backup + ".fixture") != OK:
		return false
	if DirAccess.make_dir_absolute(backup) == OK:
		return true
	if FileAccess.file_exists(backup + ".fixture"):
		DirAccess.rename_absolute(backup + ".fixture", backup)
	return false

## 撤销 [param backup] 的故障并原样还原原备份，允许原用例按相同基线重试。
static func remove(backup: String) -> bool:
	if not backup.begins_with("user://") or not DirAccess.dir_exists_absolute(backup) or DirAccess.remove_absolute(backup) != OK:
		return false
	return not FileAccess.file_exists(backup + ".fixture") or DirAccess.rename_absolute(backup + ".fixture", backup) == OK
