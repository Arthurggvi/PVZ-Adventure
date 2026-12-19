## 主档提交协议。提交标识与原字节摘要分别追踪主动保存和无版本外部编辑。
extends RefCounted

## 位于主档根的提交信息键。
const FIELD := "commit_meta"
## 允许写入的来源；历史来源为空的根仅由迁移或显式恢复创建。
const ORIGINS := ["new", "normal", "migration", "restore", "developer_grant"]

## 解析 [param data] 的提交元数据；无历史旧档返回空字典，格式拒绝返回 null。
static func decode(data: Dictionary) -> Variant:
	if not data.has(FIELD):
		return {}
	var value: Variant = data[FIELD] # 旧版不存在该字段，有字段则必须完整有效。
	if not value is Dictionary or value.get("version") != 1 or not value.get("origin") in ORIGINS:
		return null
	var seq: Variant = value.get("commit_seq") # JSON 的整数可能解码为 float。
	if not (seq is int or seq is float) or not is_finite(seq) or seq != floor(seq) or seq < 1 or seq > PlantCardInstance.MAX_JSON_INTEGER:
		return null
	for key: String in ["commit_id", "generation_id"]: # 每笔提交和整条世代分别具有独立标识。
		if not SaveProfileIdentity.is_valid(value.get(key)):
			return null
	for key: String in ["parent_commit_id", "parent_digest", "restore_of"]: # 创世或历史未知时允许明确的空串。
		if value.get(key) != "" and not SaveProfileIdentity.is_valid(value.get(key)):
			return null
	if seq > 1 and (value.parent_commit_id.is_empty() or value.parent_digest.is_empty()):
		return null
	if value.origin == "restore" and value.restore_of.is_empty():
		return null
	if value.origin != "restore" and not value.restore_of.is_empty():
		return null
	return value

## 以 [param head] 为父、[param id] 为新身份生成 [param origin] 的提交；恢复来源为 [param restore_of]。
static func next(head: Dictionary, id: String, origin: String, restore_of: String = "") -> Dictionary:
	var previous: Dictionary = head.get("meta", {}) # 无提交元数据的旧档沿用原字节摘要作为父依据。
	var seq: int = int(previous.get("commit_seq", 0)) # 先检查上界，然后递增。
	if seq >= PlantCardInstance.MAX_JSON_INTEGER or not SaveProfileIdentity.is_valid(id):
		return {}
	var generation: String = str(previous.get("generation_id", "")) # 只有建立全新血缘时分配世代号。
	if generation.is_empty():
		generation = SaveProfileIdentity.create_uid()
	var meta := {"version": 1, "commit_seq": seq + 1, "commit_id": id, "generation_id": generation,
		"parent_commit_id": previous.get("commit_id", ""), "parent_digest": "" if head.get("unknown_parent", false) else head.get("digest", ""),
		"origin": origin, "restore_of": restore_of} # 完整提交身份与快照一起序列化。
	return meta if decode({FIELD: meta}) != null else {}
