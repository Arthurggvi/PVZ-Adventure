## 单文件磁盘事务。提交点为同目录更名成功；此后绝不返回未提交。
extends RefCounted
class_name SaveFileStore

## 同目录交换与显式恢复只接触已登记的独有副本。
const Swap = preload("res://scripts/persistence/recoverable_file_swap.gd")
## 历史待提交后缀，用于识别升级前遗留的候选。
const TEMP_SUFFIX := ".pending"
## 上一次已提交文件的原字节副本。
const BACKUP_SUFFIX := ".bak"

## 读取 [param path]；[param include_source] 决定是否返回解析所用原字节。
static func read(path: String, include_source: bool = false) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": not DirAccess.dir_exists_absolute(path), "exists": false, "data": {}}
	var file := FileAccess.open(path, FileAccess.READ) # 同一文件句柄对应同一份解析和摘要输入。
	if file == null:
		return {"ok": false, "exists": true, "data": {}}
	var size: int = file.get_length() # 拒绝不完整读取，避免接受意外截断的 JSON 前缀。
	var raw: PackedByteArray = file.get_buffer(size) # 原字节可能不是规范化 JSON 文本。
	var error: Error = file.get_error() # 关闭后仍需判断读取状态。
	file.close()
	if raw.size() != size or (error != OK and error != ERR_FILE_EOF):
		return {"ok": false, "exists": true, "data": {}}
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8()) # 主档根必须为非空对象。
	var valid: bool = parsed is Dictionary and not parsed.is_empty() # 无效主档仍允许显式恢复取摘要。
	var result := {"ok": valid, "exists": true, "data": parsed if valid else {}} # 只读操作不自动恢复或改写。
	if include_source:
		result["source"] = raw
	return result

## 计算 [param bytes] 的 SHA-256，与磁盘文件的原字节比较。
static func digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new() # 不以字符串重编码替代原字节。
	if hash.start(HashingContext.HASH_SHA256) != OK or (not bytes.is_empty() and hash.update(bytes) != OK):
		return ""
	return hash.finish().hex_encode()

## 比对 [param path] 与已知原字节 [param expected]；空串仅表示目标本应不存在。
static func check_head(path: String, expected: String) -> String:
	return Swap.check_head(path, expected)

## 有写入资格时，按 [param path] 的已公布意图恢复；常规只读接口不调用。
static func recover(path: String) -> String:
	return Swap.recover(path)

## 返回 [param path] 的历史及独有候选路径，仅用于初次建立时识别未完成现场。
static func pending_paths(path: String) -> PackedStringArray:
	var directory := DirAccess.open(path.get_base_dir()) # 不存在的目录没有遗留候选。
	var found := PackedStringArray() # 不猜测多个候选的提交顺序。
	if directory == null:
		return found
	var prefix: String = path.get_file() + TEMP_SUFFIX # 与同目录其他类型文件分离。
	for name: String in directory.get_files(): # 兼容旧版固定命名及新版随机尾缀。
		if name == prefix or name.begins_with(prefix + "."):
			found.append(path.get_base_dir().path_join(name))
	return found

## 普通 JSON 调用方保存 [param data] 到 [param path]；不改变业务数据的根结构。
static func write(path: String, data: Dictionary) -> bool:
	if recover(path) != "OK":
		return false
	var expected: String = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "" # 通用调用捕获当下基线。
	return replace(path, data, expected).get("status") == "OK"

## 将 [param source] 的 [param expected] 原字节提交到 [param target]；旧备份自身也享有可恢复交换。
static func copy_confirmed(source: String, target: String, expected: String) -> String:
	if expected.is_empty():
		return "IO_ERROR"
	var status: String = recover(target) # 不用下一笔备份覆盖尚未处理的上一笔意图。
	if status != "OK":
		return status
	var prior: String = FileAccess.get_sha256(target) if FileAccess.file_exists(target) else "" # 备份自身的旧提交可能不同于复制来源。
	status = check_head(target, prior)
	if status != "OK":
		return status
	if prior == expected:
		return check_head(source, expected)
	var nonce: String = Swap.new_nonce(target) # 备份与主档各自具有独有的旧、新路径。
	if nonce.is_empty():
		return "IO_ERROR"
	var candidate: String = target + Swap.NEW + nonce # 直接复制二进制，保留源文件的实际字节。
	if DirAccess.copy_absolute(source, candidate) != OK or check_head(candidate, expected) != "OK":
		DirAccess.remove_absolute(candidate)
		return "IO_ERROR" if check_head(source, expected) == "OK" else "CONFLICT"
	return Swap.promote(target, nonce, prior, expected)

## 仅当 [param expected] 仍为 [param path] 的原字节摘要时，提交 [param data]。
## [param backup_path] 可指定损坏现场的独立保护位置。失败始终发生在晋升之前。
static func replace(path: String, data: Dictionary, expected: String, backup_path: String = "") -> Dictionary:
	if path.is_empty() or data.is_empty():
		return {"status": "INVALID_SCHEMA"}
	var status: String = recover(path) # 已持门的正式调用先复原上次中断，独立新输出没有遗留意图。
	if status == "OK":
		status = check_head(path, expected)
	if status != "OK":
		return {"status": status}
	var nonce: String = Swap.new_nonce(path) # 确认候选和旧副本名称均未使用。
	if nonce.is_empty():
		return {"status": "IO_ERROR"}
	var candidate: String = path + Swap.NEW + nonce # 晋升前仅作为独有候选，不能推断提交成功。
	var payload: PackedByteArray = JSON.stringify(data, "\t").to_utf8_buffer() # 与返回摘要使用同一缓冲区。
	var fingerprint: String = digest(payload) # 对同一原字节计算一次摘要。
	if fingerprint.is_empty() or not Swap.write_verified(candidate, payload) or not read(candidate).ok:
		DirAccess.remove_absolute(candidate)
		return {"status": "IO_ERROR"}
	if not expected.is_empty():
		var backup: String = path + BACKUP_SUFFIX if backup_path.is_empty() else backup_path # 损坏现场不得覆盖有效备份。
		status = copy_confirmed(path, backup, expected)
		if status != "OK":
			DirAccess.remove_absolute(candidate)
			return {"status": status}
	status = Swap.promote(path, nonce, expected, fingerprint)
	return {"status": "OK", "digest": fingerprint} if status == "OK" else {"status": status}
