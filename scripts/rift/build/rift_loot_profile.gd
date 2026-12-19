## 卡牌获取分布；独立于固有评分、战斗数据和星级成长。由获取场景或进度曲线选择。
extends Resource
class_name RiftLootProfile

## 普通、稀有、史诗、传说的权重。
@export var rarity_weights: Array[int] = []
## 基座、弹药的权重；混合池先按可用品阶抽，再按卡种抽。
@export var kind_weights: Array[int] = []
## 射击基座槽数1–4、最大附魔数0–5及策略的先验权重；无槽类型不消费槽数权重。
@export var slot_weights: Array[int] = []
@export var affix_weights: Array[int] = []
@export var strategy_weights: Array[int] = []
## 可选品种权重覆盖，键为 base:ID 或 projectile:ID；零禁用该物种的随机获取。
@export var definition_weights: Dictionary = {}

## [param bases] 与 [param projectiles] 为权威物种目录。纯数据校验，不加载任何角色。
func is_valid(bases: Dictionary, projectiles: Dictionary,slot_count: int=RiftBaseTraits.MAX_SLOTS) -> bool:
	if not RiftRandom.valid_weights(rarity_weights, RiftRarity.IDS.size()) or not RiftRandom.valid_weights(kind_weights, 2):
		return false
	if not RiftRandom.valid_weights(slot_weights, slot_count-RiftBaseTraits.MIN_SLOTS+1) or not RiftRandom.valid_weights(affix_weights, RiftRarity.AFFIX_POINTS.size()) or not RiftRandom.valid_weights(strategy_weights, RiftFireStrategy.IDS.size()):
		return false
	for identity: Variant in definition_weights: # 只允许实际存在的品种覆盖。
		if not identity is String or not RiftRandom.valid_weight(definition_weights[identity]):
			return false
		var parts: PackedStringArray = identity.split(":", false, 1) # 稳定卡种与定义身份。
		if parts.size() != 2 or not parts[0] in ["base","projectile"]:
			return false
		var table: Dictionary = bases if parts[0] == "base" else projectiles # 权威品种范围。
		if not table.has(parts[1]):
			return false
	return true

## [param kind]、[param id]、[param definition] 已校验的品种。缺少覆盖则用目录基础权重。
func weight_of(kind: String, id: String, definition: Dictionary) -> int:
	return int(definition_weights.get(kind + ":" + id, definition.drop_weight))
