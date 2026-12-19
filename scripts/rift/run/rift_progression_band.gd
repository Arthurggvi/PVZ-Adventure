## 数据驱动的进度阶梯选择。通过来源及三个进度下界匹配，最高优先级胜出。
extends Resource
class_name RiftProgressionBand

## 优先级在同一曲线中必须唯一，避免资源数组顺序改变结果。
@export var priority: int = 1
## any 或实际获取/战斗来源。
@export var source: String = "any"
## 生效的进度下界；房间从1开始、等级从0开始。
@export var first_floor: int = 1
@export var first_room: int = 1
@export var first_level: int = 0
## 当前进度点的可选领域覆盖；未指定的领域继承其他匹配段。
@export var profile: RiftProgressionProfile

## [param catalog] 当前权威构筑。所有参数由实际执行模块消费。
func is_valid(catalog: RiftBuildCatalog) -> bool:
	return priority > 0 and source in RiftProgressionRules.SOURCES and first_floor >= 1 and first_room >= 1 and first_room <= RiftRunRules.ROOMS_PER_FLOOR + 1 and first_level >= 0 and profile != null and profile.is_valid(catalog)

## [param floor_index]、[param room_index]、[param level]、[param channel] 当前局进度与明确来源。
func matches(floor_index: int,room_index: int,level: int,channel: String) -> bool:
	return (source == "any" or source == channel) and floor_index >= first_floor and room_index >= first_room and level >= first_level
