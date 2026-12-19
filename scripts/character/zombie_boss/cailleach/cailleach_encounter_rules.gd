## 凯莱赫的原生遭遇参数，继续使用原有的施法、处决和地形沉降。
extends Resource

## 当前遭遇二阶段的常驻减伤比例。
@export_range(0.0, 1.0, 0.01) var phase_two_damage_reduction: float = 0.0
## 凯莱赫施加的冰壳耐久。0 表示使用原生冰壳耐久。
@export_range(0, 100000, 1) var ice_shell_hp: int = 0
## 每批极光在当前动作的原有数量上增加的枚数，包含退场。
@export_range(0, 30, 1) var aurora_bonus: int = 0
## 满悲寒或冻结任一状态存在时，「安息吧」就可进入行动池。
@export var rest_either_status: bool = false

## 校验资源参数，拒绝无效减伤、冰壳耐久和落星数。
func is_valid() -> bool:
	return phase_two_damage_reduction >= 0.0 and phase_two_damage_reduction <= 1.0 \
		and ice_shell_hp >= 0 and ice_shell_hp <= 100000 and aurora_bonus >= 0 and aurora_bonus <= 30
