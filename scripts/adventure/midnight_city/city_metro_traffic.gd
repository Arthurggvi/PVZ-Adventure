## 由道路中心线生成巡航车流。只复用完全相同的轨道姿态，保留各地块的灯光和遮挡。
extends RefCounted

const ForegroundRoad := preload("res://scripts/adventure/midnight_city/foreground_road_layout.gd")

## 近景镜头的焦距、光心和世界高度，同棋盘投影。
const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
## 车身全部位于路面下方时只投主镜头，镜面着色器本来就会丢弃所有这些片元。
const BELOW_ROAD_MASK := 128

## 一个地块内的车体。网格、车道和原始层在登记时确定。
class TrafficCopy:
	## 交给主镜头和镜面共同判断的车体。
	var node: MeshInstance3D
	## 所在的周期地块，每帧只改变横向平移。
	var track: Node3D
	## 原始可见层，在路面以上恢复。
	var layers: int
	## 环线、直道或跨桥类型。
	var kind: int
	## 主镜头外的车灯仍然可能照亮近处的街面。
	var light := true
	## 跨桥车的近段裁片，非跨桥车为空。
	var near_node: MeshInstance3D


## 同一次行程的轨道、尺寸和折点只读一份，避免逐车求值时按字符串查表。
class RouteData:
	## 依照道路建立时的次序存放轨道顶点。
	var points: PackedVector3Array
	## 各折点累计米数，保留原单精度值，查询时与双精度行程比较。
	var lengths: PackedFloat64Array
	## 单圈总长，单位为米。取模时保留双精度。
	var total: float
	## 车辆进入画面前的初始路程，单位为米。
	var offset: float
	## 相对道路的行驶倍率。
	var rate: float
	## 轨道类型决定直道、跨桥与折线的采样方式。
	var kind: int
	## 保守包围球半径，单位为米。
	var radius: float
	## 只有同层水平周期路允许复用朝向。
	var straight: bool
	## 共享本行程的地块副本，先登记的实例负责提供局部姿态。
	var copies: Array[TrafficCopy] = []


## 原始登记顺序决定车灯同分时的优先级。
var vehicles: Array[TrafficCopy] = []
## 同轨、同相位、同车身的地块副本共享姿态采样，跨桥车保留各自的快门。
var _groups: Dictionary = {}
## 有序的行程引用，避免每帧重新生成分组数组。
var _paths: Array[RouteData] = []

static func loop_lanes(centerline: PackedVector3Array, lane: float) -> PackedVector3Array:
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	var tangents := PackedVector3Array()
	for i: int in range(centerline.size()):
		var delta := centerline[mini(i+1,centerline.size()-1)]-centerline[maxi(i-1,0)]
		var t := Vector3(delta.x,0,delta.z).normalized()
		var side := Vector3(-t.z,0,t.x)
		tangents.append(t)
		left.append(centerline[i]+side*lane)
		right.append(centerline[i]-side*lane)
	var points := left.duplicate()
	# Turn on the connected road beyond either endpoint. No teleporting
	# between the visible ends of a street or ramp.
	var end := centerline[-1]
	var t_end := tangents[-1]
	var s_end := Vector3(-t_end.z,0,t_end.x)
	for i: int in range(1,9):
		var angle := PI*float(i)/8.0
		points.append(end+s_end*cos(angle)*lane+t_end*sin(angle)*lane)
	for i: int in range(right.size()-2,-1,-1):
		points.append(right[i])
	var start := centerline[0]
	var t_start := tangents[0]
	var s_start := Vector3(-t_start.z,0,t_start.x)
	for i: int in range(1,9):
		var angle := PI*float(i)/8.0
		points.append(start-s_start*cos(angle)*lane-t_start*sin(angle)*lane)
	return points

## 把 [param node] 登记在按 [param points] 行进的轨道上，起点偏移 [param offset] 米，
## 速度为道路速度的 [param rate] 倍。[param kind] 区分环线、直线和跨桥。后者另有 [param near_node] 承担前景曝光。
func add_vehicle(node: MeshInstance3D,points: PackedVector3Array,offset: float,rate: float,kind: int=0,near_node: MeshInstance3D=null) -> void:
	var key := [points, offset, rate, kind, node.mesh, node.scale] # 完整运动参数，只在登记时查找。
	if not _groups.has(key):
		var lengths := PackedFloat32Array([0.0]) # 保持原来每个折点的单精度舍入。
		var total := 0.0 # 累计米数和取模仍保留双精度。
		for i: int in range(1, points.size()): # 每段中心线的末点。
			total += points[i-1].distance_to(points[i])
			lengths.append(total)
		assert(total > 0.0)
		var box := node.mesh.get_aabb() # 车体的局部边界。
		var extent := box.position.abs().max(box.end.abs()) # 囊括偏心底盘的半径向量。
		var scale_abs := node.scale.abs() # 旋转之前的车身缩放。
		var radius := (extent.length() + 1.0) * scale_abs[scale_abs.max_axis_index()] # 轮胎旋转额外留一米。
		# 只有足够长且平行 X 轴的两点周期路才有恒定切线，短道或折线保持原采样。
		var straight := kind == 1 and points.size() == 2 and absf(points[1].x - points[0].x) > 101.0 \
				and points[0].y == points[1].y and points[0].z == points[1].z # 同层直道，折返处沿用正向。
		var path := RouteData.new() # 按第一次登记的次序解算各组行程。
		path.points = points
		path.lengths = PackedFloat64Array(Array(lengths))
		path.total = total
		path.offset = offset
		path.rate = rate
		path.kind = kind
		path.radius = radius
		path.straight = straight
		_groups[key] = path
		_paths.append(path)
	var entry := TrafficCopy.new() # 独享地块位移、绘制层和本帧车灯资格。
	entry.node = node
	entry.kind = kind
	entry.track = node.get_parent() as Node3D
	entry.layers = node.layers
	entry.near_node = near_node
	vehicles.append(entry)
	(_groups[key] as RouteData).copies.append(entry)


## 查询轨道 [param path] 上距离 [param travel] 米的局部位置。二分时使用升精度后的
## 折点，避免把查询值先舍入到相邻折点。重复终点仍取最后一段。
func _sample(path: RouteData, travel: float) -> Vector3:
	var lengths: PackedFloat64Array = path.lengths # 单调递增的折点位置。
	var points: PackedVector3Array = path.points # 同索引的轨道顶点。
	var d := fposmod(travel, path.total) # 保留跨圈和反向运动。
	var lo := clampi(lengths.bsearch(d, false) - 1, 0, lengths.size() - 2) # 段首。
	var hi := lo + 1 # 段尾。
	return points[lo].lerp(points[hi], clampf((d-lengths[lo])/maxf(.001,lengths[hi]-lengths[lo]),0,1))


## 以累计 [param route] 米同步所有车辆。[param focal] 是城市焦距，[param edge_z] 是路缘深度。
## 以路缘为锚点，两种镜头的深度变化都不超过到路缘的实际距离。水平包络取两者并集，
## 同时包含镜像和中间投影。没有镜头参数时不剔除。
func advance(route: float, focal: float = 0.0, edge_z: float = 0.0) -> void:
	var half_width := Deck.VIEW.x * 0.5 # 逻辑像素。
	var curb := half_width * Vector2(Deck.CAMERA_HEIGHT, edge_z).length() / Deck.FOCAL # 路缘可见半宽上界，米。
	var slope := half_width / minf(focal, Deck.FOCAL) if focal > 0.0 else INF # 较宽视锥的斜率。
	for path: RouteData in _paths: # 一个物理行程只解算一次。
		var rate: float = path.rate # 行程倍率。
		var kind: int = path.kind # 跨桥车有独立的深度切面。
		var d := route * rate + path.offset # 未折返的累计距离。
		var straight: bool = path.straight # 当前行程是否为无坡度的水平周期路。
		var position: Vector3 # 周期地块内的局部位置。
		if straight:
			var ends: PackedVector3Array = path.points # 与普通采样相同的两个端点。
			var lengths: PackedFloat64Array = path.lengths # 分母使用原先的单精度段长。
			position = ends[0].lerp(ends[1], clampf(fposmod(d, path.total) / lengths[1], 0.0, 1.0))
		else:
			position = _sample(path, d)
		var radius: float = path.radius # 任意转向下车身的外包半径。
		var source: MeshInstance3D = null # 取固定首车的局部姿态，保留原有旋转顺序。
		for entry: TrafficCopy in path.copies: # 副本只相差地块平移。
			var node: MeshInstance3D = entry.node # 渲染实例。
			if kind != 2:
				var track: Node3D = entry.track # 世界坐标由当前地块位置决定。
				var p := track.global_transform * position # 镜面只翻转 Y，不改变到路缘的距离。
				var depth := Vector2(p.y, p.z - edge_z).length() # 深度变化绝对值的上界。
				var in_frame := absf(p.x) <= curb + radius + slope * (depth + radius) # 同时覆盖镜头和车身。
				var light := absf(p.x) <= 160.0 and p.z >= -470.0 and p.z <= -64.0 # 画外车仍可能照亮街道。
				entry.light = light
				if node.visible != in_frame:
					node.visible = in_frame
				# 首车始终使用原始缩放，避免换车重新分解旋转矩阵导致灯位累计漂移。
				if not in_frame and not light and source != null:
					continue
				var layers: int = BELOW_ROAD_MASK if p.y + radius < 0.0 else entry.layers # 保留跨越路面时的逐像素裁切。
				if node.layers != layers:
					node.layers = layers
			# 直道的首次旋转及速度仍由原采样设置。之后只平移，避免每帧拆解同一矩阵。
			if straight and node.has_meta("metro_route_velocity"):
				node.position = position
				source = node
				continue
			if source != null:
				node.transform = source.transform
				node.set_meta("metro_route_velocity",source.get_meta("metro_route_velocity"))
			else:
				source = node
				node.position = position
				var tangent := _sample(path,d+.45) - _sample(path,d-.45) # 原始前后 45 厘米采样。
				if kind == 1 and absf(tangent.x) > 100.0:
					var points: PackedVector3Array = path.points # 周期直道在圈末保留原方向。
					tangent = points[-1] - points[0]
				if tangent.length_squared() > .0001:
					node.rotation.y = atan2(tangent.z,-tangent.x)
					node.rotation.z = -atan2(tangent.y,Vector2(tangent.x,tangent.z).length())
				node.set_meta("metro_route_velocity",tangent.normalized()*rate)
			if kind != 2:
				continue
			# 一个逻辑车辆，两个互补裁切的绘制实例。同一变换、
			# 同一真实世界切面，车头跨桥时不发生整车换层跳变。
			var near_node: MeshInstance3D=entry.near_node # 同一车辆的近景绘制节点。
			assert(near_node!=null)
			near_node.transform=node.transform
			near_node.set_meta("metro_route_velocity",node.get_meta("metro_route_velocity"))
			# 两侧仅在车体及快门运动包络可能跨切面时同时参与绘制。
			var z:=node.position.z # 车体的本地深度，单位为米。
			node.visible=z<ForegroundRoad.SPLIT_Z+4.0
			near_node.visible=z>=ForegroundRoad.SPLIT_Z-4.0


## 按原顺序筛选距离街道最近的六盏车灯。跨桥车也要经过相同的灯域判断。
func nearby_lights() -> Array[Dictionary]:
	var candidates: Array[Dictionary]=[]
	for entry: TrafficCopy in vehicles: # 沿用登记顺序，保留同分时的选择。
		if not entry.light:
			continue
		var node := entry.node # 本帧车灯的世界姿态。
		var pos := node.global_position
		if absf(pos.x)>160 or pos.z<-470 or pos.z>-64:
			continue
		var bounds:=node.mesh.get_aabb()
		var kind:=String(node.get_meta("vehicle_kind","sedan"))
		var lamp_y:=.81 if kind=="living_city_bus" else (.74 if kind=="living_city_delivery" else .62)
		var head := node.global_transform*Vector3(bounds.position.x-.05,lamp_y,0)
		candidates.append({"pos":head,"rank":absf(pos.x)+absf(pos.z+120)*.28})
	candidates.sort_custom(func(a: Dictionary,b: Dictionary)->bool: return float(a["rank"])<float(b["rank"]))
	if candidates.size()>6:
		candidates.resize(6)
	return candidates
