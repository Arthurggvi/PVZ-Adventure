## 冻结点击时的身份、报价与尝试版本；回放可在耗材已消失时仅凭这些值核对请求。
extends RefCounted

## 共享规范字段编码和概率位表示，抽样身份与请求摘要各用自己的域。
const Protocol = preload("res://scripts/adventure/research/enhancement_protocol.gd")

## 绑定 [param operation]、[param context]、[param seq] 和已验证 [param preview]；返回可保存/复用的请求。
static func freeze(operation: AdventureResearchOperation, context: Dictionary, seq: int, preview: Dictionary) -> Dictionary:
	var request: Dictionary = context.duplicate() # 与 SaveService 的可变上下文对象分离。
	request["operation_id"] = SaveProfileIdentity.create_uid()
	request["attempt_seq"] = seq
	request["rules_version"] = Protocol.RULES_VERSION
	request["probability_key"] = Protocol.probability_key(float(preview.chance))
	request["fee"] = int(preview.fee)
	request["pot_count"] = int(preview.pot_required) if operation.use_pot else 0
	request["request_digest"] = fingerprint(operation, request)
	return request

## 从已验证的 [param request] 还原保存服务的四字段冻结上下文，经济参数不交由保存层解释。
static func save_context(request: Dictionary) -> Dictionary:
	return {"profile_uid": request.profile_uid, "session_epoch": int(request.session_epoch),
		"commit_id": request.commit_id, "next_commit_id": request.next_commit_id}

## 用 [param operation] 的完整规范选择及 [param request] 的冻结参数计算请求身份；耗材已按 UID 排序。
static func fingerprint(operation: AdventureResearchOperation, request: Dictionary) -> String:
	var fields: Array = ["PVZA-ENHANCE-REQUEST-v1", request.profile_uid, request.commit_id, request.next_commit_id,
		str(int(request.attempt_seq)), str(int(request.rules_version)), request.probability_key,
		str(int(request.fee)), str(int(request.pot_count)), operation.card_uid,
		"1" if operation.use_pot else "0", operation.fertilizer_id, operation.growth_agent_id,
		str(operation.material_uids.size())] # 仅请求摘要纳入成本、耗材和规则版本。
	fields.append_array(operation.material_uids)
	return Protocol.digest(fields)

## 检验 [param request] 与 [param operation] 绑定关系及 [param profile_uid] 归属，不接触当前报价、材料或提交头。
static func matches(operation: AdventureResearchOperation, request: Dictionary, profile_uid: String) -> bool:
	if not request.has_all(["profile_uid", "commit_id", "next_commit_id", "session_epoch", "operation_id",
			"attempt_seq", "rules_version", "probability_key", "fee", "pot_count", "request_digest"]):
		return false
	for field: String in ["profile_uid", "commit_id", "next_commit_id", "operation_id", "request_digest"]: # 非规范身份不能查回执。
		if not SaveProfileIdentity.is_valid(request[field]):
			return false
	for field: String in ["session_epoch", "attempt_seq", "fee", "pot_count", "rules_version"]: # 仅允许 JSON 可精确整数。
		if not PlantCardInstance.is_nonnegative_integer(request[field]):
			return false
	var key: Variant = request.probability_key # 冻结双精度概率，避免重试经过 JSON 后精度漂移。
	if not key is String or key.length() != 16 or not key.is_valid_hex_number(false):
		return false
	return request.profile_uid == profile_uid and request.request_digest == fingerprint(operation, request)

## 按 [param request] 对照 [param operation] 的实时 [param preview]，防止过时或篡改的报价被执行。
static func matches_quote(request: Dictionary, operation: AdventureResearchOperation, preview: Dictionary) -> bool:
	return request.rules_version == Protocol.RULES_VERSION and request.fee == preview.fee \
		and request.pot_count == (int(preview.pot_required) if operation.use_pot else 0) \
		and request.probability_key == Protocol.probability_key(float(preview.chance))
