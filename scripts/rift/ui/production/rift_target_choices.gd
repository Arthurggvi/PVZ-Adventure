## 各房间共用目标卡数据投影；只枚举真实库存，不携带秘密结果。
extends RefCounted
class_name RiftTargetChoices

## 目标卡与附魔书的悬停接入同一个正式详情。
const ReadoutData = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")

## [param state] 当前Run，[param kind] 目标类别，[param omit] 可选排除UID，[param with_readout] 是否同时展开卡详情。
static func cards(state: RiftRunState,kind: String="card",omit: String="",with_readout: bool=true) -> Array[Dictionary]:
	var result: Array[Dictionary]=[] # 目标身份与只读卡片信息。
	var owners: Dictionary=RiftAssemblyModel.owner_map(state.build) if with_readout else {} # 分页界面在确定可见范围后才取详情。
	for category: String in ["base","projectile"]:
		if kind in ["base","star","fresh_base","strategy"] and category!="base" or kind=="bare_projectile" and category!="projectile" or kind=="projectile" and category!="projectile":
			continue
		for uid: String in state.build.inventory.ids(category):
			if uid==omit:
				continue
			var card: Dictionary=state.build.inventory.card(uid)
			if kind=="star" and int(card.stars)>=PlantCardInstance.MAX_STARS or kind=="fresh_base" and (int(card.stars)>0 or not card.affixes.is_empty()) or kind=="bare_projectile" and not card.affixes.is_empty():
				continue
			if kind=="strategy" and int(card.get("slot_count",0))<=0 or kind=="affix" and card.affixes.is_empty():
				continue
			var option: Dictionary=item(uid,RiftCardText.display_name_for(state.build,card),"",RiftCardText.accent(card),RiftUiArt.card_key(state.build,card)) # 核心数值按卡种绘制。
			if with_readout:
				option["readout"]=RiftAssemblyModel.card(state.build,uid,owners)
			result.append(option)
	return result

## [param state] 当前Run，[param optional] 是否可不消耗材料，[param donor] 可选同身份品质限制，[param omit] 目标书索引。
static func books(state: RiftRunState,optional: bool=false,donor: Dictionary={},omit: int=-1) -> Array[Dictionary]:
	var result: Array[Dictionary]=[] # 每本独立索引。
	if optional:
		result.append(item(-1,Global.localization.revision_text("ui.rift.rift_target_choices.books", "不使用材料书"),Global.localization.revision_text("ui.rift.rift_target_choices.books", "按普通价格加工"),RiftUiStyle.GOLD))
	for index: int in state.data.books.size():
		var book: Dictionary=state.data.books[index]
		if index==omit or not donor.is_empty() and book!=donor:
			continue
		var option: Dictionary=item(index,RiftCardText.display_book_name(state,book),"",RiftCardText.book_accent(state,book),"book") # 真正的书目及品质。
		option["readout"]=ReadoutData.book(state.rules.build_catalog.affix_catalog,book)
		result.append(option)
	return result

## [param state] 当前Run，[param uid] 目标卡，[param append_allowed] 允许新增词条。
static func affixes(state: RiftRunState,uid: String,append_allowed: bool=false) -> Array[Dictionary]:
	var card: Dictionary=state.build.inventory.card(uid)
	var result: Array[Dictionary]=[] # 当前实际词条槽位。
	if append_allowed and card.affixes.size()<int(card.affix_limit):
		result.append(item(-1,Global.localization.revision_text("ui.rift.rift_target_choices.affixes", "新增词条"),Global.localization.revision_text("ui.rift.rift_target_choices.affixes", "保留原有词条"),RiftUiStyle.GOLD))
	for index: int in card.affixes.size():
		var book: Dictionary=card.affixes[index]
		var option: Dictionary=item(index,RiftCardText.display_book_name(state,book),"",RiftCardText.book_accent(state,book),"book") # 真正已装入的词条。
		option["readout"]=ReadoutData.book(state.rules.build_catalog.affix_catalog,book)
		result.append(option)
	return result

## [param identity] 实际UID或索引，[param title] 标题，[param detail] 简介，[param color] 品阶。
static func item(identity: Variant,title: String,detail: String,color: Color=RiftUiStyle.GOLD,portrait: String="") -> Dictionary:
	return {"value":identity,"title":title,"detail":detail,"accent":color,"portrait":portrait}

## [param key] 目标字段，[param heading] 标题，[param options] 依前置选择求目标列表。
static func step(key: String,heading: String,options: Callable) -> Dictionary:
	return {"key":key,"heading":heading,"options":options}
