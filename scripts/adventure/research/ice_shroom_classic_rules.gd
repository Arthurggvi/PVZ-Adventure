## 原版寒冰菇的逐目标资格及两个并行时钟，只用于本植物。
extends RefCounted

## 普通、已寒冷和水中目标的原版厘秒参数。
const CHILL_SECONDS: float = 20.0
const WATER_FREEZE_SECONDS: float = 3.0
const MEAN_FREEZE_SECONDS: float = 5.0
const FREEZE_DAMAGE: int = 20

## 真实寒冷资格：矿工未完成出土、雪橇及冰车完全免疫，其他自定义免疫照常。
static func can_chill(zombie: Zombie000Base) -> bool:
	if zombie.is_body_up_from_ground or not zombie.can_receive_negative_effects() or not zombie.can_receive_cold():
		return false
	return zombie.curr_be_attack_status != Zombie000Base.E_BeAttackStatusZombie.IsDraggedUnder

## 仅减速的阶段不扣20点冻伤，也不会创建地面冰块。
static func can_freeze(zombie: Zombie000Base) -> bool:
	if not can_chill(zombie) or not zombie.can_cold_freeze():
		return false
	if zombie.curr_be_attack_status in [Zombie000Base.E_BeAttackStatusZombie.IsJump,
			Zombie000Base.E_BeAttackStatusZombie.IsSky, Zombie000Base.E_BeAttackStatusZombie.IsJumpInPool]:
		# 蹦极到达地面后可以冻结；落地前、抓取与离场不可以。
		if not zombie is Zombie021Bungi:
			return false
	if zombie is Zombie021Bungi:
		return zombie.is_drop_end and not zombie.is_grab and not zombie._is_raising
	if zombie is Zombie016Jackbox and zombie.is_pop:
		return false
	return not zombie.is_native_airborne()

## [param cold] 是施放前的寒冷状态，不把本次刚授予的减速误判为再次冻结。
static func freeze_seconds(zombie: Zombie000Base, cold: bool) -> float:
	if zombie.is_swimming:
		return WATER_FREEZE_SECONDS
	return float(randi_range(300,400) if cold else randi_range(400,600)) / 100.0

## 仅统计实际普通寒冷或深寒，不将冻结值这一新增移速机制算作原版寒冷。
static func already_chilled(zombie: Zombie000Base) -> bool:
	return zombie.has_stored_freeze() or zombie.raw_cold_rate() < 1.0
