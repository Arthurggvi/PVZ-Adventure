## 原生电压释放与接管横扫共用植物眩晕和真实伤害入口。
extends RefCounted

## 电压的原生眩晕时长，单位为战斗秒。
const STUN_SECONDS: float = 2.0

## 由 [param boss] 命中 [param plant]，原生结算 [param stun_seconds] 秒眩晕与 [param damage] 点真实伤害。
## 返回植物是否接纳了眩晕。
static func hit(boss: ZB000Base, plant: Plant000Base, damage: int, stun_seconds: float = STUN_SECONDS) -> bool:
	if not is_instance_valid(boss) or boss.is_death or not is_instance_valid(plant) or plant.is_death:
		return false
	var stunned: bool = AdventurePlantNegativeEffects.apply(plant, AdventurePlantNegativeEffects.Kind.STUN,
		boss.get_instance_id(), stun_seconds) # 两种效果独立遵循原生免疫。
	if damage > 0 and is_instance_valid(plant) and not plant.is_death:
		plant.be_hit_from(damage, boss, BulletRegistry.AttackMode.Real, true, false)
	return stunned

static func drain(game:MainGameManager,requested:int)->int:
	if not is_instance_valid(game) or not is_instance_valid(game.card_manager):return 0
	var slot:CardSlotBattle=game.card_manager.card_slot_battle
	if not is_instance_valid(slot):return 0
	var amount:int=mini(requested,maxi(0,int(slot.sun_value)))
	if amount>0:slot.sun_value=int(slot.sun_value)-amount
	return amount

