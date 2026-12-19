## 连续能量条带的安全绘制。合法轮廓用单个多边形；自交时退回连续三角带，保留喷发形状。
extends RefCounted

## [param upper] 与 [param lower] 必须按同一方向采样。[param color] 为条带发光颜色。
static func draw(item:Node2D, upper:PackedVector2Array, lower:PackedVector2Array, color:Color)->void:
	if upper.size()<2 or upper.size()!=lower.size():return
	var contour:=upper.duplicate()
	var reverse:=lower.duplicate();reverse.reverse();contour.append_array(reverse)
	if not Geometry2D.triangulate_polygon(contour).is_empty():
		item.draw_colored_polygon(contour,color);return
	# 自交或零宽尖端时，各段独立三角化，不向引擎提交无效轮廓。
	for i in range(upper.size()-1):
		_triangle(item,upper[i],lower[i],upper[i+1],color)
		_triangle(item,lower[i],lower[i+1],upper[i+1],color)

static func _triangle(item:Node2D,a:Vector2,b:Vector2,c:Vector2,color:Color)->void:
	var triangle:=PackedVector2Array([a,b,c])
	if absf((b-a).cross(c-a))>.001 and not Geometry2D.triangulate_polygon(triangle).is_empty():
		item.draw_colored_polygon(triangle,color)

## 细小能量残痕：根部实、末端透明，避免原生平头直线在尾流上形成截面。
static func streak(item:Node2D,a:Vector2,b:Vector2,color:Color,width:float)->void:
	var d:=b-a
	if d.length_squared()<.1:return
	var n:=d.normalized().orthogonal()*width*.5
	var vertices:=PackedVector2Array([a+n,a-n,b])
	if Geometry2D.triangulate_polygon(vertices).is_empty():return
	item.draw_polygon(vertices,PackedColorArray([color,color,Color(color,0.)]))
