## 基座实例物理槽位合法性；抽取统一由稀有度池处理，不修正战场成本或攻速。
extends RefCounted
class_name RiftBaseTraits

## 所有射击基座的固定抽取区间。
const MIN_SLOTS: int = 1
const MAX_SLOTS: int = 4

## [param base] 静态定义；有发射位才具有弹槽。
static func shoots(base: Dictionary) -> bool:
	return not base.get("emission_sites", []).is_empty()

## [param base] 静态定义；[param value] JSON 读入的实例槽数。
static func valid_slots(base: Dictionary, value: Variant) -> bool:
	return PlantCardInstance.is_nonnegative_integer(value) and (int(value) >= MIN_SLOTS and int(value) <= MAX_SLOTS if shoots(base) else int(value) == 0)
