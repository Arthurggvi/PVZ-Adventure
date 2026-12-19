## 攻击物理语义独立于节点继承、弹种编号和防具伤害类型。
extends RefCounted
class_name AttackInteraction

## 实体弹、传播效果和直接攻击共用相同的障碍查询。
enum Kind { PROJECTILE, PROPAGATION, DIRECT }

## 拦截所有实体弹，包括抛射弹。
const PROJECTILE: int = 1
## 拦截不能继续穿过目标的攻击。
const NON_PENETRATING: int = 2
## 实体地形拦截所有经过其空间的攻击。
const TERRAIN: int = 4
## 只拦截平射实体弹，喷雾即使沿直线传播也不属于这一类。
const LINEAR_PROJECTILE: int = 8
## 可组合的全部阻挡条件，也供未指定类型的几何查询使用。
const ALL: int = PROJECTILE | NON_PENETRATING | TERRAIN | LINEAR_PROJECTILE

## 根据 [param kind] 和 [param linear_flight] 所示的实际弹道返回可拦截本次攻击的条件。
## [param penetrates] 表示能否穿过目标，与防具伤害类型无关。
static func blocking_mask(kind: Kind, penetrates: bool, linear_flight: bool = true) -> int:
	var mask: int = TERRAIN # 所有攻击都保留实体地形判定。
	if kind == Kind.PROJECTILE:
		mask |= PROJECTILE
		if linear_flight:
			mask |= LINEAR_PROJECTILE
	if not penetrates:
		mask |= NON_PENETRATING
	return mask

## [param obstacle_mask] 中任一条件匹配 [param attack_mask] 即可拦截。
static func blocks(obstacle_mask: int, attack_mask: int) -> bool:
	return (obstacle_mask & attack_mask) != 0
