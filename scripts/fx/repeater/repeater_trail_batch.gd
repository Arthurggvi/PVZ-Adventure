## 按纹理聚合真实尾迹几何。一个深度/混合层仅持有一个画布。
extends RefCounted

class Stream:
	var texture: Texture2D
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()

var _streams: Dictionary = {}
var _origin: Vector2
var _pose := Transform2D.IDENTITY
var _opacity: float = 1.0
var _identity: bool = true
var _last_path := PackedVector2Array()
var _last_normals := PackedVector2Array()
var _last_taper := PackedFloat32Array()
var _last_hades: bool = false

func begin() -> void:
	for stream: Stream in _streams.values():
		stream.vertices.clear()
		stream.colors.clear()
		stream.uv.clear()
		stream.indices.clear()

func anchor(origin: Vector2, opacity: float) -> void:
	_origin = origin
	_opacity = opacity
	_pose = Transform2D.IDENTITY
	_identity = true
	_last_path.clear()

func draw_set_transform(point: Vector2, angle: float = 0.0) -> void:
	_pose = Transform2D(angle, point)
	_identity = point == Vector2.ZERO and angle == 0.0

func _stream(texture: Texture2D = null) -> Stream:
	var id: int = texture.get_instance_id() if texture != null else 0
	if not _streams.has(id):
		var stream := Stream.new()
		stream.texture = texture
		_streams[id] = stream
	return _streams[id]

func _vertex(stream: Stream, point: Vector2, tint: Color, uv: Vector2 = Vector2.ZERO) -> void:
	stream.vertices.append(_origin + point if _identity else _origin + _pose * point)
	stream.colors.append(Color(tint.r, tint.g, tint.b, tint.a * _opacity))
	stream.uv.append(uv)

## 原生渐尖三角带，保持连续顶点色；hades 使用其原有指数曲线。
func ribbon(path: PackedVector2Array, width: float, tail: Color, head: Color, hades: bool = false) -> void:
	if path.size() < 2:
		return
	var stream: Stream = _stream()
	var offset: int = stream.vertices.size()
	var last: int = path.size() - 1
	# 同一中心线的三层色带共用法线和渐尖系数。
	if _last_path != path or _last_hades != hades:
		_last_path = path
		_last_hades = hades
		_last_normals.resize(path.size())
		_last_taper.resize(path.size())
		for k: int in range(path.size()):
			var unit: float = float(k) / last
			_last_normals[k] = (path[mini(k+1,last)] - path[maxi(k-1,0)]).normalized().orthogonal()
			_last_taper[k] = pow(unit,0.72) * (1.0 if hades else (0.80+0.20*sin(unit*PI)))
	for i: int in range(path.size()):
		var u: float = float(i) / last
		var half: Vector2 = _last_normals[i] * width * _last_taper[i]
		var color: Color = tail.lerp(head,u)
		_vertex(stream,path[i]+half,color)
		_vertex(stream,path[i]-half,color)
		if i > 0:
			_quad(stream,offset+(i-1)*2)

static func _quad(stream: Stream, i: int) -> void:
	stream.indices.append(i)
	stream.indices.append(i+1)
	stream.indices.append(i+2)
	stream.indices.append(i+1)
	stream.indices.append(i+3)
	stream.indices.append(i+2)

## 显式线段三角形，外缘0.6像素渐隐，保持原线宽与透明度。
func draw_line(a: Vector2, b: Vector2, color: Color, width: float, antialiased: bool = true) -> void:
	if a.is_equal_approx(b):
		return
	var stream: Stream = _stream()
	var normal: Vector2 = (b-a).normalized().orthogonal()
	var half: Vector2 = normal * width*0.5
	var i: int = stream.vertices.size()
	_vertex(stream,a+half,color)
	_vertex(stream,a-half,color)
	_vertex(stream,b+half,color)
	_vertex(stream,b-half,color)
	_quad(stream,i)
	if not antialiased:
		return
	var clear := Color(color.r,color.g,color.b,0)
	for sign_value: float in [-1.0,1.0]:
		var edge: Vector2 = half*sign_value
		var fringe: Vector2 = normal*sign_value*0.6
		i = stream.vertices.size()
		_vertex(stream,a+edge,color)
		_vertex(stream,a+edge+fringe,clear)
		_vertex(stream,b+edge,color)
		_vertex(stream,b+edge+fringe,clear)
		_quad(stream,i)

func draw_polyline(path: PackedVector2Array, tint: Color, width: float, antialiased: bool = true) -> void:
	for i: int in range(1,path.size()):
		draw_line(path[i-1],path[i],tint,width,antialiased)

func draw_colored_polygon(points: PackedVector2Array, tint: Color) -> void:
	if points.size() < 3:
		return
	var stream: Stream = _stream()
	var offset: int = stream.vertices.size()
	var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(points)
	for point: Vector2 in points:
		_vertex(stream,point,tint)
	for index: int in triangles:
		stream.indices.append(offset+index)

func draw_texture_rect(texture: Texture2D, rect: Rect2, _tile: bool, tint: Color) -> void:
	var stream: Stream = _stream(texture)
	var offset: int = stream.vertices.size()
	_vertex(stream,rect.position,tint,Vector2.ZERO)
	_vertex(stream,Vector2(rect.end.x,rect.position.y),tint,Vector2.RIGHT)
	_vertex(stream,Vector2(rect.position.x,rect.end.y),tint,Vector2.DOWN)
	_vertex(stream,rect.end,tint,Vector2.ONE)
	_quad(stream,offset)

func publish(canvas: CanvasItem) -> void:
	for stream: Stream in _streams.values():
		if stream.indices.is_empty():
			continue
		var texture := RID() if stream.texture == null else stream.texture.get_rid()
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),stream.indices,stream.vertices,stream.colors,stream.uv,PackedInt32Array(),PackedFloat32Array(),texture)
