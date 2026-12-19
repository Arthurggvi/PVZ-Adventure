## Run 内容契约；所有未定正式数值由开发资源显式提供，不使用正式默认表。
extends Resource
class_name RiftRunRules

## 内容版本身份，存档不跨版本默默变更已抽取的内容。
@export var content_id: String = ""
## 开发配置不得在发行构建中使用。
@export var development_only: bool = true
## 现有基座与弹药目录。
@export var build_catalog: RiftBuildCatalog
## 初始局内阳光；等级经验曲线独立维护。
@export var initial_sun: int = 0
## 起手抽选的容量及实例属性限制；空值仅用于旧开发夹具。
@export var start_profile: RiftStartProfile
## 独立等级成长曲线，未配置时沿用离散等级表。
@export var level_curve: RiftLevelCurve
## 敌军生成及Boss曲线相互独立；旧固定遭遇无须使用。
@export var encounter_curve: RiftEncounterCurve
@export var boss_curve: RiftBossCurve
## 可选的普通遭遇分路惩罚曲线，按楼层调整候选阵容的选行偏好。
@export var lane_penalty_curve: RiftLanePenaltyCurve
## 敌军参考威胁与 Boss 参考生命超出各自首个节点的增量倍率；1 沿用原曲线。
@export var floor_growth_multiplier: float = 1.0
## 独立经济报价；旧工作台固定价仍有效。
@export var economy: RiftEconomyProfile
## 新版经济政策；旧开发内容保持原固定动作。
@export var commerce: RiftCommerceProfile
## 独立事件内容；未配置时保留旧开发事务。
@export var events: RiftEventCatalog
## 独立局外结算规则；旧开发内容继续预览。
@export var settlement: RiftSettlementProfile
## 未获确认的规则不设正式默认值；开发资源明确声明当前验证策略。
@export var loss_resolution: String = ""
@export var interrupted_battle: String = ""
@export var formation_between_rooms: String = ""
@export var noncombat_clear_reward: String = ""
## 难度、获取与成长的统一进度查询契约。
@export var progression: RiftProgressionRules
## 每种房间类型的抽取权重。
@export var weights: Dictionary = {}
## 房间 ID -> kind、label、战斗遭遇或行动列表。
@export var rooms: Dictionary = {}
## 行动 ID -> 显示名称、费用、事务动作；商店/铁匠/事件各自引用。
@export var actions: Dictionary = {}
## 等级奖励 ID -> 显示名称及事务动作。
@export var level_rewards: Dictionary = {}
## 可选层循环契约；P3 旧开发模板保留无循环边界。
@export var cycle: RiftCycleRules
## 用户明确的层内节点数量、选项数量与生命。
const ROOMS_PER_FLOOR: int = 10
const CHOICES: int = 3
const INITIAL_LIVES: int = 3

## [param kind] 是否属于战斗房间；偶数节点只接收这两类。
static func is_combat(kind: String) -> bool:
	return kind in ["combat", "elite"]

## [param id] 房间类型；不存在返回空。
func kind_of(id: String) -> String:
	return str(rooms.get(id, {}).get("kind", ""))

## 只校验配置，不加载主题、角色或遭遇场景。
func is_valid() -> bool:
	if content_id.is_empty() or build_catalog == null or not build_catalog.is_valid() or initial_sun < 0 or progression == null or not progression.is_valid(build_catalog):
		return false
	var starter_loot: RiftLootProfile = progression.profile_for(1, 1, 0, "starter").loot_for(build_catalog) # 生效的首层开局权重。
	if start_profile != null:
		if not start_profile.is_valid(build_catalog, starter_loot):
			return false
	elif not development_only or not build_catalog.valid_starter_loot(starter_loot):
		return false
	if level_curve!=null and (not level_curve.is_valid(level_rewards) or not progression.experience_thresholds.is_empty()):
		return false
	if not is_finite(floor_growth_multiplier) or floor_growth_multiplier < 1.0:
		return false
	if encounter_curve!=null and (cycle==null or not encounter_curve.is_valid(build_catalog)):
		return false
	if lane_penalty_curve != null and (encounter_curve == null or not lane_penalty_curve.is_valid()):
		return false
	if boss_curve!=null and (encounter_curve==null or not boss_curve.is_valid()):
		return false
	if cycle!=null and cycle.theme_catalog!=null and not cycle.theme_catalog.is_valid(cycle,build_catalog):
		return false
	if economy!=null and not economy.is_valid():
		return false
	if commerce!=null and (economy==null or not commerce.is_valid(self)):
		return false
	if events!=null and (commerce==null or cycle==null or not events.is_valid()):
		return false
	if settlement!=null and (cycle==null or encounter_curve==null or loss_resolution!="advance" or cycle.boss_floor_trial_order!="after_boss_only" or not settlement.is_valid()):
		return false
	if development_only and not OS.has_feature("editor"):
		return false
	if loss_resolution not in ["advance", "retry"] or interrupted_battle != "replay_checkpoint" or formation_between_rooms != "reset" or noncombat_clear_reward != "explicit_only":
		return false # 仅接纳已经实现的策略，不把开发行为当作正式默认。
	var combat_count: int = 0 # 偶数节点必须存在三个可选的真实战斗条目。
	for id: String in rooms: # 校验所有房间引用。
		var room: Dictionary = rooms[id] # 单个房间定义。
		var kind: String = str(room.get("kind", "")) # 类型权重分组。
		if kind not in ["combat", "elite", "event", "shop", "blacksmith"] or not PlantCardInstance.is_positive_integer(weights.get(kind)) or not RiftRandom.valid_weight(weights[kind]):
			return false
		if is_combat(kind):
			combat_count += 1
			if not PlantCardInstance.is_positive_integer(room.get("stage")) or not PlantCardInstance.is_nonnegative_integer(room.get("xp")):
				return false
			if encounter_curve!=null:
				if not room.get("pattern") in ["focus","spread","stagger"] or room.has("encounter"):
					return false
			elif not room.get("encounter") is String or not ResourceLoader.exists(room.encounter,"Resource"):
				return false
		elif (commerce!=null and kind in ["shop","blacksmith"]) or (events!=null and kind=="event"):
			if room.has("actions"):
				return false # 新房间不同时维护旧一次性动作列表。
		else:
			if not room.get("actions") is Array or room.actions.is_empty():
				return false
			for action: Variant in room.actions: # 仅接受已配置动作。
				if not action is String or not actions.has(action):
					return false
				if not RiftRoomTransactions.action_allowed(kind, actions[action]):
					return false
	if combat_count < CHOICES or level_rewards.size() < CHOICES:
		return false
	for id: String in level_rewards: # 等级奖励只能发放，不允许直接锻造。
		if not RiftRoomTransactions.action_allowed("level", level_rewards[id]):
			return false
	for table: Dictionary in [actions,level_rewards]: # 所有奖励声明共享结构校验。
		for action: Dictionary in table.values(): # 只验证实际奖励操作，不重复定义房间权限。
			if action.get("op") == "reward" and (not action.get("effects") is Array or not RiftRewardBundle.valid_effects(build_catalog,action.effects)):
				return false
	return cycle==null or cycle.is_valid(rooms,boss_curve!=null,encounter_curve!=null)

## [param level] 目标等级；新曲线和旧离散表共用查询。
func level_threshold(level: int) -> int:
	if level_curve!=null:
		return level_curve.threshold(level)
	return progression.experience_thresholds[level-1] if level>=1 and level<=progression.experience_thresholds.size() else -1
