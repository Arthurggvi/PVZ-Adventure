## 局内价格曲线；不负责库存、随机、发奖或实际升星。
extends Resource
class_name RiftEconomyProfile

## 四个稀有度的卡牌/书价格。
@export var card_prices: Array[int]=[70,110,180,300]
@export var book_prices: Array[int]=[50,80,130,210]
## 从当前星级s升级至s+1的费用系数。
@export var star_base: int=60
@export var star_linear: int=20
@export var star_quadratic: int=5

## 合法正价格。
func is_valid() -> bool:
	return card_prices.size()==4 and book_prices.size()==4 and card_prices.min()>0 and book_prices.min()>0 and star_base>0 and star_linear>=0 and star_quadratic>=0

## [param kind] card/book，[param rarity] 实际已冻结取得品阶。
func item_price(kind: String,rarity: int) -> int:
	if rarity<0 or rarity>=4 or not kind in ["card","book"]:
		return -1
	return card_prices[rarity] if kind=="card" else book_prices[rarity]

## [param stars] 当前基座星级；满星或非法拒绝。
func star_price(stars: int) -> int:
	return star_base+star_linear*stars+star_quadratic*stars*stars if stars>=0 and stars<PlantCardInstance.MAX_STARS else -1
