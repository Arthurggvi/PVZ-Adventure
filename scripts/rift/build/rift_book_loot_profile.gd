## 附魔书获得分布独立于卡牌属性和实际词条执行。
extends Resource
class_name RiftBookLootProfile

## 书籍品阶及同档品质权重。
@export var rarity_weights: Array[int]=[]
@export var quality_weights: Array[int]=[4,3,2,1]
## 可选书目身份权重；缺省100。
@export var definition_weights: Dictionary={}

## [param catalog] 权威书目，拒绝不存在或敌方词条。
func is_valid(catalog: RiftAffixCatalog) -> bool:
	if not RiftRandom.valid_weights(rarity_weights,4) or not RiftRandom.valid_weights(quality_weights,4):
		return false
	for id: Variant in definition_weights:
		if not id is String or not catalog.valid_book({"id":id,"quality":0}) or not RiftRandom.valid_weight(definition_weights[id]):
			return false
	return true

## [param weights] 限定渠道品阶权重；保留阶段品质与身份权重。
func with_rarity(weights: Array) -> RiftBookLootProfile:
	var result: RiftBookLootProfile=duplicate(true) as RiftBookLootProfile
	result.rarity_weights.assign(weights)
	return result
