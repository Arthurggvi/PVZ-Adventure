## 唯一结算公式；独立计算成绩，日效率只作用于发奖。
extends RefCounted
class_name RiftSettlementScore

## [param state] 终局，[param value_x2] 最优构筑估值两倍整数。返回公开评分明细。
static func breakdown(state: RiftRunState,value_x2: int) -> Dictionary:
	var profile: RiftSettlementProfile=state.rules.settlement
	var floor_index: int=int(state.data.floor)
	var rooms: int=mini(10,int(state.data.room)-1) # 终局所在未完成房间不额外计分。
	var bosses: int=int(state.data.boss_wins)
	var progress: int=profile.progress(floor_index,rooms,bosses)
	var depth: float=floor_index-1+rooms/10.0
	var build_q: float=clampf(float(value_x2)/2.0/(profile.reference_multiplier*profile.build_reference(depth)),0.0,1.0)
	var threat_q: float=clampf(float(state.data.statistics.threat_x4)/4.0/maxf(1.0,profile.reference_multiplier*profile.threat_reference(depth)),0.0,1.0)
	var wins: int=int(state.data.wins)-bosses
	var losses: int=int(state.data.losses)
	var performance: float=float(wins)/(wins+4.0*losses) if wins+losses>0 else 0.0
	var amplitude: float=minf(progress*profile.correction_fraction,(RiftSettlementProfile.MAX_SCORE-progress)*profile.remaining_fraction)
	var quality: Array[float]=[build_q,threat_q,performance]
	var adjustments: Array[float]=[] # 各项加权的中心化修正，相加再统一取整。
	var score: float=progress
	for index: int in quality.size():
		var delta: float=amplitude*profile.quality_weights[index]*(2.0*quality[index]-1.0)
		adjustments.append(delta)
		score+=delta
	return {"progress":progress,"build_x2":value_x2,"quality":quality,"adjustments":adjustments,"score":clampi(roundi(score),0,RiftSettlementProfile.MAX_SCORE)}

## [param state] 已结束Run，[param value_x2] 构筑估值，[param prior] 当日此前原始分，[param day] 日账本日期，[param ended] 终局UTC秒。
## [param previous_best] 本局前的档案最高分。负值表示旧回执从未冻结这项信息。
static func receipt(state: RiftRunState,value_x2: int,prior: int,day: int,ended: int,previous_best: int=-1,prior_coins: int=-1) -> Dictionary:
	var result: Dictionary=breakdown(state,value_x2)
	var profile: RiftSettlementProfile=state.rules.settlement
	var effective: int=profile.reward_score(int(result.score),prior)
	var payout: Dictionary=profile.rewards(effective)
	result.merge({"run_id":state.data.run_id,"prior_score":prior,"day":day,"ended_at":ended,"efficiency":profile.efficiency(prior),"effective":effective,"coins":payout.coins,"items":payout.items,"elapsed_ms":int(state.data.statistics.elapsed_ms)})
	# 旧回执没有金币额度字段，保持原算法校验；新回执冻结结算前额度。
	if prior_coins>=0:
		result["prior_coins"]=prior_coins
		result.coins=RiftSettlementProfile.capped_coins(int(payout.coins),prior_coins)
	if previous_best>=0:
		result["previous_best"]=previous_best
	return result

## [param state] 已保存终局。校验持久回执的确定数值，不重新求背包最优解或查询今天时间。
static func valid_receipt(state: RiftRunState) -> bool:
	var raw: Dictionary=state.data.payout_receipt
	if raw.is_empty():
		return true # 仅允许仓库提交前的终局候选；发布时必须生成回执。
	for key: String in ["build_x2","prior_score","day","ended_at"]:
		if not PlantCardInstance.is_nonnegative_integer(raw.get(key)):
			return false
	var previous_best: int=-1 # 历史终局保持原键名和精确校验契约。
	if raw.has("previous_best"):
		if not PlantCardInstance.is_nonnegative_integer(raw.previous_best) or int(raw.previous_best)>RiftSettlementProfile.MAX_SCORE:
			return false
		previous_best=int(raw.previous_best)
	var prior_coins: int=-1 # 缺省仅供旧版冻结回执兼容。
	if raw.has("prior_coins"):
		if not PlantCardInstance.is_nonnegative_integer(raw.prior_coins) or int(raw.prior_coins)>RiftSettlementProfile.DAILY_COIN_CAP:
			return false
		prior_coins=int(raw.prior_coins)
	var expected: Dictionary=receipt(state,int(raw.build_x2),int(raw.prior_score),int(raw.day),int(raw.ended_at),previous_best,prior_coins) # 以同一公式还原原回执。
	if JSON.parse_string(JSON.stringify(raw))!=JSON.parse_string(JSON.stringify(expected)):
		return false
	state.data.payout_receipt=expected
	return true
