## 回收与定向订购的只读投影。册号只在冻结的书目快照内有效。
extends RefCounted

## [param state] 权威库存，[param uid] 待售卡，[param card] 对应记录。列出真正解绑与消失的词条。
static func loss(state: RiftRunState,uid: String,card: Dictionary) -> String:
	var terms: PackedStringArray=[] # 只显示该件物品确实会发生的后果。
	if card.kind=="base":
		var returned: PackedStringArray=[] # 保留每个装配实例的显示名，数量与实际一致。
		for ammo: String in state.build.sockets(uid): # 空弹槽不参与回收。
			if not ammo.is_empty(): returned.append(RiftCardText.display_name_for(state.build,state.build.inventory.card(ammo)))
		if not returned.is_empty(): terms.append("弹药返还背包　"+"、".join(returned))
	else:
		for base: String in state.build.base_ids(): # 只有被装配弹药才需提示从何处卸下。
			if state.build.sockets(base).has(uid):
				terms.append("从「%s」卸下"%RiftCardText.display_name_for(state.build,state.build.inventory.card(base)))
				break
	for affix: Dictionary in card.affixes: # 每个词条的名字与品质均可查看。
		terms.append("失去词条　"+RiftCardText.display_book_name(state,affix))
	return "\n".join(terms)

## [param state] 当前商店，[param slot] 真实货位，[param uid] 已拥有基座；返回确定的上架样品与售价。
static func order_sample(state: RiftRunState,slot: int,uid: String) -> Dictionary:
	var slots: Array[String]=state.rules.commerce.slots(int(state.data.floor)) # 真实货架类别。
	var card: Dictionary=state.build.inventory.card(uid) # 仅使用品种，属性由货位重投。
	return RiftShopStock.draw(state,slots[slot],slot,int(state.data.commerce.refresh),str(card.definition))
