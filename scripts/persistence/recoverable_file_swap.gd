## 官方写入者在同目录内向空路径更名；通过限长意图确定恢复方向，绝不枚举候选猜测提交。
extends RefCounted

## 恢复是显式写操作，只有现有官方写入门的持有者能修改遗留现场。
const Gate = preload("res://scripts/persistence/local_writer_gate.gd")
## 使用纯值十六进制身份校验，独立脚本入口无需编辑器全局类缓存。
const Identity = preload("res://scripts/autoload/global/save_profile_identity.gd")
## 目标名固定绑定意图文件；意图中没有可由外部指定的文件路径。
const MARKER := ".swap-intent"
## 单一事务的候选后缀；未公布意图的孤立候选从未取得正式身份。
const NEW := ".swap-new."
## 从主位置挪开的已确认原字节，恢复后才清理。
const OLD := ".swap-old."
## 三个十六进制字段和版本共不足 256 字节。
const INTENT_LIMIT := 256

## 判断 [param path] 是否真的空闲；目录不能用作任一步骤的目标。
static func vacant(path: String) -> bool:
	return not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path)

## [param path] 主文件及正式意图均缺失时，识别遗留的已确认旧副本；只观察名称，不推断恢复顺序。
static func has_orphaned_previous(path: String) -> bool:
	if not vacant(path) or not vacant(path + MARKER):
		return false
	var directory := DirAccess.open(path.get_base_dir()) # 新建玩家目录尚不存在时没有旧副本。
	if directory == null:
		return false
	var prefix: String = path.get_file() + OLD # 只检查当前目标的旧正式文件，未晋升的候选不会阻止初建。
	for filename: String in directory.get_files(): # 名称必须完全符合协议的随机后缀。
		if filename.begins_with(prefix):
			var nonce: String = filename.substr(prefix.length()) # 复用意图读取时的后缀校验。
			if _valid_nonce(nonce):
				return true
	return false

## 校验 [param nonce] 是固定 16 字节的小写十六进制编码；不接受路径或控制字符。
static func _valid_nonce(nonce: String) -> bool:
	return nonce.length() == 32 and Identity.is_valid(nonce + nonce)

## 比对 [param path] 当前字节和 [param expected]，空摘要只代表不存在。
static func check_head(path: String, expected: String) -> String:
	if DirAccess.dir_exists_absolute(path):
		return "IO_ERROR"
	if not FileAccess.file_exists(path):
		return "OK" if expected.is_empty() else "CONFLICT"
	var actual: String = FileAccess.get_sha256(path) # 无法读取与外部更新分别报告。
	if actual.is_empty():
		return "IO_ERROR"
	return "OK" if actual == expected else "CONFLICT"

## 为 [param path] 分配当前目录中未被占用的事务名；失败不碰已有文件。
static func new_nonce(path: String) -> String:
	var nonce: String = Crypto.new().generate_random_bytes(16).hex_encode() # 固定小写十六进制后缀。
	if nonce.length() != 32 or not vacant(path + OLD + nonce) or not vacant(path + NEW + nonce) or not vacant(path + MARKER + "." + nonce):
		return ""
	return nonce

## 写满并读回 [param bytes] 到未占用的 [param path]；调用者负责未晋升候选的清理。
static func write_verified(path: String, bytes: PackedByteArray) -> bool:
	if not vacant(path):
		return false
	var file := FileAccess.open(path, FileAccess.WRITE) # 此名称只属于本轮已分配的随机标识。
	if file == null:
		return false
	var wrote: bool = file.store_buffer(bytes) # 捕获实际短写及刷盘错误。
	file.flush()
	var error: Error = file.get_error() # 关闭前保存写入状态。
	file.close()
	return wrote and error == OK and FileAccess.get_file_as_bytes(path) == bytes

## 将 [param nonce] 唯一选中的候选晋升到 [param path]；[param expected]、[param next_hash] 是两种确认字节。
## 调用者已准备并校验候选。主文件未晋升时允许返回失败；晋升成功后清理失败也报告成功。
static func promote(path: String, nonce: String, expected: String, next_hash: String) -> String:
	var candidate: String = path + NEW + nonce # 名称部分只由调用者生成的随机后缀构成。
	var previous: String = path + OLD + nonce # 旧正式文件移往空目标后，才允许晋升候选。
	var marker: String = path + MARKER # 一处正式位置最多对应一条可恢复意图。
	var staged_marker: String = marker + "." + nonce # 不会把写到一半的意图当作有效事务。
	var status: String = check_head(path, expected) # 在准备意图前拒绝已经出现的外部冲突。
	if status != "OK" or check_head(candidate, next_hash) != "OK" or not vacant(previous) or not vacant(marker):
		DirAccess.remove_absolute(candidate)
		return status if status != "OK" else "IO_ERROR"
	if next_hash == expected:
		DirAccess.remove_absolute(candidate)
		return "OK"
	var intent: PackedByteArray = JSON.stringify({"v": 1, "nonce": nonce, "old": expected, "new": next_hash}).to_utf8_buffer() # 记录摘要与独有名称的绑定。
	if not write_verified(staged_marker, intent) or not vacant(marker) or DirAccess.rename_absolute(staged_marker, marker) != OK:
		DirAccess.remove_absolute(staged_marker)
		DirAccess.remove_absolute(candidate)
		return "IO_ERROR"
	status = check_head(path, expected)
	if status == "OK" and not expected.is_empty():
		if not vacant(previous) or DirAccess.rename_absolute(path, previous) != OK:
			status = "IO_ERROR"
		else:
			status = check_head(previous, expected)
	if status == "OK":
		status = check_head(path, "")
	if status == "OK" and DirAccess.rename_absolute(candidate, path) == OK:
		_cleanup(path, nonce, expected, next_hash)
		return "OK"
	# 提交前错误：主名空缺且旧副本符合意图时才复位。复位失败原封保留现场。
	var recovery: String = _resolve(path, nonce, expected, next_hash) # 初次写入没有旧文件，回到缺席即可。
	if recovery == "CONFLICT":
		return recovery
	return status if status != "OK" else "IO_ERROR"

## 显式恢复 [param path] 的单一意图；未知正式文件或损坏意图保留现场并停止。
static func recover(path: String) -> String:
	var marker: String = path + MARKER # 没有意图时不写任何文件，独立新输出也可使用本协议。
	if vacant(marker):
		return "OK"
	if not Gate.held():
		return "WRITER_UNAVAILABLE"
	var file := FileAccess.open(marker, FileAccess.READ) # 只接受很小的固定格式，拒绝任意长度输入。
	if file == null:
		return "IO_ERROR"
	var size: int = file.get_length() # 读取前先限制大小。
	var bytes: PackedByteArray = file.get_buffer(size) if size > 0 and size <= INTENT_LIMIT else PackedByteArray() # 不读取过长意图。
	file.close()
	if bytes.is_empty() or bytes.size() != size:
		return "IO_ERROR"
	var intent: Variant = JSON.parse_string(bytes.get_string_from_utf8()) # 不接受意图内的路径或额外字段。
	if not intent is Dictionary or intent.size() != 4 or intent.get("v") != 1 or not intent.get("nonce") is String \
			or not _valid_nonce(intent.nonce) \
			or not Identity.is_valid(intent.get("new")) or (intent.get("old") != "" and not Identity.is_valid(intent.get("old"))) \
			or intent.old == intent.new:
		return "IO_ERROR"
	return _resolve(path, intent.nonce, intent.old, intent.new)

## 按 [param path] 的真实字节区分 [param next_hash] 已提交或 [param expected] 待恢复；只访问 [param nonce] 的副本。
static func _resolve(path: String, nonce: String, expected: String, next_hash: String) -> String:
	if not vacant(path):
		var status: String = check_head(path, next_hash) # 新字节已经在正式位置，绝不回滚成功的提交。
		if status != "OK":
			status = check_head(path, expected)
		if status != "OK":
			return status
	elif not expected.is_empty():
		var previous: String = path + OLD + nonce # 唯一可恢复的旧正式副本。
		var status: String = check_head(previous, expected) # 失败保留旧副本、候选及意图，供下次重试。
		if status != "OK":
			return status
		if not vacant(path) or DirAccess.rename_absolute(previous, path) != OK:
			return "IO_ERROR"
	# 正式头已确定，清理失败不改变读档结论；新事务只有在旧意图清理成功后才能安装自己的意图。
	_cleanup(path, nonce, expected, next_hash)
	return "OK"

## 清理 [param path] 的 [param nonce] 专属副本；只删除内容等于 [param expected] 或 [param next_hash] 的对应文件。
static func _cleanup(path: String, nonce: String, expected: String, next_hash: String) -> bool:
	for entry: Array in [[path + NEW + nonce, next_hash], [path + OLD + nonce, expected]]: # 意图文件最后删除，清理可重试。
		if vacant(entry[0]):
			continue
		if check_head(entry[0], entry[1]) != "OK" or DirAccess.remove_absolute(entry[0]) != OK:
			return false
	return DirAccess.remove_absolute(path + MARKER) == OK
