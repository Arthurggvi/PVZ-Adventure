## 家园独立场景的唯一导航入口；不持有模型或档案引用。
extends RefCounted
class_name HomeEntry

## 正式家园场景路径，仅在点击建筑时读取。
const HOME := "res://scenes/home/home.tscn"
## 家园唯一允许的来源和返回地点。
const TOWN := "res://scenes/main/01StartMenuCoastal.tscn"

## [param transition] 为当前主城的共享切场器；返回请求是否被接纳。
static func open_home(transition: Node) -> bool:
	if transition == null or transition.busy or not AdventureToolbarFeatures.can_open_home():
		return false
	var source: Node = transition.get_tree().current_scene # 必须来自正式主城。
	if not is_instance_valid(source) or source.scene_file_path != TOWN:
		return false
	var permit: RefCounted = (load("res://scripts/adventure/tutorial/journey_route_permit.gd") as Script).new(source)
	return transition.change_scene(HOME, Callable(), PackedStringArray(), 0.0, true, {}, permit.guard_for(HOME))

## [param transition] 为家园自己的共享切场器；失败保留当前场景。
static func return_to_town(transition: Node) -> bool:
	if transition == null or transition.busy:
		return false
	var source: Node = transition.get_tree().current_scene
	if is_instance_valid(source) and source.scene_file_path in [AdventureSession.MAP_SCENE, "res://scenes/adventure/wonderland_map.tscn"] and Global.save_service.is_current_profile_loaded():
		var permit: RefCounted = (load("res://scripts/adventure/tutorial/journey_route_permit.gd") as Script).new(source)
		return transition.change_scene(TOWN, Callable(), PackedStringArray(), 0.0, true, {}, permit.guard_for(TOWN))
	# 家园预览或档案故障时必须能安全返回城镇，不要求经济事务成功。
	return transition.change_scene(TOWN)
