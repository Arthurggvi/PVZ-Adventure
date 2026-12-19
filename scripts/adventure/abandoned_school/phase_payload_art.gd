## 待发弹药底片：按原有枪口分组，增量维护；不消费战斗数据。
extends Node2D

const Batch = preload("res://scripts/adventure/abandoned_school/phase_exposure_batch.gd")
const Param = Bullet000NormBase.E_InitParasAttr

class Appearance:
	var texture: Texture2D
	var bounds: Rect2
	var tint: Color = Color.WHITE

## FIFO 成员只记录序号，保留最新真实载荷。
class ExposureGroup:
	var lane: int
	var key: String
	var latest: PhaseAttackPayload
	var members: PackedInt64Array = []
	var head: int = 0

	func count() -> int:
		return members.size() - head

	func first() -> int:
		return members[head]

	func consume() -> void:
		head += 1
		if head >= 256 and head * 2 >= members.size():
			members = members.slice(head)
			head = 0

class LaneCanvas extends Node2D:
	var lane: int
	var groups: Dictionary[String, ExposureGroup] = {}
	## 同深度透明绘制的权威顺序；生产序号单调递增，消费时只移动受影响的组。
	var _ordered: Array[ExposureGroup] = []
	var art: Dictionary[String, Appearance]
	var _batch := Batch.new()

	## 数量饱和且枪口完全相同时不重新提交绘制指令。
	func add_payload(payload: PhaseAttackPayload) -> ExposureGroup:
		var origin: Vector2 = payload.parameters[Param.Position]
		var axis: Vector2 = payload.parameters[Param.Direction]
		var key: String = "%s:%d:%d:%d" % [payload.scene.resource_path, roundi(origin.x / 14.0), roundi(origin.y / 12.0), roundi(axis.angle() * 10.0)]
		var group: ExposureGroup = groups.get(key)
		var redraw: bool = group == null
		if group == null:
			group = ExposureGroup.new()
			group.lane = lane
			group.key = key
			groups[key] = group
			_ordered.append(group) # 新组的首发序号晚于所有现有组。
		else:
			redraw = group.count() == 1 or origin != group.latest.parameters[Param.Position] or axis != group.latest.parameters[Param.Direction]
		group.latest = payload
		group.members.append(payload.serial)
		if redraw:
			queue_redraw()
		return group

	## 消费 [param group] 的最早成员。数量饱和且混合顺序不变时不失效画布。
	func consume(group: ExposureGroup) -> void:
		var was_count: int = group.count() # 2降至1时可见底片层数才减少。
		group.consume()
		if group.count() == 0:
			groups.erase(group.key)
			_ordered.erase(group)
			queue_redraw()
			return
		var index: int = _ordered.find(group) # 全局FIFO正常位于本行首位。
		var next: int = index + 1 # 首发序号只能增加，因而仅可能向后移动。
		while next < _ordered.size() and _ordered[next].first() < group.first():
			next += 1
		var moved: bool = next > index + 1 # 只有实际跨过另一组才改变透明顺序。
		if moved:
			_ordered.remove_at(index)
			_ordered.insert(next - 1, group)
		if moved or was_count == 2:
			queue_redraw()

	## 外部验收获得副本；绘制直接使用维护好的原顺序。
	func ordered_groups() -> Array[ExposureGroup]:
		return _ordered.duplicate()

	## 清空本局视觉登记与排序索引，释放最后真实载荷的引用。
	func clear_groups() -> void:
		if groups.is_empty():
			return
		groups.clear()
		_ordered.clear()
		queue_redraw()

	func _draw() -> void:
		_batch.begin(self)
		for group: ExposureGroup in _ordered:
			_print_exposure(group.latest, group.count())
		_batch.finish()

	func _print_exposure(payload: PhaseAttackPayload, count: int) -> void:
		var origin: Vector2 = payload.parameters[Param.Position]
		var axis: Vector2 = payload.parameters[Param.Direction]
		var appearance: Appearance = art.get(payload.scene.resource_path)
		if appearance == null or appearance.texture == null:
			return
		var normal := Vector2(-axis.y, axis.x)
		var layers: int = mini(4, 2 + count)
		for i: int in range(layers - 1, -1, -1):
			var echo: Vector2 = axis * float(i) * 7.0 + normal * float(i % 2) * 3.2
			var opacity: float = 0.94 if i == 0 else maxf(0.19, 0.60 - float(i) * 0.12)
			var stretch: Vector2 = Vector2(1.0 + float(i) * 0.22, 1.0)
			var pose := Transform2D(axis.angle(), stretch, 0.0, origin + echo)
			_batch.add(appearance.texture, pose, appearance.bounds, Color(1, 1, 1, opacity))

var _art: Dictionary[String, Appearance] = {}
var _payloads: Array[PhaseAttackPayload] = []
var _lanes: Dictionary[int, LaneCanvas] = {}
var _membership: Dictionary[int, ExposureGroup] = {}
var _exposure_material: ShaderMaterial

func set_exposure_material(value: ShaderMaterial) -> void:
	_exposure_material = value
	for canvas: LaneCanvas in _lanes.values():
		canvas.material = value

func bind_payloads(payloads: Array[PhaseAttackPayload]) -> void:
	_payloads = payloads

## 首次见到弹种仅采样树外原生精灵，不执行 READY。
func prepare(scene: PackedScene) -> bool:
	var key: String = scene.resource_path
	if _art.has(key):
		return true
	var sample: Node = scene.instantiate()
	var sprite := sample.get_node_or_null("Body/BulletBody") as Sprite2D
	var appearance := Appearance.new()
	if sprite != null and sprite.texture != null:
		appearance.texture = sprite.texture
		appearance.bounds = sprite.transform * sprite.get_rect()
		appearance.tint = sprite.modulate * sprite.self_modulate
	_art[key] = appearance
	sample.free()
	return true

func _ready() -> void:
	if not _payloads.is_empty():
		changed(0)

func _canvas(lane: int) -> LaneCanvas:
	var canvas: LaneCanvas = _lanes.get(lane)
	if canvas == null:
		canvas = LaneCanvas.new()
		canvas.lane = lane
		canvas.z_index = lane * 50 + 45
		canvas.material = _exposure_material
		canvas.art = _art
		_lanes[lane] = canvas
		add_child(canvas)
	return canvas

func _add(payload: PhaseAttackPayload) -> void:
	var lane: int = int(payload.parameters[Param.BulletLane])
	_membership[payload.serial] = _canvas(lane).add_payload(payload)

func added(_lane: int, _head: int) -> void:
	if is_inside_tree() and not _payloads.is_empty():
		_add(_payloads.back())

## 以入队序号直接定位，避免释放改变行号或目标后查错组。
func consumed(payload: PhaseAttackPayload) -> void:
	var group: ExposureGroup = _membership.get(payload.serial)
	if group == null:
		return
	_membership.erase(payload.serial)
	_lanes[group.lane].consume(group)

func clear() -> void:
	_membership.clear()
	for canvas: LaneCanvas in _lanes.values():
		canvas.clear_groups()

## 仅初始化、整体重新绑定和测试需要重建；正常释放不调用。
func changed(head: int) -> void:
	if not is_inside_tree():
		return
	clear()
	for i: int in range(head, _payloads.size()):
		if _payloads[i] != null:
			_add(_payloads[i])
