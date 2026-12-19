## 家居百货的轮换家具、固定限购家具与常驻饰面。货品身份来自家园软装目录。
extends RefCounted
class_name HomeMarket

## 时装和家具沿用同一自然日抽取实现，使用各自的种子序列。
const Draw := preload("res://scripts/adventure/shop/daily_offer_draw.gd")
## 日期必须为可排序的规范公历日期。
const Calendar := preload("res://scripts/time/calendar_date.gd")
## 每日轮换六款，一款一件。
const OFFER_COUNT := 6
## 固定货架顺序，每个经济日每种可购买一件。
const SPECIAL_IDS: Array[String] = ["fertilizer_mixer", "growth_catalyst", "lab_bench", "ceramic_flower_pot"]
## 四种特殊家具的单件金币售价，不参与体积估价和每日浮动。
const SPECIAL_PRICE := 50_000
## 最低售价，单位金币。
const MIN_PRICE := 10_000
## 最高售价，单位金币。
const MAX_PRICE := 100_000
## 报价以整千金币为一档。
const PRICE_STEP := 1_000
## 货品报价在其体量档位上波动的最高档数。
const DAILY_SPREAD := 15
## 达到大件档的模型估值体量，单位立方米。
const LARGE_VOLUME := 2.0

## 根据 [param day] 和成交记录 [param sales] 装配货架。[param special] 选择固定货架，共享同日售罄清单。
static func offers(day: String, sales: Dictionary, special := false) -> Array[Dictionary]:
	var rows: Array[Dictionary] = [] # 每次都从权威规则生成独立视图。
	if day.is_empty() or not Calendar.valid_day(day):
		return rows
	var stock := stock_for_day(day, sales) # 同日成交后冻结六格，目录更新也不会改变旧报价。
	if special:
		for id: String in SPECIAL_IDS: # 旧版已售出的花盆同样占用该日限额。
			rows.append({"id": id, "day": day, "price": SPECIAL_PRICE, "sold": id in stock.sold})
		return rows
	for quote: Dictionary in stock.quotes: # 依照数组顺序恢复座位，不依赖存档字典排序。
		rows.append({"id": quote.id, "day": day, "price": int(quote.price), "sold": quote.id in stock.sold})
	return rows

## 取得 [param day] 当天的货架。若旧档 [param sales] 中有花盆，仅替换其原货位，保留原有成交记录。
static func stock_for_day(day: String, sales: Dictionary) -> Dictionary:
	if sales.get("day") != day:
		return new_stock(day)
	var stock := sales.duplicate(true) # 仅在下一笔交易成功时保存迁移后的报价。
	for index: int in stock.quotes.size(): # 已验证过的旧货架至多有一只花盆。
		if stock.quotes[index].id != String(HomePlantingRules.POT_ASSET):
			continue
		for replacement: Dictionary in new_stock(day).quotes: # 六个不重复候选中至少一个未被其余五格占用。
			if not stock.quotes.any(func(row: Dictionary) -> bool: return row.id == replacement.id):
				stock.quotes[index] = replacement
				break
		break
	return stock

## [param category] 的常驻饰面报价与 [param owned] 的永久购买状态。原有饰面不会上架。
static func finish_offers(category: String, owned: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = [] # 两种分类独立陈列，报价不受经济日影响。
	var styles: Dictionary = HomeDecorCatalog.FINISHES.get(category, {}) # 未知分类没有商品。
	for id: String in styles: # 沿用装修目录顺序。
		var info: Dictionary = styles[id] # 可售款的名字和价格与装修目录共用。
		var price := int(info.get("price", 0)) # 免费的原有项没有报价。
		if price > 0:
			rows.append({"id": id, "name": info.name, "price": price, "owned": HomeDecorCatalog.owns_finish(owned, category, id)})
	return rows

## [param category] 的 [param id] 在百货的固定报价。不可出售的身份返回 0。
static func finish_price(category: String, id: String) -> int:
	var styles: Dictionary = HomeDecorCatalog.FINISHES.get(category, {}) # 未知分类不会形成报价。
	return int(styles.get(id, {}).get("price", 0))

## 生成 [param day] 的六格独立报价及空售罄清单，只有成交才写入主档。
static func new_stock(day: String) -> Dictionary:
	var pool: Array[String] = [] # 家具和灯具来自同一库存目录。
	for asset: StringName in HomeDecorCatalog.ASSETS: # 顺序由正式目录固定。
		if String(asset) not in SPECIAL_IDS:
			pool.append(String(asset))
	var quotes: Array[Dictionary] = [] # 有序存档报价只存家具身份与金币数。
	for id: String in Draw.sample(pool, OFFER_COUNT, "home_furniture|" + day): # 不与每日时装共享同一序列。
		quotes.append({"id": id, "price": _price(id, day)})
	return {"day": day, "quotes": quotes, "sold": []}

## 为当天 [param day] 的 [param id] 报价。以模型体量定档，纸箱保持在小件档。
static func _price(id: String, day: String) -> int:
	var asset: Dictionary = HomeDecorCatalog.ASSETS[StringName(id)] # 直接用正式目录的单位尺寸。
	var footprint: Vector2 = asset.size # 与摆放共用的米制长宽。
	var thickness := maxf(float(asset.height), 0.28) # 织毯以面积计入估值，不因薄而跌到纸箱价。
	var fill := sqrt(clampf(footprint.x * footprint.y * thickness / LARGE_VOLUME, 0.0, 1.0)) # 大件到顶为止。
	if id in HomeDecorCatalog.STARTER_OWNED:
		fill = 0.0
	@warning_ignore("integer_division")
	var base_steps := (MAX_PRICE - MIN_PRICE) / PRICE_STEP - DAILY_SPREAD # 顶档给每日波动留出空间。
	var roll := ("%s|%s|furniture_price" % [day, id]).sha256_text().left(8).hex_to_int() % (DAILY_SPREAD + 1) # 下一次换货才更新。
	return MIN_PRICE + (roundi(fill * base_steps) + roll) * PRICE_STEP

## 验证 [param value] 中的货位、价格与售罄清单。旧档无记录用空对象。
static func valid_sales(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	if value.size() != 3 or not Calendar.valid_day(value.get("day")) or value.day.is_empty() \
			or not value.get("quotes") is Array or value.quotes.size() != OFFER_COUNT \
			or not value.get("sold") is Array or value.sold.size() > OFFER_COUNT + SPECIAL_IDS.size():
		return false
	var remaining := {} # 已验证的唯一报价身份，随后划掉卖出的货位。
	for quote: Variant in value.quotes: # 恢复金币为 JSON 中可精确表示的整千价格。
		if not quote is Dictionary or quote.size() != 2 or not quote.get("id") is String \
				or not HomeDecorCatalog.is_catalog_item(StringName(quote.id)) or remaining.has(quote.id) \
				or HomeDecorCatalog.Workshop.ASSETS.has(StringName(quote.id)):
			return false
		var price: Variant = quote.get("price") # JSON 读取后金额可能为浮点型。
		if not (price is int or price is float) or not is_finite(price) or price < MIN_PRICE \
				or price > MAX_PRICE or price != floor(price) or int(price) % PRICE_STEP != 0:
			return false
		remaining[quote.id] = true
	for id: String in SPECIAL_IDS: # 固定报价不写入轮换六格，只登记售罄状态。
		remaining[id] = true
	for id: Variant in value.sold: # 售罄只能指向当天报价，每款只出现一次。
		if not id is String or not remaining.erase(id):
			return false
	return true
