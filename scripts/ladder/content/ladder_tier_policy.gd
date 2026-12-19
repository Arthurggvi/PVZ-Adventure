## 天梯等阶成长只使用现有五阶目录；源关卡的单物种覆盖继续作为等阶上限。
extends RefCounted
class_name LadderTierPolicy

## 等阶顺序沿用原生目录的稳定 ID。
const ORDER: Array[StringName] = [&"base", &"veteran", &"elite", &"tier4", &"tier5"]

## [param floor] 的初版难度档位；复杂战场的第一轮也不退化为全一阶。
static func weights(floor: LadderFloorDefinition) -> Dictionary[StringName, int]:
	var anchors: Array = [[1,1.0],[15,1.45],[16,1.85],[39,2.3],[40,2.8],[89,3.3],[90,3.8],[159,4.3],[160,4.8],[450,5.0]]
	var mean: float = 5.0
	for i: int in range(1, anchors.size()):
		if floor.number <= int(anchors[i][0]):
			var t: float = float(floor.number - int(anchors[i-1][0])) / float(int(anchors[i][0]) - int(anchors[i-1][0]))
			mean = lerpf(float(anchors[i-1][1]), float(anchors[i][1]), t)
			break
	var index: int = clampi(floori(mean) - 1, 0, 4)
	var upper: int = roundi((mean - floorf(mean)) * 100.0)
	var out: Dictionary[StringName, int] = {ORDER[index]: 100 - upper}
	if upper > 0 and index < 4:
		out[ORDER[index+1]] = upper
	return out

## [param desired] 为难度权重，[param original] 为单物种原生限制；将超限权重归入允许上限。
static func capped(desired: Dictionary[StringName, int], original: Dictionary) -> Dictionary[StringName, int]:
	var cap: int = -1 # 原配置允许的最高正权重阶级。
	for id: StringName in ORDER:
		if int(original.get(id, 0)) > 0:
			cap = ORDER.find(id)
	if cap < 0:
		return desired.duplicate()
	var result: Dictionary[StringName, int] = {} # 新池不修改源配置。
	for id: StringName in desired:
		var target: StringName = ORDER[mini(ORDER.find(id), cap)] # 所有目标均来自已知阶级。
		result[target] = int(result.get(target, 0)) + desired[id]
	return result
