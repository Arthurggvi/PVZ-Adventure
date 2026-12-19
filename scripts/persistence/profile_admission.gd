## 载入与恢复在主线程中构造完整候选；成功提交后才把可发布状态交还门面。
extends RefCounted

## 同一次读取解析原字节、业务域与归属。
const Snapshot = preload("res://scripts/persistence/profile_snapshot.gd")
## 装配中的会话与当前运行态隔离。
const Writer = preload("res://scripts/persistence/profile_writer.gd")

## 当前目录下可由修改器建立的正式备份名。
const CHEAT_BACKUP_NAME := "CheatSnapshot.json"

## 对 [param path] 的新档或合法旧档建立候选；[param active] 保留上次会话代次。
static func load_profile(path: String, active: Writer) -> Dictionary:
	var status: String = SaveFileStore.recover(path) # 正式加载在既有写入门下恢复，读取导出副本不会走此入口。
	if status != "OK":
		return {"status": status}
	var decoded: Dictionary = Snapshot.read(path) # 损坏或未知版本不能建新档。
	if not decoded.ok:
		return {"status": "INVALID_SCHEMA"}
	if decoded.new and active.path == path and not active.head.get("digest", "").is_empty():
		return {"status": "CONFLICT"}
	return _install(path, decoded, decoded.head, active.epoch, "new" if decoded.new else "migration")

## 将 [param source] 恢复到 [param target]；[param active] 的已知身份和基线必须相符。
static func restore(source: String, target: String, active: Writer) -> Dictionary:
	if target.is_empty() or source.is_empty() or ProjectSettings.globalize_path(source).simplify_path() == ProjectSettings.globalize_path(target).simplify_path():
		return {"status": "INVALID_SCHEMA"}
	var status: String = SaveFileStore.recover(target) # 显式还原也必须先确定目标正式头。
	if status == "OK" and _is_named_backup(source, target):
		status = SaveFileStore.recover(source)
	if status != "OK":
		return {"status": status}
	var current: Dictionary = Snapshot.read(target) # 当前有效主档续写，损坏文件只作为现场保护。
	var legacy_uid: String = "" # 未确认当前迁移血缘时，保留源档独立解出的身份。
	if current.ok and not current.new and _is_named_backup(source, target):
		var owner: AdventureState = current.adventure # 仅接受已经迁移落盘的旧档血缘。
		var uid: String = owner.equipment.profile_uid # 根须与当前已确认身份的确定性旧档根一致。
		if not current.head.meta.is_empty() and owner.integrity.lineage_origin == "legacy" and owner.integrity.rng_root == AdventureState.Integrity.legacy_root(uid):
			legacy_uid = uid
	var decoded: Dictionary = Snapshot.read(source, legacy_uid) # 身份绑定发生在旧格式迁移及装备验证之前。
	if not decoded.ok or decoded.new:
		return {"status": "INVALID_SCHEMA"}
	var baseline: Dictionary # 协议父必须来源于可验证头。
	var known_uid: String = active.uid if active.path == target else "" # 损坏时仍尊重已加载的归属。
	if current.ok and not current.new:
		baseline = current.head
		known_uid = current.adventure.equipment.profile_uid
		if active.path == target and active.head.digest != baseline.digest:
			return {"status": "CONFLICT"}
	else:
		if known_uid.is_empty() and ProjectSettings.globalize_path(source).simplify_path().get_base_dir() != ProjectSettings.globalize_path(target).simplify_path().get_base_dir():
			return {"status": "INVALID_SCHEMA"}
		if not current.ok and not current.has("observed"):
			return {"status": "IO_ERROR"} # 无法完整读到的主档不允许推断身份或覆盖。
		baseline = {"digest": current.get("observed", ""), "meta": {}, "unknown_parent": true}
	if not known_uid.is_empty() and known_uid != decoded.adventure.equipment.profile_uid:
		return {"status": "INVALID_SCHEMA"}
	return _install(target, decoded, baseline, active.epoch, "restore")

## [param source] 必须是 [param target] 所在档案目录内两个既有的约定备份之一。
static func _is_named_backup(source: String, target: String) -> bool:
	var file: String = ProjectSettings.globalize_path(source).simplify_path() # 路径归一，拒绝通过父目录越界。
	var main: String = ProjectSettings.globalize_path(target).simplify_path() # 正式目标由当前玩家索引提供。
	return file.get_base_dir() == main.get_base_dir() and file.get_file() in [main.get_file() + SaveFileStore.BACKUP_SUFFIX, CHEAT_BACKUP_NAME]

## 用 [param baseline]、[param epoch] 和 [param origin] 在 [param path] 安装 [param decoded]。
## 任何错误都发生在正式提交前；发布由调用方在主线程完成。
static func _install(path: String, decoded: Dictionary, baseline: Dictionary, epoch: int, origin: String) -> Dictionary:
	var login: Dictionary = Snapshot.prepare_login(decoded) # 对账仅更改未发布的状态。
	if login.is_empty():
		return {"status": "INVALID_SCHEMA"}
	var next := Writer.new() # 失败不改变活跃会话头或其内存进度。
	next.epoch = epoch
	next.bind_profile(path, decoded.adventure.equipment.profile_uid, baseline)
	if login.changed or origin == "restore":
		var source: String = "" # 无历史提交号的备份使用实际原字节摘要。
		var backup: String = "" # 显式恢复不能覆盖选中备份或损坏现场。
		if origin == "restore":
			decoded.data["adventure"] = decoded.adventure.save_snapshot() # 写回已经过滤可选材料的完整候选。
			source = decoded.head.meta.get("commit_id", decoded.head.digest)
			backup = ProjectSettings.globalize_path(path) + ".before-restore"
			if baseline.get("unknown_parent", false):
				backup += "." + next.next_id # 损坏现场无法判断可回收性，单独保留。
		var job: Dictionary = next.ticket(origin, source, backup) # 历史源与本次写入父分开记录。
		var result: Dictionary = Writer.persist(job, decoded.data) # 替换成功即已提交。
		if result.status != "OK":
			return result
		next.accept(job, result)
	return {"status": "OK", "writer": next, "decoded": decoded, "pending": login.pending}
