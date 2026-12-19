## 天梯积分、旧档迁移与战果界面脚本回归。
extends Node
const Rewards = preload("res://scripts/ladder/progression/ladder_reward_rules.gd")
const START: int = 1796140790 # UTC+8 midnight minus ten seconds.
const DAY: int = 86400
var checks: int = 0
var failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("REWARD_FAIL ", label)

func at_height(highest: int) -> Dictionary:
	var data := LadderCheckpoint.empty()
	data.highest = highest
	for n: int in range(1,highest+1):
		data.records[str(n)] = {"first_at":START-DAY,"first_ms":100000,"best_ms":100000,"clears":1,"grade":"B","revision":"ladder_v6"}
	return data

func play(data: Dictionary, number: int, result: String, elapsed: int, completion: int, start: int, end: int) -> Dictionary:
	var attempt := LadderAttemptRules.begin(data,LadderFloorCatalog.floor_at(number),start)
	if attempt.is_empty():
		return {}
	return LadderAttemptRules.settle(data,str(attempt.id),result,elapsed,completion,end)

func _run() -> void:
	if not OS.get_user_data_dir().contains("ladder-rewards-test"):
		printerr("UNSAFE_USER_DIR");get_tree().quit(2);return
	# One-time issuance is exact across the full tower. First-win points never depend on clear time.
	var full := LadderCheckpoint.empty()
	var first_total: int = 0
	for floor: int in range(1,451):
		var day: int = START + DAY * ((floor-1)/3)
		var receipt := play(full,floor,"victory",30000 if floor%2==0 else 150000,1000,day,day)
		if receipt.is_empty():
			check(false,"full progression floor %d"%floor);break
		first_total += int(receipt.points)
	check(first_total==49500 and int(full.highest)==450,"450-floor fixed first issuance")
	check(not LadderCheckpoint.decode(full).is_empty(),"full checkpoint validates")
	var replay := at_height(450)
	for floor: int in [446,447,450]:
		check(int(play(replay,floor,"victory",1000,1000,START,START).get("points",-1))==25,"near repeat %d"%floor)
	check(int(replay.points)==75 and LadderAttemptRules.begin(replay,LadderFloorCatalog.floor_at(449),START).is_empty(),"75/day hard repeat ceiling")
	replay = at_height(450)
	for expected: int in [25,5,5]:
		check(int(play(replay,449,"victory",1000,1000,START,START).get("points",-1))==expected,"same near floor")
	replay = at_height(450)
	for expected: int in [10,5,5]:
		check(int(play(replay,1,"victory",1000,1000,START,START).get("points",-1))==expected,"same low floor")
	var fail := at_height(15)
	check(int(play(fail,16,"breach",50000,500,START,START).get("points",-1))==7,"frontier progress compensation")
	check(int(play(fail,15,"breach",50000,1000,START,START).get("points",-1))==0,"repeat failure no points")
	check(int(play(fail,16,"abandoned",50000,1000,START,START).get("points",-1))==0,"abandon no points")
	# Cross-day result belongs to the day on which the attempt was debited.
	var cross := at_height(20)
	var first := play(cross,20,"victory",1000,1000,START,START+20)
	check(int(first.get("points",-1))==25 and int(first.day)==Rewards.day_at(START),"cross-day frozen reward day")
	check(int(play(cross,20,"victory",170000,1000,START+21,START+21).get("points",-1))==25,"new day first repeat")
	check(int(play(cross,20,"victory",1000,1000,START+22,START+22).get("points",-1))==5,"new day duplicate")
	var legacy := at_height(15) # 第一版楼层与永久战绩样本。
	legacy.schema = 1
	var migrated := LadderCheckpoint.decode(legacy) # 转换为当前结构的第一版数据。
	check(not migrated.is_empty() and int(migrated.schema) == LadderCheckpoint.SCHEMA
		and migrated.highest == legacy.highest and migrated.records == legacy.records, "v1 migration keeps progress")
	var legacy_v2 := cross.duplicate(true) # 第二版样本包含冻结挑战日及旧领取记录。
	legacy_v2.schema = 2
	legacy_v2["milestone_claims"] = {"15": "promotion_peashooter_tempering"}
	var migrated_v2 := LadderCheckpoint.decode(legacy_v2) # 迁移后只保留当前存档字段。
	check(not migrated_v2.is_empty() and not migrated_v2.has("milestone_claims")
		and migrated_v2.records == legacy_v2.records and migrated_v2.points == legacy_v2.points
		and migrated_v2.history == legacy_v2.history, "v2 migration discards claims and keeps settlement")
	# 全塔毕业的30个完整挑战日；不同近期楼层取最大重复收益。
	var month := at_height(450)
	for day: int in range(30):
		var t: int = START + day*DAY
		for floor: int in [446,447,448]:
			play(month,floor,"victory",1000,1000,t,t)
	check(int(month.points)==2250,"30-day repeat ceiling")
	# 本次首通也计入同日该楼层首次胜利，避免立即循环刷关。
	var just_won := LadderCheckpoint.empty()
	check(int(play(just_won,1,"victory",10000,1000,START,START).points)==100,"first floor 100")
	check(int(play(just_won,1,"victory",10000,1000,START,START).points)==5,"same day after breakthrough")
	# 旧在途凭证没有奖励版本，仍按此前冻结值结算。
	var prior := at_height(0)
	var old_attempt := LadderAttemptRules.begin(prior,LadderFloorCatalog.floor_at(1),START)
	prior.active.erase("reward_policy")
	prior.active.base_points=60
	check(int(LadderAttemptRules.settle(prior,str(old_attempt.id),"victory",180000,1000,START).points)==72,"legacy attempt frozen payout")
	var page_script: Script = load("res://scripts/ladder/ui/ladder_page.gd")
	var result_script: Script = load("res://scripts/ladder/ui/ladder_result_dialog.gd")
	check(page_script!=null and page_script.can_instantiate() and result_script!=null and result_script.can_instantiate(),"page and result compile")
	print("REWARD_RESULT ",JSON.stringify({"checks":checks,"failed":failures,"first_total":first_total,"max_replay_30_days":2250}))
	get_tree().quit(0 if failures==0 else 1)
