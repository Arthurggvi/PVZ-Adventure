## 等级阈值、保底容量与奖励资格；不接触敌军或战场。
extends Resource
class_name RiftLevelCurve

## 首级增量及后续每级增量的递增量。
@export var first_xp: int=40
@export var xp_step: int=20
## 前两级每级1点；其后每级2点。
@export var early_levels: int=2
@export var early_capacity: int=1
@export var later_capacity: int=2
## 扩军及投资资格。
@export var expansion_id: String="capacity"
@export var expansion_first_level: int=2
@export var income_id: String="income"
@export var income_cap: int=75
@export var income_step: int=25
## 技术整数边界。
const MAX_LEVEL: int=100000

## [param rewards] 奖励表；确保至少三项合法选择。
func is_valid(rewards: Dictionary) -> bool:
	return first_xp>0 and xp_step>0 and early_levels>=0 and early_capacity>=0 and later_capacity>=0 and expansion_first_level==2 and income_step>0 and income_cap>=income_step and income_cap%income_step==0 and rewards.size()>=4 and rewards.has(expansion_id) and rewards.has(income_id) and expansion_id!=income_id

## [param level] 目标等级。累计阈值；越界返回-1。
func threshold(level: int) -> int:
	if level<1 or level>MAX_LEVEL:
		return -1
	var value: float=float(first_xp)*level+float(xp_step)*level*(level-1)*0.5
	return int(value) if value<=PlantCardInstance.MAX_JSON_INTEGER else -1

## [param level] 即将领取的等级；成功选择后提交保底容量。
func capacity_gain(level: int) -> int:
	return early_capacity if level<=early_levels else later_capacity

## [param ids] 奖励身份，[param level] 目标等级，[param income] 已叠加收入。
func eligible(ids: Array,level: int,income: int) -> Array:
	var result: Array=ids.duplicate() # 不修改配置。
	if level<expansion_first_level:
		result.erase(expansion_id)
	if income+income_step>income_cap:
		result.erase(income_id)
	return result
