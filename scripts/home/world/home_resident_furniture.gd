## 正式家具的居民交互位置。坐垫、枕头、盆土和屏面来自各自 GLB，统一输出可供居民寻路的世界坐标。
class_name HomeResidentFurniture
extends RefCounted

## 屏幕由家园的现有唯一解码器控制。
const Media = preload("res://scripts/home/world/home_furniture_media.gd")
## 身体半径取自同一套寻路，另给挡脚的家具边缘留三厘米余量。
const Navigation = preload("res://scripts/home/character/home_resident_navigation.gd")
## 水第一次真正入盆前在盆上登记，取消、重复接触和归位均不会额外结算。
const PENDING_WATER := &"_resident_water_pending"
## 园丁举起真实手壶后仍可让水顺重力下落的最高土面，单位米。
const MAX_SOIL_HEIGHT := .76
## 各坐面的坐骨受力位置，单位米。小园丁的膝盖在臀前约 .23 米，臀部须靠近前缘，给小腿和靴子让出空间。
## 有关节的条目相对下方指定的关节，其他条目相对模型根。
const SEATS := {
	&"starter_desk_chair": [Vector3(0, .010, .150)],
	&"lounge_sofa": [Vector3(-.423, .521, .325), Vector3(.426, .521, .325)],
	&"attic_stool": [Vector3(0, .415, .126)],
	&"kitchen_bench": [Vector3(-.245, .505, .037), Vector3(.245, .505, .037)],
	&"floor_lounger": [Vector3(0, .177, .192)],
	&"hanging_egg_chair": [Vector3(-.004, -1.285, -.007)],
	&"rocking_chair": [Vector3(0, .095, .152)],
	&"bean_bag_chair": [Vector3(-.016, .364, .311)],
	&"leather_swivel_chair": [Vector3(0, .132, .150)],
	&"gaming_chair": [Vector3(0, .153, .17)],
	&"tatami_seat": [Vector3(0, .073, .309)],
	&"window_bench": [Vector3(0, .532, .12)],
	&"plush_floor_cushion": [Vector3(0, .163, .168)],
	&"bed_end_storage_bench": [Vector3(-.27, .586, .12), Vector3(.27, .586, .12)],
	&"freestanding_hammock": [Vector3(0, -.556, .251)],
}
## 会升降、转动、摇摆或局部压缩的坐盘枢轴，坐下后由同一节点携带角色。
const SEAT_PARTS := {
	&"starter_desk_chair": &"SeatAnchor", &"floor_lounger": &"MotionLoungeSeat",
	&"hanging_egg_chair": &"MotionEggBasket", &"rocking_chair": &"MotionRockingFrame",
	&"bean_bag_chair": &"MotionBeanBag", &"leather_swivel_chair": &"MotionLeatherSeat",
	&"gaming_chair": &"MotionGamingSeat", &"tatami_seat": &"MotionTatamiCenter",
	&"plush_floor_cushion": &"MotionPlushPad",
	&"freestanding_hammock": &"MotionHammockSling",
}
## 能从长边两侧落座的无靠背家具；圆凳和地垫还能从另外两侧使用。
const TWO_SIDED := [&"attic_stool", &"kitchen_bench", &"tatami_seat", &"plush_floor_cushion", &"bed_end_storage_bench", &"freestanding_hammock"]
## 朝外露土面落水的局部坐标；有盖玻璃瓶、干花和关在玻璃柜里的小盆不提供土面。
const SOIL := {
	&"catalog_monstera": Vector3(.09, .345, .10),
	&"catalog_cactus_arrangement": Vector3(.015, .151, .13),
	&"catalog_bonsai": Vector3(.04, .136, .09),
	&"catalog_giant_mushroom": Vector3(.17, .258, -.09),
	&"catalog_hanging_pothos": Vector3(0, .526, .08),
}
## 竖起的手掌拍到机壳正面。电视从右侧边框、扬声器面到下框按高度择一，洗衣机固定选择左上面板。
const CASINGS := {
	&"crt_tv": [Vector3(.29, .44, .265), Vector3(.30, .20, .265), Vector3(-.16, .095, .257), Vector3(.01, .061, .230)],
	&"washing_machine": [Vector3(-.13, .79, .232)],
}
## 各设备从真屏面量起的观看距离，单位米；投影从悬空的投影画面开始量。
const VIEW_DISTANCE := {
	&"crt_tv": .94, &"retro_computer": .83, &"dual_monitor_pc": .94,
	&"arcade_cabinet": .56, &"handheld_console": .54, &"projector": 1.47,
}

## [param piece] 能实际提供的动作种类；单个动作的走近位置由 [method slots] 给出。
static func actions(piece: HomeInteractable) -> Array[StringName]:
	var result: Array[StringName] = [] # 资产身份与玩家存档中的单件摆放身份分开。
	if not is_instance_valid(piece) or piece.definition == null or piece.resident_model() == null:
		return result
	var id := piece.definition.asset_id # 查询正式目录，未知摆件没有通用点头动作。
	if SEATS.has(id):
		result.append(&"sit")
	if id == &"bedroom_bed":
		result.append(&"lie")
	if id == HomePlantingRules.POT_ASSET or SOIL.has(id):
		var room := piece.get_parent_node_3d() # 实际花盆土面及装配标高；不禁止玩家高处种植。
		var target := water_target(piece)
		if room != null and target.is_finite() and room.to_local(target).y <= MAX_SOIL_HEIGHT:
			result.append(&"water")
	if CASINGS.has(id):
		result.append(&"pat")
	if VIEW_DISTANCE.has(id):
		result.append(&"watch")
	return result

## [param piece] 当前能否进行 [param kind]。[param media] 提供点播状态，[param planting] 校验作物；
## [param autonomous] 区分住户主动照料与玩家交代的首次教学浇水。
static func available(piece: HomeInteractable, kind: StringName, media: Media, planting: HomePlantingFlow = null, autonomous := false) -> bool:
	if kind not in actions(piece):
		return false
	if kind == &"watch":
		return is_instance_valid(media) and media.can_resident_watch(piece)
	if kind == &"water" and planting != null and piece.definition.asset_id == HomePlantingRules.POT_ASSET:
		return planting.resident_can_water(piece, autonomous)
	return true

## 返回 [param piece] 上 [param kind] 的候选。[param planting] 补齐尚未装配作物外观的土层信息。approach 是地坪行走终点，anchor 是坐/躺承重点或站立脚心，
## target 是枕头、土面、机壳或屏幕；facing 沿人物正 Z，躺下时指往脚端。carrier 可把承重点绑定到真实运动部件。
static func slots(piece: HomeInteractable, kind: StringName, planting: HomePlantingFlow = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 只有实际装配且能定位的部件才会返回候选。
	if kind not in actions(piece):
		return result
	var art := piece.resident_model() # 缩放来自资源；局部坐面始终随真实模型的变换。
	var floor := piece.get_parent_node_3d() # Furniture 容器的局部 Y=0 就是这一间房的真实地坪。
	if floor == null:
		return result
	var bounds := _obstacle_bounds(piece, floor) # 行走终点还必须避开承载电视、电脑、小盆的桌柜。
	match kind:
		&"sit": _seat_slots(result, piece, art, floor, bounds)
		&"lie": _bed_slots(result, art, floor, bounds)
		_: _standing_slots(result, piece, art, floor, bounds, kind, planting)
	return result

## 获取 [param art] 自身或其子树中的 [param label]，兼容导入器把单网格部件作为根节点。
static func _part(art: Node3D, label: StringName) -> Node3D:
	return art if art.name == label else art.find_child(String(label), true, false) as Node3D

## 把 [param piece] 的选取包络变为 [param floor] 坐标。有支承关系时合并台面，最后按居民半径外扩。
static func _obstacle_bounds(piece: HomeInteractable, floor: Node3D) -> AABB:
	var objects: Array[HomeInteractable] = [piece] # 台上物和支承物共用同一房间容器。
	if not piece.support_id.is_empty():
		var support := floor.get_node_or_null(NodePath(piece.support_id)) as HomeInteractable # 该稳定身份就是摆件在场景内的节点名。
		if is_instance_valid(support):
			objects.append(support)
	var inverse := floor.global_transform.affine_inverse() # 与导航系统采用同一米制房间基准。
	var bounds := AABB() # 首件赋值，后续只合并实际支承物。
	for object: HomeInteractable in objects: # 使用正式碰撞轮廓的粗包络，避免从桌底凭空伸到屏面。
		var size := object.definition.hit_size # 定义中的选取尺寸已计入家具的导入比例。
		var box := inverse * object.global_transform * AABB(object.definition.hit_center - size * .5, size) # 将旋转计入地面占位。
		bounds = box if object == piece else bounds.merge(box)
	return bounds.grow(Navigation.RADIUS + .032)

## 由 [param origin] 沿 [param direction] 在 XZ 面穿过 [param bounds] 的最后一个交点，单位米。射线不相交取零。
static func _edge_distance(origin: Vector3, direction: Vector3, bounds: AABB) -> float:
	var entry := 0.0 # 仅沿正向寻找最近可落脚的位置。
	var leave := INF # 逐轴把射线截到矩形边缘。
	for axis: int in [Vector3.AXIS_X, Vector3.AXIS_Z]: # 高柜与桌上摆设的地面投影共用两条水平轴。
		var low := bounds.position[axis] # 含居民身体半径的近边。
		var high := bounds.end[axis] # 同一轴的远边。
		if absf(direction[axis]) < .0001:
			if origin[axis] < low or origin[axis] > high:
				return 0.0
			continue
		var a := (low - origin[axis]) / direction[axis] # 交换前按实际轴方向保留符号。
		var b := (high - origin[axis]) / direction[axis] # 交点与出射原点的有向距离。
		entry = maxf(entry, minf(a, b))
		leave = minf(leave, maxf(a, b))
	return leave if leave >= entry and is_finite(leave) else 0.0

## 从世界坐标 [param origin] 向 [param outward] 在 [param floor] 的地坪上取点；与 [param bounds]、[param distance] 两者均保持净空。
static func _ground(floor: Node3D, bounds: AABB, origin: Vector3, outward: Vector3, distance := 0.0) -> Vector3:
	var start := floor.to_local(origin) # 台面高度在返回前投影回地坪。
	var direction := floor.global_basis.inverse() * outward # 指向可接近的一侧，去掉椅盘摇动带来的上下分量。
	direction.y = 0.0
	direction = direction.normalized()
	start.y = 0.0
	return floor.to_global(start + direction * maxf(distance, _edge_distance(start, direction, bounds)))

## 把 [param carrier] 的承重点 [param anchor]、注视点 [param target]、行走落点 [param approach] 和角色正向 [param facing] 放入 [param result]。
static func _add_support(result: Array[Dictionary], carrier: Node3D, approach: Vector3, anchor: Vector3, target: Vector3, facing: Vector3) -> void:
	result.append({"approach": approach, "anchor": anchor, "target": target, "facing": facing.normalized(), "carrier": carrier})

## 按 [param piece] 的独立座位将 [param art] 投影到 [param floor]，在 [param bounds] 外选择正前方，并写入 [param result]。
static func _seat_slots(result: Array[Dictionary], piece: HomeInteractable, art: Node3D, floor: Node3D, bounds: AABB) -> void:
	var id := piece.definition.asset_id # 软包双人沙发和长凳的左右座位各自计算。
	var seat: Node3D = _part(art, SEAT_PARTS[id]) if SEAT_PARTS.has(id) else art # 机械电脑椅直接使用座盘下的 SeatAnchor。
	if seat == null:
		return
	var directions: Array[Vector3] = [Vector3.BACK] # 有靠背的座椅只从扶手之间的前方就座。
	if id in TWO_SIDED:
		directions.append(Vector3.FORWARD)
	if id in [&"attic_stool", &"plush_floor_cushion"]:
		directions.append_array([Vector3.RIGHT, Vector3.LEFT])
	for center: Vector3 in SEATS[id]: # 坐标相对每件家具实际承重的那一层。
		for direction: Vector3 in directions: # 可双面使用的凳子把坐姿和腿一同转向其空闲的一侧。
			var local := Vector3(center.x, center.y, 0) + direction * center.z # 反面落座时仍靠近本侧前沿。
			var anchor := seat.to_global(local) # 保留椅盘已有的转角、升降与缩放。
			var facing := (seat.global_basis * direction).normalized() # 前向来自运动中的椅盘，不能使用房间正面。
			var approach := _ground(floor, bounds, anchor, facing) # 足部停在座前，接下来的降身由居民演出控制。
			_add_support(result, seat, approach, anchor, anchor + facing * .30, facing)

## 按双人床的枕端和真实床面 [param art] 填写 [param result]，从 [param floor] 上的 [param bounds] 外侧上床。
static func _bed_slots(result: Array[Dictionary], art: Node3D, floor: Node3D, bounds: AABB) -> void:
	for side: float in [-1.0, 1.0]: # 每侧对准各自的枕头，另一边靠墙也能使用。
		var anchor := art.to_global(Vector3(side * .34, .647, -.06)) # 床罩承重点，与高出床面的床头板区分。
		var pillow := art.to_global(Vector3(side * .34, .682, -.70)) # 枕头位于负 Z；角色头往这一端落下。
		var approach := _ground(floor, bounds, anchor, art.global_basis.x * side) # 床边起身原路落地。
		_add_support(result, art, approach, anchor, pillow, art.global_basis.z)

## 得到 [param piece] 的实际入水位置。优先使用已经装配的土层，[param planting] 可补足暂未进镜的盆。空盆落点避开排水孔。
static func water_target(piece: HomeInteractable, planting: HomePlantingFlow = null) -> Vector3:
	if not is_instance_valid(piece) or piece.resident_model() == null:
		return Vector3.INF
	var art := piece.resident_model() # 锚点与真实泥土会随家具和资源一起缩放。
	var id := piece.definition.asset_id # 其他正式盆栽使用各自的已测土面。
	if id != HomePlantingRules.POT_ASSET:
		return art.to_global(SOIL[id]) if SOIL.has(id) else Vector3.INF
	var inside := _part(art, &"PotInterior") # 陶盆底部的永久标记跟随搬动和缩放。
	if inside == null:
		return Vector3.INF
	var soil := inside.get_node_or_null(^"Crop/Soil") as MeshInstance3D # 渐入、阶段更新时仍使用泥土本体的变换。
	var offset := Vector3(.06, HomeCropVisual.SOIL_LEVEL, .09) # 实测 Soil 网格在该处高 .2344 米。
	if is_instance_valid(soil):
		return soil.to_global(offset)
	if planting == null or not planting.resident_has_crop(piece):
		offset.y = 0.0
	return inside.to_global(offset)

## 按 [param art] 的实际装配标高，从 [param faces] 中取最接近站姿掌高的一块机壳。[param floor] 提供真实地面。
static func _casing_target(art: Node3D, floor: Node3D, faces: Array) -> Vector3:
	var best := Vector3.INF # 放在高台上的电视使用较低的木质面框。
	var difference := INF # 用米制竖向距离挑选伸手姿态。
	for local: Vector3 in faces: # 每一点都在机壳实测正面，避开旋钮和显示玻璃。
		var point := art.to_global(local) # 房间旋转、缩放与实际台面位置全部计入。
		var offset := absf(floor.to_local(point).y - .73) # 地上放的电视尽量选高处，高柜上则优先下边框。
		if offset < difference:
			best = point
			difference = offset
	return best

## 从 [param piece] 的实物 [param art] 取得 [param kind] 的接触点，根据 [param planting] 识别有土的盆。脚心投影到 [param floor]，在 [param bounds] 外进入，写入 [param result]。
static func _standing_slots(result: Array[Dictionary], piece: HomeInteractable, art: Node3D, floor: Node3D, bounds: AABB, kind: StringName, planting: HomePlantingFlow) -> void:
	var id := piece.definition.asset_id # 同类不同尺寸的设备使用各自的画面或外壳。
	var target: Vector3 # 在动作开始前即确定的世界接触位置。
	var near := 0.0 # 伸手动作紧贴禁入区，观看按画幅留出距离。
	var forward := art.global_basis.z # 屏面正侧、家具前侧均由模型坐标决定。
	var directions: Array[Vector3] = [] # 朝向身体站位的候选水平单位向量。
	match kind:
		&"watch":
			var screen := _part(art, &"ScreenAnchor") # 投影机的这块屏面实际位于镜筒的另一侧。
			if screen == null:
				return
			target = screen.global_position
			forward = screen.global_basis.z
			near = VIEW_DISTANCE[id]
		&"water":
			target = water_target(piece, planting)
		&"pat":
			target = _casing_target(art, floor, CASINGS[id])
		_:
			return
	if not target.is_finite():
		return
	var right := forward.cross(floor.global_basis.y).normalized() # 左右两侧均可选到外壳或屏幕的正面。
	forward = forward.normalized()
	directions.assign([forward, (forward + right * .72).normalized(), (forward - right * .72).normalized()])
	if kind == &"water":
		directions.append_array([right, -right, -forward]) # 独立花盆可绕行，靠墙或桌上的盆保留临近的可达侧。
	for outward: Vector3 in directions: # 观看还要给紧凑房间中的小屏留一个近些的站位。
		var approach := _ground(floor, bounds, target, outward, near) # 桌上设备的站位不会继承台面标高。
		_add_standing(result, floor, kind, target, approach)
		if kind == &"watch" and near > .65:
			var closer := _ground(floor, bounds, target, outward, near * .72) # 墙边电视未必能腾出完整距离。
			if not closer.is_equal_approx(approach):
				_add_standing(result, floor, kind, target, closer)

## 依据 [param floor] 上的 [param approach] 与 [param target] 距离排除 [param kind] 实际够不到的桌柜或高挂花盆，合格位置加入 [param result]。
static func _add_standing(result: Array[Dictionary], floor: Node3D, kind: StringName, target: Vector3, approach: Vector3) -> void:
	var feet := floor.to_local(approach) # 抵达合法导航点，然后在同一侧略微前探；起身仍回到原接近点。
	var reach := floor.to_local(target) - feet # 身体尺寸与导航一致，在米制房间空间内检查。
	var planar := Vector2(reach.x, reach.z) # 手掌和水壶都有最大可达距离。
	var step := 0.0 # 观看只需站在原地，不前倾穿入其他家具。
	if kind == &"pat":
		step = clampf(planar.length() - .205, 0.0, .14)
	elif kind == &"water":
		step = clampf(planar.length() - .43, 0.0, .075)
	var horizontal := planar.length() - step # 身体稳住后，实际掌面或壶嘴要跨过的水平距离。
	if (kind == &"water" and (reach.y > MAX_SOIL_HEIGHT or horizontal > .65)) or (kind == &"pat" and (reach.y > 1.14 or horizontal > .36)):
		return
	reach.y = 0.0
	var facing := (floor.global_basis * reach).normalized() # 水平身体朝向；头、眼、手用包含真实高度的目标。
	if not facing.is_zero_approx():
		var anchor := floor.to_global(feet + reach.normalized() * step) # 入姿时向前移重，结束后可退回可行走地面。
		result.append({"approach": approach, "anchor": anchor, "target": target, "facing": facing})

## [param piece] 抵达后开始 [param kind]；只有观看需要 [param media] 立刻打开节目。浇水等待实际入水帧。
static func begin(piece: HomeInteractable, kind: StringName, media: Media) -> void:
	if not is_instance_valid(piece):
		return
	if kind == &"watch" and is_instance_valid(media):
		media.begin_resident_watch(piece)
	elif kind == &"water":
		piece.set_meta(PENDING_WATER, true)

## 身体或手势在接触帧作用于 [param piece]。[param kind] 决定受力或入水，[param planting] 管理种植事务，[param _media] 维持当前节目。
static func contact(piece: HomeInteractable, kind: StringName, planting: HomePlantingFlow, _media: Media) -> void:
	if not is_instance_valid(piece) or piece.resident_model() == null:
		return
	match kind:
		&"sit", &"lie":
			piece.play_motion(true)
		&"pat":
			piece.resident_knock()
		&"water":
			if not piece.has_meta(PENDING_WATER):
				return
			piece.remove_meta(PENDING_WATER)
			var art := piece.resident_model() # 这一帧再次取实际正在接受水流的物件。
			var target := water_target(piece, planting) # 就算切到成熟阶段也只落在实际盆内。
			if not target.is_finite():
				return
			if piece.definition.asset_id == HomePlantingRules.POT_ASSET:
				if planting != null:
					planting.resident_water(piece, target)
			else:
				var splash := HomeCropVisual.CropAction.new() # 装饰盆栽没有种植存档，仍使用正式入水效果。
				art.add_child(splash)
				splash.receive_water(splash.to_local(target))

## [param piece] 的节目是否仍由 [param media] 显示或处于开机交接；玩家关机、换台可让住户自然收姿。
static func watching(piece: HomeInteractable, media: Media) -> bool:
	return is_instance_valid(media) and media.resident_is_watching(piece)

## 正常离开或打断 [param piece] 的 [param kind] 时收回临时动作；[param media] 保留玩家原先点开的节目。
static func finish(piece: HomeInteractable, kind: StringName, media: Media) -> void:
	if not is_instance_valid(piece):
		return
	if kind == &"watch" and is_instance_valid(media):
		media.end_resident_watch(piece)
	elif kind == &"water" and piece.has_meta(PENDING_WATER):
		piece.remove_meta(PENDING_WATER)
