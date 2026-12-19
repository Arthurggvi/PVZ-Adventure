## 每行三张共享实例画布：原生弹身、原生影子与真实历史底片。
extends Node2D

const STRIDE: int = 12

class Lane:
	var body: MultiMeshInstance2D
	var shadow: MultiMeshInstance2D
	var ghost: MultiMeshInstance2D
	var body_data := PackedFloat32Array()
	var shadow_data := PackedFloat32Array()
	var ghost_data := PackedFloat32Array()
	var count: int = 0
	var ghost_count: int = 0

var _lanes: Array[Lane] = []
var _body_texture: Texture2D
var _shadow_texture: Texture2D
var _body_mesh: ArrayMesh
var _shadow_mesh: ArrayMesh
var _body_pose: Transform2D
var _shadow_pose: Transform2D
var _material: ShaderMaterial
var _frozen: bool = false
var _fade: float = 0.0
var _pending_rows: Array = []
var _pending_display: bool = false

func _ready() -> void:
	set_process(false)

## 物理步仅发布最新状态引用，显示帧最多上传一次完整实例缓冲。
func request_flights(rows: Array) -> void:
	_pending_rows = rows
	if not _pending_display:
		_pending_display = true
		set_process(true)

func _process(_delta: float) -> void:
	if _pending_display:
		_pending_display = false
		update_flights(_pending_rows)
	_pending_rows = []
	set_process(false)

func configure(body: Sprite2D, shadow: Sprite2D, body_pose: Transform2D) -> void:
	_body_texture = body.texture
	_shadow_texture = shadow.texture
	_body_mesh = _sprite_mesh(body)
	_shadow_mesh = _sprite_mesh(shadow)
	_body_pose = body_pose
	_shadow_pose = shadow.transform

## 原生 Sprite2D 的真实矩形及帧 UV；影子保持原始图集帧，不生成新纹理。
static func _sprite_mesh(sprite: Sprite2D) -> ArrayMesh:
	var rect: Rect2 = sprite.get_rect()
	var region: Rect2 = sprite.region_rect if sprite.region_enabled else Rect2(Vector2.ZERO, sprite.texture.get_size())
	var frame_size: Vector2 = region.size / Vector2(sprite.hframes, sprite.vframes)
	region = Rect2(region.position + Vector2(sprite.frame_coords) * frame_size, frame_size)
	var a: Vector2 = region.position / sprite.texture.get_size()
	var b: Vector2 = region.end / sprite.texture.get_size()
	var vertices := PackedVector3Array([Vector3(rect.position.x, rect.position.y, 0), Vector3(rect.end.x, rect.position.y, 0), Vector3(rect.end.x, rect.end.y, 0), Vector3(rect.position.x, rect.end.y, 0)])
	var uv := PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func set_exposure_material(value: ShaderMaterial) -> void:
	_material = value
	for lane: Lane in _lanes:
		lane.ghost.material = value

func _make_batch(mesh: Mesh, texture: Texture2D, depth: int) -> MultiMeshInstance2D:
	var batch := MultiMeshInstance2D.new()
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_2D
	instances.use_colors = true
	instances.mesh = mesh
	batch.multimesh = instances
	batch.texture = texture
	batch.z_index = depth
	add_child(batch)
	return batch

func _lane(index: int) -> Lane:
	while _lanes.size() <= index:
		var row: int = _lanes.size()
		var lane := Lane.new()
		lane.shadow = _make_batch(_shadow_mesh, _shadow_texture, row * 50 + 44)
		lane.ghost = _make_batch(_body_mesh, _body_texture, row * 50 + 44)
		lane.ghost.material = _material
		lane.body = _make_batch(_body_mesh, _body_texture, row * 50 + 45)
		_lanes.append(lane)
	return _lanes[index]

func _reserve(batch: MultiMeshInstance2D, data: PackedFloat32Array, required: int) -> PackedFloat32Array:
	if required > batch.multimesh.instance_count:
		var capacity: int = maxi(32, nearest_po2(required))
		batch.multimesh.instance_count = capacity
		data.resize(capacity * STRIDE)
	return data

func _write(data: PackedFloat32Array, index: int, pose: Transform2D, color: Color) -> void:
	var offset: int = index * STRIDE
	data[offset] = pose.x.x
	data[offset + 1] = pose.y.x
	data[offset + 2] = 0.0
	data[offset + 3] = pose.origin.x
	data[offset + 4] = pose.x.y
	data[offset + 5] = pose.y.y
	data[offset + 6] = 0.0
	data[offset + 7] = pose.origin.y
	data[offset + 8] = color.r
	data[offset + 9] = color.g
	data[offset + 10] = color.b
	data[offset + 11] = color.a

func _publish(batch: MultiMeshInstance2D, data: PackedFloat32Array, count: int) -> void:
	if count > 0:
		batch.multimesh.buffer = data
	batch.multimesh.visible_instance_count = count
	batch.visible = count > 0

## 不创建逐弹 CanvasItem；只按真实飞行数组提交实例数据。
func update_flights(rows: Array, update_ghosts: bool = false) -> void:
	for index: int in range(rows.size()):
		var shots: Array = rows[index]
		if shots.is_empty() and index >= _lanes.size():
			continue
		var lane: Lane = _lane(index)
		lane.count = shots.size()
		lane.body_data = _reserve(lane.body, lane.body_data, lane.count)
		lane.shadow_data = _reserve(lane.shadow, lane.shadow_data, lane.count)
		var ghost_total: int = 0
		if update_ghosts:
			for shot in shots:
				ghost_total += shot.history.size()
			# 沿用学校原有的每行历史显影容量，不限制真实在场弹药。
			ghost_total = mini(384, ghost_total)
			lane.ghost_data = _reserve(lane.ghost, lane.ghost_data, ghost_total)
		var ghost_index: int = 0
		for i: int in range(shots.size()):
			var shot = shots[i]
			var tint: Color = Color(1.82, 0.96, 0.52, 1.0) if shot.finisher else Color.WHITE
			var rotation: float = shot.direction.angle()
			_write(lane.body_data, i, Transform2D(rotation, shot.position) * _body_pose, tint)
			_write(lane.shadow_data, i, Transform2D(0.0, shot.position) * _shadow_pose, Color.WHITE)
			if update_ghosts:
				for j: int in range(shot.history.size()):
					if ghost_index >= ghost_total:
						break
					var opacity: float = 0.11 + 0.42 * float(j + 1) / float(shot.history.size())
					_write(lane.ghost_data, ghost_index, Transform2D(rotation, shot.history[j]) * _body_pose, Color(tint.r, tint.g, tint.b, opacity))
					ghost_index += 1
		_publish(lane.body, lane.body_data, lane.count)
		_publish(lane.shadow, lane.shadow_data, lane.count)
		if update_ghosts:
			lane.ghost_count = ghost_index
			_publish(lane.ghost, lane.ghost_data, ghost_index)

func set_frozen(value: bool, rows: Array) -> void:
	if _frozen == value:
		return
	_frozen = value
	if value:
		_fade = 0.0
		_pending_display = false
		_pending_rows = []
		set_process(false)
		update_flights(rows, true)
		for lane: Lane in _lanes:
			lane.ghost.self_modulate.a = 1.0
	else:
		_fade = 0.2

func advance_fade(delta: float) -> void:
	if _frozen or _fade <= 0.0:
		return
	_fade = maxf(0.0, _fade - delta)
	for lane: Lane in _lanes:
		lane.ghost.self_modulate.a = _fade / 0.2
		if _fade == 0.0:
			lane.ghost.hide()
			lane.ghost.multimesh.visible_instance_count = 0

func clear() -> void:
	_pending_display = false
	_pending_rows = []
	set_process(false)
	for lane: Lane in _lanes:
		for batch: MultiMeshInstance2D in [lane.body, lane.shadow, lane.ghost]:
			batch.multimesh.visible_instance_count = 0
			batch.hide()
