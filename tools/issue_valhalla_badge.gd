## 离线奖励工具的 Godot 入口；只处理隔离启动器显式指定的文件。
extends Node

## 与正式游戏共享的规范编码、可信目录和签名验证。
const Certificate := preload("res://scripts/adventure/player/reward_certificate.gd")
## 离线副本必须复用正式档案提交协议。
const Snapshot := preload("res://scripts/persistence/profile_snapshot.gd")

## 让自动加载完成后再执行一次指令。
func _ready() -> void:
	call_deferred("_run")

## 核对隔离目录；未知命令或校验失败以非零状态退出。
func _run() -> void:
	var root: String = OS.get_environment("PVZ_REWARD_ISOLATED").replace("\\", "/").simplify_path() # 启动器本次分配的独立目录。
	var own_dir: String = OS.get_user_data_dir().replace("\\", "/").simplify_path() # 确保没有使用正式用户目录。
	var args: PackedStringArray = OS.get_cmdline_user_args() # 只接受 -- 后的显式参数。
	if DisplayServer.get_name() != "headless" or root.is_empty() or not own_dir.begins_with(root + "/") or args.is_empty():
		_stop("需要通过隔离的奖励工具启动。")
		return
	if args[0] == "issue" and args.size() == 3:
		if not _issue(args[1], args[2], root):
			_stop("签发失败。请检查声明、发行编号、受信公钥和外置私钥配置。")
			return
	elif args[0] == "verify" and args.size() == 2:
		if Certificate.verified(Certificate.decode(_read(args[1]))).is_empty():
			_stop("奖励证书未通过签名、声明或发行编号校验。")
			return
	elif args[0] == "import" and args.size() == 4:
		if not _import_copy(args[1], args[2], args[3]):
			_stop("导入失败。请检查目标档案、证书与全新输出目录。")
			return
	else:
		_stop("未知命令或参数数量错误。")
		return
	print("REWARD_COMMAND_OK")
	get_tree().quit()

## 从 [param path] 读取有界 UTF-8，拒绝重复编码、截断或大文件。
func _read(path: String) -> String:
	if not path.is_absolute_path():
		return ""
	var file := FileAccess.open(path, FileAccess.READ) # 不对私钥使用此入口。
	if file == null or file.get_length() < 1 or file.get_length() > Certificate.MAX_BYTES:
		return ""
	var raw: PackedByteArray = file.get_buffer(file.get_length()) # 不依赖系统默认编码。
	var value: String = raw.get_string_from_utf8() # 规范字符可逐字节往返。
	return value if raw == value.to_utf8_buffer() else ""

## 读取 [param path] 的显式审核声明，使用外置私钥写 [param root] 内的暂存 [param output]。
func _issue(path: String, output: String, root: String) -> bool:
	if output.replace("\\", "/").simplify_path() != root.path_join("signed.json"):
		return false
	var wire: String = _read(path) # 启动器已检查重复键并写出规范紧凑文本。
	var claims: Dictionary = Certificate.payload(JSON.parse_string(wire)) # 任何未知字段或非法声明都阻止签发。
	if claims.is_empty() or JSON.stringify(claims) != wire or Certificate.Trust.public_key(claims.key_id) == null:
		return false
	var key_path: String = OS.get_environment("PVZ_REWARD_KEY").replace("\\", "/").simplify_path() # 私钥路径来自外部签发环境。
	var project: String = ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/") # 拒绝从工程中加载私钥。
	if not key_path.is_absolute_path() or key_path.to_lower().begins_with(project.to_lower() + "/"):
		return false
	var key := CryptoKey.new() # 仅签发进程持有私钥，日志不输出材料。
	if key.load(key_path) != OK or key.is_public_only():
		return false
	var hash: PackedByteArray = Certificate.digest(claims) # 已确认声明对应的固定摘要。
	var signature: PackedByteArray = Crypto.new().sign(HashingContext.HASH_SHA256, hash, key) # 仅在明确签发时使用。
	var package: Dictionary = {"payload": claims, "signature": Marshalls.raw_to_base64(signature)} # 以客户端公钥回验并检查发行号。
	if Certificate.verified(package).is_empty():
		return false
	var file := FileAccess.open(output, FileAccess.WRITE) # 输出仅在暂存区，登记后由启动器交付。
	return file != null and file.store_string(JSON.stringify(package))

## 用 [param cert_path] 对 [param source_path] 的独立副本授予，输出到 [param destination] 新目录。
func _import_copy(cert_path: String, source_path: String, destination: String) -> bool:
	if (not destination.is_absolute_path() or not source_path.is_absolute_path()
			or source_path.get_file() != SaveService.SaveGameFileName):
		return false
	var package: Dictionary = Certificate.decode(_read(cert_path)) # 拒绝重复字段和非规范文件。
	if package.is_empty():
		return false
	var decoded: Dictionary = SaveService.read_profile_snapshot(source_path) # 含原始提交头的独立已验证状态。
	if not decoded.ok or decoded.new or not decoded.data.has("adventure"):
		return false
	var adventure: AdventureState = decoded.adventure # 装备只有在身份注入后才会验证。
	var service := PlayerEquipmentService.new(adventure.equipment) # 复用游戏实际使用的奖励事务。
	var write_copy: Callable = func() -> bool: # 只为有效导入新建目录，永不覆盖旧输出。
		if DirAccess.make_dir_absolute(destination) != OK:
			return false
		var profile: Dictionary = decoded.data.duplicate(true) # 保留来源中其他顶层业务域。
		profile[SaveProfileIdentity.FIELD] = adventure.equipment.profile_uid
		profile.adventure = adventure.save_snapshot()
		var written: bool = Snapshot.write_derivative(destination.path_join(SaveService.SaveGameFileName), decoded, profile)
		if not written:
			DirAccess.remove_absolute(destination) # 只移除本次新建、仍为空的目录；保留恢复材料。
		return written
	var result: String = service.import_reward_certificate(package, write_copy) # 已安装的同包也允许导出独立副本。
	return result == "granted" or (result == "already_imported" and write_copy.call() == true)

## 用 [param message] 报告分类错误，不含签名私钥、存档或审核材料。
func _stop(message: String) -> void:
	printerr(message)
	get_tree().quit(1)
