## 海滨家园的常驻园丁。站在实际地坪上歇脚、散步、触碰家具，并沿已接通的房门或楼梯串门。
class_name HomeResident
extends Node3D

## 实际跨过门槛、楼口或被放进另一间房时发出，[param id] 为此刻脚下的房间。
signal room_changed(id: StringName)
## 当前要去的家具、正在使用的部位或起身状态发生变化，刷新玩家可用的指令。
signal furniture_changed

## 居民使用的正式外观，位置原点在鞋底。
const FARMER := preload("res://scenes/home/character/default_farmer.tscn")
## 在真实墙脚和摆件之间寻找脚下路线。
const Navigation = preload("res://scripts/home/character/home_resident_navigation.gd")
## 家具尺寸、接触面及实际设备联动。
const Furniture = preload("res://scripts/home/world/home_resident_furniture.gd")
## 单次转身、入座或接触的连续驱动。
const Visit = preload("res://scripts/home/character/home_resident_visit.gd")
## 房间原有的屏幕播放器。
const Media = preload("res://scripts/home/world/home_furniture_media.gd")
## 家具带动时才把碰撞和有限行程的关节挂到正式骨架。
const Ragdoll = preload("res://scripts/home/character/home_resident_ragdoll.gd")
## 从家具实际碰到身体的一点短暂散开的卡通反馈。
const HitBurst = preload("res://scripts/home/character/home_hit_burst.gd")
## 与原地 Walk 步幅相配的位移速度，单位米每秒。
const WALK_SPEED := .50625
## 行走时复查临时挪动过的物件的间隔，单位秒。
const OBSTACLE_INTERVAL := .20
## 首次进入时朝客厅前侧站立，若被已有家具占用则选附近的净空。
const START := Vector3(-.95, 0, .78)
## 区分室内路线与门槛、梯段等不能横向离开的专用通路。
enum Activity { IDLE, WALK, PASSAGE, FURNITURE }

## 由脚下的实际位置决定，提供给房间显隐与投掷物命中判断。
var room_id := HomeStarterLayout.LIVING_ID
## 当前住户所在的家园场景。
var _world: HomeStarterWorld
## 用于把建筑米制坐标转换成世界位置的地坪原点。
var _house: Node3D
## 接收房间切换显隐通知的当前房间。
var _room_node: Node3D
## 美术实例独自管理面部材质及动作。
var _visual: HomeCharacterVisual
## 原模型的蒙皮骨架，物理、跟拍与点选均使用这一实例。
var _skeleton: Skeleton3D
## 骨骼修改器解算后的胸口，跟拍时能随园丁坐低、侧身和躺下。
var _chest_anchor: BoneAttachment3D
## 一次家具手势或随后的失衡与起身才拥有这个修改器。
var _ragdoll: Ragdoll
## 当前家园会话独有的寻路器。
var _nav: Navigation
## 用一只单次计时器安排长待机和短暂让路，歇脚时无需逐帧执行 AI。
var _alarm := Timer.new()
## 自主选择行动的随机源，不消耗其他游戏模式的随机序列。
var _rng := RandomNumberGenerator.new()
## 正在执行的地坪或过门行动。
var _activity := Activity.IDLE
## 当前连续的建筑坐标路径。
var _path := PackedVector3Array()
## 下一个要实际走到的路径点。
var _index := 0
## 距离下一次查验家具实际位置的秒数。
var _check_in := 0.0
## 只在新家具占据了脚下时允许从其包络走出。
var _escaping := false
## 正在靠近的已摆件；不持有任何存档或经济事务。
var _interest: HomeInteractable
## 已约定的实物部位。寻路成功后才建立，起身或被中断后即释放。
var _visit: Visit
## 玩家明确指定的目的家具，跨门、上楼与从上一个座位起身时保留。
var _order: HomeInteractable
## 玩家为该家具选择的动作，如同一台电视的观看或拍打。
var _order_kind: StringName
## 由家园持有的屏幕与种植事务，居民只在接触时借用。
var _media: Media
## 使用主档中同一盆植物的浇水资格和生长状态。
var _planting: HomePlantingFlow
## 当前串门使用的扩建标识；普通散步时为空。
var _gate: StringName
## 当前连接两端中出发的一间，受阻时沿原路返回。
var _origin_room: StringName
## 走出门槛或梯段后应抵达的房间。
var _goal_room: StringName
## 已核对过的门槛或楼梯中心线。
var _passage := PackedVector3Array()
## 踏入楼梯时的真实结构样式。
var _stair_style: StringName
## 返回已走过的通路期间，若两端均受阻便停下来让路。
var _retreating := false
## 编辑和运镜期间停住自主行动。
var _suspended := false
## 玩家手动隐藏时暂停自主行为、骨骼及碰撞观察，独立于切房和编辑暂停。
var _model_hidden := false
## 被玩家提起时暂停行动和家具命中，独立于编辑与镜头交接的暂停。
var _carried := false
## 提起前的完整世界姿态，用于还原拖拽预览的倾斜及撤回。
var _pickup_pose := Transform3D.IDENTITY
## 哭泣期间独占动作，结束后继续未走完的路。
var _crying := false
## 家具互动时从鞋底轻轻前倾的单次动作。
var _gesture: Tween
## 新落脚点确定后，在物理姿势仍占主导的短段中将站姿移到真实落地点。
var _rise_shift: Tween

## 宿主完成布置之前不开始行走。
func _ready() -> void:
	set_physics_process(false)

## 在 [param world] 安置园丁；[param media] 和 [param planting] 沿用玩家使用的真实设备与种植入口。
func configure(world: HomeStarterWorld, media: Media = null, planting: HomePlantingFlow = null) -> void:
	if _world != null:
		return
	_world = world
	_media = media
	_planting = planting
	_house = world.room(HomeStarterLayout.LIVING_ID)
	_nav = Navigation.new(world)
	_nav.read_floor(room_id)
	var spot := _nav.nearest_clear(START) # 兼容玩家早已布置好的客厅。
	global_position = _house.to_global(spot if spot.is_finite() else HomeStarterLayout.STAIR_FOOT + Vector3.BACK * .4)
	rotation.y = HomeCamera.DEFAULT_YAW
	_visual = FARMER.instantiate() as HomeCharacterVisual
	add_child(_visual)
	_skeleton = _visual.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	_chest_anchor = BoneAttachment3D.new()
	_chest_anchor.bone_name = &"J_Bip_C_UpperChest"
	_skeleton.add_child(_chest_anchor)
	_visual.cry_finished.connect(_finish_cry)
	_alarm.one_shot = true
	add_child(_alarm)
	_alarm.timeout.connect(_on_alarm)
	world.furnishings.layout_applying.connect(_before_layout)
	world.furnishings.layout_applied.connect(_layout_changed)
	_bind_room(room_id)
	_rest(_rng.randf_range(3.5, 6.0))

## [param shown] 解除或进入手动休眠。先安全归还家具、临时物理和动作，再停止模型和自主行为。
## 门梯途中保留既有安全路径；恢复后继续通行并重新核对障碍。
func set_model_visible(shown: bool) -> void:
	if _model_hidden == (not shown):
		return
	_model_hidden = not shown
	if _model_hidden:
		_cancel_gesture()
		_interrupt_reaction()
		_before_layout()
	_visual.visible = shown
	if shown:
		_refresh_visibility()
	_check_in = 0.0
	_sync_activity()
	_refresh_visibility()

## 手动休眠与当前房间的视图裁切相互独立。
func is_model_hidden() -> bool:
	return _model_hidden

## 只有园丁模型和所在房间都可见时，才允许点选人物。
func is_model_visible() -> bool:
	return is_instance_valid(_visual) and _visual.is_visible_in_tree()

## [param value] 为真时暂停脚步和家具动作。[param vacate] 用于装修、退出等必须归还家具的场合。
func set_suspended(value: bool, vacate := false) -> void:
	if value and vacate:
		_before_layout()
	if _suspended == value:
		return
	_suspended = value
	if _world != null:
		_cancel_gesture()
		if value:
			_interrupt_reaction()
		_check_in = 0.0
		_sync_activity()

## 能提起可见园丁时返回真；先交还物理和表情控制，再暂停原脚步或歇脚计时。
func begin_player_move() -> bool:
	if _world == null or _suspended or _world.travelling or _carried or not is_model_visible():
		return false
	var return_feet := Vector3.INF # 从椅面或床上提起时保持抓住的位置，取消拖动才退到原来的地坪。
	if _activity == Activity.PASSAGE:
		_clear_order()
	elif _visit != null or is_instance_valid(_order):
		if _visit != null and _visit.started:
			_nav.read_floor(room_id)
			var clear := _nav.nearest_clear(_house.to_local(_visit.entrance)) # 不能取消到家具底下。
			return_feet = _house.to_global(clear) if clear.is_finite() else _visit.entrance
			_release_visit(false)
		_rest(1.2)
	_pickup_pose = global_transform
	if return_feet.is_finite():
		_pickup_pose.origin = return_feet
	_carried = true
	_cancel_gesture()
	_interrupt_reaction()
	_sync_activity()
	return true

## [param relocated] 为真时落到经宿主核对的 [param id] 房间世界脚点 [param feet]，再重新选择生活目标。
## 撤回时准确恢复提起前的姿态、未完路线和计时。
func finish_player_move(id: StringName, feet: Vector3, relocated: bool) -> void:
	if not _carried:
		return
	global_transform = _pickup_pose
	_carried = false
	_check_in = 0.0
	if relocated and feet.is_finite() and _world.room(id) != null:
		global_position = feet
		_rest(_rng.randf_range(1.2, 2.5))
		_bind_room(id)
	else:
		_sync_activity()

## 从家具撞上身体到站稳、擦完眼泪期间返回真。
func is_reacting() -> bool:
	return _crying or (_ragdoll != null and _ragdoll.reacting)

## 返回当前画面中胸部的世界位置；倒地、收腿和站直时仍能跟拍和点到角色。
func chest_position() -> Vector3:
	if _ragdoll != null and _ragdoll.reacting:
		return _ragdoll.chest_world
	return _chest_anchor.global_position

## [param id] 的家具处于牵引或短暂飞行时，使用其 [param layer] 配置同房间的实体接触。
## 角色正被提起、正在表演或没有显示时返回假。
func prepare_impact(id: StringName, layer: int) -> bool:
	if _suspended or _carried or is_reacting() or id != room_id or not is_model_visible():
		end_impact_watch()
		return false
	if _ragdoll == null:
		_ragdoll = Ragdoll.new()
		_skeleton.add_child(_ragdoll)
		_ragdoll.prepare(layer)
		_ragdoll.getting_up.connect(_place_for_rise)
		_ragdoll.stood_up.connect(_start_cry)
	return true

## 清除未命中手势的临时骨骼碰撞。已经受力的身体保留至起身完成。
func end_impact_watch() -> void:
	if _ragdoll != null and not _ragdoll.reacting:
		_discard_ragdoll()

## [param part] 为实际撞中的物理骨。[param point] 与 [param velocity] 是接触点世界位置和速度，
## [param impulse] 为求解器给出的冲量大小。只在当前手势的骨骼接纳首次接触时返回真。
func react_to_hit(part: PhysicalBone3D, point: Vector3, velocity: Vector3, impulse: float) -> bool:
	if _ragdoll == null or part.get_parent() != _ragdoll or is_reacting() or _suspended or _carried or _model_hidden:
		return false
	_cancel_gesture()
	_ragdoll.fall(part, point, velocity, impulse, _activity == Activity.PASSAGE)
	if _visit != null or is_instance_valid(_order):
		# 先让刚体接住命中这一帧的坐姿或躺姿，落地时再按真实骨盆位置选落脚点。
		_release_visit(false)
		if _activity == Activity.PASSAGE:
			_clear_order()
		else:
			_rest(1.2)
	_visual.play_idle()
	_sync_activity()
	HitBurst.spawn(self, point, velocity)
	return true

## [param id] 的最后一件游玩家具归位时，先停止对将被拆除的地板和墙壁的依赖。
func release_room_physics(id: StringName) -> void:
	if id != room_id or _ragdoll == null:
		return
	if _ragdoll.reacting:
		_start_cry()
	else:
		_discard_ragdoll()

## 回收临时碰撞与起身姿态；在同一帧内也可开始全新的手势。
func _discard_ragdoll() -> void:
	if _ragdoll != null:
		_ragdoll.retire()
		_ragdoll = null
	if _rise_shift != null:
		_rise_shift.kill()
		_rise_shift = null
		_visual.position = Vector3.ZERO

## 把 [param pelvis] 下方最近的同房净空作为起身的脚点。门槛和梯段仍沿原有支撑继续走。
func _place_for_rise(pelvis: Vector3) -> void:
	if _activity == Activity.PASSAGE:
		return
	var old := _house.to_local(global_position) # 角色倒下前的实际地面标高。
	var landing := _house.to_local(pelvis) # 在碰撞后的位置收腿，而非远远滑回原脚印。
	landing.y = old.y
	_nav.read_floor(room_id)
	var spot := _nav.nearest_clear(landing) # 避开仍压在身旁的纸箱和家具，始终留在同层。
	if not spot.is_finite() or old.distance_to(spot) < .04:
		return
	if _nav.can_stand(old) and old.distance_to(landing) <= spot.distance_to(landing) + .025:
		return
	var previous_visual := _visual.global_transform # 移动导航锚点时，保持当前骨骼的世界姿态连续。
	global_position = _house.to_global(spot)
	_visual.global_transform = previous_visual
	_rise_shift = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_rise_shift.tween_property(_visual, "position", Vector3.ZERO, .29).set_trans(Tween.TRANS_SINE)
	_rest(1.2)

## 提起、切房或进入编辑时收回物理与哭泣控制，原来的路线由暂停状态保留。
func _interrupt_reaction() -> void:
	_discard_ragdoll()
	_crying = false

## 站稳后才进入封板啜泣和擦泪动作。
func _start_cry() -> void:
	_discard_ragdoll()
	_crying = true
	_sync_activity()
	_visual.play_cry()

## 实际哭泣动作播完后解除情绪独占，脚步可从原地继续。
func _finish_cry() -> void:
	_crying = false
	_check_in = 0.0
	_sync_activity()
	_refresh_visibility()

## 让待机、走路和受击共用当前实际的编辑、动作及让路状态。
func _sync_activity() -> void:
	_alarm.paused = _suspended or _carried or is_reacting() or _model_hidden
	var moving := not _alarm.paused and _activity != Activity.IDLE and _alarm.is_stopped() # 等待让路也会站住。
	set_physics_process(moving)
	if not is_reacting():
		if moving and _activity != Activity.FURNITURE:
			_visual.play_walk()
		else:
			_visual.play_idle()

## [param id] 是脚下房间，显隐直接跟随其视图变化，待机时也不需要轮询。
func _bind_room(id: StringName) -> void:
	var next := _world.room(id) # 每次只订阅一间房的显隐。
	var crossed := room_id != id # 初始装配不应被当作跨房。
	if _room_node != next:
		if _room_node != null:
			_room_node.visibility_changed.disconnect(_refresh_visibility)
		_room_node = next
		room_id = id
		_room_node.visibility_changed.connect(_refresh_visibility)
	_refresh_visibility()
	if crossed:
		room_changed.emit(id)

## 当前视图隐藏房间时省下骨骼更新，已开始的单次哭泣仍能正常发出结束信号。
func _refresh_visibility() -> void:
	visible = _world.room_in_view(room_id)
	_visual.process_mode = Node.PROCESS_MODE_INHERIT if not _model_hidden and (is_visible_in_tree() or is_reacting()) else Node.PROCESS_MODE_DISABLED

## [param seconds] 为负数时随机歇脚。[param keep_order] 只用于换乘门梯或从上一件家具起身。
func _rest(seconds := -1.0, keep_order := false) -> void:
	_release_visit(true)
	if not keep_order:
		_clear_order()
	_activity = Activity.IDLE
	_path.clear()
	_passage.clear()
	_gate = &""
	_escaping = false
	_retreating = false
	_interest = null
	_alarm.start(_rng.randf_range(6.0, 12.0) if seconds < 0.0 else seconds)
	_sync_activity()

## 歇够后选择短距离散步、探访家具或串门；通路上短暂让路时则继续原行程。
func _on_alarm() -> void:
	if _model_hidden:
		_alarm.start(.8)
		_sync_activity()
		return
	if _activity == Activity.PASSAGE:
		_check_in = 0.0
		_sync_activity()
		return
	_nav.read_floor(room_id)
	var feet := _house.to_local(global_position) # 新摆件或落在脚边的家具可能占用了原来的位置。
	if not _nav.can_stand(feet):
		var clear := _nav.nearest_clear(feet) # 从重叠处走出，全程保留实际所在房间。
		if clear.is_finite():
			_escaping = true
			_walk(PackedVector3Array([clear]))
		else:
			_rest()
		return
	var choice := _rng.randf() # 待机占主要时间；每次只接下一个有真实去路的行动。
	if choice < .16 and _try_room():
		return
	if choice < .44 and _try_furniture():
		return
	if choice < .83 and _try_stroll():
		return
	_rest()

## 在同一房间内找一小段能直接迈过去的空地，失败时保持待机。
func _try_stroll() -> bool:
	var feet := _house.to_local(global_position) # 不使用格点重设起步位置。
	for attempt: int in 8: # 窄小房间或周围家具较多时尝试几次其他方向。
		var stride := Vector2.RIGHT.rotated(_rng.randf_range(-PI, PI)) * _rng.randf_range(.48, .95) # 只走两三步。
		var goal := feet + Vector3(stride.x, 0, stride.y) # 隔着柜子便另选方向。
		if _nav.can_walk_direct(feet, goal):
			_walk(PackedVector3Array([goal]))
			return true
	return false

## 返回 [param piece] 已经接下的动作，包括跨房赶来和正在起身的阶段，空值表示空闲。
func furniture_order_for(piece: HomeInteractable) -> StringName:
	if not is_instance_valid(piece):
		return &""
	if piece == _order:
		return _order_kind
	if _visit != null and _visit.piece == piece:
		return _visit.kind
	return &""

## [param piece] 上已开始转身或就位时为真，指令栏据此提供起身、起床或结束观看。
func using_furniture(piece: HomeInteractable) -> bool:
	return _visit != null and _visit.piece == piece and _visit.started

## 正在使用 [param piece] 时，把入口到家具的整段身体包络交给特写。未到场时返回空包络。
func furniture_frame(piece: HomeInteractable) -> AABB:
	if not using_furniture(piece):
		return AABB()
	var size := piece.definition.hit_size # 床面、整只花盆或摆在高柜上的屏幕均参加取景。
	var frame := piece.global_transform * AABB(piece.definition.hit_center - size * .5, size) # 当前家具整个外形。
	var body := AABB(Vector3(-.24, 0.0, -.24), Vector3(.48, 1.22, .48)) # 入口处尚站直、就位后也含草帽。
	return frame.merge(AABB(_visit.entrance + body.position, body.size))

## 指派园丁去已摆好的 [param piece] 执行 [param kind]，失败表示目标不支持、不可用或走不到。
## 跨房会沿已装配的门梯前往；正在上一件家具上时，先正常起身再换目标。
func request_furniture_action(piece: HomeInteractable, kind: StringName) -> bool:
	if _world == null or _suspended or _carried or _model_hidden or is_reacting() or not _valid_order(piece, kind):
		return false
	if furniture_order_for(piece) == kind:
		return true
	_order = piece
	_order_kind = kind
	if _activity == Activity.FURNITURE:
		_visit.leave()
	elif _activity != Activity.PASSAGE:
		_rest(.7, true)
		if not _route_order():
			_rest()
			return false
	furniture_changed.emit()
	return true

## 玩家主动结束当前指派。已经坐下、躺好或伸手时会正常收姿，门梯上先走完本段。
func finish_furniture_action() -> void:
	_clear_order()
	if _activity == Activity.FURNITURE:
		_visit.leave()
	elif _activity != Activity.PASSAGE:
		_rest()

## [param piece] 被物理抓走前，先解除它和台面附属物的预约或占用。
func furniture_will_move(piece: HomeInteractable) -> void:
	if (_visit != null and is_instance_valid(_visit.piece) and
			(_visit.piece == piece or _visit.piece.support_id == String(piece.object_id))) or (
			is_instance_valid(_order) and (_order == piece or _order.support_id == String(piece.object_id))):
		_before_layout()

## 即使在楼梯上取消了家具指派，也保留脚下走到另一侧的现有安全路线。
func _before_layout() -> void:
	if _activity == Activity.PASSAGE:
		_clear_order()
	elif _visit != null or is_instance_valid(_order):
		_rest(.8)

## 释放玩家指派的引用，按钮上不再显示取消或起身。
func _clear_order() -> void:
	if not _order_kind.is_empty():
		_order = null
		_order_kind = &""
		furniture_changed.emit()

## [param land] 为真时从座位或床面退回进入点；家具被挪过则选同层最近的合法地坪。
func _release_visit(land: bool) -> void:
	if _visit == null:
		return
	var previous := _visit # 先移交引用，以免收屏回调再次释放同一动作。
	_visit = null
	previous.release(_visual, _media)
	if land and previous.started:
		_nav.read_floor(room_id)
		var safe := _nav.nearest_clear(_house.to_local(previous.entrance)) # 退出动作期间，门前也可能被塞进其他家具。
		global_position = _house.to_global(safe) if safe.is_finite() else previous.entrance
	furniture_changed.emit()

## [param piece] 与 [param kind] 必须仍可使用；[param autonomous] 的浇水按作物的自然缺水时间判断。
func _valid_order(piece: HomeInteractable, kind: StringName, autonomous := false) -> bool:
	return is_instance_valid(piece) and _world.furnishings.contains(piece) and piece.visible \
			and not piece.get_parent() is HomeTossBody and Furniture.available(piece, kind, _media, _planting, autonomous)

## 从当前实际房间继续执行外部指派。两间扩建房之间先经过客厅。
func _route_order() -> bool:
	if not _valid_order(_order, _order_kind):
		return false
	_nav.read_floor(room_id)
	if _order.room_id == room_id:
		return _approach_action(_order, _order_kind)
	var next := _order.room_id if room_id == HomeStarterLayout.LIVING_ID else HomeStarterLayout.LIVING_ID # 当前门梯的另一侧。
	return _walk_to_room(next)

## 从已实测的部位中选择通得过去的一侧；[param piece]、[param kind] 都是当前房间的真实家具和动作。
func _approach_action(piece: HomeInteractable, kind: StringName) -> bool:
	var options := Furniture.slots(piece, kind, _planting) # 各个沙发垫或可进入的床侧各自有独立的接近位置。
	var feet := _house.to_local(global_position) # 寻路始终使用客厅地坪坐标。
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return global_position.distance_squared_to(a.approach) < global_position.distance_squared_to(b.approach))
	for slot: Dictionary in options: # 靠墙的一侧走不到时，不会穿过靠背或床头。
		var door := _house.to_local(slot.approach) # 将实物的世界接近点换到步行网格。
		door.y = feet.y
		if not _nav.can_use_slot(piece, kind, door, slot): # 先剔除承重点、身体或手部被挡的候选。
			continue
		var path := _nav.floor_path(feet, door) # 通过净空校验后仍须完成真实路径。
		if path.is_empty():
			continue
		var duration := 1.70 if kind == &"pat" else 2.12 # 完成两次轻拍，或等最后几滴水落进土里。
		match kind:
			&"sit": duration = _rng.randf_range(6.0, 11.0)
			&"lie": duration = _rng.randf_range(8.0, 14.0)
			&"watch": duration = _rng.randf_range(7.0, 13.0)
		_visit = Visit.new(piece, kind, slot, duration)
		_walk(path)
		furniture_changed.emit()
		return true
	return false

## 在真实布置里找一件可到达的家具，只在走到跟前后触发其反馈。
func _try_furniture() -> bool:
	var pieces := _world.furnishings.room_pieces(room_id) # 包含玩家本次进入后新增的物件。
	if pieces.is_empty():
		return false
	var first := _rng.randi_range(0, pieces.size() - 1) # 避免总是选择最先摆下的那件。
	var fallback: HomeInteractable # 没有可用专属动作时，仍可招呼原来的普通物件。
	for offset: int in mini(pieces.size(), 8): # 一次念头的探路开销有界。
		var piece := pieces[(first + offset) % pieces.size()] # 玩家正抓着、或收起来的件不接待互动。
		if not piece.visible or piece.structure_proxy or piece.get_parent() is HomeTossBody \
				or HomeDecorCatalog.ASSETS[piece.definition.asset_id].get("rug", false):
			continue
		var actions := Furniture.actions(piece) # 同一台电视既能观看也能拍一拍。
		if actions.is_empty():
			if fallback == null:
				fallback = piece
			continue
		var start := _rng.randi_range(0, actions.size() - 1) # 两个动作各有机会，另一个此刻不可用也能尝试。
		for i: int in actions.size(): # 已摆家具没有匹配部位便继续查看其他实物。
			var action := actions[(start + i) % actions.size()] # 本次考虑的设备用途。
			if _valid_order(piece, action, true) and _approach_action(piece, action):
				return true
	if fallback != null:
		var path := _nav.approach(_house.to_local(global_position), fallback) # 保留其他家具原有的近身动效。
		if not path.is_empty():
			_interest = fallback
			_walk(path)
			return true
	return false

## 只探访和当前房间直接连通且已经装配的邻居，先走到门前再过门或爬楼。
func _try_room() -> bool:
	var neighbors: Array[StringName] = [] # 每个扩建房仅直接连客厅。
	if room_id == HomeStarterLayout.LIVING_ID:
		for id: StringName in HomeStarterLayout.ROOM_NAMES: # 锁定和正在装配的房间均无实体入口。
			if id != room_id and _world.room(id) != null:
				neighbors.append(id)
	else:
		neighbors.append(HomeStarterLayout.LIVING_ID)
	if neighbors.is_empty():
		return false
	var first := _rng.randi_range(0, neighbors.size() - 1) # 在接通的房间之间公平选择。
	for offset: int in neighbors.size(): # 其中一个门口被堵仍可去其他房间。
		var next := neighbors[(first + offset) % neighbors.size()] # 这次探访的邻室。
		if _walk_to_room(next):
			return true
	return false

## 走到通往相邻 [param next] 房间的实际门口或梯脚。玩家叫园丁与自主串门使用相同的通路。
func _walk_to_room(next: StringName) -> bool:
	var leaving := room_id == HomeStarterLayout.LIVING_ID # 出客厅时使用门槛的正方向。
	var extension := next if leaving else room_id # 扩建身份同时标记该接缝。
	var passage := _nav.passage(extension, leaving) # 真实踏板或门洞的专用路线。
	if passage.is_empty():
		return false
	var path := _nav.floor_path(_house.to_local(global_position), passage[0]) # 先抵达当前房间一侧的入口。
	if path.is_empty():
		return false
	_gate = extension
	_origin_room = room_id
	_goal_room = next
	_passage = passage
	_stair_style = _world.stair_style()
	_walk(path)
	return true

## 沿 [param path] 开始室内行走。所有路径点都要逐步走到。
func _walk(path: PackedVector3Array) -> void:
	_activity = Activity.WALK
	_path = path
	_index = 0
	_check_in = 0.0
	_alarm.stop()
	_sync_activity()

## [param delta] 为物理步秒数，沿真实路线按步速前进并平滑朝向移动方向。
func _physics_process(delta: float) -> void:
	if _visit != null and not _visit.still_placed():
		_rest(.85)
		return
	if _activity == Activity.FURNITURE:
		if _visit.advance(delta, self, _visual, _media, _planting):
			var next_order := is_instance_valid(_order) and (_order != _visit.piece or _order_kind != _visit.kind) # 起身前玩家另选的家具。
			_rest(-1.0, next_order)
			if next_order and not _route_order():
				_rest()
		return
	var feet := _house.to_local(global_position) # 整条路线共享同一个建筑坐标系。
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = OBSTACLE_INTERVAL
		var boxes := _nav.furniture_obstacles(room_id) # 重新读取真实刚体，包括已被甩到新位置的家具。
		if _activity == Activity.PASSAGE:
			boxes.append_array(_nav.furniture_obstacles(_gate if room_id == HomeStarterLayout.LIVING_ID else HomeStarterLayout.LIVING_ID))
		var ahead := feet.move_toward(_path[_index], .40) # 留足下次复查前的反应距离。
		if Navigation.blocked(boxes, feet, ahead, _escaping or _retreating):
			_yield_path()
			return
	var travel := WALK_SPEED * delta # 拐点很近时把余下的步幅带到下一段。
	while travel > 0.0 and _index < _path.size():
		var target := _path[_index] # 下一个弯道或真正的到达点。
		var distance := feet.distance_to(target) # 斜梯同样按路面三维长度计速。
		if distance > .0001:
			_face(target - feet, 1.0 - exp(-12.0 * delta))
		feet = feet.move_toward(target, travel)
		travel -= distance
		if travel >= 0:
			_index += 1
	global_position = _house.to_global(feet)
	if _activity == Activity.PASSAGE:
		_track_room(feet)
	if _index == _path.size():
		_arrive()

## 在 [param direction] 的实际水平朝向与当前姿态间按 [param weight] 转身，美术正面为 +Z。
func _face(direction: Vector3, weight: float) -> void:
	var forward := _house.global_basis * direction # 转到世界后不受居民所在父节点影响。
	if Vector2(forward.x, forward.z).length_squared() > .000001:
		global_rotation.y = lerp_angle(global_rotation.y, atan2(forward.x, forward.z), weight)

## [param feet] 跨过真实门槛或进入楼上可见的最后两级踏步时才切换归属与显隐。
func _track_room(feet: Vector3) -> void:
	var inside := false # 专用通路两端共用同一个物理分界。
	if _gate == &"attic":
		inside = feet.y >= HomeStarterLayout.ATTIC_LANDING.y - .34
	else:
		inside = _world.socket(_gate).to_local(_house.to_global(feet)).z >= 0.0
	var id := _gate if inside else HomeStarterLayout.LIVING_ID # 摄影机切换不改变居民的位置。
	if id != room_id:
		_bind_room(id)

## 门口被临时家具占据时沿走过的脚步回退；室内散步可以直接终止再选路。
func _yield_path() -> void:
	if _activity != Activity.PASSAGE:
		_rest(_rng.randf_range(.8, 1.6))
		return
	if not _retreating:
		if _index == 0:
			_rest()
			return
		var back := PackedVector3Array() # 不切直线，从当前台阶或门洞退回原地坪。
		for i: int in range(_index - 1, -1, -1): # 只经过此前已实际走过的那一段。
			back.append(_path[i])
		_path = back
		_index = 0
		_retreating = true
		_goal_room = _origin_room
	_alarm.start(.6)
	_sync_activity()

## 抵达门前后再一次核对整段净空；走到家具旁才按其当前姿态交互。
func _arrive() -> void:
	if _activity == Activity.WALK and not _gate.is_empty():
		var boxes := _nav.furniture_obstacles(_origin_room) # 门口两侧临时物件都能挡住居民。
		boxes.append_array(_nav.furniture_obstacles(_goal_room))
		for i: int in range(1, _passage.size()): # 上下楼的每一段也受现实家具约束。
			if Navigation.blocked(boxes, _passage[i - 1], _passage[i]):
				_rest()
				return
		_activity = Activity.PASSAGE
		_path = _passage
		_index = 0
		_check_in = 0.0
		return
	if _activity == Activity.PASSAGE:
		_bind_room(_goal_room)
		if is_instance_valid(_order) and not _retreating:
			_rest(.7, true)
			if not _route_order():
				_rest()
			return
	if _visit != null:
		_arrive_at_furniture()
		return
	var piece := _interest # 待机前取出仍在现场的目标，再复核是否够得着。
	_rest()
	if is_instance_valid(piece) and _world.furnishings.contains(piece) and piece.room_id == room_id \
			and piece.visible and not piece.get_parent() is HomeTossBody:
		var hand := _house.to_local(global_position) + Vector3.UP * .66 # 以手臂所在高度核实家具没有被挪走。
		var reach := _nav.contact(hand, piece) - hand # 指向最近的真实家具边缘。
		if Vector2(reach.x, reach.z).length() <= Navigation.RADIUS + .16 and absf(reach.y) <= .60:
			_face(reach, 1.0)
			_world.furnishings.prepare_motion(piece)
			piece.play_motion()
			_cancel_gesture()
			_gesture = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_gesture.tween_property(_visual, "rotation:x", .11, .27)
			_gesture.tween_interval(.17)
			_gesture.tween_property(_visual, "rotation:x", 0.0, .32)

## 联系家具前再次读座面、土层和净空，避免用走来之前的作物高度或隔着新搬来的柜子伸手。
func _arrive_at_furniture() -> void:
	if _visit.still_placed() and _valid_order(_visit.piece, _visit.kind, _order != _visit.piece):
		_nav.read_floor(room_id)
		var feet := _house.to_local(global_position) # 最后一步实际落到的世界地坪。
		for slot: Dictionary in Furniture.slots(_visit.piece, _visit.kind, _planting): # 仅考虑刚刚走到的接近侧。
			if global_position.distance_squared_to(slot.approach) > .0256 or not _nav.can_use_slot(_visit.piece, _visit.kind, feet, slot):
				continue
			_activity = Activity.FURNITURE
			_path.clear()
			_visit.use_slot(slot)
			_visit.arrive(global_position, global_rotation.y)
			_world.furnishings.prepare_motion(_visit.piece)
			_sync_activity()
			furniture_changed.emit()
			return
	_rest()

## 受击、进入编辑或下一次家具互动前复位身体，避免和正式动画争夺姿态。
func _cancel_gesture() -> void:
	if _gesture != null:
		_gesture.kill()
		_gesture = null
		_visual.rotation.x = 0.0

## 新家具、扩建或装修可能影响前方路线。若脚下楼梯已更换，只重新对齐同一标高的踏板。
func _layout_changed() -> void:
	if _activity != Activity.PASSAGE:
		_rest(.8)
		return
	_check_in = 0.0
	if _gate != &"attic" or _stair_style == _world.stair_style():
		return
	_stair_style = _world.stair_style()
	var revised := _nav.passage(_gate, _goal_room == _gate) # 使用新装的梯形保留原行进方向。
	var feet := _house.to_local(global_position) # 不在重新装修时跳层。
	var distance := INF # 水平段共享标高时选择原来脚下最近的一段。
	var support := feet # 当前楼层归属和垂直进度都保留。
	for i: int in range(1, revised.size()): # 在新梯形上寻找相同标高的落脚处。
		var a := revised[i - 1] # 当前梯段起点。
		var b := revised[i] # 当前梯段终点。
		if feet.y < minf(a.y, b.y) - .001 or feet.y > maxf(a.y, b.y) + .001:
			continue
		var point := Geometry3D.get_closest_point_to_segment(feet, a, b) if is_equal_approx(a.y, b.y) \
				else a.lerp(b, clampf((feet.y - a.y) / (b.y - a.y), 0.0, 1.0)) # 只随新踏板的水平位置移动。
		var apart := feet.distance_squared_to(point) # 同标高有转台时尽量少动。
		if apart < distance:
			distance = apart
			support = point
			_index = i
	if is_finite(distance):
		_path = revised
		global_position = _house.to_global(support)
