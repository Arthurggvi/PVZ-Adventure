## 救主独立遭遇的分身生命、行动和安乐光柱参数。
extends Resource

## 二阶段每个成员的独立满血。
@export var split_member_hp: int = 10000
## 两个阶段的祈祷行动间隔统一减少的动作秒数。
@export_range(0.0, 5.9, 0.1) var prayer_interval_reduction: float = 0.0
## 安乐的光柱对植物施加的灼烧战斗秒数。0 时只执行原生转化。
@export_range(0.0, 30.0, 0.1) var peace_burn_seconds: float = 0.0

## 检查血量及计时参数，保证每个阶段都有正的行动间隔。
func is_valid() -> bool:
	return split_member_hp > 0 and prayer_interval_reduction >= 0.0 and prayer_interval_reduction < 6.0 \
		and is_finite(peace_burn_seconds) and peace_burn_seconds >= 0.0
