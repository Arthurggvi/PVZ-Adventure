
## 组装单面室内墙的显示、选取代理、门洞填墙与室内饰面。
extends RefCounted
class_name HomeWall

## 当前能承载挂件的实体覆盖率。
signal coverage_changed(coverage: float)

const CutawayRenderer = preload("res://scripts/home/world/home_wall_cutaway_renderer.gd")

## 向镜头投影达到此比例时才把该侧墙面切开。
const HIDE_AT := 0.085
## 回到接近侧视才复原，形成角度滞回。
const SHOW_AT := 0.035
## 镜头到墙的米制距离。近端完全让出室内，远端保留原有墙、门窗和踢脚线的轮廓。
const CUTAWAY_NEAR := 7.25
const CUTAWAY_FAR := 18.0
const DISTANT_VEIL := .26

## 导入资产中的墙体根，局部 +Z 背向所属房间。
var _visual: Node3D
## 与墙体机位对应的目标裁切状态。
var _cut := false
## 完整墙面逆变换，用于检测实际遮挡，收放期间保持不变。
var _plane: Transform3D
## 墙在局部坐标中的有效轮廓。
var _bounds: AABB
## 当前取景的墙局部采样点，前段为本房间或物件，后段为总览中的相邻房间。
var _samples := PackedVector3Array()
## 用于将主取景与相邻房间分开判断，保留原有的遮挡滞回顺序。
var _primary_count := 0
## 物件近景校验墙体的完整厚度。
var _inspect_volume := false
## 各楼层墙面与当地家具使用相同射线层。
var _pick_layer := 1
## 墙体、门窗和饰件同速淡出。
var _motion: CutawayRenderer
var _room_view := false
## 实体墙和门窗的选取代理。
var _fixed: StaticBody3D
## 门洞填墙，每个连接共用墙体的显示状态。
var _closed: Dictionary[String, StaticBody3D] = {}
## 独立观察时封住出入口视线的门扇和选取代理。
var _room_doors: Dictionary[String, StaticBody3D] = {}
## 可以独立替换材质的灰泥和瓷砖面片。
var _finishes: Array[MeshInstance3D] = []
## 墙的背面另有自己的饰面槽，避免跨房间改色。
var _reverse_finishes: Array[MeshInstance3D] = []
## 跨两房的背面有可单独替换的分区。
var _reverse_sections: Dictionary[StringName, MeshInstance3D] = {}

## [param visual] 是导入墙模块。[param upper] 指定对应的楼层射线层。
func _init(visual: Node3D, upper := false, atlas: Resource = null) -> void:
	_visual = visual
	_pick_layer = HomeInteractable.ATTIC_LAYER if upper else HomeInteractable.GROUND_LAYER
	_plane = _visual.global_transform.affine_inverse()
	var core := _visual.get_node(String(_visual.name) + "Core") as MeshInstance3D # 真实墙宽与高度。
	_bounds = core.get_aabb()
	if upper:
		_bounds.size.y = maxf(_bounds.size.y, 2.82)
	_motion = CutawayRenderer.new(_visual, atlas)
	_motion.picking_changed.connect(_sync_picking)
	_motion.solid_changed.connect(coverage_changed.emit)
	_fixed = _pick_body(_visual, [&"Core", &"WindowAndDoor"])
	_finishes.append(_visual.get_node(String(_visual.name) + "InteriorFinish"))
	var reverse_prefix := String(_visual.name) + "ReverseFinish" # 区分墙背面各房间的饰面。
	for part: Node3D in _visual.get_children(): # 将填墙单独登记，保留已预制的门套。
		if part.name.begins_with(reverse_prefix) and part is MeshInstance3D:
			var section := StringName(String(part.name).trim_prefix(reverse_prefix)) # 空身份表示完整背面。
			if section.is_empty():
				_reverse_finishes.append(part)
			else:
				_reverse_sections[section] = part
		elif part.name.begins_with("Infill"):
			var id := String(part.name).trim_prefix("Infill") # 与同名静止门槛配对。
			_closed[id] = _pick_body(part, [&"Core"])
			_visual.get_parent().get_node("Threshold" + id).hide()
			_finishes.append(part.get_node(String(part.name) + "InteriorFinish"))
			_reverse_finishes.append(part.get_node(String(part.name) + "ReverseFinish"))
		elif part.name.begins_with("Reveal"):
			part.hide()
		elif part.name.begins_with("RoomDoor") and part is MeshInstance3D:
			var key := String(part.name).trim_prefix("RoomDoor") # 与实际开通的门洞成对。
			var door_body := StaticBody3D.new() # 单间内的密闭门面挡住直视邻室。
			part.add_child(door_body)
			door_body.collision_mask = 0
			door_body.collision_layer = 0
			var door_shape := CollisionShape3D.new() # 选取用的真实门板轮廓。
			door_shape.shape = part.mesh.create_trimesh_shape()
			door_body.add_child(door_shape)
			_room_doors[key] = door_body
			part.hide()

## [param enabled] 为这段墙属于当前取景。[param room_view] 表示为单间保留闭合门扇。
func set_view(enabled: bool, room_view: bool) -> void:
	_room_view = room_view
	for key: String in _room_doors:
		_room_doors[key].get_parent().visible = enabled and room_view and not _closed.has(key)
		_motion.set_portal_state(key, 0 if _closed.has(key) else (2 if room_view else 1))
	_motion.set_enabled(enabled, room_view)
	_sync_picking(_motion.blocks())

## 返回正式场景中的墙面节点名称。
func wall_name() -> StringName:
	return _visual.name

## 返回可在同一墙轴上交换的正式场景节点。
func visual_node() -> Node3D:
	return _visual

## [param installed] 表示已有定制窗占据原窗洞。隐藏旧框与对应碰撞体，保留实体墙及门洞。
func set_replacement_window(installed: bool) -> void:
	var frame := _visual.get_node_or_null(String(_visual.name) + "WindowAndDoor") as MeshInstance3D # 可替换墙位没有外门一体模型。
	if frame != null:
		frame.visible = not installed
	var pick := _fixed.get_node_or_null(^"WindowAndDoor") as CollisionShape3D # 仍保留原墙芯和门户代理。
	if pick != null:
		pick.set_deferred("disabled", installed)
	_motion.set_proxy_enabled(not installed)

## 给新摆上的挂件同步当前实体覆盖率。
func solid_coverage() -> float:
	return _motion.solid_coverage()

## [param parent] 拥有选取表面。[param surfaces] 是归入同一个静态射线代理的网格名。
func _pick_body(parent: Node3D, surfaces: Array[StringName]) -> StaticBody3D:
	var body := StaticBody3D.new() # 仅用于鼠标/触屏选取，不掺入角色物理。
	body.name = &"PickBody"
	body.collision_mask = 0
	body.collision_layer = _pick_layer
	parent.add_child(body)
	for surface: StringName in surfaces: # 碰撞体保留真实门窗洞，避免整墙盒遮住窗口。
		var visual := parent.get_node_or_null(NodePath(String(parent.name) + String(surface))) as MeshInstance3D # 无门窗的墙只含 Core。
		if visual != null:
			var shape := CollisionShape3D.new() # 简化壳体共享模块坐标。
			shape.name = surface
			shape.shape = visual.mesh.create_trimesh_shape()
			shape.transform = visual.transform
			body.add_child(shape)
	return body

## 缓存 [param area] 的墙局部取样点，仅在构图范围或墙面装配变化时调用。
## 总览的共用墙面还保护 [param neighboring_areas] 的室内视线。
## [param inspect_height] 同时保护近景取景体积的上沿和底部。
func prepare_cutaway(area: AABB, neighboring_areas: Array, inspect_height: bool) -> void:
	_samples.clear()
	_inspect_volume = inspect_height
	_append_slice(area, area.get_center().y)
	if inspect_height:
		_append_slice(area, area.position.y)
		_append_slice(area, area.end.y)
	_primary_count = _samples.size()
	for neighbor: AABB in neighboring_areas: # 仍按门洞装配顺序检查相邻房间。
		_append_slice(neighbor, neighbor.get_center().y)

## 从真实镜头 [param eye] 判断遮挡。[param immediate] 在揭幕前直接布置透明度。
func update_cutaway(eye: Vector3, immediate: bool) -> void:
	var eye_local := _plane * eye # 透视射线的共同出发点，计入左右界面的镜头位移。
	_cut = _occludes(eye_local, 0, _primary_count, _inspect_volume)
	if not _cut and _primary_count < _samples.size():
		_cut = _occludes(eye_local, _primary_count, _samples.size(), false)
	var veil := 0.0 # 近景完全打开遮挡面。
	if _cut:
		var nearest := eye_local.clamp(_bounds.position, _bounds.end) # 点到整段有限墙面的距离，旋转时连续变化。
		var distance := eye_local.distance_to(nearest)
		veil = DISTANT_VEIL * smoothstep(CUTAWAY_NEAR, CUTAWAY_FAR, distance)
	_motion.set_cutaway(_cut, veil, immediate)

## 将 [param area] 在世界高度 [param height] 的中心和四个内角变换到墙局部。
func _append_slice(area: AABB, height: float) -> void:
	var center := area.get_center() # 斜向观察时优先检测中心。
	var start := area.position # 对角的世界坐标。
	var end := area.end
	_samples.append(_plane * Vector3(center.x, height, center.z))
	_samples.append(_plane * Vector3(start.x, height, start.z))
	_samples.append(_plane * Vector3(start.x, height, end.z))
	_samples.append(_plane * Vector3(end.x, height, start.z))
	_samples.append(_plane * Vector3(end.x, height, end.z))

## 取 [param first] 至 [param limit]（不含）的采样点与局部 [param eye] 连成有限线段。
## [param volume] 检查墙的真实厚度，避免靠近俯视时墙顶从中面漏过。
func _occludes(eye: Vector3, first: int, limit: int, volume: bool) -> bool:
	var margin := .105 if _cut else .02 # 已虚化的墙在越过边缘后才重新变实。
	if volume:
		var slab := _bounds.grow(margin) # 近景也测试能够实际挡住盆底的墙帽。
		for index: int in range(first, limit): # 先查中部，再查底缘与上沿。
			if slab.intersects_segment(_samples[index], eye) != null:
				return true
		return false
	var threshold := SHOW_AT if _cut else HIDE_AT # 侧视时留出角度滞回。
	var min_x := _bounds.position.x - margin # 有限墙面的扩展横向边界。
	var max_x := _bounds.end.x + margin
	var min_y := _bounds.position.y - margin # 有限墙面的扩展纵向边界。
	var max_y := _bounds.end.y + margin
	for index: int in range(first, limit): # 相邻房间沿用各自的中心与角点。
		var point := _samples[index] # 已知的墙局部起点。
		var ray := eye - point # 透视下各采样线的方向不同。
		if absf(ray.z) <= maxf(.001, Vector2(ray.x, ray.z).length() * threshold):
			continue
		var fraction := -point.z / ray.z # 墙面必须在观察点和真实镜头之间。
		if fraction <= 0.0 or fraction >= 1.0:
			continue
		var crossing := point + ray * fraction # 有限线段与有限墙面的交点。
		if crossing.x >= min_x and crossing.x <= max_x and crossing.y >= min_y and crossing.y <= max_y:
			return true
	return false

## [param shown] 表示墙体达到遮挡阈值，同步门扇、固定墙和填墙的选取代理。
func _sync_picking(shown: bool) -> void:
	_fixed.collision_layer = _pick_layer if shown else 0
	for body: StaticBody3D in _closed.values(): # 只恢复尚未卸下的填墙。
		body.collision_layer = _pick_layer if shown else 0
	for body: StaticBody3D in _room_doors.values():
		body.collision_layer = _pick_layer if shown and body.get_parent().visible else 0

## [param name] 是装配数据指定的连接段；如存在，仅拆除对应砌块并露出门套。
func open_portal(name: String) -> void:
	var body: StaticBody3D = _closed.get(name) # 未登记的门洞不能被重复卸下。
	if body == null:
		return
	var fill: Node3D = body.get_parent() # 真实的可拆墙段，其余墙体保持原位。
	body.collision_layer = 0
	fill.hide()
	_closed.erase(name)
	_visual.get_node("Reveal" + name).show()
	_visual.get_parent().get_node("Threshold" + name).show()
	_motion.set_portal_state(name, 2 if _room_view else 1)

## 房间交接只调节本墙的独立显示乘数。
func set_stage_alpha(alpha: float) -> void:
	_motion.set_stage_alpha(alpha)

## [param finish] 为空时恢复原图集。[param reverse] 选择分别属于两间房的墙面。
func apply_finish(finish: Material, reverse := false) -> void:
	for panel: MeshInstance3D in (_reverse_finishes if reverse else _finishes): # 包括仍存在的连接段。
		_motion.set_finish(panel, finish)

## [param section] 对应背面的相邻房间。[param finish] 为空时恢复导入饰面。
func apply_reverse_section(section: StringName, finish: Material) -> void:
	var panel: MeshInstance3D = _reverse_sections.get(section) # 双接缝墙背面只修改指定的半幅。
	if panel != null:
		_motion.set_finish(panel, finish)

## 返回所属房间的自定义饰面，合并重复隔墙时用于交接。
func current_finish() -> Material:
	return _motion.finish_of(_finishes[0])

## 房间交接保留实际透明度，避免打断环绕时墙体回弹。
func freeze_occlusion() -> void:
	_motion.freeze()

## 是否为单间取景补齐的入口侧。
func is_view_wall() -> bool:
	return _visual.name.begins_with("ViewWall")

## 返回目标裁切状态。
func is_cut() -> bool:
	return _cut
