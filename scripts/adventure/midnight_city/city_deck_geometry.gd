## 不夜城四行十列载具的权威几何。模型、种植命中、脚点与镜头共享参数。
## 接驳甲板只供通行和光影采样，不属于可种植网格。
extends RefCounted

## 战斗画布的逻辑像素尺寸。
const VIEW := Vector2(1422.0,800.0)
## 近端摄影机离路面的高度。
const CAMERA_HEIGHT := 43.0
## 摄影机俯视角，单位为度。
const CAMERA_PITCH := 35.0
## 与三维相机一致的像素焦距。
const FOCAL := 3100.0
## 土面和接驳步道的共同高度。
const HEIGHT := 1.924500897
## 本关实际攻击行数。
const ROWS := 4
## 本关每行种植列数。
const COLUMNS := 10
## 包含窄土边的物理半尺寸，模型编译器同步读取。
const MODEL_SOIL_HALF := Vector2(9.45,5.10)
## 可种植网格半尺寸，X为长度、Y为纵深。
const GRID_HALF := Vector2(9.25,4.9)
## 载具世界位置，收窄纵深后露出更多城市。
const TRUCK_POSITION := Vector3(-0.8,0,-53.8)
## 整车按最终比例输出，不再压扁车轮。
const TRUCK_SCALE := Vector3.ONE
## 原生角色在格子纵向六分之五处落脚。
const FOOT_FRACTION := 5.0/6.0
## 四路控制舱的物理前缘。
const CONTROL_X := -10.4
## 计入僵尸接触盒前缘后，失守发生在控制舱入口。
const BREACH_CONTACT_MARGIN := 0.35
## 玩家后甲板的桥接点。
const BOARDING_HINGE_X := 10.6
## 伸缩桥完全展开的长度。
const BOARDING_LENGTH := 3.1
## 敌车接驳端的局部 X 坐标。
const RAIDER_FRONT_X := BOARDING_HINGE_X + BOARDING_LENGTH
## 敌车甲板延伸至屏幕外的范围。
const WALKWAY_REAR_X := 22.0
## 连续登车通道的半宽。
const WALKWAY_HALF_WIDTH := 5.10

## 将 [param p] 的世界坐标投到战斗画布。
static func project(p: Vector3) -> Vector2:
	var angle:=deg_to_rad(CAMERA_PITCH) # 相机俯角。
	var q:=p-Vector3(0,CAMERA_HEIGHT,0) # 相机相对坐标。
	var depth: float=-q.y*sin(angle)-q.z*cos(angle) # 前向深度。
	var up: float=q.y*cos(angle)-q.z*sin(angle) # 镜头竖轴坐标。
	return VIEW*.5+Vector2(q.x,-up)*FOCAL/maxf(depth,.001)

## 将 [param s] 投回 [param height] 高度的承载面。
static func unproject(s: Vector2,height: float=HEIGHT) -> Vector3:
	var angle:=deg_to_rad(CAMERA_PITCH) # 相机俯角。
	var v:=(VIEW.y*.5-s.y)/FOCAL # 归一化竖直像素。
	var ray:=Vector3((s.x-VIEW.x*.5)/FOCAL,-sin(angle)+cos(angle)*v,-cos(angle)-sin(angle)*v) # 镜头射线。
	return Vector3(0,CAMERA_HEIGHT,0)+ray*((height-CAMERA_HEIGHT)/minf(ray.y,-.001))

## 将面内坐标 [param p] 转成世界点。
static func local_to_world(p: Vector2) -> Vector3:
	return TRUCK_POSITION+Vector3(p.x*TRUCK_SCALE.x,HEIGHT,p.y*TRUCK_SCALE.z)

## [param column]、[param row] 允许小数，格线和脚点共用投影。
static func grid_point(column: float,row: float) -> Vector2:
	var fraction:=Vector2(column/float(COLUMNS),row/float(ROWS)) # 棋盘比例。
	return project(local_to_world((fraction*2.0-Vector2.ONE)*GRID_HALF))

## 返回 [param row]、[param column] 格的屏幕命中多边形。
static func cell_polygon(row: int,column: int) -> PackedVector2Array:
	return PackedVector2Array([grid_point(column,row),grid_point(column+1,row),
		grid_point(column+1,row+1),grid_point(column,row+1)])

## 返回 [param row]、[param column] 格的原生脚点。
static func foot(row: int,column: int) -> Vector2:
	return grid_point(float(column)+.5,float(row)+FOOT_FRACTION)

## 返回可种植范围的屏幕包围盒。
static func bounds() -> Rect2:
	var rect:=Rect2(grid_point(0,0),Vector2.ZERO) # 包围矩形。
	for q: Vector2 in [grid_point(COLUMNS,0),grid_point(COLUMNS,ROWS),grid_point(0,ROWS)]: # 其余三个角。
		rect=rect.expand(q)
	return rect

## 判断 [param point] 是否在土面；[param physical] 选择物理土边或可种格边。
static func contains_screen(point: Vector2,physical: bool=true) -> bool:
	var p:=unproject(point) # 面上世界点。
	var local:=Vector2((p.x-TRUCK_POSITION.x)/TRUCK_SCALE.x,(p.z-TRUCK_POSITION.z)/TRUCK_SCALE.z) # 面内坐标。
	var half:=MODEL_SOIL_HALF if physical else GRID_HALF # 半尺寸。
	return absf(local.x)<=half.x and absf(local.y)<=half.y

## 返回第 [param row] 行相对镜头的深度。
static func depth_for_row(row: int) -> float:
	var f: float=(float(clampi(row,0,ROWS-1))+FOOT_FRACTION)/float(ROWS) # 行脚点纵深比例。
	var p:=local_to_world(Vector2(0,lerpf(-GRID_HALF.y,GRID_HALF.y,f))) # 面上世界点。
	var q:=p-Vector3(0,CAMERA_HEIGHT,0) # 相机相对坐标。
	var angle:=deg_to_rad(CAMERA_PITCH) # 相机俯角。
	return -q.y*sin(angle)-q.z*cos(angle)

## 返回第 [param row] 行只作用于身体与影子的透视比例。
static func visual_scale(row: int) -> float:
	return depth_for_row(ROWS/2)/depth_for_row(row)

## 按脚点高度 [param y] 选择最近有效行。
static func nearest_row(y: float) -> int:
	var best:=0 # 当前最近行。
	var distance:=INF # 当前最短距离。
	for row: int in range(ROWS): # 本关实际行。
		var d:=absf(foot(row,0).y-y) # 当前行距离。
		if d<distance:
			distance=d
			best=row
	return best

## 返回屏幕高度 [param y] 处的土面左缘。
static func left_edge_at_y(y: float) -> float:
	var a:=grid_point(0,0) # 远侧左角。
	var b:=grid_point(0,ROWS) # 近侧左角。
	return lerpf(a.x,b.x,clampf((y-a.y)/(b.y-a.y),0.0,1.0))

## 返回第 [param row] 行脚点在载具上的物理纵深。
static func lane_local_z(row: int) -> float:
	return lerpf(-GRID_HALF.y,GRID_HALF.y,(float(clampi(row,0,ROWS-1))+FOOT_FRACTION)/float(ROWS))

## [param point] 是否由载具甲板承载；只供光影使用，不扩大种植区。
static func supports_actor(point: Vector2) -> bool:
	var local := unproject(point)-TRUCK_POSITION # 脚点的载具局部坐标。
	return local.x>=CONTROL_X and local.x<=WALKWAY_REAR_X and absf(local.z)<=WALKWAY_HALF_WIDTH

## 返回方向影子裁切四角：远左、远右、近右、近左。
static func walkway_polygon() -> PackedVector2Array:
	return PackedVector2Array([
		project(local_to_world(Vector2(CONTROL_X,-WALKWAY_HALF_WIDTH))),
		project(local_to_world(Vector2(WALKWAY_REAR_X,-WALKWAY_HALF_WIDTH))),
		project(local_to_world(Vector2(WALKWAY_REAR_X,WALKWAY_HALF_WIDTH))),
		project(local_to_world(Vector2(CONTROL_X,WALKWAY_HALF_WIDTH)))])

## 从控制舱位置生成原生失败区域，保持僵尸接触盒的检测余量。
static func breach_polygon() -> PackedVector2Array:
	var x := CONTROL_X-BREACH_CONTACT_MARGIN # 真实控制面的接触边界。
	var far := project(local_to_world(Vector2(x,-WALKWAY_HALF_WIDTH))) # 远侧边界。
	var near := project(local_to_world(Vector2(x,WALKWAY_HALF_WIDTH))) # 近侧边界。
	return PackedVector2Array([Vector2(-130,far.y-36),Vector2(far.x,far.y-36),Vector2(near.x,near.y+36),Vector2(-130,near.y+36)])
