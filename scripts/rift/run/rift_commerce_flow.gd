## 房间级经济生命周期。沿原Run候选事务进入/操作/退出，不维护第二份货币或房间进度。
extends RefCounted
class_name RiftCommerceFlow

## [param state] 当前局；是否使用新版经济房间。
static func active(state: RiftRunState) -> bool:
	return state.rules.commerce!=null and state.data.phase==RiftRunState.ROOM and state.rules.kind_of(str(state.data.selected)) in ["shop","blacksmith"]

## [param state] 已选择房间候选；初始化一次经济账本。
static func enter(state: RiftRunState) -> bool:
	if not active(state):
		return true
	var kind: String=state.rules.kind_of(str(state.data.selected))
	if kind=="shop":
		var context: int=RiftBookRollPool.context(state.build)
		var shelf: Dictionary=RiftShopStock.freeze_generation(state,0,context)
		if shelf.is_empty():
			return false
		state.data["commerce"]={"kind":kind,"refresh":0,"sold":{},"order":{},"book_context":{"0":context},"stock":{"0":shelf}}
	else:
		state.data["commerce"]={"kind":kind,"used":0,"stars":0,"rerolls":0,"pending":{}}
	return true

## [param state] 当前候选，[param action] 房间操作，[param args] 用户身份选择。
static func apply(state: RiftRunState,action: String,args: Dictionary) -> bool:
	if not active(state):
		return false
	return RiftShopTransactions.apply(state,action,args) if state.data.commerce.kind=="shop" else RiftForgeTransactions.apply(state,action,args)

## [param state] 当前局；付费候选未处理时不得离开或修改其他内容。
static func pending(state: RiftRunState) -> bool:
	return active(state) and not state.data.get("commerce",{}).get("pending",{}).is_empty()

## [param state] 离开房间后清空临时交易账本，不影响已取得卡与书。
static func clear(state: RiftRunState) -> void:
	state.data.erase("commerce")

## [param state] 完整解码候选；校验账本与当前房间边界。
static func validate(state: RiftRunState,schema: int=RiftRunStorage.ENVELOPE_VERSION) -> bool:
	if not active(state):
		return not state.data.has("commerce")
	var raw: Variant=state.data.get("commerce")
	if not raw is Dictionary or raw.get("kind")!=state.rules.kind_of(str(state.data.selected)) or not state.data.used_actions.is_empty():
		return false
	return _shop_valid(state,raw,schema) if raw.kind=="shop" else _forge_valid(state,raw,schema)

## [param state] 当前局，[param raw] 商店账本；售出位置保留其购买代次。
static func _shop_valid(state: RiftRunState,raw: Dictionary,schema: int) -> bool:
	var policy: RiftCommerceProfile=state.rules.commerce
	var floor_index: int=int(state.data.floor)
	var slots: Array[String]=policy.slots(floor_index)
	if raw.size() not in ([4,5,6] if schema<RiftRunStorage.ENVELOPE_VERSION else [6]) or not PlantCardInstance.is_nonnegative_integer(raw.get("refresh")) or int(raw.refresh)>policy.refresh_limit(floor_index) or not raw.get("sold") is Dictionary or not raw.get("order") is Dictionary:
		return false
	# 每代货架冻结适用能力；购买或出售卡牌不应无故换掉尚未售出的书。
	var archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
	var version: int=archive.version_for_schema(schema)
	if not raw.has("book_context"):
		if schema>=RiftRunStorage.ENVELOPE_VERSION:
			return false
		raw["book_context"]={}
		for generation: int in range(int(raw.refresh)+1):
			raw.book_context[str(generation)]=RiftBookRollPool.context(state.build,version)
	if not raw.book_context is Dictionary or raw.book_context.size()!=int(raw.refresh)+1:
		return false
	for generation: int in range(int(raw.refresh)+1):
		var key: String=str(generation)
		if not RiftBookRollPool.valid_context(raw.book_context.get(key)):
			return false
		raw.book_context[key]=int(raw.book_context[key])
	for key: Variant in raw.sold:
		if not key is String or not key.is_valid_int() or str(int(key))!=key or int(key)<0 or int(key)>=slots.size() or not PlantCardInstance.is_nonnegative_integer(raw.sold[key]) or int(raw.sold[key])>int(raw.refresh):
			return false
		raw.sold[key]=int(raw.sold[key])
	var order: Dictionary=raw.order
	if not order.is_empty():
		if floor_index<policy.late_floor or order.size() not in [3,4] or not PlantCardInstance.is_nonnegative_integer(order.get("slot")) or int(order.slot)>=slots.size() or not slots[int(order.slot)].begins_with("base") or not PlantCardInstance.is_nonnegative_integer(order.get("generation")) or int(order.generation)>int(raw.refresh) or not order.get("definition") is String:
			return false
		if order.has("version") and not archive.valid_version(order.version):
			return false
		order.slot=int(order.slot)
		order.generation=int(order.generation)
		if raw.sold.has(str(order.slot)) and int(raw.sold[str(order.slot)])<order.generation:
			return false
	var reconstruct: bool=not raw.has("stock")
	if reconstruct:
		if schema>=RiftRunStorage.ENVELOPE_VERSION:
			return false
		raw["stock"]={}
		if not order.is_empty():
			order["version"]=version
		for generation: int in range(int(raw.refresh)+1):
			var key: String=str(generation)
			var shelf: Dictionary=RiftShopStock.freeze_generation(state,generation,int(raw.book_context[key]),version,order)
			if shelf.is_empty():
				return false
			raw.stock[key]=shelf
	if not raw.stock is Dictionary or raw.stock.size()!=int(raw.refresh)+1:
		return false
	for generation: int in range(int(raw.refresh)+1):
		var key: String=str(generation)
		var checked: Dictionary=RiftShopStock.validate_generation(state,raw.stock.get(key),generation,int(raw.book_context[key]),order)
		if checked.is_empty():
			return false
		raw.stock[key]=checked
	raw.refresh=int(raw.refresh)
	return true

## [param state] 当前局，[param raw] 加工账本；已付候选必须可从确定用途精确重建。
static func _forge_valid(state: RiftRunState,raw: Dictionary,schema: int) -> bool:
	var limits: Vector2i=state.rules.commerce.forge_limits(int(state.data.floor))
	if raw.size()!=5 or not raw.get("pending") is Dictionary:
		return false
	for key: String in ["used","stars","rerolls"]:
		if not PlantCardInstance.is_nonnegative_integer(raw.get(key)):
			return false
		raw[key]=int(raw[key])
	if int(raw.used)>limits.x or int(raw.stars)>limits.y or int(raw.rerolls)>state.rules.commerce.reroll_count or int(raw.stars)+int(raw.rerolls)>int(raw.used):
		return false
	var pending: Dictionary=raw.pending
	if pending.is_empty():
		return true
	if int(raw.rerolls)==0 or pending.size() not in ([4,5] if schema<RiftRunStorage.ENVELOPE_VERSION else [5]) or not pending.get("target") is String or not PlantCardInstance.is_nonnegative_integer(pending.get("index")) or not state.valid_book(pending.get("before")) or not state.valid_book(pending.get("after")):
		return false
	var index: int=int(pending.index)
	# JSON数字可能为float；在同一权威书目校验通过后恢复稳定身份再比较。
	for key: String in ["before","after"]:
		var book: Dictionary=pending[key]
		if book.size()!=2:
			return false
		pending[key]={"id":str(book.id),"quality":int(book.quality)}
	if not preload("res://scripts/rift/run/rift_forge_draw.gd").validate(state,pending,int(raw.rerolls)-1,schema):
		return false
	pending.index=index
	return true
