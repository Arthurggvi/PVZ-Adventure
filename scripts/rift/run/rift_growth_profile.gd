## 胜利成长参数；与稀有度、敌方难度独立。所有收益由原房间候选事务提交。
extends Resource
class_name RiftGrowthProfile

## 基础阳光（不含玩家额外收入）与房间经验倍率。
@export var clear_sun: int = 100
@export var xp_factor: float = 1.0
## 可选胜利额外奖励，复用原奖励操作及可选概率；当前开发基准为空。
@export var victory_rewards: Array[Dictionary] = []

## [param catalog] 权威卡池；验证配置结构与定义身份，实际掉率由匹配的获取配置决定。
func is_valid(catalog: RiftBuildCatalog) -> bool:
	return clear_sun >= 0 and clear_sun <= 1000000 and is_finite(xp_factor) and xp_factor > 0.0 and xp_factor <= 1000.0 and RiftRewardBundle.valid_effects(catalog,victory_rewards)

## [param base_xp] 已登记房间经验；保持整数结算语义。
func reward_xp(base_xp: int) -> int:
	return roundi(base_xp * xp_factor)
