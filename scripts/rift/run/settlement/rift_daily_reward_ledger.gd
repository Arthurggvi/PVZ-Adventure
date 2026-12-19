## 每档案日负荷、历史最高分和最近100局摘要。纯数据，不加载历史卡组、关卡或回放。
extends RefCounted
class_name RiftDailyRewardLedger

## 独立主存档子域；跨内容版本的已完成局共享每日负荷。
const KEY: String="settlement_v1"

## [param checkpoint] 主档乱流子域，[param profile] 结算配置；复制并校验已有摘要。
static func read(checkpoint: Dictionary,profile: RiftSettlementProfile) -> Dictionary:
	var raw: Variant=checkpoint.get(KEY,{"day":0,"raw":0,"runs":0,"total_ms":0,"total_runs":0,"history":[],"daily_coins":0})
	if not raw is Dictionary or raw.size()!=6+int(raw.has("best_score"))+int(raw.has("daily_coins")) or not raw.get("history") is Array or raw.history.size()>200:
		return {}
	var result: Dictionary=raw.duplicate(true) # 迁移只修改本次候选，原档在发布成功前保持可读。
	for key: String in ["day","raw","runs","total_ms","total_runs"]: # 主账本字段统一还原成整数。
		if not PlantCardInstance.is_nonnegative_integer(result.get(key)):
			return {}
		result[key]=int(result[key])
	if int(result.runs)>int(result.total_runs) or result.history.size()>int(result.total_runs):
		return {}
	var seen: Dictionary={} # 历史身份去重。
	var retained_ms: int=0 # 裁剪前校验已保留记录不超过累计时长。
	var retained_best: int=0 # 旧档从全部可读取记录恢复最高分，再按当前规则裁剪。
	for row: Variant in result.history: # 使用已结算记录，不受当天效率折扣影响。
		if not row is Dictionary or row.size()!=11 or not row.get("content_id") is String or str(row.content_id).is_empty() or not SaveProfileIdentity.is_valid(row.get("id")) or seen.has(row.id) or not row.get("result") in ["boss_defeat","no_lives","retired"]:
			return {}
		seen[row.id]=true
		for key: String in ["floor","room","bosses","elapsed_ms","build_x2","score","effective","ended_at"]: # 逐项校验冻结的值。
			if not PlantCardInstance.is_nonnegative_integer(row.get(key)):
				return {}
			row[key]=int(row[key])
		if row.floor<1 or row.room<1 or row.room>11 or row.bosses>row.floor/3 or row.score>RiftSettlementProfile.MAX_SCORE or row.effective>row.score or retained_ms>int(result.total_ms)-int(row.elapsed_ms):
			return {}
		retained_ms+=int(row.elapsed_ms)
		retained_best=maxi(retained_best,int(row.score))
	var best: Variant=result.get("best_score",retained_best) # 已持久化的高分可以早于历史列表。
	if not PlantCardInstance.is_nonnegative_integer(best) or int(best)<retained_best or int(best)>RiftSettlementProfile.MAX_SCORE:
		return {}
	result["best_score"]=int(best)
	if result.has("daily_coins"):
		if not PlantCardInstance.is_nonnegative_integer(result.daily_coins) or int(result.daily_coins)>RiftSettlementProfile.DAILY_COIN_CAP:
			return {}
		result.daily_coins=int(result.daily_coins)
	else:
		result["daily_coins"]=_legacy_daily_coins(result,profile)
	while result.history.size()>profile.history_limit:
		result.history.pop_back()
	return result

## 旧账本最近的 runs 条属于当前逻辑日；旧金币可由冻结有效分精确还原。
## 极端情况下历史已裁剪，以未保留原始分的金币上界计入额度，避免升级重复开放收益。
static func _legacy_daily_coins(ledger: Dictionary,profile: RiftSettlementProfile) -> int:
	var retained_score: int=0
	var coins: int=0
	var retained: int=mini(int(ledger.runs),ledger.history.size())
	for index: int in retained:
		var row: Dictionary=ledger.history[index]
		retained_score+=int(row.score)
		coins+=int(row.effective)*profile.coins_per_point
	if retained<int(ledger.runs):
		var missing: int=clampi(int(ledger.raw)-retained_score,0,RiftSettlementProfile.DAILY_COIN_CAP)
		coins+=missing*profile.coins_per_point
	return mini(coins,RiftSettlementProfile.DAILY_COIN_CAP)

## [param ledger] 独立候选账本，[param profile] 政策，[param unix_seconds] 结算UTC秒。
static func advance_day(ledger: Dictionary,profile: RiftSettlementProfile,unix_seconds: int) -> void:
	if unix_seconds <= 0:
		return
	var day: int=floori(float(unix_seconds+profile.day_offset_seconds)/86400.0)
	if day>int(ledger.day): # 时钟回拨不重复刷新已记录日；本地时钟不具备可信服务器保证。
		ledger.day=day
		ledger.raw=0
		ledger.runs=0
		ledger.daily_coins=0

## [param state] 已结束候选，[param checkpoint] 候选主档，[param unix_seconds] 当前UTC秒。冻结成绩、奖励和历史。
static func prepare(state: RiftRunState,checkpoint: Dictionary,unix_seconds: int) -> bool:
	if unix_seconds <= 0:
		return false
	var profile: RiftSettlementProfile=state.rules.settlement
	var ledger: Dictionary=read(checkpoint,profile)
	if ledger.is_empty():
		return false
	advance_day(ledger,profile,unix_seconds)
	for row: Dictionary in ledger.history:
		if row.id==state.data.run_id:
			return false # 同一个Run不能再次发奖。
	var value: int=RiftBuildValuation.calculate(state.build,profile)
	var receipt: Dictionary=RiftSettlementScore.receipt(state,value,int(ledger.raw),int(ledger.day),unix_seconds,int(ledger.best_score),int(ledger.daily_coins)) # 冻结破纪录前的成绩。
	if int(ledger.raw)>PlantCardInstance.MAX_JSON_INTEGER-int(receipt.score) or int(ledger.runs)>=PlantCardInstance.MAX_JSON_INTEGER:
		return false
	if int(ledger.total_ms)>PlantCardInstance.MAX_JSON_INTEGER-int(receipt.elapsed_ms) or int(ledger.total_runs)>=PlantCardInstance.MAX_JSON_INTEGER:
		return false
	ledger.total_ms+=int(receipt.elapsed_ms)
	ledger.total_runs+=1
	ledger.daily_coins+=int(receipt.coins) # 与实际发奖同一候选事务，失败不消耗额度。
	ledger.raw+=int(receipt.score)
	ledger.runs+=1
	ledger.best_score=maxi(int(ledger.best_score),int(receipt.score))
	ledger.history.push_front({"id":state.data.run_id,"content_id":state.rules.content_id,"floor":int(state.data.floor),"room":int(state.data.room),"bosses":int(state.data.boss_wins),"elapsed_ms":int(receipt.elapsed_ms),"build_x2":value,"score":int(receipt.score),"effective":int(receipt.effective),"ended_at":unix_seconds,"result":state.data.result})
	while ledger.history.size()>profile.history_limit:
		ledger.history.pop_back()
	state.data.payout_receipt=receipt
	checkpoint[KEY]=ledger
	return true
