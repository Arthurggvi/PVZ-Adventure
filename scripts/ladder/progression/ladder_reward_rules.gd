## 天梯奖励规则：只依赖冻结挑战日、真实进度及回执；评级不参与产出。
extends RefCounted

const VERSION := 1
const NORMAL_FIRST := 100
const BOSS_FIRST := 150
const NEAR_REPLAY := 25
const FAR_REPLAY := 10
const SAME_DAY_REPLAY := 5
const FAILURE_CAP := 15
const NEAR_COUNT := 5

## 兼容旧回执：此前只记录结束时间，新回执明确记录扣次日。
static func day_at(seconds: int) -> int:
	return floori(float(seconds + LadderCheckpoint.DAY_OFFSET_SECONDS) / 86400.0)

## 每日复通只认已经成功结算的本层胜利，首次通关也占同日首胜。
static func won_that_day(data: Dictionary, number: int, day: int) -> bool:
	for receipt: Dictionary in data.get("history", []):
		if receipt.result == "victory" and int(receipt.floor) == number and int(receipt.get("day", day_at(int(receipt.ended_at)))) == day:
			return true
	return false

static func quote(data: Dictionary, floor: LadderFloorDefinition) -> int:
	if data.is_empty() or floor == null:
		return 0
	var highest: int = int(data.highest)
	if floor.number > highest:
		return BOSS_FIRST if floor.is_boss() else NORMAL_FIRST
	if won_that_day(data, floor.number, int(data.day)):
		return SAME_DAY_REPLAY
	return NEAR_REPLAY if floor.number > highest - NEAR_COUNT else FAR_REPLAY

## 旧版本在途凭证按冻结旧规则结算，不影响已保存的历史成绩。
static func payout(data: Dictionary, attempt: Dictionary, result: String, elapsed_ms: int, completion: int) -> int:
	var first: bool = int(attempt.floor) > int(data.highest)
	var base: int = int(attempt.base_points)
	if int(attempt.get("reward_policy", 0)) != VERSION:
		if result == "victory":
			var limit: int = int(attempt.limit_ms)
			return base + base * (limit - elapsed_ms) / (limit * 5) + (base / 5 if first else 0)
		return base * completion / 5000 if result in ["timeout", "breach"] else 0
	if result == "victory":
		return base
	return FAILURE_CAP * completion / 1000 if first and result in ["timeout", "breach"] else 0
