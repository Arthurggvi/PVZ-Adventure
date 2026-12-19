## 主线 Boss 种子的三次独立随机判定，物种取自全游戏可播种的植物。
extends RefCounted

## 每个有效击败事件至多掉出一粒种子。
const DROP_PERCENT := 50
## 掉出种子后抽中金盏花的条件百分比。
const MARIGOLD_PERCENT := 15
## 普通、稀有、超凡、史诗、传说的相对权重，与物种无关。
const QUALITY_WEIGHTS := [12.0, 6.0, 3.0, 2.0, 1.0]

## 用独立的 [param rng] 从全局候选 [param plants] 抽取物种与品质，未掉落返回零向量。
static func roll(plants: Array[int], rng: RandomNumberGenerator) -> Vector2i:
	if plants.is_empty() or rng.randi_range(1, 100) > DROP_PERCENT:
		return Vector2i.ZERO
	var plant: int = HomePlantingRules.MARIGOLD # 金盏花只占专门的条件概率。
	if rng.randi_range(1, 100) > MARIGOLD_PERCENT:
		plant = plants[rng.randi_range(0, plants.size() - 1)]
	var quality := rng.rand_weighted(PackedFloat32Array(QUALITY_WEIGHTS)) + 1 # 转为家园品质 1–5。
	return Vector2i(plant, quality)

## 返回家园可播种的全部注册植物。金盏花单独判定，不能再占普通池的名额。
static func plant_pool() -> Array[int]:
	var pool: Array[int] = [] # 沿用注册表顺序，每个物种只占一个位置。
	for plant: int in CharacterRegistry.PlantInfo: # 不受本关配方、玩家解锁进度或已持有卡片影响。
		if plant != HomePlantingRules.MARIGOLD and PlantCardInstance.is_plant_type(plant):
			pool.append(plant)
	return pool
