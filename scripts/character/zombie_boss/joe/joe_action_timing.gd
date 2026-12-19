## 乔四招时间与镜头事件，不包含资源或战斗调度。
extends RefCounted

## 四个已批准演出的完整秒数，包含起手、持续阶段和收势。
const DURATIONS: Dictionary = {&"stellar": 27.0, &"summon": 5.6, &"boundary": 20.1, &"voltage": 5.65}
## 精确事件时刻；演出本身不赋予伤害、阳光消耗、减伤或眩晕状态。
const CUES: Dictionary = {
	&"stellar": [[2.0, &"stellar_birth"], [22.0, &"stellar_burst"]],
	&"summon": [[0.9, &"summon_release"], [2.02, &"summon_land_1"], [2.18, &"summon_land_2"], [2.36, &"summon_land_3"], [2.54, &"summon_land_4"]],
	&"boundary": [[1.5, &"boundary_raise"], [16.5, &"boundary_break"], [17.46, &"boundary_clear"]],
	&"voltage": [[0.96, &"voltage_release"], [1.295, &"voltage_hit_1"], [1.625, &"voltage_hit_2"], [1.915, &"voltage_hit_3"], [2.185, &"voltage_hit_4"], [2.445, &"voltage_hit_5"]]}

## [param cue] 只在事件越界时触发原生镜头短震，不改变镜头缩放或持续占用镜头。
static func shake(host: Node, cue: StringName) -> void:
	var strength: float = 16.0 if cue == &"stellar_burst" else (7.0 if String(cue).begins_with("summon_land_") or String(cue).begins_with("voltage_hit_") else 0.0) # 世界像素震幅。
	var game: Node = Global.main_game # 仅影响本角色所在的正式战场。
	if strength <= 0.0 or not is_instance_valid(game) or not game.is_ancestor_of(host):
		return
	var camera: Node = game.get_node_or_null("Camera2D") # 既有一次性镜头接口。
	if camera != null and camera.has_method("shake_once"):
		camera.call("shake_once", Vector2(strength, strength * 0.6), 0.22, 9.0)


## 返回第[param index]行原落地时刻；前四路不变，额外道路沿同一错拍延续。
static func summon_land_time(index: int) -> float:
	return float(CUES[&"summon"][index + 1][0]) if index < 4 else 2.54 + 0.18 * float(index - 3)

## [param action]沿原事件表；仅召唤按[param rows]实际道路数增加同型落地事件。
static func events(action: StringName, rows: int) -> Array:
	if action != &"summon": return CUES[action]
	var result: Array = [[0.9, &"summon_release"]] # 与原四路相同的释放时刻。
	for index: int in rows: # 每条合法道路只有一名真演员与一次落地。
		result.append([summon_land_time(index), StringName("summon_land_%d" % (index + 1))])
	return result
