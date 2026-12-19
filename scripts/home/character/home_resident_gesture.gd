## 园丁的点选与搬动。选区跟随蒙皮，落脚位置共用住户实际使用的地坪和障碍。
class_name HomeResidentGesture
extends RefCounted

## 与自主散步共用地面净空规范，玩家可直接将园丁抱过家具。
const Navigation = preload("res://scripts/home/character/home_resident_navigation.gd")
## 持有时鞋底离开地面的高度，单位米。
const LIFT := .10

## 指针已实际接管园丁时为真，跟随镜头暂时停在取景位置。
var carrying := false
## 当前指针对应的地面足以安全放下园丁。
var can_drop := false
## 受控居民及其当前家园。
var _resident: HomeResident
## 实体户型决定可见的放置区域。
var _world: HomeStarterWorld
## 投影使用玩家正在观察的镜头。
var _camera: Camera3D
## 选区附在相应骨骼上，在走路、倒地和起身时都跟随实际姿态。
var _volumes: Array[Node3D] = []
## 玩家搬动使用独立的地坪快照，保留居民原有寻路状态以便取消。
var _navigation: Navigation
## 保持最初抓住的部位在指针下的世界水平面。
var _plane := Plane(Vector3.UP)
## 真实抓取点到脚底的水平偏移。
var _offset := Vector3.ZERO
## 抓取之前的脚底，取消时退回该处。
var _origin := Vector3.ZERO
## 抓取之前的实际房间。
var _origin_room: StringName
## 最近可以放下园丁的世界坐标。
var _feet := Vector3.ZERO
## 最近的合法地坪所属房间。
var _room: StringName


## 为 [param resident] 建立动态选区，以 [param world] 和 [param camera] 判断视线与地坪。
func _init(resident: HomeResident, world: HomeStarterWorld, camera: Camera3D) -> void:
	_resident = resident
	_world = world
	_camera = camera
	_navigation = Navigation.new(world)
	# 这里的尺寸来自封板 GLB 的静止素体，单位米。逆绑定矩阵把它们送到各自骨骼。
	var skeleton := resident.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D # 服装和脸共用的正式骨架。
	var mesh := skeleton.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D # 从蒙皮网格取得绑定姿态。
	var skin := mesh.skin # 存储原画素体到各骨骼的逆变换。
	var head := _joint(skeleton, &"J_Bip_C_Head") # 发帽和脸共用同一骨骼，分别保留宽度。
	_volume(head, skin, Vector3(0, .965, -.010), Vector3(.164, .163, .141))
	_volume(head, skin, Vector3(0, 1.107, -.042), Vector3(.229, .073, .199))
	_volume(_joint(skeleton, &"J_Bip_C_Chest"), skin, Vector3(0, .639, 0), Vector3(.120, .176, .101))
	for side: int in [-1, 1]: # 左右裤腿、靴子和袖口分别跟随相应关节。
		var prefix := "J_Bip_L_" if side == 1 else "J_Bip_R_" # 左右沿用 Shipa 骨架的命名。
		_volume(_joint(skeleton, prefix + "UpperLeg"), skin, Vector3(side * .064, .404, 0), Vector3(.087, .161, .092))
		_volume(_joint(skeleton, prefix + "LowerLeg"), skin, Vector3(side * .067, .160, .002), Vector3(.074, .157, .093))
		_volume(_joint(skeleton, prefix + "UpperArm"), skin, Vector3(side * .130, .767, -.016), Vector3(.099, .062, .066))
		_volume(_joint(skeleton, prefix + "LowerArm"), skin, Vector3(side * .292, .768, -.017), Vector3(.106, .034, .039))


## 让射线选区跟随 [param skeleton] 中名为 [param bone] 的最终骨姿。
func _joint(skeleton: Skeleton3D, bone: StringName) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new() # 原生骨骼挂点也会接收局部布娃娃修改器的姿态。
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	return attachment


## 把绑定姿态下的 [param center] 与椭球半轴 [param radii] 转到 [param joint] 的局部坐标。
## [param skin] 来自实际绘制的模型，仅在创建时读取。
func _volume(joint: BoneAttachment3D, skin: Skin, center: Vector3, radii: Vector3) -> void:
	for index: int in skin.get_bind_count(): # 导入器按名绑定，兼容有数值骨索引的蒙皮。
		var named := skin.get_bind_name(index) # 具名绑定的数值索引可以是 -1。
		if named != joint.bone_name and not (named.is_empty() and joint.bone_idx >= 0 and skin.get_bind_bone(index) == joint.bone_idx):
			continue
		var volume := Node3D.new() # 只在指针选取时作球面求交，不参与房间刚体求解。
		joint.add_child(volume)
		volume.transform = skin.get_bind_pose(index) * Transform3D(Basis.from_scale(radii), center)
		_volumes.append(volume)
		return


## 返回 [param origin] 至首个房间遮挡面 [param end] 之间最近的园丁表面，无命中返回无穷坐标。
func surface(origin: Vector3, end: Vector3) -> Vector3:
	if carrying or not _resident.is_model_visible():
		return Vector3.INF
	var nearest := Vector3.INF # 最近命中会缩短后续骨骼选区的有效射线。
	for volume: Node3D in _volumes: # 将射线变到单位球，保留帽檐与裤腿实际的扁长比例。
		var inverse := volume.global_transform.affine_inverse() # 同时校正朝向与非均匀半轴。
		var contact := Geometry3D.segment_intersects_sphere(inverse * origin, inverse * end, Vector3.ZERO, 1.0) # 第一个元素是可见表面。
		if not contact.is_empty():
			nearest = volume.to_global(contact[0])
			end = nearest
	return nearest


## 从 [param hit] 抓起当前可见的园丁，记录真实鞋底和房间以支持撤销。
func begin(hit: Vector3) -> bool:
	if carrying or not hit.is_finite() or not _resident.begin_player_move():
		return false
	carrying = true
	can_drop = false
	_origin = _resident.global_position
	_origin_room = _resident.room_id
	_feet = _origin
	_room = _origin_room
	_plane = Plane(Vector3.UP, hit.y)
	_offset = (_origin - hit).slide(Vector3.UP)
	return true


## [param screen] 为真实镜头的逻辑像素。在已显示、已装配的任意合法地面上预览放置。
func move(screen: Vector2) -> void:
	can_drop = false
	if not carrying:
		return
	var projected: Variant = _plane.intersects_ray(_camera.project_ray_origin(screen), _camera.project_ray_normal(screen)) # 与水平面平行时无交点。
	if not projected is Vector3:
		return
	var candidate: Vector3 = projected + _offset # 确认落地时只采用所在地坪的标高。
	for id: StringName in HomeStarterLayout.ROOM_NAMES: # 总览可搬到相邻的已开房间，单间采用其可见地坪。
		if not _world.room_in_view(id):
			continue
		var module := _world.room(id) # 每个模块独自定义踢脚线与落地高度。
		var local := module.to_local(candidate) # 地坪净空使用房间的局部 XZ。
		if not HomeStarterLayout.interior_floor(id).has_point(Vector2(local.x, local.z)):
			continue
		local.y = 0
		var floor_point := module.to_global(local) # 给角色的最终落地锚点为世界坐标。
		_navigation.read_floor(id)
		if not _navigation.can_stand(_world.room(HomeStarterLayout.LIVING_ID).to_local(floor_point)):
			return
		_room = id
		_feet = floor_point
		can_drop = true
		_resident.global_position = _feet + Vector3.UP * LIFT
		return


## [param commit] 为真时在最近一次合法指针位置落脚，松在障碍或被系统打断则归还原处。
func finish(commit: bool) -> void:
	if not carrying:
		return
	carrying = false
	var moved := commit and can_drop and (_origin_room != _room or _origin.distance_to(_feet) > .012) # 原地轻晃无需清除原行动。
	_resident.finish_player_move(_room if moved else _origin_room, _feet if moved else _origin, moved)
	can_drop = false
