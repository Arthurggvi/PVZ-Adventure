## 单个进度段独立覆盖卡牌获取、书籍获取、难度或成长；空字段表示不覆盖。
extends Resource
class_name RiftProgressionProfile

## 掉率权重；无覆写时继承构筑目录默认权重。
@export var loot: RiftLootProfile
## 独立附魔书获取配置。
@export var books: RiftBookLootProfile
## 敌人难度，独立于掉率和成长。
@export var difficulty: RiftDifficultyProfile
## 经验、胜利阳光及可选额外奖励。
@export var growth: RiftGrowthProfile

## [param catalog] 当前卡池；[param complete] 是否为全局基准（基准必须明确难度及成长）。
func is_valid(catalog: RiftBuildCatalog,complete: bool = false) -> bool:
	if catalog == null or (complete and (difficulty == null or growth == null)) or (not complete and loot == null and books==null and difficulty == null and growth == null):
		return false
	return (books==null or RiftBookRollPool.compile(catalog.affix_catalog,books)!=null) and (loot == null or loot.is_valid(catalog.bases,catalog.projectiles)) and (difficulty == null or difficulty.is_valid()) and (growth == null or growth.is_valid(catalog))

## [param catalog] 当前权威目录，返回实际匹配的获取配置。
func loot_for(catalog: RiftBuildCatalog) -> RiftLootProfile:
	return loot if loot != null else catalog.loot
