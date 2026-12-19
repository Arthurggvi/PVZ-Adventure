## 根据玩家摆放的记录装配家具，保留原有模型实例和机械姿态。
extends RefCounted
class_name HomeFurnitureSet

## 正式布置覆盖场景前先归还正在游玩的同一批家具实例。
signal layout_applying
## 正式组装完成后，将已安装的楼梯身份同步给实体射线。
signal layout_applied

const RenderBatches = preload("res://scripts/home/editing/home_furniture_render_batches.gd")
## 开合模型在原占位外的最大缓冲，单位米。摆布局部包络不随动画修改。
const OPEN_BUFFER := .06
## 单间内全部无阴影灯的能量上限，开关其他灯时已亮灯的强度保持稳定。
const ROOM_LAMP_ENERGY := 2.45
var _render_batches := RenderBatches.new()

## 按房间身份查找正式装配的 Node3D。
var _find_room: Callable
## 正式墙面查询，可在纯画廊中省略。
var _find_wall: Callable
## 家具成批提交前同步墙体与楼梯的安装状态。
var _update_structure: Callable
## 首次摆放或预览时才获取模型资源。
var _definitions: Dictionary[StringName, HomeAssetDefinition] = {}
## 真实摆件保留其定义；额外的浏览缓存最多保留六种近期资产。
const IDLE_DEFINITION_LIMIT := 6
var _recent_definitions: Array[StringName] = []
## 房间中可编辑家具的容器。
var _holders: Dictionary[StringName, Node3D] = {}
## 场景中的稳定物件实例。
var _placed: Dictionary[String, HomeInteractable] = {}
## 房间成员索引随正式布置事务提交；临时物理移动不改变归属。
var _room_index: Dictionary[StringName, Array] = {}
## 存档只含关灯的实例，首帧按同一份状态装配。
var _dark_lamps: Dictionary = {}
## 新装配的灯也跟随当前房间交接覆盖率。
var _light_stage := 1.0
## 当前独立取景的房间，空身份显示一楼总览。
var _view_room: StringName
## 房间运镜期间由已有裁切系统统一显示家具。
var _suspended := false

## [param find_room] 与 [param find_wall] 查询实际房间和墙面，[param update_structure] 应用结构物。
func _init(find_room: Callable, find_wall: Callable = Callable(), update_structure: Callable = Callable()) -> void:
	_find_room = find_room
	_find_wall = find_wall
	_update_structure = update_structure

## [param asset] 的正式装配资源路径，供实例和场景的准备批次共用。未知资产返回空字符串。
static func resource_path(asset: StringName) -> String:
	var data: Dictionary = HomeDecorCatalog.ASSETS.get(asset, {}) # 模型与定义的选取由家具目录决定。
	if data.is_empty():
		return ""
	if data.has("definition"):
		return "res://resources/home/%s.tres" % data.definition
	return "res://assets/home/models/starter/%s.glb" % asset

## 首次选择 [param asset] 时载入模型。已有交互资源的物品继续使用原装配。
func definition(asset: StringName) -> HomeAssetDefinition:
	if _definitions.has(asset):
		_touch_definition(asset)
		return _definitions[asset]
	var path := resource_path(asset) # 与试铺档案家具的资源准备使用同一个入口。
	if path.is_empty():
		return null
	var data: Dictionary = HomeDecorCatalog.ASSETS[asset] # 目录提供占地和选取尺寸。
	var result: HomeAssetDefinition
	if data.has("definition"):
		result = load(path) as HomeAssetDefinition
	else:
		var model := load(path) as PackedScene # 各家具都有独立的原材质模型。
		if model == null:
			return null
		result = HomeAssetDefinition.new()
		result.asset_id = asset
		result.model = model
		result.hit_size = Vector3(data.size.x, data.height, data.size.y)
		result.hit_center = Vector3.UP * float(data.height) * .5
		result.pick_boxes = HomeDecorLayout.Geometry.pick_boxes(asset)
		result.solid_only_boxes = HomeDecorLayout.Geometry.solid_only_boxes(asset)
		result.focus_offset = result.hit_center
	if result != null:
		_definitions[asset] = result
		_touch_definition(asset)
		_trim_definitions()
	return result

## 目录浏览使用有界 LRU；已有摆件和拖动预览自行持有活动资源引用。
func _touch_definition(asset: StringName) -> void:
	_recent_definitions.erase(asset)
	_recent_definitions.append(asset)

## 不逐帧扫描，不驱逐场景中的资产，避免再放同类家具失去共享网格。
func _trim_definitions() -> void:
	var used: Dictionary = {}
	for object: HomeInteractable in _placed.values():
		if is_instance_valid(object) and object.definition != null:
			used[object.definition.asset_id] = true
	var idle := 0
	for asset: StringName in _recent_definitions:
		if not used.has(asset):
			idle += 1
	for asset: StringName in _recent_definitions.duplicate():
		if idle <= IDLE_DEFINITION_LIMIT:
			break
		if not used.has(asset):
			_definitions.erase(asset)
			_recent_definitions.erase(asset)
			idle -= 1

## [param object] 是否为玩家已摆放的可编辑家具。
func contains(object: HomeInteractable) -> bool:
	return is_instance_valid(object) and _placed.get(String(object.object_id)) == object

## 通过稳定摆件身份 [param id] 查询已经装配的真实家具。
func placed_piece(id: String) -> HomeInteractable:
	return _placed.get(id)

## 返回 [param id] 内全部已摆的家具。包括暂时移动过的原实例。
func room_pieces(id: StringName) -> Array[HomeInteractable]:
	if not _room_index.has(id):
		return []
	# 返回独立数组，调用方的排序或修改不影响正式索引。
	return _room_index[id].duplicate()

## 保留正式摆件表的迭代顺序，跨房、收回及部分装配共用同一提交点。
func _rebuild_room_index() -> void:
	_room_index.clear()
	for object: HomeInteractable in _placed.values():
		if not _room_index.has(object.room_id):
			var members: Array[HomeInteractable] = []
			_room_index[object.room_id] = members
		_room_index[object.room_id].append(object)

## 用 [param object] 的实物包络检查临近件，只缩短视觉开合的有效行程。
func prepare_motion(object: HomeInteractable) -> void:
	if not object.has_open_motion():
		return
	var parent := _holder(object.room_id) # 用同一房间完成面比较真实坐标。
	if parent == null:
		return
	var inverse := parent.global_transform.affine_inverse()
	var bounds := _motion_bounds(object, inverse)
	var clearance := OPEN_BUFFER
	if HomeDecorLayout.Mount.kind(object.definition.asset_id).is_empty():
		var floor := HomeStarterLayout.interior_floor(object.room_id)
		clearance = minf(clearance, minf(bounds.position.x - floor.position.x, floor.end.x - bounds.end.x))
		clearance = minf(clearance, minf(bounds.position.z - floor.position.y, floor.end.y - bounds.end.z))
	for neighbor: HomeInteractable in room_pieces(object.room_id):
		if neighbor == object or not neighbor.visible or HomeDecorCatalog.ASSETS[neighbor.definition.asset_id].get("rug", false):
			continue
		var other := _motion_bounds(neighbor, inverse)
		if bounds.end.y <= other.position.y + .008 or other.end.y <= bounds.position.y + .008:
			continue
		var x := maxf(0.0, maxf(bounds.position.x - other.end.x, other.position.x - bounds.end.x))
		var z := maxf(0.0, maxf(bounds.position.z - other.end.z, other.position.z - bounds.end.z))
		clearance = minf(clearance, Vector2(x, z).length())
	object.set_opening_motion(clampf((clearance - .004) / (OPEN_BUFFER - .004), 0.0, 1.0))

## [param object] 转换到 [param inverse] 表示的房间空间，保留旋转及真实台面高度。
static func _motion_bounds(object: HomeInteractable, inverse: Transform3D) -> AABB:
	var size := object.definition.hit_size
	return inverse * object.global_transform * AABB(object.definition.hit_center - size * .5, size)

## 只在展示范围内有实际家具时才提示抓取。
func has_visible_pieces() -> bool:
	for object: HomeInteractable in _placed.values(): # 沿用选取范围，包括物理移动中的家具。
		if _pickable(object.room_id):
			return true
	return false

## 家具开始物理移动或归位后更新静态实例批次，无需逐帧重建。
func refresh_render_batches() -> void:
	_render_batches.sync(_placed, _holders)

## [param id] 是搬动的家具身份。[param carried] 同时隐藏其承载的台灯。
func set_carried(id: String, carried: bool) -> void:
	for object: HomeInteractable in _placed.values(): # 承载关系只有一层。
		if String(object.object_id) == id or object.support_id == id:
			object.set_carried(carried)
	_render_batches.sync(_placed, _holders)

## 房间过渡使用真实模型材质；过渡完成再恢复静态 GPU 实例批次。
func set_batch_suspended(value: bool) -> void:
	_suspended = value
	_render_batches.suspend(value, _placed, _holders)
	for object: HomeInteractable in _placed.values():
		object.suspend_motion(value)

## [param room_id] 是当前唯一展示房间，空身份允许选取一楼家具。
func set_view(room_id: StringName) -> void:
	_view_room = room_id
	for object: HomeInteractable in _placed.values(): # 只切换选取层，保留实际模型。
		_bind_mount_wall(object)
		object.set_room_pickable(_pickable(object.room_id))

## [param dark_lamps] 是已保存的关灯身份。[param immediate] 用于初次入场。
func set_lamp_states(dark_lamps: Dictionary, immediate := false) -> void:
	_dark_lamps = dark_lamps.duplicate()
	for id: String in _placed: # 已装配的灯就地更新，新实例使用同一份字典。
		_placed[id].set_lamp_on(not _dark_lamps.has(id), immediate)

## [param alpha] 是原有空间切换的舞台覆盖率。
func set_light_stage(alpha: float) -> void:
	_light_stage = alpha
	for lamp: HomeInteractable in _placed.values(): # 发光跟随模型的空间交接。
		if lamp.is_lamp():
			lamp.set_light_stage(alpha)

## 由 [param records] 同步布置。[param mounted] 非空时只装配本次新加入的房间。
func apply(records: Array, mounted: Array[StringName] = []) -> void:
	if mounted.is_empty():
		layout_applying.emit()
	if _update_structure.is_valid() and (mounted.is_empty() or &"living_room" in mounted or &"attic" in mounted):
		_update_structure.call(records)
	var pieces := HomeDecorLayout.pieces(records) # 只解析玩家明确放入房间的家具。
	for id: String in _placed.keys(): # 收起的件立即停止选取并离开场景。
		if not pieces.has(id) and (mounted.is_empty() or _placed[id].room_id in mounted):
			var removed: HomeInteractable = _placed[id] # 释放原实例前先停用射线代理。
			removed.set_carried(true)
			removed.get_parent().remove_child(removed)
			removed.queue_free()
			_placed.erase(id)
	for id: String in pieces: # 按当前快照更新位置。
		var piece: Dictionary = pieces[id] # 房间局部坐标、朝向和高度。
		if not mounted.is_empty() and piece.room not in mounted:
			continue
		var parent := _holder(piece.room) # 容器跟随房间的显示和过渡。
		if parent == null:
			continue
		var object: HomeInteractable = _placed.get(id) # 保留已存在的家具和机械状态。
		if object == null:
			var asset := definition(piece.asset) # 仅新实例请求资源，已存在的实例无需重新查询。
			if asset == null:
				continue
			object = _spawn(id, piece, asset, parent)
		elif object.get_parent() != parent:
			object.reparent(parent, false)
		object.room_id = piece.room
		object.support_id = piece.support
		object.support_surface = piece.surface
		object.grid_point = piece.point
		object.position = Vector3(piece.center.x, piece.height, piece.center.y)
		object.placement_turns = piece.turns
		object.basis = piece.basis
		object.set_carried(false)
		object.set_room_pickable(_pickable(object.room_id))
	# 父承托物可能晚于子物件装配；全部实例存在后才绑定同一墙面。
	for object: HomeInteractable in _placed.values():
		_bind_mount_wall(object)
	_rebuild_room_index()
	_balance_room_lamps()
	_render_batches.sync(_placed, _holders)
	_trim_definitions()
	layout_applied.emit()

## 在布置有变化时重分配能量。选房、经过暗墙或开关灯时，其余灯不会重新调亮。
func _balance_room_lamps() -> void:
	var totals: Dictionary[StringName, float] = {} # 按每盏灯具的设计上限汇总两层各房间。
	for object: HomeInteractable in _placed.values(): # 首轮仅累计设计能量。
		if object.is_lamp():
			totals[object.room_id] = float(totals.get(object.room_id, 0.0)) + object.lamp_nominal_energy()
	for object: HomeInteractable in _placed.values(): # 额度在同间房的灯之间按比例分配。
		if object.is_lamp():
			object.set_lamp_budget(ROOM_LAMP_ENERGY / maxf(ROOM_LAMP_ENERGY, totals[object.room_id]))

## 让 [param object] 跟随当前真正可见的墙面，包括房间共用隔墙。
func _bind_mount_wall(object: HomeInteractable) -> void:
	var anchor: HomeInteractable = object if object.support_id.is_empty() else _placed.get(object.support_id) # 承托组共享实际墙。
	var wall: RefCounted = null
	if _find_wall.is_valid() and is_instance_valid(anchor) and HomeDecorLayout.Mount.kind(anchor.definition.asset_id) in [&"wall", &"window"]:
		var turns := anchor.placement_turns # 墙轴取承托者的稳定逻辑朝向。
		wall = _find_wall.call(anchor.room_id, HomeDecorLayout.Mount.WALL_NAMES[turns])
	object.bind_wall(wall, anchor != object)

## [param room_id] 是否属于当前取景集合。
func _pickable(room_id: StringName) -> bool:
	return room_id != &"attic" if _view_room.is_empty() else room_id == _view_room

## 建立 [param room_id] 的家具容器。未装配的房间不生成模型。
func _holder(room_id: StringName) -> Node3D:
	if not _holders.has(room_id):
		var room: Node3D = _find_room.call(room_id) # 容器随房间显示。
		if room == null:
			return null
		var holder := Node3D.new() # 坐标始终相对正式房间。
		holder.name = &"Furniture"
		room.add_child(holder)
		_holders[room_id] = holder
	return _holders[room_id]

## 使用 [param asset] 在 [param parent] 装入 [param id] 指定的 [param piece]。
func _spawn(id: String, piece: Dictionary, asset: HomeAssetDefinition, parent: Node3D) -> HomeInteractable:
	var data: Dictionary = HomeDecorCatalog.ASSETS[piece.asset] # 目录共享显示名与台灯配置。
	var object := HomeInteractable.new() # 同一个场景入口支持带行为或普通静态模型。
	object.name = id
	object.object_id = StringName(id)
	object.room_id = piece.room
	object.definition = asset
	object.display_name = data.name
	object.structure_proxy = data.get("mount", &"") == &"stairs"
	if HomeDecorCatalog.is_light(asset.asset_id) and not data.has("definition"):
		var glow := OmniLight3D.new() # 有内置 Accent 的灯继续使用其作者配置。
		glow.name = &"Accent"
		glow.position.y = float(data.height) * float(data.get("light_height_ratio", .77))
		glow.light_color = data.get("light", Color("#ffbd86"))
		glow.light_energy = float(data.get("light_energy", .43))
		glow.light_specular = .25
		glow.omni_attenuation = 1.35
		glow.omni_range = 1.65 if glow.light_energy <= .22 else 2.45
		if data.get("mount") == &"ceiling":
			glow.omni_range = 3.10 # 吊灯的补光延伸至吊挂下方的地面。
		object.add_child(glow)
	parent.add_child(object)
	object.set_light_stage(_light_stage)
	object.set_lamp_on(not _dark_lamps.has(id), true)
	_placed[id] = object
	object.suspend_motion(_suspended)
	object.motion_submission_changed.connect(refresh_render_batches)
	return object
