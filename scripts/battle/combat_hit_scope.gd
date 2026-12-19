## 单次攻击归因与可选的实际承伤资格；调用者决定同次攻击中哪些命中需要去重。
extends RefCounted
class_name CombatHitScope

## 最终致死伤害的语义来源；持续缠怨属于普通伤害，不沿用施加它的冥弹类型。
enum DeathCause { NORMAL, FIRE, HADES }
## 与致死演出独立的伤害语义；可同时为火焰和爆炸，不占用新的死因枚举。
enum HitTag {
	ELECTRIC = 1, EXPLOSION = 2, AREA = 4,
	PLANT_INSTANT_LETHAL = 8, ## 植物必杀被防御转为数值伤害时保留例外语义。
	SUPPRESS_DEATH_EFFECTS = 16, SAP_ECHO = 32,
	BURN = 64, ## 灼烧跳伤，包括持续地火。火焰直击不带此标志。
	FIRE_SPLASH = 128, ## 火焰溅射，与普通范围伤害及爆炸独立。
}

## 同一伤害事务允许派生独立爆炸，但同一个单位只能对外传播一次。
class Propagation:
	## 已向外传播的单位编号，不保留角色或弹体。
	var _sources: Dictionary[int, bool] = {}

	## 为 [param source_id] 预占本次传播，嵌套伤害和延迟伤害共用。
	func claim(source_id: int) -> bool:
		if _sources.has(source_id):
			return false
		_sources[source_id] = true
		return true

## 按需创建，独立于实际承伤去重。派生伤害只需继承这一份传播记录。
var propagation: Propagation:
	get:
		if propagation == null:
			propagation = Propagation.new()
		return propagation

## 本次攻击的语义位；普通旧伤害保持零。
var hit_tags: int = 0
## 是否采集额外命中前状态；仅具备相应反应的来源开启。
var capture_reactions: bool = false
## 伤害对植物的表现类别；直接伤害包括啃食、寻常弹体和数值伤害。
enum PlantImpact { DIRECT, EXPLOSION, CRUSH }
## 可归因的真实攻击者编号；节点离场后允许伤害继续结算。
var attacker_id: int = 0
const Relations = preload("res://scripts/battle/combat_relations.gd")
var source_faction: int = Relations.Side.NEUTRAL
var target_policy: int = Relations.Policy.UNATTRIBUTED
var exclude_boss: bool = false

func set_attack_origin(attacker: Character000Base, policy: int = Relations.Policy.HOSTILE_ONLY) -> void:
	attacker_id = attacker.get_instance_id() if is_instance_valid(attacker) else 0
	source_faction = Relations.faction_of(attacker)
	target_policy = policy if is_instance_valid(attacker) else Relations.Policy.UNATTRIBUTED
	exclude_boss = is_instance_valid(attacker) and attacker.is_hypno

func permits_target(target: Character000Base) -> bool:
	return Relations.allows(source_faction, target, target_policy, attacker_id, exclude_boss)
## 仅植物读取的受击类别。
var plant_impact: PlantImpact = PlantImpact.DIRECT
## 单纯伤害归因可以在一轮多目标爆炸中共享，各原定目标的伤害仍各结算一次。
var _claim_once: bool = true
## 当前结算群组的伤害来源，跟随代伤转移到最终承伤者。
var death_cause: DeathCause = DeathCause.NORMAL
## 僵王在易伤、格挡和减伤结算后的本次最大承伤，-1 保持原有结算。
var boss_damage_cap: int = -1
## 特殊伤害模式由实际承伤者解析基础值，此倍率只作用于该基础值。
var special_damage_multiplier: float = 1.0
## 本群组已经消费的角色实例ID；不持有角色引用，不延长实体生命。
var _claimed: Dictionary[int, bool] = {}
## 可选的致死前观察口，只接收实际承伤角色。
var before_death: Callable
## 可选实际承伤者同击修饰，[param primary] 主伤与附伤均在原减伤前计算。
var adjust_damage: Callable
## 是否可发起新的植物承伤分配；一次分配的各分支共享同击资格，但不会递归保护。
var allow_plant_transfer: bool=true
## 是否允许僵尸护卫接手本击；已附着在承伤者体内的状态可以禁止再次转移。
var allow_zombie_transfer: bool = true
## 原生本体伤害满足比例阈值时的可选处决许可（0不启用）。
var execute_fraction: float=0.0
## 明确的技能本体生命流失，跳过常规防具和增减伤，但不绕过无敌、阶段保护或死亡流程。
var direct_health_loss: bool = false
## 仅绕过两类装备防具，普通格挡、减伤、临时护甲及无敌不变。
var ignore_equipment: bool = false
## 本次直接流失同时永久削减普通僵尸本体最大生命。
var maximum_health_loss: bool = false

## 仅真正的独立植物炸弹结算使用；同帧其他攻击及普通范围弹不具备此资格。
var plant_bomb_resolution_open: bool = false
## 主动引爆的灰烬原卡物种。零表示转职派生、弹体范围伤害或其他无关爆炸。
var ash_card: int = 0
## 同次爆炸已由光环保护的植物、已消耗费用的灯；不同爆炸必须拥有独立账本。
var aura_explosion_protected: Dictionary[int, bool] = {}
var aura_explosion_paid: Dictionary[int, bool] = {}

## 复用旧归因对象的多次独立爆炸在每次着地前重置保护账本。
func reset_aura_explosion() -> void:
	aura_explosion_protected.clear()
	aura_explosion_paid.clear()

## 创建一次真实炸弹的结算身份；调用方在本次目标处理完毕后关闭。
## [param direct_card] 仅由原卡本体引信传入，不能从伤害模式或特效颜色推断。
static func for_plant_bomb(direct_card: int = 0) -> CombatHitScope:
	var scope := CombatHitScope.new() # 每次爆炸拥有独立身份。
	scope.ash_card = direct_card
	scope.plant_bomb_resolution_open = true
	return scope


## 结束本次爆炸的双杀资格，不影响原有伤害去重。
func finish_plant_bomb() -> void:
	plant_bomb_resolution_open = false

## 返回携带 [param cause] 的独立命中群组；调用方决定是否共享多目标去重。
static func for_cause(cause: DeathCause) -> CombatHitScope:
	var scope := CombatHitScope.new() # 死因只属于本次结算，不写入仍存活的目标。
	scope.death_cause = cause
	return scope

## 保存 [param attacker] 和 [param impact]；多目标的原定命中资格由调用方负责。
static func for_plant_attack(attacker: Character000Base, impact: PlantImpact = PlantImpact.DIRECT) -> CombatHitScope:
	var scope := CombatHitScope.new() # 攻击归因独立于既有的实际承伤者去重群组。
	scope.set_attack_origin(attacker)
	scope.plant_impact = impact
	scope._claim_once = false
	return scope

## 为真正承受伤害的 [param target] 核对资格；去重群组拒绝重复，所有路径拒绝死亡及待删除目标。
## 保护者转移必须先完成，再调用此处；调用方须在受击事件和扣血之前检查结果。
func try_claim(target: Character000Base, check_relation: bool = true) -> bool:
	if not can_claim(target, check_relation):
		return false
	if _claim_once:
		_claimed[target.get_instance_id()] = true
	return true

## 同一真实往返投射物开启新的接触程；各共享溅射分支保留同一字典身份。
func reset_claims() -> void:
	_claimed.clear()
	propagation = null

## 排除已知 [param identity] 的实际承伤者，用于派生弹不重复命中其来源目标。
func exclude_identity(identity: int) -> void:
	if identity > 0:
		_claimed[identity] = true

## [param hp] 是最终承伤组件；[param amount] 是护甲分流后即将扣除的本体伤害。
## 默认无需采集；跨越原生死亡阈值才观察，调用先于死亡和掉落。
func before_body_loss(hp: HpComponentZombie, amount: int) -> void:
	if not before_death.is_null() and hp.would_die_from_damage(amount) and before_death.is_valid():
		before_death.call(hp.owner_character)

## [param target] 本击实际承伤资格的只读查询；分配前检查，避免已经消费的目标吸走伤害。
func can_claim(target: Character000Base, check_relation: bool = true) -> bool:
	return is_instance_valid(target) and (not check_relation or permits_target(target)) and not target.is_death and not target.is_queued_for_deletion() and (not is_instance_valid(target.hp_component) or not target.hp_component.is_death) and (not _claim_once or not _claimed.has(target.get_instance_id()))

## [param raw_share] 是否是原始容量分担；已减伤的致死代偿不再重复攻击方的同击附伤。
## 返回共享原命中去重账本、独立禁止二次转移的承伤分支。
func plant_transfer_branch(raw_share: bool) -> CombatHitScope:
	var branch:=CombatHitScope.new()
	branch.attacker_id=attacker_id
	branch.source_faction=source_faction
	branch.target_policy=target_policy
	branch.exclude_boss=exclude_boss
	branch.plant_impact=plant_impact
	branch.death_cause=death_cause
	branch.hit_tags=hit_tags
	branch._claim_once=_claim_once
	branch._claimed=_claimed
	branch.propagation=propagation
	branch.aura_explosion_protected=aura_explosion_protected
	branch.aura_explosion_paid=aura_explosion_paid
	branch.allow_plant_transfer=false
	branch.allow_zombie_transfer=allow_zombie_transfer
	branch.adjust_damage=adjust_damage if raw_share else Callable()
	branch.special_damage_multiplier=special_damage_multiplier
	branch.direct_health_loss=direct_health_loss
	branch.ignore_equipment=ignore_equipment
	branch.maximum_health_loss=maximum_health_loss
	return branch

## 创建仅携带实际范围伤害语义的独立命中。
static func for_area() -> CombatHitScope:
	var result:=CombatHitScope.new() # 保留普通死因。
	result.hit_tags=HitTag.AREA
	return result

## [param tags] 增加到本次派生份额的语义；共享实际承伤去重，保留所有已有命中属性。
func with_added_tags(tags: int) -> CombatHitScope:
	var branch:=CombatHitScope.new() # 新份额只改变语义，不改变同击权威。
	branch.attacker_id=attacker_id
	branch.source_faction=source_faction
	branch.target_policy=target_policy
	branch.exclude_boss=exclude_boss
	branch.plant_impact=plant_impact
	branch.death_cause=death_cause
	branch.hit_tags=hit_tags | tags
	branch.capture_reactions=capture_reactions
	branch.boss_damage_cap=boss_damage_cap
	branch.special_damage_multiplier=special_damage_multiplier
	branch._claim_once=_claim_once
	branch._claimed=_claimed
	branch.propagation=propagation
	branch.aura_explosion_protected=aura_explosion_protected
	branch.aura_explosion_paid=aura_explosion_paid
	branch.before_death=before_death
	branch.adjust_damage=adjust_damage
	branch.allow_plant_transfer=allow_plant_transfer
	branch.allow_zombie_transfer=allow_zombie_transfer
	branch.execute_fraction=execute_fraction
	branch.direct_health_loss=direct_health_loss
	branch.ignore_equipment=ignore_equipment
	branch.maximum_health_loss=maximum_health_loss
	return branch

## [param receipt] 实际命中回执及其代伤分支；只汇总实际损失，不以攻击量或血量差估算。
static func receipt_loss(receipt: Dictionary) -> int:
	var result: int=maxi(0,int(receipt.get("actual_loss",0))) # 原实际承伤者的损失。
	for child: Dictionary in receipt.get("transferred_hits",[]): # 其他真正承伤份额。
		result+=receipt_loss(child)
	return result
