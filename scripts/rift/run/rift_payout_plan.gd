## 局外奖励回执查询及旧开发预览；新版本真实发放由独立结算事务完成。
extends RefCounted
class_name RiftPayoutPlan

## [param bands] 明确配置的成绩门槛及奖励范围；未知物品不接纳。
static func valid_bands(bands: Array) -> bool:
	if bands.is_empty():
		return false
	for band: Variant in bands: # 所有测试/未来正式条目走同一校验。
		if not band is Dictionary or not PlantCardInstance.is_nonnegative_integer(band.get("wins")) or not PlantCardInstance.is_nonnegative_integer(band.get("boss_wins")) or not PlantCardInstance.is_nonnegative_integer(band.get("coins")) or not band.get("items") is Array:
			return false
		var seen: Dictionary = {} # 单档奖励不重复物品 ID。
		for item: Variant in band.items: # 只引用原冒险物品目录。
			if not item is Dictionary or not item.get("id") is String or not ItemRegistry.has_item(item.id) or seen.has(item.id) or not PlantCardInstance.is_positive_integer(item.get("min")) or not PlantCardInstance.is_positive_integer(item.get("max")) or int(item.min) > int(item.max) or int(item.max) > 2147483647:
				return false
			seen[item.id] = true
	return int(bands[0].wins) == 0 and int(bands[0].boss_wins) == 0

## [param state] 已结束的 Run；按配置最后满足的档位产生确定奖励计划。
static func quote(state: RiftRunState) -> Dictionary:
	if state.rules.cycle == null or state.data.phase != RiftRunState.FINISHED:
		return {}
	if state.rules.settlement!=null:
		return state.data.payout_receipt.duplicate(true)
	var selected: Dictionary = {} # 只从已验证成绩表选择。
	for band: Dictionary in state.rules.cycle.payout_bands: # 顺序为明确配置的档位优先级。
		if int(state.data.wins) >= int(band.wins) and int(state.data.boss_wins) >= int(band.boss_wins):
			selected = band
	if selected.is_empty():
		return {}
	var rng: RandomNumberGenerator = RiftRandom.stream(int(state.data.seed), "payout:" + str(state.data.run_id)) # 不受房间、战斗随机干扰。
	var items: Dictionary = {} # 复用正式物品 ID。
	for item: Dictionary in selected.items: # 只抽一次数量。
		items[item.id] = rng.randi_range(int(item.min), int(item.max))
	return {"run_id": state.data.run_id, "items": items, "coins": int(selected.coins), "preview_only": true}

## [param plan] 已冻结奖励，[param source] 正式档案纯数据快照，[param coins] 当前金币。
## 返回独立候选，不修改传入档案；未来正式发放必须与回执共用一次 SaveService 提交。
static func candidate(plan: Dictionary, source: Dictionary, coins: int) -> Dictionary:
	if not plan.get("items") is Dictionary or not PlantCardInstance.is_nonnegative_integer(plan.get("coins")) or coins < 0 or coins > PlantCardInstance.MAX_JSON_INTEGER - int(plan.coins):
		return {}
	var adventure: AdventureState = AdventureState.from_dict(source) # 只构造候选，不替换 Global 或已绑定服务。
	if adventure == null:
		return {}
	var inventory := AdventureInventoryService.new(adventure) # 复用正式库存事务边界。
	for id: Variant in plan.items: # 任何非法物品或溢出丢弃整个候选。
		if not id is String or not inventory.add_item(id, plan.items[id]):
			return {}
	return {"adventure": adventure, "coins": coins + int(plan.coins)}

## [param state] 回执只在结束状态存在，重读时规范化数字，不重复抽取奖励。
static func valid_receipt(state: RiftRunState) -> bool:
	if state.rules.settlement!=null:
		return RiftSettlementScore.valid_receipt(state)
	var receipt: Dictionary = state.data.payout_receipt # 空表示尚未生成预览。
	if receipt.is_empty():
		return true
	var expected: Dictionary = quote(state) # 同一 Run 的确定结果。
	if JSON.parse_string(JSON.stringify(receipt)) != JSON.parse_string(JSON.stringify(expected)):
		return false
	state.data.payout_receipt = expected
	return true

## [param state] 候选 Run；[param source] 当前冒险快照；[param coins] 当前金币。
## 开发局只验证候选发放并保存预览收据，绝不发布冒险对象或真实金币。
static func claim_preview(state: RiftRunState, source: Dictionary, coins: int) -> bool:
	if state.rules.settlement!=null or not state.rules.development_only or state.data.phase != RiftRunState.FINISHED or not state.data.payout_receipt.is_empty():
		return false
	var plan: Dictionary = quote(state) # 唯一确定奖励。
	if plan.is_empty() or candidate(plan, source, coins).is_empty():
		return false
	state.data.payout_receipt = plan
	return true
