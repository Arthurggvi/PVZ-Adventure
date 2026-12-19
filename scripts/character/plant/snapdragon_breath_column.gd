## 一列喷流沿主行地形平移烘焙图案；水平和竖直都用同一源格距。
extends RefCounted

## 出口在喷火节点局部空间中的位置；下一列从这里接入同一股气流。
var outlet: Vector2
## 本列收到真实攻击点火的战斗时间，单位为秒。
var at: float
## 本列热场在世界中的四角，包住所有动画帧的采样范围。
var _points: PackedVector2Array
## 同一组四角在烘焙场中的格距坐标，零点为喷口。
var _coords: PackedVector2Array


## [param inlet]、[param end] 是沿地形的两个轴线端点；[param source_x] 是对应的源横坐标。
## [param field_y] 含平流和扰动所需的采样余量。[param world_per_cell] 为整次喷火冻结的等比尺度。
## [param ignition] 为实际点火时刻；方向相反时仍按从喷口到远端的顺序采样。
func _init(inlet: Vector2, end: Vector2, source_x: Vector2, field_y: Vector2,
		world_per_cell: float, ignition: float) -> void:
	outlet = end
	at = ignition
	var top := Vector2.DOWN * field_y.x * world_per_cell # 两个端点共用同一纵向基向量。
	var bottom := Vector2.DOWN * field_y.y * world_per_cell # 源图内火舌和余烟的纵横比一致。
	_points = PackedVector2Array([inlet + top, end + top, end + bottom, inlet + bottom])
	_coords = PackedVector2Array([Vector2(source_x.x, field_y.x), Vector2(source_x.y, field_y.x),
			Vector2(source_x.y, field_y.y), Vector2(source_x.x, field_y.y)])


## 在 [param canvas] 提交一个连续四边形，当前帧实际需要的高度由材质收紧。
func draw_on(canvas: Node2D) -> void:
	canvas.draw_colored_polygon(_points, Color.WHITE, _coords)
