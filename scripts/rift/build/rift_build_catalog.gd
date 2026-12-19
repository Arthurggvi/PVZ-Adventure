## 乱流构筑目录。数值和初始发放由资源配置，实例及装备关系不写回共享资源。
extends Resource
class_name RiftBuildCatalog

## 基座稳定 ID -> 物种、容量、独立发射位与弹道。槽数与策略均属于实例。
@export var bases: Dictionary = {}
## 已独立维护的正式候选弹药资源。
@export var ammunition: RiftAmmoCatalog
## 默认获取权重；进度覆写使用同一资源契约。
@export var loot: RiftLootProfile
## 只读兼容查询门面，弹药定义只有一个权威资源。
var projectiles: Dictionary:
	get:
		return ammunition.definitions if ammunition != null else {}
## 初次取得的基座定义 ID，顺序决定本次实例 UID。
@export var starter_bases: Array[String] = []
## 初次取得的弹药定义 ID，允许重复，实例各有 UID。
@export var starter_projectiles: Array[String] = []
## 初始容量，单位为战场点数。
@export var capacity: int = 20
## 词条定义目录；初始附魔只用于开发验证，正式附魔由铁匠事务提供。
@export var affix_catalog: RiftAffixCatalog
## 敌方固定机制目录；不依赖评分实现。
@export var enemy_affixes: RiftEnemyAffixCatalog
## 敌方威胁目录，只用于内容编译、试炼资格及预算。
@export var enemy_threat: RiftEnemyThreatCatalog
## 初始开发样例 UID -> 词条 ID/品质列表；仅在实例随机上限允许时整组安装。
@export var starter_affixes: Dictionary = {}
## 开发验证的战斗独立随机种子，不参与路线/奖励随机。
@export var combat_seed: int = 1337

## 仅检查纯配置，失败拒绝创建试运行，不加载物种场景。
func is_valid() -> bool:
	if capacity <= 0 or not PlantCardInstance.is_nonnegative_integer(combat_seed) or starter_bases.is_empty() or starter_projectiles.is_empty() or affix_catalog == null or not affix_catalog.is_valid() or enemy_affixes == null or not enemy_affixes.is_valid() or enemy_threat == null or not enemy_threat.is_valid() or not enemy_threat.covers_affixes(enemy_affixes) or ammunition == null or not ammunition.is_valid() or loot == null or not loot.is_valid(bases, projectiles):
		return false
	for id: String in bases: # 检查独立定义及原生物种身份。
		var data: Dictionary = bases[id] # 单个基座静态定义。
		if data.has("fixed_score") or not RiftBaseSchema.valid(data) or not RiftRarity.valid_definition(data,RiftBaseTraits.shoots(data)) or not PlantCardInstance.is_plant_type(data.get("species")) or not PlantCardInstance.is_nonnegative_integer(data.get("capacity")):
			return false
		# 拒绝旧耦合字段，不允许某个物种强制规定卡实例策略。
		if data.has("schedule") or data.has("slot_factors") or data.has("fire_strategy") or data.has("slots") or data.has("affix_limit"):
			return false
		var sites: Variant = data.get("emission_sites", []) # 每项是原生弹口编号，可重复，数量独立于槽位。
		if not sites is Array or sites.size() > 32:
			return false
		if bool(data.get("ash", false)) and not sites.is_empty():
			return false
		if not sites.is_empty() and not data.get("trajectory") in ["linear", "lob"]:
			return false
		for site: Variant in sites: # 物理弹口有效性在树外出生计划再确认。
			if not PlantCardInstance.is_nonnegative_integer(site):
				return false
		for key: String in ["attack_interval", "lob_speed"]: # 基座独立周期/抛射速度；正数单位秒或像素/秒。
			if data.has(key) and (not (data[key] is int or data[key] is float) or not is_finite(data[key]) or float(data[key]) <= 0.0):
				return false
	for id: String in starter_bases: # 每张初始卡均引用定义。
		if not bases.has(id):
			return false
	for id: String in starter_projectiles: # 确认初始弹药 ID 存在。
		if not projectiles.has(id):
			return false
	var accepted: Dictionary[String, bool] = {} # 每条初始附魔必须属于真实初始卡牌。
	# 按初始基座序号验证实际 UID。
	for index: int in starter_bases.size():
		var uid: String = "B%d" % (index + 1) # 与初始库存统一分配顺序。
		var sample: Variant = starter_affixes.get(uid, []) # 开发样例不得要求超过任何合法实例的最大上限。
		if not sample is Array or sample.size() > RiftRarity.MAX_AFFIX_LIMIT or affix_catalog.resolve(sample, "base", RiftBaseTraits.MIN_SLOTS if RiftBaseTraits.shoots(bases[starter_bases[index]]) else 0) == null:
			return false
		accepted[uid] = true
	# 按初始弹药序号验证实际 UID。
	for index: int in starter_projectiles.size():
		var uid: String = "P%d" % (index + 1) # 独立弹药身份。
		var sample: Variant = starter_affixes.get(uid, []) # 同一上限适用于弹药。
		if not sample is Array or sample.size() > RiftRarity.MAX_AFFIX_LIMIT or affix_catalog.resolve(sample, "projectile") == null:
			return false
		accepted[uid] = true
	for uid: String in starter_affixes: # 不允许无主词条。
		if not accepted.has(uid):
			return false
	return valid_starter_loot(loot)

## [param profile] 初始固定品种的获取配置。每种初始卡必须有合法结果，防止静默丢卡。
func valid_starter_loot(profile: RiftLootProfile) -> bool:
	for kind: String in ["base", "projectile"]: # 每个初始品种只检查一次。
		var ids: Array[String] = starter_bases if kind == "base" else starter_projectiles # 初始物种列表。
		var seen: Dictionary = {} # 同种多张只验证一次。
		for id: String in ids:
			if seen.has(id):
				continue
			seen[id] = true
			if RiftCardRollPool.compile(self,profile,[{"kind":kind,"definition":id}]) == null:
				return false
	return true
