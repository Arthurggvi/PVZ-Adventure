## 天梯商店的兑换目录。表现层只提交商品 ID 与组数。
extends RefCounted
class_name LadderShopCatalog

## 商店页签；补给包括花盆和金币。
enum Section { CRYSTALS, SUPPLIES }

## 育苗花盆实际进入背包的道具 ID。
const POT := &"seedling_pot"
## 金币包的商品 ID，直接发到原金币钱包。
const COINS := &"coin_bundle"
## 角色专属晶石：五项技能满级共1268枚，对应6340积分。
const CRYSTAL_PRICE := 5
## 补给：每个保育花盆25积分。
const POT_PRICE := 25
## 每组金币的天梯积分价格。
const COIN_PRICE := 50
## 每组金币的实际面额。
const COIN_AMOUNT := 5000
## 与原晶石接口共用的单次兑换组数上限。
const MAX_BATCH := 999

## 返回 [param id] 的正式条目；角色商品使用角色 ID，未知条目返回空字典。
static func product(id: StringName) -> Dictionary:
	if id == COINS:
		return {"id": id, "title": "金币", "short_title": "金币", "quantity": COIN_AMOUNT, "price": COIN_PRICE, "item": ""}
	if id == POT:
		return _item(id, String(POT), POT_PRICE)
	var crystal: String = CharacterSkillRoster.crystal_id(id) # 固定成长或胜场成长的角色没有晶石。
	if crystal.is_empty():
		return {}
	return _item(id, crystal, CRYSTAL_PRICE)

## 按 [param section] 返回已注册的真实商品，晶石沿用角色目录顺序。
static func products(section: Section) -> Array[Dictionary]:
	var offers: Array[Dictionary] = [] # 界面只能读到独立的商品快照。
	var ids: Array = [POT, COINS] if section == Section.SUPPLIES else CharacterSkillRoster.CHARACTERS.keys() # 目录顺序也是默认货架顺序。
	for id: StringName in ids: # 每项重新通过注册目录校验。
		var offer := product(id) # 忽略没有培养晶石的角色。
		if not offer.is_empty():
			offers.append(offer)
	return offers

## [param id]、[param item] 和 [param price] 均由内部目录给出。
static func _item(id: StringName, item: String, price: int) -> Dictionary:
	if not ItemRegistry.has_item(item):
		return {}
	var definition: Dictionary = ItemRegistry.get_item_definition(item) # 主标题沿用正式背包物品名称。
	return {"id": id, "title": definition.name, "short_title": str(definition.name).trim_suffix("晶石"), "quantity": 1, "price": price, "item": item}
