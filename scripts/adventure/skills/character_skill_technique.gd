## 角色新技能的效果适配器。通过现有战场接口结算，无角色 ID 分支或独立的状态系统。
extends CharacterSkillEffect
class_name CharacterSkillTechnique

## 周期斩击只在实际激活这个被动时加载，启动和其他角色不会加载专属世界表现。
const CLEAVE_PATH: String = "res://scripts/adventure/skills/unemployed_reaper_periodic_cleave.gd"

## 该主动技能通过的战斗机制。
var mechanic: CharacterSkillRoster.Effect
## 该技能等级对应的效果值，单位由机制决定。
var amount: float

## [param context] 仍属于可操作战斗时允许尝试施放，最终命中由效果判定。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active()

## 在 [param context] 同步提交本等级效果；有实质变化才消耗主动冷却。
func execute(context: CharacterSkillContext) -> bool:
	return apply(context, mechanic, amount)

## 在 [param context] 按 [param effect] 与 [param value] 执行已学主动或被动。
## 连续阶段、失效战斗与未实际改变战场的效果均返回 false。
static func apply(context: CharacterSkillContext, effect: CharacterSkillRoster.Effect, value: float) -> bool:
	if context == null or not context.is_active() or value <= 0.0:
		return false
	match effect:
		CharacterSkillRoster.Effect.SUN:
			return _add_sun(context, roundi(value))
		CharacterSkillRoster.Effect.CARD_REFRESH:
			return _refresh_cards(context, 1.0 - value / 100.0)
		CharacterSkillRoster.Effect.HEAL:
			return _heal_plants(context, roundi(value))
		CharacterSkillRoster.Effect.PLANT_REGENERATION:
			return context.game.character_skill_runtime.regenerate_plants(context, value / 100.0)
		CharacterSkillRoster.Effect.EVE_TWIN_STAR:
			var meteor: Script = load("res://scripts/adventure/skills/eve_meteor_cast.gd") # 周期被动仅在实际兑现时加载。
			return bool(meteor.call("launch", context, 1, roundi(value), 0.0, true))
		CharacterSkillRoster.Effect.SLOW:
			return _slow(context, value)
		CharacterSkillRoster.Effect.FRONT_HIT, CharacterSkillRoster.Effect.FIELD_HIT:
			return _hit(context, roundi(value), effect == CharacterSkillRoster.Effect.FRONT_HIT)
		CharacterSkillRoster.Effect.VERTICAL_CLEAVE:
			var cleave := load(CLEAVE_PATH) as GDScript # 被动独立处理实际三格与短刀演出。
			return bool(cleave.call(&"apply", context, roundi(value)))
	return false

## 将 [param amount_sun] 阳光直接结算到 [param context] 的标准卡槽。
## 使用传送带等无阳光余额的玩法无法提交阳光效果。
static func _add_sun(context: CharacterSkillContext, amount_sun: int) -> bool:
	var slot: CardSlotBattle = context.sun_slots() # 复用费用可用性刷新的权威余额。
	if slot == null:
		return false
	slot.sun_value += amount_sun
	return true

## 将 [param context] 现有出战卡的剩余冷却乘以 [param ratio]；0 会结束当前冷却。
static func _refresh_cards(context: CharacterSkillContext, ratio: float) -> bool:
	if not is_instance_valid(context.game.card_slot_root):
		return false
	var changed: bool = false # 只有确实加速至少一卡才算提交。
	for card: Card in context.game.card_slot_root.curr_cards: # 保持与战场实际出战名单一致。
		if is_instance_valid(card) and not card.is_queued_for_deletion() and card.card_context == Card.CardContext.Battle:
			changed = card.adventure_multiply_remaining_cooldown(ratio) or changed
	return changed

## 以 [param health] 恢复 [param context] 各种植层和伴生层的存活植物。多格单位只处理一次。
static func _heal_plants(context: CharacterSkillContext, health: int) -> bool:
	var changed: bool = false # 满血植物不算实际治疗。
	for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(context): # 同一血池只处理一次。
		if is_instance_valid(plant) and not plant.is_death and not plant.is_queued_for_deletion() \
				and is_instance_valid(plant.hp_component):
			changed = plant.hp_component.heal(health) > 0 or changed
	return changed

## 返回 [param context] 内已进入棋盘且可被袭击的普通敌人。
static func _board_enemies(context: CharacterSkillContext) -> Array[Character000Base]:
	var targets: Array[Character000Base] = [] # 排除仍在盘外等待入场的僵尸。
	var bounds: Rect2 = BoardQueries.bounds(context.board.cells()) # 依据现行布局，兼容稀疏与移动地块。
	for target: Character000Base in context.hostile_targets(false): # Boss 和设施不进入新技能的普通敌人范围。
		var x: float = target.global_position.x # 使用脚点判定，跨行及斜坡不影响横向边界。
		if x >= bounds.position.x and x <= bounds.end.x and ElectricPeaFlightQuery.can_hit(target):
			targets.append(target)
	return targets

## 对 [param context] 的普通敌人施加 [param seconds] 游戏秒减速，沿用寒冷抗性和深寒状态。
static func _slow(context: CharacterSkillContext, seconds: float) -> bool:
	var changed: bool = false # 免疫对象不计为成功控制。
	for target: Character000Base in _board_enemies(context): # 通过控制网关复核受击资格。
		changed = CharacterSkillControlGateway.apply_slow(context, target as Zombie000Base, seconds) or changed
	return changed

## 在 [param context] 结算 [param damage] 基础伤害；[param front_only] 限制为每行领头敌人。
## 通过现有护甲、保护者和伤害回执判定真实命中，同一实际承伤者每次只算一次。
static func _hit(context: CharacterSkillContext, damage: int, front_only: bool) -> bool:
	var targets: Array[Character000Base] = _board_enemies(context) # 这是当前施放的临时目标快照。
	if front_only:
		var front: Dictionary[int, Character000Base] = {} # 按当前逻辑行选最接近屋子的普通敌人。
		for zombie: Character000Base in targets: # 选目标时还未修改血量。
			var leader: Character000Base = front.get(zombie.lane) # 该行暂存的领头敌人。
			if leader == null or zombie.global_position.x < leader.global_position.x:
				front[zombie.lane] = zombie
		targets.assign(front.values())
	var scope := CombatHitScope.new() # 复用命中范围记录，多个目标转伤时也不会重复穿透。
	var receipt: Dictionary = {} # 每次命中写入当前真实承伤信息。
	var changed: bool = false # 空场、全免疫及阶段切换不会强行消耗冷却。
	for target: Character000Base in targets: # 先前命中的同步回调可能已移除后续目标。
		if not CharacterSkillTargetQuery.is_valid_hostile(context, target):
			continue
		receipt.clear()
		target.be_attacked_bullet(damage, BulletRegistry.AttackMode.Norm, true, false, 0, -1, receipt, scope)
		changed = int(receipt.get("actual_loss", 0)) > 0 or changed
	return changed
