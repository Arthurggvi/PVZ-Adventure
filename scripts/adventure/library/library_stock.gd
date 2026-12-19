## 图书馆每日货架的独立存档协议；不接触库存、金币或文件。
extends RefCounted

## 权威技能书定义，存档不重复保存价格和技能数据。
const Books = preload("res://scripts/adventure/research/research_promotion_catalog.gd")
## 最近一次生成货架的经济日（UTC+8），空字符串表示尚未开馆。
var day := ""
## [member day] 当天的付费换书机会是否已用完，生成新一天的货架时重置。
var refresh_used := false
## 货架版本；每次换日或付费刷新递增，拦截旧按钮提交。
var revision := 0
## 五个货位，各保存书 ID 与是否售出。
var offers: Array[Dictionary] = []

## 返回不共享容器的存档数据。
func to_dict() -> Dictionary:
	return {"day": day, "refresh_used": refresh_used, "revision": revision, "offers": offers.duplicate(true)}

## 从 [param data] 恢复独立货架；旧档缺少付费换书标记时默认未用，损坏内容返回 null。
static func validate_snapshot(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	var used: Variant = data.get("refresh_used", false) # 旧货架的版本同时包含自动更新，无法从版本推算当天用量。
	if not data.get("day") is String or not data.get("offers") is Array \
			or not used is bool or not PlantCardInstance.is_nonnegative_integer(data.get("revision")):
		return false
	if data.day == "" and not used and data.revision == 0 and data.offers.is_empty():
		return true
	# 未初始化的空货架已在上面处理，正式货架必须具有有效非空公历日。
	if data.day.is_empty() or not preload("res://scripts/time/calendar_date.gd").valid_day(data.day) \
			or data.revision < 1 or data.offers.size() != 5:
		return false
	for offer: Variant in data.offers: # 售出标志只能是布尔值，书目必须仍在统一目录。
		if not offer is Dictionary or not offer.get("id") is String \
				or Books.definition(offer.id).is_empty() or not offer.get("sold") is bool:
			return false
	return true

static func from_dict(data: Variant) -> RefCounted:
	if not validate_snapshot(data):
		return null
	return _restore_validated(data)

## 内部恢复入口：仅由同一协议校验成功后调用，不重复扫描已核准的字段。
static func _restore_validated(data: Dictionary) -> RefCounted:
	var stock := new()
	if data.is_empty() or data.day.is_empty():
		return stock
	var used: bool = data.get("refresh_used", false)
	for offer: Dictionary in data.offers:
		stock.offers.append({"id": Books.canonical_book_id(offer.id), "sold": offer.sold})
	stock.day = data.day
	stock.refresh_used = used
	stock.revision = int(data.revision)
	return stock
