## 商店与铁匠独立政策；不持有库存、随机、UI或战斗状态。
extends Resource
class_name RiftCommerceProfile

## 稳定货架类别；可附魔槽、普通书槽先约束合法池。
const SLOT_KINDS: Array[String]=["base","base_enchant","projectile","projectile_enchant","book_base","book_projectile","book_common"]
## 保证候选与早晚期货架。
@export var route_guarantees: Dictionary={"3":"shop","7":"blacksmith"}
@export var early_slots: Array[String]=["base","base_enchant","projectile","projectile_enchant","book_base","book_projectile"]
@export var late_slots: Array[String]=["base","base_enchant","base","projectile","projectile_enchant","projectile","book_base","book_projectile","book_common"]
@export var late_floor: int=4
## 刷新、订购及回收报价参数。
@export var refresh_prices: Array[int]=[35,70]
@export var order_fee: int=35
@export var recycle_percent: int=25
## 工匠分段、总加工及升星上限。
@export var forge_floors: Array[int]=[1,4,7]
@export var forge_counts: Array[int]=[6,8,10]
@export var star_counts: Array[int]=[2,3,4]
## 依书品阶计价。
@export var install_prices: Array[int]=[20,30,45,70]
@export var extract_prices: Array[int]=[25,40,65,105]
@export var reroll_prices: Array[int]=[25,40,65,100]
@export var reroll_count: int=2
@export var reroll_next_percent: int=150
## 书品质升级及稀有度开放。
@export var quality_prices: Array[int]=[60,110,180]
@export var quality_floors: Array[int]=[1,3,5]
@export var rarity_floors: Array[int]=[1,1,3,6]
## 融合、材料书减价及跨品阶附加价。
@export var fusion_discount_percent: int=75
@export var book_discount_percent: int=50
@export var upgrade_gap_percent: int=50

## [param rules] 权威内容组合；确保阶段数值与路线候选有效。
func is_valid(rules: RiftRunRules) -> bool:
	if late_floor<2 or not _prices(refresh_prices,2) or order_fee<=0 or recycle_percent<0 or recycle_percent>=100:
		return false
	if early_slots.size()!=6 or late_slots.size()!=9 or not "book_common" in late_slots:
		return false
	for slot: String in early_slots+late_slots:
		if not slot in SLOT_KINDS:
			return false
	if not _prices(install_prices,4) or not _prices(extract_prices,4) or not _prices(reroll_prices,4) or not _prices(quality_prices,3):
		return false
	if not _prices(forge_floors,3) or not _prices(forge_counts,3) or not _prices(star_counts,3) or not _prices(quality_floors,3) or not _prices(rarity_floors,4):
		return false
	if forge_floors[0]!=1 or forge_floors[1]<=1 or forge_floors[2]<=forge_floors[1] or reroll_count!=2 or reroll_next_percent<100 or fusion_discount_percent<=0 or fusion_discount_percent>=100 or book_discount_percent<=0 or book_discount_percent>=100 or upgrade_gap_percent<0:
		return false
	for index: int in 3:
		if star_counts[index]>forge_counts[index]:
			return false
	for key: Variant in route_guarantees:
		if not key is String or not key.is_valid_int() or int(key)<1 or int(key)>RiftRunRules.ROOMS_PER_FLOOR or int(key)%2==0 or not route_guarantees[key] in ["shop","blacksmith"]:
			return false
		var found: bool=false # 保证候选必须有房间。
		for id: String in rules.rooms:
			found=found or rules.kind_of(id)==route_guarantees[key]
		if not found:
			return false
	return true

## [param values] 正整数配置；[param count] 固定长度。
func _prices(values: Array[int],count: int) -> bool:
	return values.size()==count and values.min()>0 and values.max()<=1000000

## [param floor_index] 当前层的货架类别。
func slots(floor_index: int) -> Array[String]:
	return (late_slots if floor_index>=late_floor else early_slots).duplicate()

## [param floor_index] 当前层刷新上限。
func refresh_limit(floor_index: int) -> int:
	return 2 if floor_index>=late_floor else 1

## [param floor_index] 当前层；返回总加工与升星次数。
func forge_limits(floor_index: int) -> Vector2i:
	var index: int=2 if floor_index>=forge_floors[2] else (1 if floor_index>=forge_floors[1] else 0)
	return Vector2i(forge_counts[index],star_counts[index])

## [param value] 基准售价；向下取整至5的倍数。
func resale(value: int) -> int:
	return floori(float(value)*recycle_percent/500.0)*5 if value>0 else -1

## [param direct] 当前直接升星报价；[param main]、[param donor] 主副卡星级。
func fusion_price(direct: int,main: int,donor: int) -> int:
	if direct<=0 or donor<0 or main<donor:
		return -1
	return round_up_five(float(direct)*(1.0-float(fusion_discount_percent)*(donor+1)/(100.0*(main+1))))

## [param level] 当前0起始品质，[param floor_index] 层，[param current]、[param next] 当前及下档品阶，
## [param prices] 经济配置，[param material] 是否使用相同材料书。
func quality_price(level: int,floor_index: int,current: int,next: int,prices: RiftEconomyProfile,material: bool) -> int:
	if level<0 or level>=quality_prices.size() or current<0 or current>=4 or next<0 or next>=4 or floor_index<quality_floors[level] or floor_index<rarity_floors[next]:
		return -1
	var gap: int=maxi(0,prices.item_price("book",next)-prices.item_price("book",current))
	var amount: float=quality_prices[level]+gap*upgrade_gap_percent/100.0
	if material:
		amount*=1.0-book_discount_percent/100.0
	return round_up_five(amount)

## [param tier] 当前词条品阶，[param used] 已付费洗炼次数。
func reroll_price(tier: int,used: int) -> int:
	if tier<0 or tier>=4 or used<0 or used>=reroll_count:
		return -1
	return round_up_five(float(reroll_prices[tier])*(1.0 if used==0 else reroll_next_percent/100.0))

## [param amount] 向上取整至5，排除浮点表示误差。
static func round_up_five(amount: float) -> int:
	return ceili(amount/5.0-0.000000001)*5
