## 室内家园装配、独立房间取景与整面墙的遮挡控制。
extends Node3D
class_name HomeStarterWorld

## 报告后台读取已完成，交给空间运镜选择装配帧。
signal modules_prepared

## 已解锁时才请求对应资产。楼梯与阁楼同批发布。
const MODULE_PATHS := {
	&"living_wing": "res://assets/home/models/starter/room_lounge.glb",
	&"kitchen_dining": "res://assets/home/models/starter/room_kitchen.glb",
	&"bedroom": "res://assets/home/models/starter/room_bedroom.glb",
	&"bathroom": "res://assets/home/models/starter/room_bathroom.glb",
	&"attic": "res://assets/home/models/starter/room_attic.glb",
}
const STAIR_PATH := "res://assets/home/models/starter/interior_stairs.glb"
## 可替换结构随已保存的室内布置加载。
const TALL_WINDOW_WALL := "res://assets/home/models/starter/collection_left_tall_wall.glb"
const SPIRAL_PATH := "res://assets/home/models/starter/collection_spiral_structure.glb"
## 资产读取沿用跨平台资源批次。装配仍由家园运镜决定。
const ResourceBatch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
const ProxyAtlas = preload("res://scripts/home/world/home_wall_proxy_atlas.gd")
const INITIAL_ATLAS := "res://resources/home/cutaway/living_room.res"
## 等候读取的房间、当前读取批次及已可装配结果。
var _loading: Array[StringName] = []
var _requested: Array[StringName] = []
var _batch: ResourceBatch
var _prepared: Dictionary[StringName, Array] = {}
## 读取失败的区域可在玩家重新点击时重试，避免后台持续报错。
var _failed: Dictionary[StringName, bool] = {}
## 房间各自的可编辑家具实例。
var furnishings: HomeFurnitureSet

## 稳定原点保持在原客厅完成地坪中心。
@onready var _living: Node3D = $LivingRoom
## 场景局部房间实例及每间房的墙体。
var _rooms: Dictionary[StringName, Node3D] = {}
var _wall_sets: Dictionary[StringName, Array] = {}
## 各房间的观察包络采用世界坐标，仅装配时计算。
var _room_areas: Dictionary[StringName, AABB] = {}
## 总览中，同一实体墙保护其连接房间的观察空间。
const NO_ADJACENT: Array[AABB] = []
var _adjacent_areas: Dictionary[HomeWall, Array] = {}
## 房间固定结构的选取代理，仅在对应房间显示时启用。
var _fixed_picks: Dictionary[StringName, Array] = {}
## 原客厅中可开通的连接墙。
var _portals: Dictionary[StringName, HomeWall] = {}
## 连接缝标记，独立于墙体收放。
var _sockets: Dictionary[StringName, Marker3D] = {}
## 首屏在揭幕前直接确定墙面位置。
var _first_view := true
## 楼梯在物件近景与室内墙使用同样的淡出。
var _stair_motion: HomeSurfaceFade
## 楼梯完整位置的包络，不受显示进度影响。
var _stair_bounds := AABB()
## 正在显示的接层楼梯，可以使用原直梯或已安装的旋梯。
var _stairs: Node3D
var _spiral := false
## 已安装旋梯的稳定家具身份，空值代表直梯。
var _spiral_item := ""
## 落地窗装配时保留原墙，回收后恢复原接缝。
var _original_left: HomeWall
var _window: StringName
## 各房间已用墙材质及最后一个真实机位，用于接纳安装后的结构。
var _wall_styles: Dictionary[StringName, Material] = {}
var _last_eye := Vector3.INF
## 阻挡台阶以及独立客厅中完整转台的选取代理。
var _stair_pick: StaticBody3D
var _landing_pick: StaticBody3D
var _landing: MeshInstance3D
## 当前是否请求将挡住近景的楼梯收起。
var _stair_cut := false
## 当前的一楼家具近景才允许裁切楼梯。
var _object_view := false
## 卧室的独立隔墙，两间一起显示时共用卫生间的同轴隔墙。
var _bedroom_divider: HomeWall
## 保留陶砖和背面灰泥两个独立饰面槽的共享隔墙。
var _bath_divider: HomeWall
## 空房间身份代表一楼总览。
var _active_room: StringName
## 正在观察的范围，空范围是楼层全景。
var _upper := false
var _inspection := AABB()
## 可独立验证的花盆近景包围盒需要让出上下边缘的视线。
var _inspect_height := false
## 按原有房间顺序缓存当前视图的墙与取样点。
var _cutaway_walls: Array[HomeWall] = []
## 房间、物件近景范围或已装配墙面变化后，下一次更新时重建取景采样。
var _cutaway_dirty := true
## 镜头在两间房之间移动时保持两端各自的墙面状态。
var travelling := false:
	set(value):
		if travelling == value:
			return
		travelling = value
		if furnishings != null:
			furnishings.set_batch_suspended(value)

## 装配起始客厅和连接锚点。未开放的房间及楼梯不会实例化。
func _ready() -> void:
	_collect(HomeStarterLayout.LIVING_ID, _living, load(INITIAL_ATLAS))
	for id: StringName in HomeStarterLayout.EXTENSIONS: # 连接均从原客厅发出。
		var slot: Dictionary = HomeStarterLayout.EXTENSIONS[id] # 米制位置和向外方向。
		_sockets[id] = _marker(String(id), slot.point, slot.outward)
	_marker("StairFoot", HomeStarterLayout.STAIR_FOOT, Vector3.FORWARD)
	_sockets[&"attic"] = _marker("AtticLanding", HomeStarterLayout.ATTIC_LANDING, Vector3.FORWARD)
	furnishings = HomeFurnitureSet.new(room, _furniture_wall, _apply_structures)
	furnishings.layout_applied.connect(_bind_stair_picking)
	_compose_view()
	set_process(false)

## 同步 [param unlocked] 的已开放房间。[param initial] 在首屏揭幕前直接装配旧档已有区域。
func sync_unlocked(unlocked: Array, initial := false) -> void:
	for key: String in unlocked: # 持久化的区域身份是 JSON 字符串。
		var id := StringName(key) # 房间节点使用稳定的场景身份。
		if _rooms.has(id) or _loading.has(id) or _prepared.has(id) or _failed.has(id):
			continue
		if initial:
			var packed := load(MODULE_PATHS[id]) as PackedScene # 只载入旧档已经开放的正式模型。
			var stairs := load(STAIR_PATH) as PackedScene if id == &"attic" else null # 上下楼接缝一起读取。
			_mount(id, packed, stairs, load(ProxyAtlas.path_for(id)))
		else:
			retry_room(id)
	if initial:
		_compose_view()

## [param unlocked] 使用扩建身份。仅列出已开放房间及阁楼所需的楼梯。
static func module_paths(unlocked: Array) -> PackedStringArray:
	var paths := PackedStringArray() # 交给统一资源批次按平台分帧准备。
	for area: Variant in unlocked: # 存档为 String，装配队列为 StringName。
		var id := StringName(area) # 两种入口共用一张正式资产映射。
		if MODULE_PATHS.has(id):
			paths.append(MODULE_PATHS[id])
			paths.append(ProxyAtlas.path_for(id))
			if id == &"attic":
				paths.append(STAIR_PATH)
	return paths

## 返回 [param records] 已装上的特殊墙洞及楼梯资源。
static func structure_paths(records: Array) -> PackedStringArray:
	var paths := PackedStringArray() # 常规窗洞及直梯已由基础室内模型提供。
	for record: Dictionary in records: # 只准备已安装的结构。
		if record.asset == "quartz_picture_window":
			paths.append(TALL_WINDOW_WALL)
		elif record.asset == "spiral_staircase":
			paths.append(SPIRAL_PATH)
	return paths

## 请求读取已开放的 [param id]，重试时不改变已记账的开放资格。
func retry_room(id: StringName) -> void:
	if not MODULE_PATHS.has(id) or _rooms.has(id) or _loading.has(id) or _prepared.has(id):
		return
	_failed.erase(id)
	_loading.append(id)
	set_process(true)

## [param id] 的资源已读完，可在运镜交接时装配。
func is_prepared(id: StringName) -> bool:
	return _prepared.has(id)

## 是否有等待运镜安装的模块。
func has_prepared_rooms() -> bool:
	return not _prepared.is_empty()

## [param id] 的资产读取曾失败，可以重新点击区域重试。
func load_failed(id: StringName) -> bool:
	return _failed.has(id)

## 安装本批已解码房间并同步门洞、楼梯和碰撞。返回新装配的身份。
func mount_prepared() -> Array[StringName]:
	var added: Array[StringName] = [] # 一次运镜可安装同批开放的区域。
	for id: StringName in _prepared: # 并行读取完成的资源只在主线程实例化。
		var scenes: Array = _prepared[id] # 阁楼的第二个资源为楼梯，否则为空。
		if _mount(id, scenes[0], scenes[1], scenes[2]):
			added.append(id)
	_prepared.clear()
	_compose_view()
	return added

## 一楼所有已装配房间的合并占地，用于按实际规模取景。
func ground_bounds() -> Rect2:
	var bounds := HomeStarterLayout.LIVING_FOOTPRINT # 默认只框住起始客厅。
	for id: StringName in _rooms: # 阁楼使用单独机位。
		if id != &"attic":
			bounds = bounds.merge(HomeStarterLayout.footprint(id))
	return bounds

## [param _delta] 是渲染帧时间。房间资源容器通过共享调度分帧读取。
func _process(_delta: float) -> void:
	if _batch == null:
		_requested.assign(_loading)
		_batch = ResourceBatch.new()
		if _batch.start(module_paths(_requested)) != OK:
			_finish_batch(false)
			return
	var status := _batch.poll() # 尚未读完时仍显示现有房间和工地。
	if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_finish_batch(status == ResourceLoader.THREAD_LOAD_LOADED)

## 发布 [param success] 的读取结果，每批完成后的场景交接由家园控制器统一处理。
func _finish_batch(success: bool) -> void:
	for id: StringName in _requested: # 同一批次一起保留可用资源。
		_loading.erase(id)
		var area := _batch.get_resource(MODULE_PATHS[id]) as PackedScene if success else null # 读取已结束，不额外发起加载。
		var stairs := _batch.get_resource(STAIR_PATH) as PackedScene if success and id == &"attic" else null # 二层通道与房间一起交付。
		var atlas := _batch.get_resource(ProxyAtlas.path_for(id)) if success else null
		if area == null or atlas == null or (id == &"attic" and stairs == null):
			_failed[id] = true
		else:
			_prepared[id] = [area, stairs, atlas]
	_requested.clear()
	_batch = null
	if _loading.is_empty():
		set_process(false)
		modules_prepared.emit()

## 离场撤销业务读取，不让旧家园在释放后发布结果。
func _exit_tree() -> void:
	if _batch != null:
		_batch.abandon()
		_batch = null
	if _original_left != null and _original_left.visual_node().get_parent() == null:
		_original_left.visual_node().free()

## 安装 [param id] 的 [param packed] 模块。二层要求同时提供 [param stairs]。
func _mount(id: StringName, packed: PackedScene, stairs: PackedScene, atlas: Resource) -> bool:
	var success := false # 正式资产的锚点校验失败时保留重试入口。
	if packed != null and atlas != null:
		if id == &"attic":
			success = _attach_attic(packed, stairs, atlas)
		else:
			var module := packed.instantiate() as Node3D # 地面模块从完成地坪中心装配。
			success = attach_room(id, module, atlas)
			if not success and module != null:
				module.free()
	if not success:
		_failed[id] = true
		push_warning("家园区域装配失败 " + String(id))
	return success

## [param id] 为房间身份；尚未装配时返回 null。
func room(id: StringName) -> Node3D:
	return _rooms.get(id)

## [param id] 为连接房间的稳定身份；不存在时返回 null。
func socket(id: StringName) -> Marker3D:
	return _sockets.get(id)

## 当前实际接通阁楼的楼梯样式；未装配阁楼时返回空身份。
func stair_style() -> StringName:
	if not is_instance_valid(_stairs):
		return &""
	return &"spiral" if _spiral else &"straight"

## 按 [param id] 与 [param side] 将墙挂件连接到当前正式的墙面裁切。
func _furniture_wall(id: StringName, side: StringName) -> HomeWall:
	if id == &"bedroom" and side == &"WallRight" and _active_room.is_empty() and _bath_divider != null:
		return _bath_divider
	for wall: HomeWall in _wall_sets.get(id, []): # 一个房间中的正式墙名唯一。
		if wall.wall_name() == side:
			return wall
	return null

## [param id] 为唯一可见的房间，空值返回一楼总览。
func select_view(id: StringName) -> void:
	var changed := id != _active_room # 特写与当前房间共用连续的墙面变化。
	_active_room = id
	_object_view = false
	_inspect_height = false
	_upper = id == &"attic" and _rooms.has(id)
	_first_view = _first_view or changed
	_inspection = _room_areas.get(id, AABB())
	_compose_view()

## [param id] 是否属于正在展示的房间。编辑拖放沿用同一显示集合。
func room_in_view(id: StringName) -> bool:
	return _rooms.has(id) and (id != &"attic" if _active_room.is_empty() else id == _active_room)

## 将 [param id] 中已装配的台阶、栏杆及梯口形状共享给 [param body]，独立于镜头裁切。
func copy_play_obstacles(id: StringName, body: StaticBody3D) -> void:
	var sources: Array = _fixed_picks.get(id, []).duplicate() # 保留楼层射线原本的选取集合。
	if id == HomeStarterLayout.LIVING_ID and is_instance_valid(_stair_pick):
		sources.append(_stair_pick)
	var inverse := body.global_transform.affine_inverse() # 将各网格的代理投影到同一静态刚体。
	for source: StaticBody3D in sources: # 只复用实际已开放的结构。
		for child: Node in source.get_children(): # 楼梯视觉无摄影机距离造成的物理消失。
			var original := child as CollisionShape3D # 已存在的实体表面。
			var copy := CollisionShape3D.new() # 同一形状资源可独立绑定到第二个掩码。
			copy.shape = original.shape
			copy.transform = inverse * original.global_transform
			body.add_child(copy)

## 保持模块相对建筑的实际位置，只收起未选中的组件及其交互代理。
func _compose_view() -> void:
	_cutaway_dirty = true
	var isolated := not _active_room.is_empty() # 总览沿用共用墙与实际通道。
	for id: StringName in _rooms:
		var enabled := room_in_view(id) # 相邻房间完全不参与画面或射线。
		var module: Node3D = _rooms[id]
		module.visible = enabled
		var sill := module.get_node_or_null("ViewSill") as Node3D # 单独查看浴室时的完整墙脚。
		if sill != null:
			sill.visible = isolated
		var layer := HomeInteractable.ATTIC_LAYER if id == &"attic" else HomeInteractable.GROUND_LAYER
		for blocker: StaticBody3D in _fixed_picks[id]: # 隐藏房间的梯口和栏杆退出选取。
			blocker.collision_layer = layer if enabled else 0
		for wall: HomeWall in _wall_sets[id]:
			var independent := wall.is_view_wall() # 补齐只看一个房间时的入口侧。
			var duplicate := wall == _bedroom_divider and _bath_divider != null
			wall.set_view(enabled and (isolated or not independent) and (isolated or not duplicate), isolated)
	if furnishings != null:
		furnishings.set_view(_active_room)
	if _stair_motion != null:
		_landing.visible = _active_room == HomeStarterLayout.LIVING_ID
		_stair_motion.set_enabled(room_in_view(HomeStarterLayout.LIVING_ID), isolated)
		_set_stair_picking(_stair_motion.blocks())

## [param point] 是物件观察锚点。[param bounds] 可指明盆身至花冠的完整世界包络。
func inspect_object(point: Vector3, bounds := AABB()) -> void:
	_object_view = not _upper
	var inspect_height := bounds.has_volume() # 盆栽同时保护包络的上沿和底部。
	var inspection := bounds if inspect_height else AABB(point - Vector3(0.31, 0.36, 0.37), Vector3(0.62, 0.72, 0.74))
	if inspection != _inspection or inspect_height != _inspect_height:
		_inspect_height = inspect_height
		_inspection = inspection
		_cutaway_dirty = true

## 从 [param eye] 判断当前画面的真实遮挡。[param force] 用于空间交接时先布置新房。
func update_cutaway(eye: Vector3, force := false) -> void:
	_last_eye = eye
	if travelling and not force:
		return
	if _cutaway_dirty:
		_prepare_cutaway()
	var immediate := _first_view or force # 揭幕前直接交付新机位的遮挡状态。
	for wall: HomeWall in _cutaway_walls: # 镜头移动只重新计算射线与墙的交点。
		wall.update_cutaway(eye, immediate)
	if _stair_motion != null:
		_stair_cut = _object_view and room_in_view(HomeStarterLayout.LIVING_ID) and _stairs_occlude(_living.to_local(eye))
		_stair_motion.set_shown(not _stair_cut, immediate)
	_first_view = false

## 重建当前构图需要判断的墙面，以及它们各自的墙局部采样。
func _prepare_cutaway() -> void:
	_cutaway_walls.clear()
	var overview := _active_room.is_empty() # 总览为每间房分别判断视线。
	for id: StringName in _wall_sets: # 保持实际装配顺序。
		if not room_in_view(id):
			continue
		var area: AABB = _room_areas[id] if overview else _inspection # 特写只保护选中物件。
		for wall: HomeWall in _wall_sets[id]:
			var adjacent: Array = _adjacent_areas.get(wall, NO_ADJACENT) if overview else NO_ADJACENT # 同时保证已连通房间可读。
			wall.prepare_cutaway(area, adjacent, _inspect_height)
			_cutaway_walls.append(wall)
	_cutaway_dirty = false

## 房间级舞台覆盖率独立于遮挡。仅已显示的房间需要更新。
func set_wall_stage_alpha(alpha: float) -> void:
	furnishings.set_light_stage(alpha)
	for id: StringName in _wall_sets:
		if not room_in_view(id):
			continue
		for wall: HomeWall in _wall_sets[id]:
			wall.set_stage_alpha(alpha)
	if _stair_motion != null:
		_stair_motion.set_stage_alpha(alpha)

## 房间切换开始时停住当前透明度，交接由整房淡动统一接管。
func begin_travel() -> void:
	travelling = true
	freeze_cutaway()

## 从当前透明度停住裁墙和楼梯。下次机位更新会从该帧继续。
func freeze_cutaway() -> void:
	for id: StringName in _wall_sets:
		for wall: HomeWall in _wall_sets[id]:
			wall.freeze_occlusion()
	if _stair_motion != null:
		_stair_motion.freeze()

## [param eye] 是客厅局部的实际相机位置。只移开位于物件和镜头之间的近侧扶手。
func _stairs_occlude(eye: Vector3) -> bool:
	var margin := .11 if _stair_cut else .03 # 已切开的扶手越过边缘后再返回。
	var near_x := _stair_bounds.end.x if eye.x > _stair_bounds.get_center().x else _stair_bounds.position.x
	var middle := _living.to_local(_inspection.get_center()) # 选中家具的观察锚点。
	for offset: float in [-.30, 0.0, .30]: # 检查物件中部和两侧的真实透视射线。
		var start := middle + Vector3(0.0, -.23, offset)
		var ray := eye - start # 到实际镜头的有限线段。
		if absf(ray.x) < .001:
			continue
		var fraction := (near_x - start.x) / ray.x
		if fraction <= 0.0 or fraction >= 1.0:
			continue
		var crossing := start + ray * fraction # 与楼梯侧面的切点。
		if crossing.z < _stair_bounds.position.z - margin or crossing.z > _stair_bounds.end.z + margin:
			continue
		var progress := inverse_lerp(_stair_bounds.end.z, _stair_bounds.position.z, crossing.z) # 从起步向阁楼。
		var rail_height := lerpf(1.0, _stair_bounds.end.y, clampf(progress, 0.0, 1.0))
		if crossing.y < rail_height + margin:
			return true
	return false

## 按两端接缝装配地面房间。[param id] 为布局身份，[param module] 需尚未入树。
func attach_room(id: StringName, module: Node3D, atlas: Resource = null) -> bool:
	if module == null or module.get_parent() != null or _rooms.has(id) or not HomeStarterLayout.EXTENSIONS.has(id):
		return false
	var entry := module.get_node_or_null("EntryAnchor") as Node3D # 模块作者提供的有向门洞接缝。
	if entry == null:
		return false
	var slot: Dictionary = HomeStarterLayout.EXTENSIONS[id] # 占地与对应填墙。
	var flip := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) # 两端标记面对彼此。
	var pose: Transform3D = _sockets[id].transform * flip * entry.transform.affine_inverse() # 目标房间变换。
	var center: Vector2 = slot.bounds.get_center() # 模块地坪中心。
	if not pose.basis.is_equal_approx(Basis.IDENTITY) or not pose.origin.is_equal_approx(Vector3(center.x, 0.0, center.y)):
		return false
	if atlas == null:
		atlas = load(ProxyAtlas.path_for(id))
	if atlas == null:
		return false
	module.transform = _living.transform * pose # 所有房间在同一坐标系下独立显隐。
	add_child(module)
	_collect(id, module, atlas)
	_join_bedroom_and_bath()
	var portal: HomeWall = _portals[slot.wall] # 装配前该房间不参与门洞墙的遮挡判断。
	var adjacent: Array = _adjacent_areas.get(portal, []) # 客厅背墙可能同时接通卧室和卫生间。
	adjacent.append(_room_areas[id])
	_adjacent_areas[portal] = adjacent
	portal.open_portal(slot.infill)
	return true

## 两侧装好后只保留一堵实体墙；单独装配任意房间时各有完整隔墙。
func _join_bedroom_and_bath() -> void:
	if _bedroom_divider == null or _bath_divider == null:
		return
	_bath_divider.apply_finish(_bedroom_divider.current_finish(), true)
	_adjacent_areas[_bath_divider] = [_room_areas[&"bedroom"]]

## [param id] 为房间身份。[param floor_finish]、[param wall_finish] 为空时恢复导入材质。
func set_room_finishes(id: StringName, floor_finish: Material, wall_finish: Material) -> bool:
	var module := room(id) # 模块独立持有饰面。
	if module == null:
		return false
	_wall_styles[id] = wall_finish
	var floor_panel := module.get_node("FloorOak") as MeshInstance3D # 保留玄关石砖。
	floor_panel.material_override = floor_finish
	for wall: HomeWall in _wall_sets[id]: # 沿用已有饰面接口。
		wall.apply_finish(wall_finish)
	if HomeStarterLayout.EXTENSIONS.has(id):
		var slot: Dictionary = HomeStarterLayout.EXTENSIONS[id] # 客厅连接墙的背面属于新房间。
		var portal: HomeWall = _portals.get(slot.wall)
		if portal != null:
			if slot.wall == &"WallBack":
				portal.apply_reverse_section(StringName(slot.infill), wall_finish)
			else:
				portal.apply_finish(wall_finish, true)
	if id == &"bedroom" and _bath_divider != null:
		_bath_divider.apply_finish(wall_finish, true)
	return true

## 按落点装配 [param attic_scene] 和 [param stair_scene]。接缝一致才放入实体楼梯。
func _attach_attic(attic_scene: PackedScene, stair_scene: PackedScene, atlas: Resource) -> bool:
	if attic_scene == null or stair_scene == null or _rooms.has(&"attic"):
		return false
	var attic: Node3D = attic_scene.instantiate() # 阁楼局部坐标从二层地坪起算。
	var entry := attic.get_node_or_null("EntryAnchor") as Node3D # GLB 中的楼梯出口。
	if entry == null or not entry.basis.is_equal_approx(Basis.IDENTITY):
		attic.free()
		push_error("家园阁楼缺少有效落点")
		return false
	var offset := HomeStarterLayout.ATTIC_LANDING - entry.position # 对齐二层入口并核对平面。
	if not offset.is_equal_approx(Vector3(0.0, HomeStarterLayout.ATTIC_LANDING.y, 0.0)):
		attic.free()
		push_error("家园阁楼落点未对齐")
		return false
	attic.transform = _living.transform * Transform3D(Basis.IDENTITY, offset)
	add_child(attic)
	_collect(&"attic", attic, atlas)
	_mount_stair(stair_scene, false)
	return true

## 将 [param packed] 的两端接层部件装回阁楼通路，[param spiral] 记录当前样式。
func _mount_stair(packed: PackedScene, spiral: bool) -> void:
	if is_instance_valid(_stairs):
		_stair_motion.freeze()
		_living.remove_child(_stairs)
		_stairs.queue_free()
	_spiral = spiral
	_stairs = packed.instantiate() as Node3D # 两种楼梯都使用原客厅的米制原点。
	_stairs.name = &"InteriorStairs"
	_living.add_child(_stairs)
	var steps := _stairs.get_node("StepsAndBalustrade") as MeshInstance3D # 台阶、梯梁和栏杆的一体网格。
	_stair_bounds = steps.transform * steps.get_aabb()
	_landing = _stairs.get_node("ViewLanding") as MeshInstance3D
	_stair_motion = HomeSurfaceFade.new(_stairs, false, null, true)
	_stair_pick = _make_pick_body(steps)
	_landing_pick = _make_pick_body(_landing)
	_stair_motion.picking_changed.connect(_set_stair_picking)

## 从正式布置 [param records] 更新真实窗洞与阁楼接层。
func _apply_structures(records: Array) -> void:
	var next_window := &"" # 主客厅保留一个独立可换的左窗位。
	_spiral_item = ""
	for record: Dictionary in records: # 存档已校验安装件身份与所属房间。
		var asset := StringName(record.asset) # 目录决定安装类型。
		match HomeDecorLayout.Mount.kind(asset):
			&"window": next_window = asset
			&"stairs": _spiral_item = record.id
	var next_spiral := not _spiral_item.is_empty() # 安装旋梯后才移除原通路。
	var changed := false # 移动普通家具时不重新绘制裁墙。
	if next_window != _window:
		changed = _set_window(next_window)
	if _rooms.has(&"attic") and next_spiral != _spiral:
		var stairs := load(SPIRAL_PATH if next_spiral else STAIR_PATH) as PackedScene # 按当前已保存样式读取。
		if stairs != null:
			_mount_stair(stairs, next_spiral)
			changed = true
	if changed:
		_compose_view()
		if _last_eye.is_finite():
			update_cutaway(_last_eye, true)

## 安装 [param asset] 的窗，空身份回装原窗。落地窗更换带实际墙洞的同轴墙段。
func _set_window(asset: StringName) -> bool:
	var wall: HomeWall = _portals[&"WallLeft"] # 门槛与起居室仍沿用原轴线。
	var tall := asset == &"quartz_picture_window" # 普通款沿用现有矩形洞。
	if tall and _original_left == null:
		var scene := load(TALL_WINDOW_WALL) as PackedScene # 同轴预制墙与缩略图模型独立。
		if scene == null:
			return false
		var model := scene.instantiate() as Node3D # 只取墙，保留旧门槛。
		var visual := model.get_node_or_null(^"WallLeft") as Node3D
		if visual == null:
			model.free()
			return false
		model.remove_child(visual)
		model.free()
		_original_left = wall
		wall.freeze_occlusion()
		wall.set_view(false, false)
		_living.remove_child(wall.visual_node())
		_living.add_child(visual)
		_replace_left_wall(wall, HomeWall.new(visual))
	elif not tall and _original_left != null:
		var original := _original_left # 恢复原墙节点及切墙材质。
		_original_left = null
		wall.freeze_occlusion()
		wall.visual_node().hide()
		_living.remove_child(wall.visual_node())
		wall.visual_node().queue_free()
		_living.add_child(original.visual_node())
		_replace_left_wall(wall, original)
	_window = asset
	wall = _portals[&"WallLeft"]
	wall.set_replacement_window(not asset.is_empty())
	return true

## 把 [param previous] 换成 [param current]，保留相邻房间的饰面与遮挡关系。
func _replace_left_wall(previous: HomeWall, current: HomeWall) -> void:
	var walls: Array = _wall_sets[HomeStarterLayout.LIVING_ID] # 同一墙轴保留原有遍历顺序。
	walls[walls.find(previous)] = current
	_portals[&"WallLeft"] = current
	if _adjacent_areas.has(previous):
		_adjacent_areas[current] = _adjacent_areas[previous]
		_adjacent_areas.erase(previous)
	if _rooms.has(&"living_wing"):
		current.open_portal("LivingWing")
	current.apply_finish(_wall_styles.get(HomeStarterLayout.LIVING_ID))
	current.apply_finish(_wall_styles.get(&"living_wing"), true)

## [param shown] 同步踏步与完整转台的选取代理。
func _set_stair_picking(shown: bool) -> void:
	var layer := HomeInteractable.GROUND_LAYER if shown else 0
	_stair_pick.collision_layer = layer
	_landing_pick.collision_layer = layer if _landing.visible else 0

## 选取使用踏步和栏杆的真实表面，透空位置仍可点选楼梯后的家具。
func _bind_stair_picking() -> void:
	if not _spiral:
		return
	var item := furnishings.placed_piece(_spiral_item) # 模型与库存记录共享选取身份。
	_stair_pick.set_meta(&"home_object", item)
	_landing_pick.set_meta(&"home_object", item)
	if item != null:
		item.bind_structure_motion(_stairs)

## [param id] 和 [param module] 标记房间并登记其墙面。
func _collect(id: StringName, module: Node3D, atlas: Resource) -> void:
	_cutaway_dirty = true
	_rooms[id] = module
	var extent := HomeStarterLayout.footprint(id).size - Vector2.ONE * .84 # 沿墙后退，取实际室内空间。
	_room_areas[id] = AABB(module.global_position + Vector3(-extent.x * .5, .46, -extent.y * .5),
			Vector3(extent.x, .86, extent.y))
	module.set_meta("room_id", id)
	var walls: Array[HomeWall] = [] # 独立于地板家具体积，便于镜头裁切。
	for part: Node in module.get_children(): # 只取模块一级的墙体子节点。
		if part is Node3D and (part.name.begins_with("Wall") or part.name.begins_with("ViewWall")):
			var wall := HomeWall.new(part, id == &"attic", atlas) # 对高度不同的墙使用适合的收放。
			walls.append(wall)
			if id == HomeStarterLayout.LIVING_ID:
				_portals[part.name] = wall
			elif id == &"bedroom" and part.name == &"WallRight":
				_bedroom_divider = wall
			elif id == &"bathroom" and part.name == &"WallLeft":
				_bath_divider = wall
	_wall_sets[id] = walls
	var blockers: Array[StaticBody3D] = [] # 梯口栏杆和楼梯开口边缘是实际遮挡物。
	for mesh_name: StringName in [&"LandingRail", &"Stairwell"]:
		var mesh := module.get_node_or_null(NodePath(mesh_name)) as MeshInstance3D
		if mesh != null:
			blockers.append(_make_pick_body(mesh))
	_fixed_picks[id] = blockers

## [param mesh] 的静态几何参与当前视图的物件选取。
func _make_pick_body(mesh: MeshInstance3D) -> StaticBody3D:
	var body := StaticBody3D.new() # 由房间状态分配射线层。
	body.collision_mask = 0
	mesh.add_child(body)
	var shape := CollisionShape3D.new() # 实体网格不随淡出改变形状。
	shape.shape = mesh.mesh.create_trimesh_shape()
	body.add_child(shape)
	return body

## [param label] 是标记名，[param point] 和 [param outward] 为原客厅局部坐标。
func _marker(label: String, point: Vector3, outward: Vector3) -> Marker3D:
	var marker := Marker3D.new() # 仅用于对齐模块，不参与渲染。
	marker.name = label
	marker.transform = Transform3D(Basis.looking_at(-outward, Vector3.UP), point)
	_living.add_child(marker)
	return marker
