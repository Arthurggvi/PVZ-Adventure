## 本局唯一进度查询。各领域独立选最高匹配优先级，避免楼层难度与精英掉率相互覆盖。
extends Resource
class_name RiftProgressionRules

## 已有场景来源；新来源需明确接入。
const SOURCES: Array[String] = ["any","starter","shop","blacksmith","event","level","combat","elite","boss"]
## 等级累计经验阈值，严格递增。
@export var experience_thresholds: Array[int] = []
## 全局基准；难度及成长必须显式给出，掉率可继承目录。
@export var baseline: RiftProgressionProfile
## 独立进度段，只覆写明确配置的领域。
@export var bands: Array[RiftProgressionBand] = []

## [param catalog] 当前构筑；校验唯一优先级与初始固定卡的可达性。
func is_valid(catalog: RiftBuildCatalog) -> bool:
	if baseline == null or not baseline.is_valid(catalog,true):
		return false
	var previous: int = 0 # 严格递增累计经验。
	for threshold: int in experience_thresholds: # 每档一次升级奖励。
		if threshold <= previous:
			return false
		previous = threshold
	var seen: Dictionary = {} # 优先级不得重复。
	for band: RiftProgressionBand in bands: # 每段校验已配置领域。
		if band == null or not band.is_valid(catalog) or seen.has(band.priority):
			return false
		seen[band.priority] = true
	return true # 实际开局名单可达性由Run内容组合验证。

## [param floor_index]、[param room_index]、[param level]、[param source] 当前已提交进度。
## 返回独立配置组合，不改资源；各领域取最高匹配优先级的非空字段。
func profile_for(floor_index: int,room_index: int,level: int,source: String) -> RiftProgressionProfile:
	var selected := RiftProgressionProfile.new() # 纯查询结果，不写回共享基准。
	selected.loot = baseline.loot
	selected.books=baseline.books
	var books_priority: int=0 # 独立书籍领域。
	selected.difficulty = baseline.difficulty
	selected.growth = baseline.growth
	var loot_priority: int = 0 # 掉率领域最高优先级。
	var difficulty_priority: int = 0 # 难度领域最高优先级。
	var growth_priority: int = 0 # 成长领域最高优先级。
	for band: RiftProgressionBand in bands: # 每段独立匹配进度与来源。
		if not band.matches(floor_index,room_index,level,source):
			continue
		if band.priority > loot_priority and band.profile.loot != null:
			selected.loot = band.profile.loot
			loot_priority = band.priority
		if band.priority>books_priority and band.profile.books!=null:
			selected.books=band.profile.books
			books_priority=band.priority
		if band.priority > difficulty_priority and band.profile.difficulty != null:
			selected.difficulty = band.profile.difficulty
			difficulty_priority = band.priority
		if band.priority > growth_priority and band.profile.growth != null:
			selected.growth = band.profile.growth
			growth_priority = band.priority
	return selected
