## 正式裂隙仓库、实际主档事务与跨日收益账本的集成验证。
extends RefCounted

const DAY: int = 86400000

## [param suite] 已加载真实档案，测试正式规则。
static func run(suite: Node) -> void:
	var rules: RiftRunRules = load(RiftModeAccess.RULES)
	if not suite.check(rules != null and rules.is_valid() and rules.settlement != null, "formal rift rules load"):
		return
	var repo := RiftRunRepository.new(rules)
	if not suite.check(repo.is_bound(), "formal rift repo bound"):
		return
	var state: RiftRunState = repo.create()
	if not suite.check(state != null, "create real rift run"):
		return
	var id: String = str(state.data.run_id)
	var revision: int = int(state.data.revision)
	var original: Dictionary = suite.wallet.rift_checkpoint.duplicate(true)
	var coins: int = suite.wallet.coin_value
	var stamp: int = GameTimeService.now_unix_seconds()
	suite.check(suite.fault(true), "inject rift terminal anchor failure")
	suite.check(repo.transact(id, revision, RiftRunFlow.retire) == null and suite.wallet.rift_checkpoint == original
		and suite.wallet.coin_value == coins, "rift terminal failure cannot publish rewards")
	suite.check(suite.fault(false), "restore rift anchor path")
	suite.advance(DAY + 1000, 365 * DAY)
	var done: RiftRunState = repo.transact(id, revision, RiftRunFlow.retire)
	if not suite.check(done != null, "rift terminal retry"):
		return
	var receipt: Dictionary = done.data.payout_receipt
	suite.check(int(receipt.ended_at) == stamp, "rift retry freezes original date")
	var ledger: Dictionary = RiftDailyRewardLedger.read(suite.wallet.rift_checkpoint, rules.settlement)
	suite.check(int(ledger.total_runs) == 1 and int(ledger.runs) == 1 and ledger.history.size() == 1, "one durable ledger receipt")
	suite.check(repo.transact(id, revision, RiftRunFlow.retire) == null, "rift stale revision cannot repay")
	var projected: Dictionary = repo.history_page(0)
	suite.check(int(projected.daily_runs) == 0 and int(projected.total_runs) == 1, "read-only next-day projection")
	var fresh: RiftRunState = repo.restart(id, int(done.data.revision))
	if not suite.check(fresh != null, "restart keeps historical ledger"):
		return
	suite.advance(1000, -730 * DAY)
	var second: RiftRunState = repo.transact(str(fresh.data.run_id), int(fresh.data.revision), RiftRunFlow.retire)
	if not suite.check(second != null, "next real day settlement"):
		return
	var next_ledger: Dictionary = RiftDailyRewardLedger.read(suite.wallet.rift_checkpoint, rules.settlement)
	suite.check(int(next_ledger.day) > int(ledger.day) and int(next_ledger.runs) == 1 and int(next_ledger.total_runs) == 2, "only logical day resets rift allowance")
	suite.check(next_ledger.history.size() == 2 and str(next_ledger.history[0].id) != str(next_ledger.history[1].id), "unique rift receipts")
	_verify_coin_cap(suite, second)

## 覆盖硬上限、旧版回执及旧日账本迁移；不修改真实档案。
static func _verify_coin_cap(suite: Node, state: RiftRunState) -> void:
	var profile: RiftSettlementProfile=state.rules.settlement
	var cap: int=RiftSettlementProfile.DAILY_COIN_CAP
	suite.check(cap==100000 and RiftSettlementProfile.capped_coins(50000,0)==50000, "unchanged first payout")
	suite.check(RiftSettlementProfile.capped_coins(50000,99999)==1 and RiftSettlementProfile.capped_coins(50000,cap)==0, "partial payout and hard cap")
	var stamp: int=86400*21000
	var day: int=floori(float(stamp+profile.day_offset_seconds)/86400.0)
	var id: String=str(state.data.run_id)
	var row: Dictionary={"id":id,"content_id":state.rules.content_id,"floor":12,"room":11,"bosses":4,"elapsed_ms":0,"build_x2":0,"score":10000,"effective":10000,"ended_at":stamp,"result":"retired"}
	var legacy: Dictionary={"day":day,"raw":10000,"runs":1,"total_ms":0,"total_runs":1,"history":[row]}
	var ledger: Dictionary=RiftDailyRewardLedger.read({RiftDailyRewardLedger.KEY:legacy},profile)
	suite.check(not ledger.is_empty() and int(ledger.get("daily_coins",-1))==50000 and not legacy.has("daily_coins"), "legacy day earnings restored without mutation")
	ledger.daily_coins=cap
	RiftDailyRewardLedger.advance_day(ledger,profile,stamp-86400)
	suite.check(int(ledger.daily_coins)==cap,"clock rollback cannot reset coin cap")
	RiftDailyRewardLedger.advance_day(ledger,profile,stamp+86400)
	suite.check(int(ledger.daily_coins)==0 and int(ledger.runs)==0,"next logical day renews cap")
	# 独立候选的满分终局，用相同的真实评分、回执与账本实现。
	var sample: RiftRunState=RiftRunState.decode(state.rules,state.to_dict())
	if not suite.check(sample!=null,"decode independent finished run"):
		return
	sample.data.floor=13
	var uncapped: Dictionary=RiftSettlementScore.receipt(sample,0,0,day,stamp,0)
	var clipped: Dictionary=RiftSettlementScore.receipt(sample,0,0,day,stamp,0,99999)
	suite.check(int(uncapped.coins)==50000 and int(clipped.coins)==1 and uncapped.items==clipped.items and uncapped.score==clipped.score and uncapped.effective==clipped.effective,"only coins clipped; score and materials unchanged")
	sample.data.payout_receipt=uncapped
	suite.check(RiftSettlementScore.valid_receipt(sample),"legacy receipt remains valid")
	sample.data.payout_receipt=clipped
	suite.check(RiftSettlementScore.valid_receipt(sample),"capped receipt remains valid")
	sample.data.payout_receipt.coins=2
	suite.check(not RiftSettlementScore.valid_receipt(sample),"tampered capped receipt rejected")
	var checkpoint: Dictionary={RiftDailyRewardLedger.KEY:{"day":day,"raw":0,"runs":0,"total_ms":0,"total_runs":0,"history":[],"daily_coins":99999}}
	suite.check(RiftDailyRewardLedger.prepare(sample,checkpoint,stamp) and int(sample.data.payout_receipt.coins)==1 and int(checkpoint[RiftDailyRewardLedger.KEY].daily_coins)==cap,"settlement freezes payout and consumes same daily allowance")
	suite.check(not RiftDailyRewardLedger.prepare(sample,checkpoint,stamp),"duplicate terminal cannot consume cap")
