## 将时空路线牌的刚体姿态投影到固定设计画布；不持有节点与纹理。
extends RefCounted
class_name RiftRouteProjection

## 透视相机焦距，与概念动画一致。
const FOCAL_LENGTH := 1600.0
## 设计画布的光学中心。
const CENTER := Vector2(960.0, 540.0)
## 路线牌的默认物理宽高。
const CARD_SIZE := Vector2(350.0, 525.0)
## 顺时针纹理坐标角点。
const UV_CORNERS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]

## 补齐姿态字段；[param value] 为调用方传入的局部姿态。
static func normalized(value: Dictionary) -> Dictionary:
	# 默认姿态同时约束纹理比例和整牌透明度。
	var result := {"x": CENTER.x, "y": CENTER.y, "z": 0.0, "rx": 0.0,
		"ry": 0.0, "rz": 0.0, "w": CARD_SIZE.x, "h": CARD_SIZE.y, "alpha": 1.0}
	result.merge(value, true)
	return result

## [param pose] 实体姿态。每次姿态变化只计算一次按 X、Y、Z 顺序旋转的局部变换。
static func card_space(pose: Dictionary) -> Transform3D:
	var rotation := Vector3(float(pose.get("rx",0.0)),float(pose.get("ry",0.0)),float(pose.get("rz",0.0))) # 原轨迹使用固定轴顺序。
	var basis := Basis.from_euler(rotation,EULER_ORDER_ZYX) # 共享旋转轴，纸厚保持原单位。
	basis.x *= float(pose.get("w",CARD_SIZE.x))
	basis.y *= float(pose.get("h",CARD_SIZE.y))
	var center := Vector3(float(pose.get("x",CENTER.x)),float(pose.get("y",CENTER.y)),float(pose.get("z",0.0))) # 实际牌心。
	return Transform3D(basis,center)

## 计算刚体坐标；[param space] 共用局部变换，[param uv] 归一化位置，[param depth] 纸厚偏移。
static func world(space: Transform3D, uv: Vector2, depth := 0.0) -> Vector3:
	return space * Vector3(uv.x-0.5,uv.y-0.5,depth)

## 透视投影单个点；[param point] 为设计空间三维坐标。
static func project(point: Vector3) -> Vector2:
	# 近面保护只防止非法姿态除零，不改变正常运动范围。
	var scale_factor := FOCAL_LENGTH / maxf(80.0, FOCAL_LENGTH - point.z)
	return CENTER + (Vector2(point.x, point.y) - CENTER) * scale_factor

## 判断可见面；[param space] 共用局部变换。结果为负时显示正面并水平反转 UV。
static func facing(space: Transform3D) -> float:
	var view := Vector3(CENTER.x,CENTER.y,FOCAL_LENGTH)-space.origin # 偏离画面中央时，视角也随观察方向改变。
	return space.basis.z.dot(view.normalized())

## 返回四角投影；[param pose] 为姿态，[param depth] 为可选纸厚偏移。
static func corners(pose: Dictionary, depth := 0.0) -> PackedVector2Array:
	var space := card_space(pose) # 四角共用触桌姿态。
	# 有序角点供命中检测及纹理阴影共用。
	var points := PackedVector2Array()
	# 角点逐一投影，保持与纹理 UV 相同的顺序。
	for uv: Vector2 in UV_CORNERS:
		points.append(project(world(space, uv, depth)))
	return points

## 返回小圆角轮廓；[param space] 共用局部变换，[param depth] 纸面偏移。
static func perimeter(space: Transform3D, depth := 0.0) -> PackedVector2Array:
	# 归一化半径对应设计画布上的五像素圆角。
	var radius := Vector2(5.0/space.basis.x.length(),5.0/space.basis.y.length())
	# 每个圆弧以中心和起始角描述。
	var arcs := [Vector3(1.0 - radius.x, radius.y, -PI / 2.0),
		Vector3(1.0 - radius.x, 1.0 - radius.y, 0.0),
		Vector3(radius.x, 1.0 - radius.y, PI / 2.0), Vector3(radius.x, radius.y, PI)]
	# 轮廓点只在姿态变化时重建。
	var points := PackedVector2Array()
	# 四段圆角依顺时针方向连接。
	for arc: Vector3 in arcs:
		# 每段圆弧含六个采样点，保留边缘连续性。
		for sample_index in range(6):
			# 当前圆角采样角度。
			var angle := arc.z + float(sample_index) * PI / 10.0
			points.append(project(world(space, Vector2(arc.x, arc.y) + Vector2(cos(angle), sin(angle)) * radius, depth)))
	return points

## 生成单独创建的插画牌网格；[param space] 共用局部变换，[param depth] 可见纸面，[param flip_u] 修正正面镜像。
static func mesh_quads(space: Transform3D, depth: float, flip_u: bool) -> Array[Dictionary]:
	# 平放时无需细分；旋转阶段使用八乘十二透视网格。
	var oblique: float = absf(space.basis.z.x)+absf(space.basis.z.y)
	# 横向和纵向细分数量。
	var divisions := Vector2i(1, 1) if oblique < 0.002 else Vector2i(8, 12)
	# 每个网格保存共享几何点和归一化纹理坐标。
	var result: Array[Dictionary] = []
	# 行索引用于归一化纵坐标。
	for row in range(divisions.y):
		# 列索引用于归一化横坐标。
		for column in range(divisions.x):
			# 当前单元四角与纹理坐标保持一致。
			var points := PackedVector2Array()
			# 正反面使用同一几何，仅改变横向纹理坐标。
			var uvs := PackedVector2Array()
			# 单元内的顺时针角点。
			for corner: Vector2 in UV_CORNERS:
				# 单元角点在整张牌上的归一化位置。
				var uv := (Vector2(column, row) + corner) / Vector2(divisions)
				points.append(project(world(space, uv, depth)))
				uvs.append(Vector2(1.0 - uv.x if flip_u else uv.x, uv.y))
			result.append({"points": points, "uvs": uvs})
	return result

## 方向光在桌面上的仿射投影；四角必须共用同一投影平面。
## 阴影纹理的余量可能越过桌面，使用有符号高度保持连续映射，逐角截断会折叠纸面。
static func ground_corners(space: Transform3D,padding: float)->PackedVector2Array:
	var dimensions:=Vector2(space.basis.x.length(),space.basis.y.length())
	var points:=PackedVector2Array()
	if not dimensions.is_finite() or dimensions.x<=0.0 or dimensions.y<=0.0:
		return points
	for corner: Vector2 in UV_CORNERS:
		var uv: Vector2=(corner*(dimensions+Vector2.ONE*padding*2.0)-Vector2.ONE*padding)/dimensions
		var point: Vector3=world(space,uv)
		points.append(Vector2(point.x,point.y)+Vector2(.20,.29)*point.z+Vector2(3.0,5.0))
	return points