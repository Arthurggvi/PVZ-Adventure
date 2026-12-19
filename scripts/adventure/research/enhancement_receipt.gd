## 强化收据只记录正式事务的结算值，读档与生成均不依赖资源目录。
extends RefCounted

## 经济日可为空，沿用现有时钟服务的公历格式。
const Calendar = preload("res://scripts/time/calendar_date.gd")
## 已有收据按其固定版本解释，不因平衡调整重算历史结果。
const Protocol = preload("res://scripts/adventure/research/enhancement_protocol.gd")
## 最多保留 64 次正式强化；过期回放由提交头与尝试计数拒绝。
const LIMIT := 64

## 将 [param request] 的冻结身份、[param operation] 的主卡与 [param preview] 的报价写入收据。
## [param before]、[param after] 与 [param outcome] 为实际结算；[param spent]、[param removed]、[param day] 记录净消耗和经济日。
static func create(request: Dictionary, operation: AdventureResearchOperation, preview: Dictionary,
		before: int, after: int, outcome: int, spent: Dictionary, removed: Array, day: String) -> Dictionary:
	return {"receipt_version": 1, "profile_uid": request.profile_uid, "operation_id": request.operation_id,
		"parent_commit_id": request.commit_id, "commit_id": request.next_commit_id, "request_digest": request.request_digest, "card_uid": operation.card_uid,
		"attempt_seq": request.attempt_seq, "rules_version": request.rules_version, "roll_protocol": Protocol.ROLL_DOMAIN,
		"probability": float(preview.chance), "probability_key": request.probability_key, "before_stars": before, "after_stars": after, "outcome": outcome,
		"coins_spent": int(preview.fee), "items_spent": spent.duplicate(), "removed_card_uids": removed.duplicate(),
		"material_uids": operation.material_uids.duplicate(), "economic_day": day}

## 从 [param receipt] 投影原有界面返回合同；读回 JSON 后计数显式转回整数。
static func result(receipt: Dictionary) -> Dictionary:
	return {"ok": true, "message": "操作成功。", "uid": "", "success": receipt.outcome == 0,
		"stars": int(receipt.after_stars), "protected_failure": receipt.outcome == 2}

## 校验 [param value] 的固定字段、尺寸与 JSON 整数；拒绝重复耗卡、未限定文本与不可重放的记录。
static func valid(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 20 or value.get("receipt_version") != 1 \
			or value.get("roll_protocol") != Protocol.ROLL_DOMAIN or value.get("rules_version") != 1:
		return false
	for field: String in ["profile_uid", "operation_id", "commit_id", "parent_commit_id", "request_digest"]: # 所有摘要及请求身份均为 32 字节。
		if not SaveProfileIdentity.is_valid(value.get(field)):
			return false
	if PlantCardInstance.uid_number(value.get("card_uid")) == 0 or not PlantCardInstance.is_nonnegative_integer(value.get("attempt_seq")) \
			or value.attempt_seq >= PlantCardInstance.MAX_JSON_INTEGER or not Calendar.valid_day(value.get("economic_day")):
		return false
	for field: String in ["before_stars", "after_stars", "outcome", "coins_spent"]: # 只接受能无损往返的非负整数。
		if not PlantCardInstance.is_nonnegative_integer(value.get(field)):
			return false
	var chance: Variant = value.get("probability") # 明确允许边界 0、1。
	if typeof(chance) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(chance) or chance < 0.0 or chance > 1.0 \
			or value.before_stars >= PlantCardInstance.MAX_STARS or value.after_stars > PlantCardInstance.MAX_STARS or value.outcome > 2:
		return false
	var bits: Variant = value.get("probability_key") # JSON 展示值可能舍入，精确阈值以冻结的八字节编码为准。
	if not bits is String or bits.length() != 16 or not bits.is_valid_hex_number(false):
		return false
	var exact: float = bits.hex_decode().decode_double(0) # 恢复参与比较的原始双精度值。
	if not is_finite(exact) or exact < 0.0 or exact > 1.0 or absf(exact - float(chance)) > 0.000001:
		return false
	if (value.outcome == 0 and (value.after_stars != value.before_stars + 1 or exact == 0.0)) \
			or (value.outcome != 0 and (value.after_stars > value.before_stars or exact == 1.0)) \
			or (value.outcome == 2 and value.after_stars != value.before_stars):
		return false
	var items: Variant = value.get("items_spent") # 仅可扣除花盆、一个肥料和一个生长剂。
	var removed: Variant = value.get("removed_card_uids") # 失败受保护时可以为空。
	if not items is Dictionary or items.size() > 3 or not removed is Array or removed.size() > 3:
		return false
	for id: Variant in items: # 不依赖可能变更的道具目录来读取历史账目。
		if not id is String or id.is_empty() or id.length() > 64 or not id.is_valid_ascii_identifier() \
				or not PlantCardInstance.is_positive_integer(items[id]):
			return false
	if (value.outcome == 2) != removed.is_empty() or (value.outcome == 2 and not items.has("seedling_pot")):
		return false
	var materials: Variant = value.get("material_uids") # 受保护时也要留存原请求投入了哪些卡。
	if not materials is Array or materials.is_empty() or materials.size() > 3 or (value.outcome != 2 and materials != removed):
		return false
	var seen := {} # 单个耗材 UID 不能在同一收据出现两次。
	for uid: Variant in materials: # 原始卡已可被消耗，核验编号而不访问库存。
		if PlantCardInstance.uid_number(uid) == 0 or uid == value.card_uid or seen.has(uid):
			return false
		seen[uid] = true
	return JSON.stringify(value).to_utf8_buffer().size() <= 2048
