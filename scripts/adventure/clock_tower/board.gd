## 七阶校时台的静态身份与投影。在环面运动中保持地块 ID、卡组、占用和原生身体不变。
extends BoardGridDefinition

## 固定镜头、整数坐标。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 七乘七个初始机座。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")

## 实际承台四角，顺序与命中轮廓一致。多次换向只需改变承台基底。
const CORNERS := [Vector3(-.965, 0., -.97), Vector3(.965, 0., -.97), Vector3(.965, 0., .97), Vector3(-.965, 0., .97)]

## 从同一个 [param frame] 取得 [param data] 所在托盘的四角与角色落脚点。
static func project_cell(data: BoardCellDefinition, frame: Transform3D) -> void:
	var center := frame*(Vector3.UP*Deck.FACE) # 托盘表面中心。
	var outline := PackedVector2Array() # 使用伺服机构实际变形后的四角。
	for corner: Vector3 in CORNERS: # 轮廓从左后角起。
		outline.append(Deck.project(center + frame.basis * corner))
	var bounds := Rect2(outline[0],Vector2.ZERO) # 矩形宽相，四边形精确命中。
	for point: Vector2 in outline: # 投影顶点。
		bounds = bounds.expand(point)
	for i: int in range(4): # 转为原生 PlantCell 的局部几何。
		outline[i] = (outline[i]-bounds.position).clamp(Vector2.ZERO,bounds.size)
	data.position = bounds.position
	data.size = bounds.size
	data.hit_polygon = outline
	var foot := Deck.project(frame * Motion.FOOT)-bounds.position # 身体保持朝向进攻线。
	data.ground_anchor_x = clampf(foot.x,0.,bounds.size.x)
	data.ground_anchor_y = clampf(foot.y,0.,bounds.size.y)

## 每次展开提供独立数据，按稳定登记次序生成。
func cell_definitions() -> Array[BoardCellDefinition]:
	var result := super.cell_definitions() # 继承足迹、地形和稳定编号。
	for cell: BoardCellDefinition in result: # 初始平面与重排后的承载面使用同一投影。
		var point := Vector2i(cell.address.y-3,cell.address.x-3) # 转为以中央轴为原点的坐标。
		project_cell(cell,Motion.flat(point))
	return result

## 原生敌人沿七条稳定接驳线行进，植物按脚点高度重新归行。
func lane_definitions() -> Array[BoardLaneDefinition]:
	var result := super.lane_definitions() # 沿用地形和出生类型。
	for lane: int in range(result.size()): # 纵向接驳线穿过托盘脚点。
		var origin := Deck.rest(Vector2i(-3,lane-3)) # 最左侧托盘。
		var start := Deck.project(origin + Motion.BERTH + Vector3.LEFT * 1.24) # 左缘。
		result[lane].spawn_position.y = start.y
		result[lane].mower_position = start-Vector2(28.,0.)
	return result
