## 活动旅程生命周期：只读分类、显式迁移/隔离候选。唯一写入权仍属正式仓库。
extends RefCounted
class_name RiftCheckpointLifecycle

static func inspect(checkpoint: Dictionary, rules: RiftRunRules) -> RiftCheckpointRead:
	var envelope: Variant = RiftRunStorage.envelope(checkpoint, rules)
	var writable: bool = RiftRunStorage.can_write(checkpoint, rules)
	if envelope == null and writable:
		if rules.settlement != null and RiftDailyRewardLedger.read(checkpoint, rules.settlement).is_empty():
			return RiftCheckpointRead.new(RiftCheckpointRead.Kind.BLOCKED, "ledger_invalid")
		return RiftCheckpointRead.new(RiftCheckpointRead.Kind.EMPTY)
	var state: RiftRunState = RiftCheckpointRead.decode(rules, envelope)
	if state != null and writable:
		var valid := RiftCheckpointRead.new(RiftCheckpointRead.Kind.FINISHED if state.data.phase == RiftRunState.FINISHED else RiftCheckpointRead.Kind.ACTIVE)
		valid.state = state
		return valid
	var result := RiftCheckpointRead.new(RiftCheckpointRead.Kind.UNREADABLE)
	result.token = RiftRunStorage.capture(checkpoint, rules)
	if state != null:
		result.repair = state
		result.reason = "storage_invalid"
	elif not envelope is Dictionary:
		result.reason = "envelope_invalid"
	elif not RiftRunStorage.supports(envelope.get("schema_version")):
		result.reason = "schema_unsupported"
	elif int(envelope.schema_version) in [1,2,3]:
		result.repair = RiftCheckpointMigration.migrate(rules, envelope.get("active_run"), int(envelope.schema_version))
		result.reason = "legacy_content" if result.repair != null else "legacy_decode_failed"
	else:
		result.reason = "run_decode_failed"
	if not writable and result.repair == null:
		result.reason = "storage_invalid"
	if result.repair != null:
		result.kind = RiftCheckpointRead.Kind.REPAIRABLE
	return result

## [param expected] 来自本次大厅展示的读结果。对当前存档重查后才生成候选；
## 仅移出活动快照，历史、日账本、主线、资产及图鉴不变。
static func prepare(checkpoint: Dictionary, rules: RiftRunRules, expected: RiftCheckpointRead, discard: bool) -> Dictionary:
	if expected == null or not expected.can_discard():
		return {}
	var actual: RiftCheckpointRead = inspect(checkpoint, rules)
	if actual.kind != expected.kind or actual.token != expected.token or actual.reason != expected.reason:
		return {}
	if not discard and actual.repair == null:
		return {}
	var candidate: Dictionary = checkpoint.duplicate(true)
	var snapshot: String = RiftRunStorage.snapshot_json(RiftRunStorage.detach(candidate, rules))
	if snapshot.is_empty() or snapshot != actual.token:
		return {}
	RiftRunStorage.archive(candidate, rules.content_id, snapshot, actual.reason, discard)
	if not discard:
		# 同一 Run 身份，迁移后递增版本使旧页面与战斗回执失效。
		var state: RiftRunState = actual.repair
		if int(state.data.revision) >= PlantCardInstance.MAX_JSON_INTEGER:
			return {}
		state.data.revision = int(state.data.revision) + 1
		if not RiftRunStorage.put(candidate, rules, {"schema_version": RiftRunStorage.ENVELOPE_VERSION, "active_run": state.to_dict()}):
			return {}
		if RiftCheckpointRead.decode(rules, RiftRunStorage.envelope(candidate, rules)) == null:
			return {}
	elif RiftRunStorage.envelope(candidate, rules) != null or not RiftRunStorage.can_write(candidate, rules):
		return {}
	return candidate if AdventureState.is_json_value(candidate) else {}
