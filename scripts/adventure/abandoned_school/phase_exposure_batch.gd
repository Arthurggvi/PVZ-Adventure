## 连续同纹理底片合并为有序三角流；保留透明顺序。
## AtlasTexture 仍使用原生 UV/边距路径。
extends RefCounted

var _canvas: CanvasItem
var _texture: Texture2D
var _vertices := PackedVector2Array()
var _uvs := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()

func begin(canvas: CanvasItem) -> void:
	_canvas = canvas
	_texture = null
	_clear()

func add(texture: Texture2D, pose: Transform2D, rect: Rect2, tint: Color) -> void:
	if texture is AtlasTexture:
		_flush()
		_canvas.draw_set_transform_matrix(pose)
		_canvas.draw_texture_rect(texture, rect, false, tint)
		_canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	if texture != _texture:
		_flush()
		_texture = texture
	var start: int = _vertices.size()
	_vertices.append(pose * rect.position)
	_vertices.append(pose * Vector2(rect.end.x, rect.position.y))
	_vertices.append(pose * rect.end)
	_vertices.append(pose * Vector2(rect.position.x, rect.end.y))
	_uvs.append(Vector2.ZERO)
	_uvs.append(Vector2.RIGHT)
	_uvs.append(Vector2.ONE)
	_uvs.append(Vector2.DOWN)
	for i: int in range(4):
		_colors.append(tint)
	_indices.append(start)
	_indices.append(start + 1)
	_indices.append(start + 2)
	_indices.append(start)
	_indices.append(start + 2)
	_indices.append(start + 3)

func finish() -> void:
	_flush()
	_canvas = null
	_texture = null

func _flush() -> void:
	if _vertices.is_empty() or _texture == null:
		return
	_canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	RenderingServer.canvas_item_add_triangle_array(_canvas.get_canvas_item(), _indices, _vertices, _colors, _uvs,
		PackedInt32Array(), PackedFloat32Array(), _texture.get_rid())
	_clear()

func _clear() -> void:
	_vertices.clear()
	_uvs.clear()
	_colors.clear()
	_indices.clear()
