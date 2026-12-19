## 真实鞋底的柔边接触阴影；拓扑和透明度只创建一次，不分配贴图或逐帧重建。
extends Node2D

## 合并后的三个贴地椭圆顶点，全部使用400×600原画坐标。
var _points := PackedVector2Array()
## 同一固定批次的三角形索引。
var _indices := PackedInt32Array()
## 内深外浅的阴影颜色，最外环完全透明。
var _colors := PackedColorArray()

## 宽接触面与两个鞋底遮蔽共同压住桥面；随角色父节点移动，胸部发力不改变脚点。
func _ready() -> void:
	z_index = -2
	_append(Vector2(-27., 1.), Vector2(107., 21.), .31)
	_append(Vector2(-47., 0.), Vector2(36., 8.), .46)
	_append(Vector2(4., 0.), Vector2(29., 7.), .52)
	queue_redraw()

## [param center]、[param radius] 为扁椭圆，五个径向环保留平滑透视边缘。
func _append(center: Vector2, radius: Vector2, opacity: float) -> void:
	var begin: int = _points.size() # 当前椭圆的局部索引起点。
	for ring: int in range(5): # 只在初始化计算正余弦和衰减。
		var radial: float = float(ring) / 4. # 中心到外缘的归一化半径。
		var alpha: float = opacity * exp(-radial * radial * 5.) if ring < 4 else 0. # 外缘无硬边。
		for step: int in range(32): # 扁椭圆的固定周向采样。
			var angle: float = TAU * float(step) / 32. # 当前周向弧度。
			_points.append(center + Vector2(cos(angle), sin(angle)) * radius * radial)
			_colors.append(Color(.035, .018, .021, alpha))
			if ring == 0: continue
			var first: int = begin + (ring - 1) * 32 + step # 内环当前点。
			var next: int = begin + (ring - 1) * 32 + (step + 1) % 32 # 内环下一点。
			_indices.append_array(PackedInt32Array([first, first + 32, next, next, first + 32, next + 32]))

## 同一固定几何一次提交，不建立离屏视口；引擎沿父节点处理可见性和变换。
func _draw() -> void:
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _points, _colors)
