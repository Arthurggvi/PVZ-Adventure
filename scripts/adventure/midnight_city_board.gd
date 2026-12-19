## 不夜城棋盘保留原生逻辑地址，将三维甲板投影到战斗画布。
## 格子轮廓、种植脚点与攻击行基线共用几何契约，点击区域和材质格线始终对齐。
extends BoardGridDefinition

## 本关甲板的权威尺寸、透视和脚点定义。
const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")

## 返回本局独立格子定义；仅更新投影几何，不修改稳定身份或拓扑邻接。
func cell_definitions() -> Array[BoardCellDefinition]:
	var definitions := super.cell_definitions() # 公共生成器提供身份、地形和逻辑地址。
	for cell: BoardCellDefinition in definitions: # 每个种植点独立绑定自己的投影轮廓。
		var row := cell.address.x # 原生攻击行索引。
		var column := cell.address.y # 原生种植列索引。
		var polygon := Deck.cell_polygon(row, column) # 战斗画布中的甲板格四角。
		var rect := Rect2(polygon[0], Vector2.ZERO) # 承载交互多边形的局部矩形。
		for point: Vector2 in polygon: # 将矩形扩展至完整投影轮廓。
			rect = rect.expand(point)
		var foot: Vector2 = Deck.foot(row, column) - rect.position # 相对格子矩形的真实脚点，单位像素。
		cell.position = rect.position
		cell.size = rect.size
		cell.hit_polygon = PackedVector2Array()
		for point: Vector2 in polygon: # 转成格子局部坐标，并消除浮点误差造成的微小越界。
			cell.hit_polygon.append((point - rect.position).clamp(Vector2.ZERO, rect.size))
		cell.ground_anchor_x = foot.x
		cell.ground_anchor_y = foot.y
	return definitions

## 返回与投影脚点一致的攻击行定义；保留公共出生横坐标，只对齐行高和防线位置。
func lane_definitions() -> Array[BoardLaneDefinition]:
	var result := super.lane_definitions() # 公共定义保留行身份、出生规则与阵营关系。
	for row: int in range(result.size()): # 逐行对齐原生敌人出生脚点。
		var foot := Deck.foot(row, 0) # 本行首列脚点，供同高度的出生与防线共用。
		result[row].spawn_position.y = foot.y
		result[row].mower_position = Vector2(Deck.left_edge_at_y(foot.y) - 32.0, foot.y)
	return result
