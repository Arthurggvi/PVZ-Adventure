## 天梯日常真实结算、遗漏进度恢复、跨日和领奖防重；仅隔离测试档。
extends Node

const TASK := "daily_ladder_clear"
const START := 1796140790 # UTC+8 午夜前十秒。
const DAY := 86400
var now: int = START
var failures := 0
var checks := 0
var notifications := 0
var save_ok := true
var wallet: GlobalGameState
var state: AdventureState
var inventory: AdventureInventoryService
var repo: LadderRepository
var saved: Dictionary

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("LADDER_QUEST_FAIL ", label)
	else:
		print("LADDER_QUEST_PASS ", label)

func _persist() -> bool:
	if not save_ok:
		return false
	saved = {"ladder": wallet.ladder_checkpoint.duplicate(true), "quests": state.quests.to_dict()}
	return true

func _day() -> String:
	return GameTimeService.date_at(now)

func _record() -> Dictionary:
	return state.quests.records.get(TASK, {})

func _settle(attempt: Dictionary, result: String) -> Dictionary:
	if attempt.is_empty():
		return {}
	return repo.settle(str(attempt.id), result, 1000, 1000 if result == "victory" else 500, now)

func _run() -> void:
	if not OS.get_user_data_dir().contains("ladder-quest-test"):
		get_tree().quit(2)
		return
	wallet = GlobalGameState.new()
	state = wallet.adventure_state
	inventory = AdventureInventoryService.new(state)
	repo = LadderRepository.new(wallet, inventory, func(): return true, _persist,
		func(): return now, func(): return now)
	repo.quest_progress_committed.connect(func(): notifications += 1)
	var attempt := repo.begin(1)
	AdventureQuestService.synchronize(state, _day())
	_check(not attempt.is_empty() and _record().get("status") == "active", "task active on entry")
	_check(not AdventureQuestService.reconcile_ladder_daily(state, wallet.ladder_checkpoint, _day()), "entry alone cannot count")
	_check(not _settle(attempt, "breach").is_empty() and int(_record().get("progress", -1)) == 0, "loss cannot count")
	attempt = repo.begin(1)
	var before := state.quests.to_dict()
	var ladder_before := wallet.ladder_checkpoint.duplicate(true)
	save_ok = false
	_check(_settle(attempt, "victory").is_empty() and state.quests.to_dict() == before
		and wallet.ladder_checkpoint == ladder_before and notifications == 0, "save failure rolls back both domains")
	save_ok = true
	_check(not _settle(attempt, "victory").is_empty() and _record().get("status") == "complete"
		and int(_record().get("progress", -1)) == 1 and notifications == 1, "first win completes")
	_check(saved.quests.records[TASK].status == "complete" and saved.ladder.history[0].result == "victory",
		"receipt and task committed together")
	_check(_settle(attempt, "victory").is_empty() and notifications == 1, "duplicate receipt rejected")
	# Model a previously persisted win with a missing quest event.
	state.quests.records[TASK] = {"status": "active", "period": _day(), "progress": 0}
	var restored := AdventureQuestState.from_dict(state.quests.to_dict())
	state.quests = restored
	_check(AdventureQuestService.reconcile_ladder_daily(state, saved.ladder, _day())
		and _record().get("status") == "complete", "recover missing event from saved receipt")
	_check(not AdventureQuestService.reconcile_ladder_daily(state, saved.ladder, _day()), "reconciliation idempotent")
	var coins := wallet.coin_value
	var fertilizer := inventory.get_item_count("fertilizer_lv3")
	var growth := inventory.get_item_count("growth_agent_lv3")
	_check(AdventureQuestService.claim(state, inventory, wallet, _persist, TASK, _day(), _day()).is_empty()
		and wallet.coin_value == coins + 20000 and inventory.get_item_count("fertilizer_lv3") == fertilizer + 1
		and inventory.get_item_count("growth_agent_lv3") == growth + 1, "claim exact configured reward")
	_check(not AdventureQuestService.reconcile_ladder_daily(state, wallet.ladder_checkpoint, _day())
		and _record().get("status") == "claimed", "claimed status never reopened")
	attempt = repo.begin(1)
	_check(not _settle(attempt, "victory").is_empty() and _record().get("status") == "claimed", "same-day repeat cannot regrant")
	_check(not AdventureQuestService.claim(state, inventory, wallet, _persist, TASK, _day(), _day()).is_empty()
		and wallet.coin_value == coins + 20000, "duplicate claim rejected")
	var old_day := _day()
	now += DAY
	AdventureQuestService.synchronize(state, _day())
	_check(_record().get("status") == "active" and not AdventureQuestService.reconcile_ladder_daily(state, wallet.ladder_checkpoint, _day()),
		"previous victories cannot satisfy new day")
	_check(not AdventureQuestService.reconcile_ladder_daily(state, wallet.ladder_checkpoint, old_day), "older period cannot regress quest day")
	attempt = repo.begin(1)
	_check(not _settle(attempt, "victory").is_empty() and _record().get("status") == "complete"
		and int(repo.view().highest) == 1, "repeat floor completes new day")
	attempt = repo.begin(1)
	now += 20
	AdventureQuestService.synchronize(state, _day())
	_check(_record().get("status") == "active", "midnight resets")
	_check(not _settle(attempt, "victory").is_empty() and _record().get("status") == "complete",
		"midnight crossing counts on victory date")
	state.quests.records[TASK] = {"status": "active", "period": _day(), "progress": 0}
	var invalid := wallet.ladder_checkpoint.duplicate(true)
	invalid.history[0].floor = 999
	_check(not AdventureQuestService.reconcile_ladder_daily(state, invalid, _day()) and _record().get("status") == "active",
		"malformed checkpoint cannot award progress")
	_check(not AdventureQuestService.reconcile_ladder_daily(state, wallet.ladder_checkpoint, ""), "unavailable clock cannot award progress")
	_check(AdventureQuestService.reconcile_ladder_daily(state, wallet.ladder_checkpoint, _day()), "current day recovery after midnight")
	# 同一天日常已完成时，永久首个 Boss 目标也必须随真实回执提交。
	now += DAY
	for floor_number: int in range(2, 4):
		_check(not _settle(repo.begin(floor_number), "victory").is_empty(), "advance floor " + str(floor_number))
	now += DAY
	_check(not _settle(repo.begin(4), "victory").is_empty() and _record().get("status") == "complete", "daily complete before first boss")
	_check(not _settle(repo.begin(5), "victory").is_empty() and saved.quests.records.get("ladder_first_boss", {}).get("status") == "complete",
		"permanent boss milestone commits even with daily complete")
	repo = null
	wallet.free()
	print("LADDER_QUEST_RESULT checks=", checks, " failed=", failures)
	get_tree().quit(0 if failures == 0 else 1)
