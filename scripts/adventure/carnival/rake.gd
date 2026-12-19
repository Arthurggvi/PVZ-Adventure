## 剧院斜台。布景、预警和原生棋盘共享台面的连续坐标，只有格线收分，人物不随纵深缩放。
extends BoardGridDefinition

## 近沿与远沿相对中央排的宽度差，保留横向攻击行。
@export_range(0.0, 0.16, 0.01) var taper := 0.11

## [param column] 和 [param row] 是格界坐标，允许小数或延伸至两侧入场通道，返回台面像素坐标。
func point(column: float, row: float) -> Vector2:
	var half_columns := dimensions.y * 0.5 # 透视中心保持原地。
	var depth := row / dimensions.x # 用同一个纵深参数收窄远端、压缩后排。
	var x := half_columns + (column - half_columns) * (1.0 + taper * (depth - 0.5)) # 每行保持等列宽。
	var y := row * (1.0 + taper * (depth - 1.0)) # 前排略深，仍保留台面两端。
	return grid_origin + pitch * Vector2(x, y)

## [param address] 遵循战斗行、列顺序，返回从左上角起顺时针的实际落点边界。
func outline(address: Vector2i) -> PackedVector2Array:
	var r := address.x # 从第一条攻击线向镜头递增。
	var c := address.y # 从防守侧向入场侧递增。
	return PackedVector2Array([point(c, r), point(c + 1, r), point(c + 1, r + 1), point(c, r + 1)])

## [param address] 的脚点既用于植物，也用于同排出生和节目道具的接地。
func foot(address: Vector2i) -> Vector2:
	var t := 1.0 - lane_baseline_inset / pitch.y # 留出台面前沿的接触阴影。
	return point(address.y + 0.5, address.x).lerp(point(address.y + 0.5, address.x + 1), t)

## 保留基础矩阵的身份、地形与邻接。交互多边形和脚点均相对包围盒原点。
func cell_definitions() -> Array[BoardCellDefinition]:
	var cells_on_stage := super() # 每次展开独占，不能污染阶段资源。
	for cell: BoardCellDefinition in cells_on_stage: # 交互层与表演层使用同一四边形。
		var corners := outline(cell.address) # 世界格界。
		var bounds := Rect2(corners[0], Vector2.ZERO) # 控件的局部包围盒。
		for p: Vector2 in corners: # 近端两角可能在远端两侧。
			bounds = bounds.expand(p)
		cell.position = bounds.position
		cell.size = bounds.size
		for i: int in corners.size(): # 浮点端点误差不得越出控件。
			corners[i] = (corners[i] - bounds.position).clamp(Vector2.ZERO, bounds.size)
		cell.hit_polygon = corners
		var contact := foot(cell.address) - bounds.position # 同步原生可种植脚点。
		cell.ground_anchor_x = contact.x
		cell.ground_anchor_y = contact.y
	return cells_on_stage

## 舞台两翼保持固定开口，仅随真实行高对齐。
func lane_definitions() -> Array[BoardLaneDefinition]:
	var tracks := super() # 原生行定义含小推车与出生类型。
	for i: int in tracks.size(): # 侧幕上下对应同一排。
		var baseline := foot(Vector2i(i, 0)).y # 行内人物的足底线。
		tracks[i].spawn_position.y = baseline
		tracks[i].mower_position.y = baseline
	return tracks
