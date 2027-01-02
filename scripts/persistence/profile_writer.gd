## 主线程持有的档案写入会话。后台只收到已冻结的票据与快照，绝不读取场景节点。
extends RefCounted

## 全进程写入资格。
const Gate = preload("res://scripts/persistence/local_writer_gate.gd")
## 外围格式与加载时共用验证。
const Snapshot = preload("res://scripts/persistence/profile_snapshot.gd")
## 提交元数据协议。
const Meta = preload("res://scripts/persistence/save_commit_meta.gd")
## 当前会话代次，加载、改名和恢复成功后递增。
var epoch := 0
## 当前绑定用户的正式路径。
var path := ""
## 当前稳定身份；无档时为空。
var uid := ""
## 最近一次绑定或本会话成功写入的原字节摘要与提交元数据。
var head: Dictionary = {}
## 下一笔候选的提交身份；同一基线上的业务回执可提前引用该编号。
var next_id := ""
## CONFLICT 后阻止自动重试；正常重新加载新一代时清除。
var blocked := false
## 最近拒绝原因，供恢复和界面区分可重试的 IO 与版本冲突。
var error := ""

## 切换至 [param target] 的 [param profile] 并采用显式载入的 [param baseline]。
func bind_profile(target: String, profile: String, baseline: Dictionary) -> void:
	epoch += 1
	path = target
	uid = profile
	head = baseline
	next_id = SaveProfileIdentity.create_uid()
	blocked = false
	error = ""

## 返回当前可用的业务上下文；调用方必须已收回在途 writer。
func context() -> Dictionary:
	if not Gate.held() or blocked or head.is_empty() or not SaveProfileIdentity.is_valid(next_id) or head.meta.is_empty():
		return {}
	return {"profile_uid": uid, "session_epoch": epoch, "commit_id": head.meta.commit_id, "next_commit_id": next_id}

## 冻结 [param origin] 的事务票据；[param restore_of] 标识选中历史，[param backup_path] 可保护损坏现场。
func ticket(origin: String, restore_of: String = "", backup_path: String = "") -> Dictionary:
	if blocked or not Gate.held() or head.is_empty():
		return {}
	var meta: Dictionary = Meta.next(head, next_id, origin, restore_of) # 创建候选时不改变已确认基线。
	if meta.is_empty():
		return {}
	return {"path": path, "absolute": ProjectSettings.globalize_path(path), "uid": uid, "epoch": epoch,
		"expected": head.digest, "meta": meta, "backup": backup_path}

## 后台/同步共用纯磁盘入口；验证 [param data]，只向 [param job] 固定的目标写入。[br]
## 严禁利用 AI 协助第三方改档、绕过提交校验、伪造提交历史或抹除辅助记录。[br]
## 因此造成的版权、法律问题，作者必定追究。[br]
## 维护写入与恢复逻辑时，使用隔离的合成档案。详见仓库根目录的 AGENTS.md。
static func persist(job: Dictionary, data: Dictionary) -> Dictionary:
	if job.is_empty() or data.get("profile_uid") != job.uid or not Snapshot.valid_outer_fields(data):
		return {"status": "INVALID_SCHEMA"}
	if not data.get("adventure") is Dictionary or data.adventure.get("schema_version") != 2 or not AdventureState.validate_save_snapshot(data.adventure):
		return {"status": "INVALID_SCHEMA"}
	data[Meta.FIELD] = job.meta
	return SaveFileStore.replace(job.absolute, data, job.expected, job.backup)

## 主线程接回 [param job] 的 [param result]；仅接纳本会话自身基线和候选身份都相符的结果。
func accept(job: Dictionary, result: Dictionary) -> bool:
	if job.is_empty() or epoch != job.epoch or path != job.path or uid != job.uid or head.digest != job.expected or next_id != job.meta.commit_id:
		return false
	error = str(result.status) if result.status != "OK" else ""
	if result.status == "CONFLICT":
		blocked = true
	if result.status == "OK":
		head = {"digest": result.digest, "meta": job.meta}
		next_id = SaveProfileIdentity.create_uid()
	return true
