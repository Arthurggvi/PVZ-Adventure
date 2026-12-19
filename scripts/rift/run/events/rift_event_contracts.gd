## 跨房间事件效果；只在真实结算事务中兑现。恢复/牺牲与战败历史各自独立。
extends RefCounted
class_name RiftEventContracts

## [param state] 新局；旧内容无事件字段。
static func initialize(state: RiftRunState) -> void:
	if state.rules.events!=null:
		state.data["event_contracts"]={"restored":0,"spent":0,"income":[],"loan":{},"suspended":[]}

## [param state] 解码候选；校验独立生命账与剩余合同。
static func validate(state: RiftRunState) -> bool:
	if state.rules.events==null:
		return not state.data.has("event_contracts") and int(state.data.lives)+int(state.data.losses)==RiftRunRules.INITIAL_LIVES
	var raw: Variant=state.data.get("event_contracts") # 单份持久账。
	if not raw is Dictionary or raw.size()!=5 or not PlantCardInstance.is_nonnegative_integer(raw.get("restored")) or not PlantCardInstance.is_nonnegative_integer(raw.get("spent")) or not raw.get("income") is Array or not raw.get("loan") is Dictionary or not raw.get("suspended") is Array:
		return false
	if RiftRunRules.INITIAL_LIVES+int(raw.restored)!=int(state.data.lives)+int(state.data.losses)+int(raw.spent):
		return false
	raw.restored=int(raw.restored)
	raw.spent=int(raw.spent)
	for item: Variant in raw.income: # 延迟收益最多两次胜利。
		if not _schedule(item,2):
			return false
	if not raw.loan.is_empty() and not _schedule(raw.loan,6):
		return false
	var seen: Dictionary={} # 同一历史试炼不可叠加豁免。
	for item: Variant in raw.suspended:
		if not item is Dictionary or item.size()!=2 or not PlantCardInstance.is_nonnegative_integer(item.get("index")) or int(item.index)>=state.data.get("trials",[]).size() or not PlantCardInstance.is_positive_integer(item.get("left")) or int(item.left)>2 or seen.has(int(item.index)):
			return false
		item.index=int(item.index)
		item.left=int(item.left)
		seen[item.index]=true
	return true

## [param item] 冻结金额和次数，[param maximum] 最大兑现次数。
static func _schedule(item: Variant,maximum: int) -> bool:
	if not item is Dictionary or item.size()!=2 or not PlantCardInstance.is_positive_integer(item.get("amount")) or int(item.amount)>1000000 or not PlantCardInstance.is_positive_integer(item.get("left")) or int(item.left)>maximum:
		return false
	item.amount=int(item.amount)
	item.left=int(item.left)
	return true

## [param state] 当前Run，[param index] 试炼历史索引。是否已被暂时封存。
static func suspended(state: RiftRunState,index: int) -> bool:
	for item: Dictionary in state.data.get("event_contracts",{}).get("suspended",[]):
		if int(item.index)==index:
			return true
	return false

## [param state] 当前Run，[param boss] 是否Boss；仅过滤本场试炼投影，不修改历史。
static func trials_for(state: RiftRunState,boss: bool) -> Array:
	var history: Array=state.data.get("trials",[])
	if boss:
		return history
	var result: Array=[] # 按原顺序保留其余历史。
	for index: int in history.size():
		if not suspended(state,index):
			result.append(history[index])
	return result

## [param state] 实际成功结算候选，[param victory] 胜负，[param boss] Boss身份。只由Run唯一结算调用。
static func settle(state: RiftRunState,victory: bool,boss: bool) -> void:
	if state.rules.events==null:
		return
	var ledger: Dictionary=state.data.event_contracts
	if victory:
		for index: int in range(ledger.income.size()-1,-1,-1):
			var item: Dictionary=ledger.income[index]
			state.data.sun=int(state.data.sun)+int(item.amount)
			item.left=int(item.left)-1
			if item.left==0:
				ledger.income.remove_at(index)
		if not ledger.loan.is_empty():
			state.data.sun=int(state.data.sun)-int(ledger.loan.amount) # 基础胜利收入至少100，本目录最大单次还款70。
			ledger.loan.left=int(ledger.loan.left)-1
			if ledger.loan.left==0:
				ledger.loan={}
	if not boss:
		for index: int in range(ledger.suspended.size()-1,-1,-1):
			var item: Dictionary=ledger.suspended[index]
			item.left=int(item.left)-1
			if item.left==0:
				ledger.suspended.remove_at(index)

## [param state] 当前已提交局。仅显示已签署的持续合同，不暴露下一次事件。
static func status(state: RiftRunState) -> String:
	var ledger: Dictionary=state.data.get("event_contracts",{})
	if ledger.is_empty():
		return ""
	var parts: PackedStringArray=[] # 只展示真实剩余次数。
	for item: Dictionary in ledger.income:
		parts.append("待收成 +%d × %d次胜利"%[int(item.amount),int(item.left)])
	if not ledger.loan.is_empty():
		parts.append("还款 -%d × %d次胜利"%[int(ledger.loan.amount),int(ledger.loan.left)])
	for item: Dictionary in ledger.suspended:
		var record: Dictionary=state.data.trials[int(item.index)]
		var definition: Dictionary=state.rules.cycle.trial_definition(str(record.id),int(record.floor))
		parts.append("%s：暂停%d场非Boss战"%[definition.label,int(item.left)])
	return "" if parts.is_empty() else "\n"+"；".join(parts)
