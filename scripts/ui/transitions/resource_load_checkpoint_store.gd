## 独立活动断点的有界文件存储；不依赖玩家档案或后台线程。
extends RefCounted

const MAX_ACTIVE := 8
const LEGACY_FILE := "user://load_checkpoint.json"
const REPORT_FILE := "user://load_diagnostic.json"
## 不让损坏或人为扩大诊断文件造成大量内存分配。
const MAX_FILE_BYTES := 65536

## [param slot] 仅接受固定槽号，不能由资源路径构造文件名。
static func slot_path(slot: int) -> String:
	assert(slot >= 0 and slot < MAX_ACTIVE)
	return "user://load_checkpoint_%d.json" % slot

## 独立槽的写入必须在实际阻塞调用前 flush；完成只删除自己，不重写其他请求。
static func begin(slot: int, record: Dictionary) -> bool:
	return write_json(slot_path(slot), {"schema": 2, "record": record})

static func finish(slot: int) -> bool:
	return remove_file(slot_path(slot))

## 删除失败时调用方不得再次占用该槽；不存在视为已经撤销。
static func remove_file(path: String) -> bool:
	var absolute: String = ProjectSettings.globalize_path(path)
	if DirAccess.dir_exists_absolute(absolute):
		return false
	var error: Error = DirAccess.remove_absolute(absolute)
	return error == OK or error == ERR_FILE_NOT_FOUND

## 兼容旧 JSON 快照；限制最大读取量，异常内容不参与加载业务。
static func read_json(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		return {}
	var parser := JSON.new()
	var error: Error = parser.parse(file.get_as_text())
	file.close()
	return parser.data if error == OK and parser.data is Dictionary else {}

## 文件错误只影响诊断，不改变真实资源请求的结果。
static func write_json(path: String, data: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	var ok: bool = file.get_error() == OK
	file.close()
	return ok

## 稀少的异常报告保留旧公开 JSON 格式，通过同目录临时文件替换，避免截断旧报告。
static func write_report(report: Dictionary) -> bool:
	var temporary: String = REPORT_FILE + ".tmp"
	if not write_json(temporary, {"schema":1, "report":report}):
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(REPORT_FILE)) == OK
