## 树脂弹的类型化离手快照；通过原生 AttackSource 随相位储弹及地面弹道传递。
extends RepeaterShotContext

const Rules = preload("res://scripts/adventure/research/sapfling_promotion_rules.gd")
## 冻结配方；地面管理器不会重新读取母株或技能书。
var resin: Rules

## 使用共享发射捕获填充实际战场身份、来源及原生攻击上下文。
static func capture(plant: Plant000Base, recipe: Rules) -> RepeaterShotContext:
	var shot = new() # 由原有来源捕获统一完成战局校验。
	shot.resin = recipe.snapshot() as Rules
	return RepeaterShotContext.from_plant(plant, shot)
