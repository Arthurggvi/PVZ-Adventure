## 卡牌与附魔书获取价值的统一稀有度协议。基座/弹药实例分与书籍品阶分独立，稀有度不是战斗增益。
extends RefCounted
class_name RiftRarity

## 由低到高的稳定品阶 ID 与阈值；100 分为合法上界。
const IDS: Array[String] = ["common", "rare", "epic", "legendary"]
const LABELS: Array[String] = ["普通", "稀有", "史诗", "传说"]
const MINIMUMS: Array[int] = [0, 40, 60, 80]
const MAX_SCORE: int = 100
## 物理弹槽与最大附魔数的评分；索引就是实际数量。
const SLOT_POINTS: Array[int] = [0, 0, 2, 4, 6]
const AFFIX_POINTS: Array[int] = [0, 6, 14, 24, 36, 50]
const MAX_AFFIX_LIMIT: int = 5

## [param value] 卡牌实例最大附魔数。拒绝分数、缺失及越界。
static func valid_affix_limit(value: Variant) -> bool:
	return PlantCardInstance.is_nonnegative_integer(value) and int(value) <= MAX_AFFIX_LIMIT

## [param definition] 固有评分及物种权重，[param shooting] 是否为射击基座。
## 拒绝静态定义携带派生稀有度；必须保证所有合法实例分数不超过100。
static func valid_definition(definition: Dictionary, shooting: bool) -> bool:
	var intrinsic: Variant = definition.get("intrinsic_score") # 固有机制配置，不是实例总分。
	var weight: Variant = definition.get("drop_weight") # 同档内物种的基础权重。
	var fixed: Variant = definition.get("fixed_score", null)
	if definition.has("fixed_score") and (shooting or not valid_score(fixed) or tier(int(fixed)) != IDS.size()-1):
		return false
	var maximum: int = MAX_SCORE - AFFIX_POINTS[MAX_AFFIX_LIMIT] - (SLOT_POINTS[RiftBaseTraits.MAX_SLOTS] if shooting else 0) # 满属性仍合法。
	return PlantCardInstance.is_nonnegative_integer(intrinsic) and int(intrinsic) <= maximum and RiftRandom.valid_weight(weight) and not definition.has("score") and not definition.has("rarity")

## [param intrinsic] 固有分，[param slots] 基座物理槽数（弹药及非射击为0），[param limit] 最大附魔数。
## 调用者先完成实例合法性校验；非法返回-1，不截断分数。
static func score(intrinsic: int, slots: int, limit: int,points: Array[int]=SLOT_POINTS) -> int:
	if intrinsic < 0 or slots < 0 or slots >= points.size() or limit < 0 or limit >= AFFIX_POINTS.size():
		return -1
	var total: int = intrinsic + points[slots] + AFFIX_POINTS[limit] # 固定公式。
	return total if total <= MAX_SCORE else -1

## 固定品质仅替代实例评分，不冻结附魔容量；普通品种维持原有公式。
static func instance_score(definition: Dictionary, slots: int, limit: int,points: Array[int]=SLOT_POINTS) -> int:
	var normal: int = score(int(definition.intrinsic_score), slots, limit,points)
	return int(definition.get("fixed_score", normal)) if normal >= 0 else -1

## [param value] 基座、弹药或附魔书的合法整数总分。
static func valid_score(value: Variant) -> bool:
	return PlantCardInstance.is_nonnegative_integer(value) and int(value) <= MAX_SCORE

## [param value] 实例或书目总分；返回品阶索引，非法为-1。
static func tier(value: int) -> int:
	if value < 0 or value > MAX_SCORE:
		return -1
	for index: int in range(MINIMUMS.size() - 1, -1, -1): # 从最高阈值向下比较。
		if value >= MINIMUMS[index]:
			return index
	return -1

## [param value] 合法实例总分，供界面统一显示，不保存第二份品阶。
static func label(value: int) -> String:
	var index: int = tier(value) # 权威品阶。
	return "%s %d分" % [LABELS[index], value] if index >= 0 else "未配置"
