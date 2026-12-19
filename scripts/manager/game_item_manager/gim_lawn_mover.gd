extends Node
class_name GIM_LawnMover

@onready var game_item_manager: GameItemManager = %GameItemManager

## 小推车类型
enum E_LawnMoverType{
	LawnMover,
	PoolCleaner,
	RoofCleaner,
}

## 小推车场景
const LawnMoverScenePaths = {
	E_LawnMoverType.LawnMover : "res://scenes/item/game_scenes_item/lawn_mover/lawn_mower.tscn",
	E_LawnMoverType.PoolCleaner : "res://scenes/item/game_scenes_item/lawn_mover/pool_cleaner.tscn",
	E_LawnMoverType.RoofCleaner : "res://scenes/item/game_scenes_item/lawn_mover/roof_cleaner.tscn"
}

## Cache only the mower types instantiated by this battle manager.
var _mower_scenes: Dictionary[E_LawnMoverType, PackedScene] = {}

@onready var lawn_movers: Node2D = %LawnMovers
## 小推车生成的全局x位置
@export var GlobalXLawnMover:float = 20
var all_lawn_movers_type:Array = []
var all_lawn_movers_global_pos:Array[Vector2] = []
var all_lawn_movers:Array[LawnMover] = []

## 本局固定小推车开关；新补充的车继承此状态，不写入存档。
var cheat_fixed_enabled: bool = false

var game_scene:MainSceneRegistry.MainScenes

func _ready() -> void:
	game_scene = game_item_manager.game_para.game_sences
	## 补充小推车
	EventBus.subscribe("replenish_lawn_mover", replenish_lawn_mover)

## 初始化小推车
func init_lawn_movers() -> void:
	if game_item_manager.game_para.save_game_data_main_game != null :
		create_all_lawn_movers(game_item_manager.game_para.save_game_data_main_game.lawn_mover_manager_data["is_has_all_lawn_mover"])
	else:
		create_all_lawn_movers()

## 生成所有的小推车
func create_all_lawn_movers(is_has_all_lawn_mover:Array=[]):
	if not game_item_manager.game_para.is_lawn_mover:
		return
	all_lawn_movers_type.clear()
	for lane: BoardLaneDefinition in game_item_manager.main_game.board.lanes: # 攻击行的清洁车协议。
		all_lawn_movers_type.append(lane.mower_kind)

	print("创建小推车, 小推车类型", all_lawn_movers_type)
	assert(game_item_manager.main_game.zombie_manager.all_zombie_rows.size() == all_lawn_movers_type.size(), "小推车数量与僵尸行数量不一致")
	for lane in range(all_lawn_movers_type.size()):
		var zombie_row:ZombieRow = game_item_manager.main_game.zombie_manager.all_zombie_rows[lane]
		var global_pos_lawn_mover:Vector2 = Vector2(GlobalXLawnMover, zombie_row.zombie_create_position.global_position.y)
		if game_item_manager.main_game.board.definition != null:
			global_pos_lawn_mover = game_item_manager.main_game.to_global(game_item_manager.main_game.board.lanes[lane].mower_position)
		all_lawn_movers_global_pos.append(global_pos_lawn_mover)
		var new_lawn_mover:LawnMover
		if is_has_all_lawn_mover.is_empty() or (lane < is_has_all_lawn_mover.size() and is_has_all_lawn_mover[lane] == true):
			new_lawn_mover = create_lawn_mover(lane, all_lawn_movers_type[lane], all_lawn_movers_global_pos[lane])
		else:
			new_lawn_mover = null
		all_lawn_movers.append(new_lawn_mover)

## 补充小推车
func replenish_lawn_mover():
	if not game_item_manager.game_para.is_lawn_mover:
		return
	if all_lawn_movers.is_empty():
		create_all_lawn_movers()
	else:
		# 按行检查原位可用小推车；被碾压但尚未释放的车也需要补充。
		for i in range(all_lawn_movers.size()):
			if not game_item_manager.main_game.zombie_manager.is_lane_open(i):
				continue
			if is_instance_valid(all_lawn_movers[i]) and not all_lawn_movers[i].is_queued_for_deletion() \
				and not all_lawn_movers[i].is_destroyed and not all_lawn_movers[i].is_moving:
				continue
			else:
				# 本行新补充的小推车，替换旧引用；视觉残留不参与管理器登记。
				var new_lawn_mover = create_lawn_mover(i, all_lawn_movers_type[i], all_lawn_movers_global_pos[i])
				all_lawn_movers[i] = new_lawn_mover

## 按 [param enabled] 切换场上所有存活小推车的固定状态，包括已启动且被补车替换登记的旧车。
func set_cheat_fixed(enabled: bool) -> void:
	cheat_fixed_enabled = enabled
	for child: Node in lawn_movers.get_children(): # 直接遍历容器，覆盖仍在场上的已启动车辆。
		var mower: LawnMover = child as LawnMover # 压扁后的纯视觉残留不受开关影响。
		if mower != null and not mower.is_destroyed and not mower.is_queued_for_deletion():
			mower.set_cheat_fixed(enabled)

## 撤掉 [param lane] 上的清洁车及其补车点。
func retire_last_lane(lane: int) -> void:
	if lane != all_lawn_movers.size() - 1 or lane < 0:
		return
	for child: Node in lawn_movers.get_children(): # 已出发的清洁车也属于失去的格带。
		var mower := child as LawnMover # 纯视觉残影无行登记。
		if mower != null and mower.lane == lane:
			mower.queue_free()
	all_lawn_movers.pop_back()
	all_lawn_movers_type.pop_back()
	all_lawn_movers_global_pos.pop_back()

## 补车点随战场下降 [param descent] 世界像素，演出期间也可为保留行补车。
func lower_spawn_positions(descent: float) -> void:
	for index: int in range(all_lawn_movers_global_pos.size()): # 补车计算使用实时世界坐标。
		all_lawn_movers_global_pos[index].y += descent

## 生成一个小推车
func create_lawn_mover(lane:int, lawn_mover_type:E_LawnMoverType, global_pos:Vector2)->LawnMover:
	if not game_item_manager.game_para.is_lawn_mover:
		return null
	if not _mower_scenes.has(lawn_mover_type):
		_mower_scenes[lawn_mover_type] = load(LawnMoverScenePaths[lawn_mover_type]) as PackedScene
	var new_lawn_mover:LawnMover = _mower_scenes[lawn_mover_type].instantiate()
	new_lawn_mover.lane = lane
	new_lawn_mover.cheat_fixed_enabled = cheat_fixed_enabled
	new_lawn_mover.started.connect(
			game_item_manager.main_game.zombie_manager.zombie_wave_manager.record_mower_started)
	new_lawn_mover.z_index = lane * 50 + 40
	## 由于在ready中会检测屋顶，使用全局位置，因此在add_child之前修改其局部位置
	new_lawn_mover.position = global_pos - lawn_movers.global_position
	lawn_movers.add_child(new_lawn_mover)
	lawn_mover_appear(new_lawn_mover)
	return new_lawn_mover

## 小推车出现动画。[param lawn_mover] 为新生成的车，动画随该车销毁自动取消。
func lawn_mover_appear(lawn_mover:Node2D):
	# 滑入动画的最终局部横坐标。
	var pos_x = lawn_mover.position.x
	lawn_mover.position.x -= 100
	# 绑定车节点而非管理器，避免被碾压后继续写入已释放对象。
	var tween:Tween = lawn_mover.create_tween()
	tween.tween_property(lawn_mover, "position:x", pos_x, 0.5)

func get_save_game_data_lawn_mover_manager()->Dictionary:
	# 保存各行是否仍有未启动、未销毁的小推车。
	var save_game_data_lawn_mover:Dictionary = {}
	# 与行号对应的可用状态列表，不包含压扁后的视觉副本。
	var is_has_all_lawn_mover:Array[bool] = []
	# 当前检查的行号；待删除的原车即使引用有效也不能存为可用。
	for i in range(all_lawn_movers.size()):
		if is_instance_valid(all_lawn_movers[i]) and not all_lawn_movers[i].is_queued_for_deletion() \
			and not all_lawn_movers[i].is_destroyed and not all_lawn_movers[i].is_moving:
			is_has_all_lawn_mover.append(true)
		else:
			is_has_all_lawn_mover.append(false)
	save_game_data_lawn_mover["is_has_all_lawn_mover"] = is_has_all_lawn_mover
	return save_game_data_lawn_mover
