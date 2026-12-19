## 旅程读取结果。区分无局、正常局、可修复、不可读与不可操作，UI 不再猜测 null 的含义。
extends RefCounted
class_name RiftCheckpointRead

enum Kind { UNAVAILABLE, EMPTY, ACTIVE, FINISHED, REPAIRABLE, UNREADABLE, BLOCKED }

## state 只指当前已通过验证且可正常写入的存档；repair 只供显式迁移事务使用。
var kind: Kind
var state: RiftRunState
var repair: RiftRunState
## 原始活动局及其存储位置的快照；确认后重新比对，不接受旧页面的删除意图。
var token: String = ""
var reason: String = ""

func _init(status: Kind = Kind.UNAVAILABLE, detail: String = "") -> void:
	kind = status
	reason = detail

func can_discard() -> bool:
	return kind in [Kind.REPAIRABLE, Kind.UNREADABLE]

## 已发布终局必须含真实回执；候选结算的空回执不能作为已发布存档读取。
static func decode(rules: RiftRunRules, envelope: Variant) -> RiftRunState:
	if not envelope is Dictionary or not RiftRunStorage.supports(envelope.get("schema_version")):
		return null
	var result: RiftRunState = RiftRunState.decode(rules,envelope.get("active_run"),int(envelope.schema_version))
	if result != null and rules.settlement != null and result.data.phase == RiftRunState.FINISHED and result.data.payout_receipt.is_empty():
		return null
	return result
