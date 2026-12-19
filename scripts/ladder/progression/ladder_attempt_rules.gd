## 纯天梯挑战规则：扣次数、冻结配置、结算回执与进度。调用者负责原子持久化。
extends RefCounted
class_name LadderAttemptRules

const Rewards = preload("res://scripts/ladder/progression/ladder_reward_rules.gd")

## [param data] 是经过校验的候选存档，[param floor] 是当前层，[param now] 为 Unix 秒。
## 只在可正式开战时调用，返回冻结挑战凭证；失败不扣次。
static func begin(data: Dictionary, floor: LadderFloorDefinition, now: int) -> Dictionary:
	if floor == null or now <= 0 or not floor.is_available() or not data.active.is_empty() \
		or floor.number > int(data.highest) + 1:
		return {}
	LadderCheckpoint.advance_day(data, now)
	if int(data.used) >= LadderCheckpoint.DAILY_LIMIT:
		return {}
	var attempt: Dictionary = {"id": SaveProfileIdentity.create_uid(), "floor": floor.number,
		"day": int(data.day), "limit_ms": floor.limit_ms, "base_points": Rewards.quote(data, floor), "reward_policy": Rewards.VERSION,
		"started_at": now, "revision": LadderFloorDefinition.RULES_REVISION} # 结算不得重新查询可变参数。
	if not SaveProfileIdentity.is_valid(attempt.id):
		return {}
	data.active = attempt
	data.used = int(data.used) + 1
	return attempt.duplicate(true)

## [param data] 是候选存档，[param id] 为挑战唯一凭证，[param result] 为已锁定的战斗结果，
## [param elapsed_ms] 是有效战斗时长，[param completion] 是 0–1000 的失败完成度，[param now] 为 Unix 秒。
## 突破奖励与评级分离；未通关新层失败按完成度保底。
static func settle(data: Dictionary, id: String, result: String, elapsed_ms: int, completion: int, now: int) -> Dictionary:
	var attempt: Dictionary = data.active # 唯一尚未完成的持久凭证。
	if attempt.is_empty() or attempt.id != id or result not in LadderCheckpoint.RESULTS \
		or elapsed_ms < 0 or completion < 0 or completion > 1000 or now <= 0:
		return {}
	if result == "victory" and (elapsed_ms <= 0 or elapsed_ms > int(attempt.limit_ms)):
		return {}
	if result == "timeout" and elapsed_ms < int(attempt.limit_ms):
		return {}
	var number: int = int(attempt.floor) # 已进入层，不重新解锁。
	var limit: int = int(attempt.limit_ms)
	var points: int = Rewards.payout(data, attempt, result, elapsed_ms, completion)
	var grade: String = _grade(elapsed_ms, limit) if result == "victory" else ""
	if int(data.points) > PlantCardInstance.MAX_JSON_INTEGER - points:
		return {}
	var records: Dictionary = data.records # 候选记录，实际发布前不触碰持久状态。
	if result == "victory" and not _record_win(records, number, elapsed_ms, grade, str(attempt.revision), now):
		return {}
	if result == "victory":
		data.highest = maxi(int(data.highest), number)
	data.points = int(data.points) + points
	var receipt: Dictionary = {"id": id, "floor": number, "elapsed_ms": elapsed_ms, "points": points,
		"result": result, "grade": grade, "ended_at": now, "revision": attempt.revision, "day": int(attempt.day)} # 唯一结算事实。
	data.history.push_front(receipt)
	while data.history.size() > LadderCheckpoint.HISTORY_LIMIT:
		data.history.pop_back()
	data.active = {}
	LadderCheckpoint.advance_day(data, now)
	return receipt.duplicate(true)

## [param records] 为本次候选楼层表，其余参数来自冻结挑战及其结算。
static func _record_win(records: Dictionary, number: int, elapsed_ms: int, grade: String, revision: String, now: int) -> bool:
	var key: String = str(number) # 稳定 JSON 字典键。
	var old: Dictionary = records.get(key, {}) # 可能是第一次通关。
	if old.is_empty():
		records[key] = {"first_at": now, "first_ms": elapsed_ms, "best_ms": elapsed_ms,
			"clears": 1, "grade": grade, "revision": revision}
		return true
	if int(old.clears) >= PlantCardInstance.MAX_JSON_INTEGER:
		return false
	old.clears = int(old.clears) + 1
	if old.revision != revision:
		# 不把不同规则版本的用时拿来竞争；保留累计次数，开启该版本的记录。
		old.first_at = now
		old.first_ms = elapsed_ms
		old.best_ms = elapsed_ms
		old.grade = grade
		old.revision = revision
	elif elapsed_ms < int(old.best_ms):
		old.best_ms = elapsed_ms
		old.grade = grade
	return true

## [param elapsed_ms] 与 [param limit_ms] 为同一凭证中的毫秒时间。
static func _grade(elapsed_ms: int, limit_ms: int) -> String:
	if elapsed_ms * 100 <= limit_ms * 35:
		return "S"
	if elapsed_ms * 100 <= limit_ms * 55:
		return "A"
	if elapsed_ms * 100 <= limit_ms * 80:
		return "B"
	return "C"
