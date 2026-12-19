## 起手抽选曲线：继承首层掉率与品种权重，限制初始卡属性并保证基座与弹药可一同部署。
extends Resource
class_name RiftStartProfile

## 每轮展示的候选卡数，与后续房间或奖励的选项数量无关。
const OFFER_COUNT: int = 3

## 初期构筑允许部署的总容量。
@export var capacity: int = 6
## 初始基座弹槽数（1–4）的抽取权重，默认只开放一个槽。
@export var slot_weights: Array[int] = [1, 0, 0, 0]
## 初始卡最大附魔数（0–5）的抽取权重，默认只开放零或一个附魔位。
@export var affix_weights: Array[int] = [1, 1, 0, 0, 0, 0]

## [param catalog] 权威目录，[param early_loot] 首层开局权重。两轮都必须有足够的普通品种，即使没抽到稀有卡也能凑满三张。
func is_valid(catalog: RiftBuildCatalog, early_loot: RiftLootProfile) -> bool:
	if capacity <= 0 or early_loot == null or not early_loot.is_valid(catalog.bases, catalog.projectiles):
		return false
	var profile: RiftLootProfile = _draw_profile(early_loot) # 两轮共用的起手属性限制。
	var bases: Array[Dictionary] = _specs(catalog, profile, "") # 可进入第一轮牌池的射击基座。
	var base_pool: RiftCardRollPool = RiftCardRollPool.compile(catalog, profile, bases) # 统计普通品种，不消耗随机流。
	if base_pool == null or base_pool.definition_count(0) < OFFER_COUNT:
		return false
	for spec: Dictionary in bases: # 任意基座选择都必须能组成完整的第二轮。
		var ammo_pool: RiftCardRollPool = RiftCardRollPool.compile(catalog, profile, _specs(catalog, profile, spec.definition)) # 只计与该基座合用的弹药。
		if ammo_pool == null or ammo_pool.definition_count(0) < OFFER_COUNT:
			return false
	return true

## [param catalog] 权威目录，[param early_loot] 首层开局权重，[param seed_value] 局种子。
## [param base_id] 为空时抽基座，否则按已选基座抽弹药。返回三个不同品种的完整实例，配置不足时返回空。
func offers(catalog: RiftBuildCatalog, early_loot: RiftLootProfile, seed_value: int, base_id: String = "") -> Array[Dictionary]:
	var profile: RiftLootProfile = _draw_profile(early_loot) # 当前一轮的独立配置。
	var specs: Array[Dictionary] = _specs(catalog, profile, base_id) # 剩余可抽品种，不放回。
	var scope: String = "starter:base" if base_id.is_empty() else "starter:projectile:" + base_id # 两轮与常规掉落使用独立随机流。
	var result: Array[Dictionary] = [] # 未分配 UID 的冻结实例。
	for index: int in OFFER_COUNT: # 每个位置都从剩余的合法品种抽取。
		var pool: RiftCardRollPool = RiftCardRollPool.compile(catalog, profile, specs) # 按品阶、品种、实例属性依次抽取。
		if pool == null:
			return []
		var record: Dictionary = pool.roll(seed_value, "%s:%d" % [scope, index]) # 当前候选的稳定实例。
		if record.is_empty():
			return []
		result.append(record)
		specs.erase({"kind": record.kind, "definition": record.definition})
		profile.rarity_weights[1] = 0 # 整轮只有一次按曲线获得稀有候选的机会。
	var position: int = RiftRandom.stream(seed_value, scope + ":order").randi_range(0, result.size() - 1) # 该候选可出现在任意卡位。
	var first: Dictionary = result.pop_front() # 唯一有机会达到稀有的候选。
	result.insert(position, first)
	return result

## [param record] 冻结的候选实例。包含卡种，同名旧基座按钮无法选中下一轮的弹药。
static func offer_id(record: Dictionary) -> String:
	return "%s:%s" % [record.kind, record.definition]

## [param early_loot] 首层开局掉率。复制配置并保留普通、稀有权重；实例槽位与附魔先验采用起手限制。
func _draw_profile(early_loot: RiftLootProfile) -> RiftLootProfile:
	var profile: RiftLootProfile = early_loot.duplicate() as RiftLootProfile # 避免修改后续战利品曲线。
	profile.rarity_weights = [early_loot.rarity_weights[0], early_loot.rarity_weights[1], 0, 0]
	profile.slot_weights = slot_weights
	profile.affix_weights = affix_weights
	return profile

## [param catalog] 品种目录，[param profile] 当前掉率，[param base_id] 已选基座或空。
## 返回符合首层解锁和容量限制的候选声明，第一轮只允许能装弹的射击基座。
func _specs(catalog: RiftBuildCatalog, profile: RiftLootProfile, base_id: String) -> Array[Dictionary]:
	var choosing_base: bool = base_id.is_empty() # 第一轮没有已选基座。
	if not choosing_base and not catalog.bases.has(base_id):
		return []
	var kind: String = "base" if choosing_base else "projectile" # 本轮固定卡种。
	var table: Dictionary = catalog.bases if choosing_base else catalog.projectiles # 当前对应的定义表。
	var base_cost: int = 0 if choosing_base else int(catalog.bases[base_id].capacity) # 弹药需与已选基座一起部署。
	var result: Array[Dictionary] = [] # 只筛选品种，不生成实例属性。
	for spec: Dictionary in RiftCardRollPool.catalog_specs(catalog, kind): # 复用掉落目录。
		var definition: Dictionary = table[spec.definition] # 当前候选的容量与发射能力。
		if profile.weight_of(kind, spec.definition, definition) <= 0:
			continue
		if choosing_base and not RiftBaseTraits.shoots(definition):
			continue
		if int(definition.capacity) + base_cost <= capacity:
			result.append(spec)
	return result
