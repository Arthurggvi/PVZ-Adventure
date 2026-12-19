## 真实局外奖励与同一主档检查点原子发布。沿用已绑定库存服务，不替换冒险状态对象。
extends RefCounted
class_name RiftSettlementStore

## [param checkpoint] 完整候选乱流子域，[param receipt] 本次新增结算回执（普通事务为空），
## [param wallet] 当前真实玩家状态，[param inventory] 已绑定库存，[param save] 同步主档提交。
static func publish(checkpoint: Dictionary,receipt: Dictionary,wallet: GlobalGameState,inventory: AdventureInventoryService,save: Callable) -> bool:
	if not save.is_valid() or not inventory.owns_state(wallet.adventure_state):
		return false
	var before: Dictionary=wallet.rift_checkpoint # 旧检查点，失败恢复。
	var previous_coins: int=wallet.coin_value
	var old_items: Dictionary={} # 仅保存本次涉及的至多三个道具数量。
	var items: Dictionary=receipt.get("items",{})
	var coins: int=int(receipt.get("coins",0))
	if coins<0 or previous_coins<0 or previous_coins>PlantCardInstance.MAX_JSON_INTEGER-coins:
		return false
	for id: String in items:
		var count: int=inventory.get_item_count(id)
		if not ItemRegistry.has_item(id) or not PlantCardInstance.is_positive_integer(items[id]) or count<0 or count>PlantCardInstance.MAX_JSON_INTEGER-int(items[id]):
			return false
		old_items[id]=count
	for id: String in items:
		if not inventory.add_item(id,items[id]):
			_restore(wallet,old_items)
			return false
	wallet.rift_checkpoint=checkpoint
	if coins>0:
		wallet.coin_value=previous_coins+coins
	if save.call()==true:
		return true
	wallet.rift_checkpoint=before
	_restore(wallet,old_items)
	if coins>0:
		wallet.coin_value=previous_coins
	return false

## [param wallet] 同一冒险对象，[param counts] 原数量；不更换库存/装备服务绑定。
static func _restore(wallet: GlobalGameState,counts: Dictionary) -> void:
	for id: String in counts:
		if int(counts[id])==0:
			wallet.adventure_state.items.erase(id)
		else:
			wallet.adventure_state.items[id]=int(counts[id])
