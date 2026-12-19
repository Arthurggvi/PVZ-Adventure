## 一轮投掷的冻结来源。离手后沿用同一战场和词条，原株离场不撤销已发攻击。
extends RepeaterShotContext

## 与研究目录共用的技能位。
const Trait = preload("res://scripts/adventure/research/research_pepperpult_promotion_books.gd").Trait
## 统一受击免疫和状态登记入口。
const Effects = preload("res://scripts/adventure/adventure_plant_negative_effects.gd")
## 本轮离手时的词条组合，延迟储弹和每条弹道共享此值。
var traits: int = 0

## 返回此次落点向四周扩展的格数。默认3×3，热浪为5×5。
func splash_radius() -> int:
	return 2 if traits & Trait.HEAT_WAVE else 1

## 直击与溅射对实际承伤者 [param target] 施加本株已选的火系词条。致死命中在死亡通知前登记。
func apply_fire_traits(target: Character000Base) -> void:
	if not is_active():
		return
	if traits & Trait.PASSION:
		grant_burn(target, 2.0, self, false)
	if traits & Trait.FLASHOVER:
		Effects.apply(target, Effects.Kind.FLASHOVER, source_id, 0.0, 0.0, {"shot": self})
	if traits & Trait.GHOST_FIRE:
		Effects.apply(target, Effects.Kind.GHOST_FIRE, source_id, 0.0, 0.0, {"shot": self})
	if traits & Trait.WILDFIRE:
		Effects.apply(target, Effects.Kind.FIRE_SEED, source_id, 0.0, 0.0, {"shot": self})

## 将 [param duration] 秒原生灼烧交给 [param target]，回调强持 [param shot] 而不持有投手或子弹。
## [param additive] 由鬼烧和火种开启，热情沿用普通刷新。
static func grant_burn(target: Character000Base, duration: float, shot: RepeaterShotContext, additive: bool) -> void:
	Effects.apply(target, Effects.Kind.BURN, shot.source_id, duration, 0.0, {
		"add_duration": additive,
		"on_kill": func(casualty: Character000Base) -> void: shot.on_kill(casualty),
		"source_active": func() -> bool: return shot.is_active(),
	})
