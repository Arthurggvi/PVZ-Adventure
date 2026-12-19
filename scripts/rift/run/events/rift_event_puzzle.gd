## 可观察的谜题；答案由房间种子决定，界面只取得线索，不取得答案/奖励。
extends RefCounted
class_name RiftEventPuzzle

## [param state] 当前房间；稳定洗牌，不用全局随机。
static func roles(state: RiftRunState) -> Array[int]:
	var pool: Array[int]=[0,1,2]
	var result: Array[int]=[]
	var rng: RandomNumberGenerator=RiftRandom.stream(int(state.data.seed),RiftRunFlow.action_scope(state,"event:puzzle"))
	while not pool.is_empty():
		result.append(pool.pop_at(rng.randi_range(0,pool.size()-1)))
	return result

## [param state] 当前房间，[param kind] 谜题类型；只给玩家可观察信息。
static func clues(state: RiftRunState,kind: String) -> String:
	if kind.is_empty():
		return ""
	var order: Array[int]=roles(state)
	var names: Array[String]=["A","B","C"]
	if kind=="clock":
		var lines: PackedStringArray=[]
		for index: int in 3:
			lines.append("%s门：%s"%[names[index],["秒针向前走动","秒针向后走动","秒针纹丝不动"][order[index]]])
		return "\n".join(lines)
	var a: String=names[order.find(0)]
	var b: String=names[order.find(1)]
	var c: String=names[order.find(2)]
	var lines: PackedStringArray=["%s箱：宝物不在%s箱。"%[a,a],"%s箱：宝物在%s箱。"%[b,a],"%s箱：宝物不在%s箱。"%[c,c]]
	lines.sort()
	return "\n".join(lines)

## [param state] 当前房间，[param choice] 门或箱选择。两类谜题的角色2都是唯一解。
static func correct(state: RiftRunState,choice: String) -> bool:
	return choice in ["door0","door1","door2"] and roles(state)[int(choice.substr(4))]==2
