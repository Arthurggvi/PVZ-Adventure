## Render-only jaw alignment. Targets, roots, absorption and dust use one animated mouth anchor.
extends Node2D

const Geometry = preload("res://scripts/adventure/research/grave_buster_visual_anchors.gd")
const DigestPose = preload("res://scripts/adventure/research/grave_buster_digest_pose.gd")
const ROOT_DARK := Color("#364324")
const ROOT_LIGHT := Color("#637c36")
const LEAF := Color("#a5d36a")
const SPIRIT := Color("#cda6ed")
const DIRT := Color("#987451")
var _plant: Plant012GraveBuster
var _target: Node2D
var _rig: Node2D
var _rig_base: Vector2
var _rig_scale: Vector2
var _parts: Array[CanvasItem] = []
var _target_bounds := Rect2()
var _captured_bounds := Rect2()
var _mouth := Vector2.ZERO
var _left := Vector2.ZERO
var _right := Vector2.ZERO
var _progress: float = 0.0
var _kind: StringName
var _age: float = 0.0
var _burst: bool = false
var _digest_pose: Node2D
var _digest_attempted: bool = false
var _decorated: bool = false
var _grave_hud: Node2D
var _grave_hud_base: Vector2
## 可受击墓碑的血条避让范围，包括吞噬者原头部和实际戴着的帽子。
var _grave_hud_head_parts: Array[CanvasItem] = []
var _ground_markers: Array[Dictionary] = []
## Late process order samples the real pose after AnimationTree.
static func attach(plant: Plant012GraveBuster, target: Node2D, kind: StringName, decorated: bool) -> Node2D:
	var fx := new()
	fx._plant = plant
	fx._target = target
	fx._kind = kind
	fx._decorated = decorated
	fx._rig = plant.get_node("Body/BodyCorrect")
	fx._rig_base = fx._rig.position
	fx._rig_scale = fx._rig.scale
	var target_body: CanvasItem = target.body if target is Character000Base else target.tombstone
	if target is Character000Base:
		fx._parts = Geometry.parts(target.body)
	elif target is PvZ2AttackableTombstone:
		fx._grave_hud = target.damage_receiver.hp_component
		fx._grave_hud_base = fx._grave_hud.position
		var head := fx._rig.get_node(^"Gravebuster_head") as Sprite2D # 原血条避让的头部分件。
		fx._grave_hud_head_parts.append(head)
		var gear := head.get_node_or_null(NodePath(AdventureGraveBusterPromotionArt.GEAR_LAYER)) as Sprite2D # 已绑定的帽子随头部摆动。
		if gear != null:
			fx._grave_hud_head_parts.append(gear)
	for child: Node in plant.get_children():
		if child is Node2D and child.name == &"Shadow" or child is Control and child.has_meta(&"plant_growth_badge"):
			fx._ground_markers.append({"node": child, "position": child.position})
	var depth: int = maxi(Geometry.absolute_depth(fx._rig), Geometry.absolute_depth(target_body) + 2)
	fx._rig.z_as_relative = false
	fx._rig.z_index = depth + 2
	fx.z_as_relative = false
	fx.z_index = depth
	fx.process_priority = 100
	plant.add_child(fx)
	return fx
func update_eating(target: Node2D, progress: float) -> void:
	if target == _target:
		_progress = clampf(progress, 0.0, 1.0)
		# Headless regression still exercises the geometric alignment, but not proxy allocations.
		if DisplayServer.get_name() == "headless":
			_align()
func mouth_world() -> Vector2:
	return Geometry.jaw_middle(_rig) if is_instance_valid(_rig) else global_position
func _sample_bounds() -> Rect2:
	if _target is TombStone:
		return _target.grave_buster_art_bounds()
	if _captured_bounds.has_area():
		return _captured_bounds
	var bounds: Rect2 = Geometry.bounds(_parts)
	return bounds if bounds.has_area() else Rect2(_target.global_position + Vector2(-20, -55), Vector2(40, 55))
## Move only the native art rig: collision, star badge and planting identity stay at the true cell.
func _align() -> void:
	if not is_instance_valid(_plant) or not is_instance_valid(_target) or not is_instance_valid(_rig):
		return
	_target_bounds = _sample_bounds()
	if not _target_bounds.has_area():
		return
	var grave: bool = _target is TombStone
	var approach: float = smoothstep(0.0, 0.12, _progress)
	var swallow: float = smoothstep(0.72, 1.0, _progress)
	var chew: float = sin(_progress * TAU * 5.0) * 2.5 * approach * (1.0 - swallow)
	var box: Rect2 = _target_bounds
	var fraction: float = lerpf(0.10, 0.91, _progress) if grave else lerpf(0.08, 0.31, smoothstep(0.0, 0.72, _progress))
	if not grave:
		fraction = lerpf(fraction, 0.88, swallow)
	var desired := Vector2(box.get_center().x, box.position.y + box.size.y * fraction + chew)
	_rig.position = _rig_base
	_rig.scale = _rig_scale * Vector2(clampf(box.size.x / 65.0, 0.95, 1.35), 1.0)
	var parent: Node2D = _rig.get_parent()
	var original_jaw: Vector2 = Geometry.jaw_middle(_rig)
	_rig.position += parent.to_local(desired) - parent.to_local(original_jaw)
	_mouth = to_local(Geometry.jaw_middle(_rig))
	_left = to_local(Geometry.center(_rig.get_node("Gravebuster_tooth1")))
	_right = to_local(Geometry.center(_rig.get_node("Gravebuster_tooth6")))
	_align_overlays()
	if grave:
		_target.update_grave_buster_clip(_plant, mouth_world().y)
	elif _progress >= 0.72 and not _digest_attempted and DisplayServer.get_name() != "headless":
		_digest_attempted = true
		_captured_bounds = box
		_digest_pose = DigestPose.capture(self, _target, _parts, box)
	if is_instance_valid(_digest_pose):
		_digest_pose.advance_pose(_mouth, (_progress - 0.72) / 0.28)
	queue_redraw()
## Keep the eater's ground markers centered under its jaw, and keep the grave HP bar clear of the head.
func _align_overlays() -> void:
	var center_x: float = mouth_world().x
	for entry: Dictionary in _ground_markers:
		var marker: CanvasItem = entry.node
		if not is_instance_valid(marker):
			continue
		var base: Vector2 = entry.position
		var delta_x: float = center_x - _plant.global_position.x
		var offset: Vector2 = _plant.global_transform.affine_inverse().basis_xform(Vector2(delta_x, 0.0))
		marker.position = base + offset
	if is_instance_valid(_grave_hud):
		_grave_hud.position = _grave_hud_base
		var bar: Control = _grave_hud.get_node_or_null("ProgressBarHp") as Control
		if bar != null:
			var bar_rect: Rect2 = bar.get_global_transform() * Rect2(Vector2.ZERO, bar.size)
			var head_rect: Rect2 = Geometry.bounds(_grave_hud_head_parts) # 覆盖原头部与帽檐上方的空间。
			if not head_rect.has_area():
				return
			var shift: float = minf(0.0, head_rect.position.y - 8.0 - bar_rect.end.y)
			_grave_hud.position += (_grave_hud.get_parent() as Node2D).global_transform.affine_inverse().basis_xform(Vector2(0.0, shift))
func _exit_tree() -> void:
	if is_instance_valid(_grave_hud):
		_grave_hud.position = _grave_hud_base
static func emit(cell: PlantCell, point: Vector2, kind: StringName) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	var fx := new()
	fx._kind = kind
	fx._burst = true
	fx.z_as_relative = false
	fx.z_index = Geometry.absolute_depth(cell) + 24
	cell.add_child(fx)
	fx.global_position = point
	fx.queue_redraw()
func _process(delta: float) -> void:
	if not _burst:
		_align()
		return
	_age += delta
	if _age >= 0.8:
		queue_free()
		return
	queue_redraw()
func _draw() -> void:
	if _burst:
		_draw_burst()
		return
	if not _decorated or not _target_bounds.has_area():
		return
	var growth: float = smoothstep(0.02, 0.21, _progress)
	var retract: float = smoothstep(0.72, 1.0, _progress)
	var tint: Color = SPIRIT if _kind == &"zombie" else LEAF
	var center: Vector2 = to_local(_target_bounds.get_center())
	var half: Vector2 = _target_bounds.size * 0.5
	# Roots originate at both actual outer teeth and follow the target's silhouette.
	for i: int in range(4):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var start: Vector2 = _left if side < 0.0 else _right
		var tip: Vector2 = center + Vector2(side * half.x * 0.75, half.y * (0.78 if i < 2 else 0.10))
		tip = tip.lerp(_mouth, retract)
		var control: Vector2 = start.lerp(tip, 0.5) + Vector2(side * (13.0 + 4.0 * sin(_progress * TAU * 3.0)), 6.0)
		_root(start, control, tip, growth, 6.5 if i < 2 else 4.5, tint)
	for i: int in range(7):
		var t: float = fposmod(_progress * 4.8 + float(i) / 7.0, 1.0)
		var p: Vector2 = center.lerp(_mouth, t) + Vector2(sin(t * PI + i) * 8.0, 0.0)
		_shard(p, (_mouth - p).normalized() * 7.0, 2.4, Color(tint, sin(t * PI) * growth))
func _root(start: Vector2, control: Vector2, end: Vector2, growth: float, width: float, tint: Color) -> void:
	var previous: Vector2 = start
	for j: int in range(1, 11):
		var t: float = float(j) / 10.0 * growth
		var p: Vector2 = start.lerp(control, t).lerp(control.lerp(end, t), t)
		var size: float = maxf(0.65, width * (1.0 - t * 0.8))
		draw_line(previous, p, ROOT_DARK, size + 1.8, true)
		draw_line(previous, p, ROOT_LIGHT.lerp(tint, t * 0.35), size * 0.7, true)
		if j == 5 or j == 9:
			_shard(p, (p - previous).normalized().rotated(0.8) * 8.0, size * 0.5, tint)
		previous = p
func _shard(at: Vector2, axis: Vector2, width: float, color: Color) -> void:
	var side: Vector2 = axis.normalized().orthogonal() * width
	draw_colored_polygon(PackedVector2Array([at - side, at + axis, at + side, at - axis * 0.22]), color)
func _draw_burst() -> void:
	var t: float = clampf(_age / 0.8, 0.0, 1.0)
	var fade: float = pow(1.0 - t, 1.25)
	var summon: bool = _kind in [&"living", &"dead"]
	var tint: Color = SPIRIT if _kind in [&"zombie", &"dead"] else LEAF if _kind in [&"plant", &"living"] else DIRT
	for i: int in range(15):
		var velocity := Vector2(sin(float(i) * 2.399) * (25.0 + float(i % 5) * 11.0), -35.0 - float(i % 6) * 12.0)
		var p: Vector2 = velocity * t + Vector2(0.0, (60.0 if not summon else -35.0) * t * t)
		var axis: Vector2 = Vector2.from_angle(float(i) * 1.6 + t * 5.0) * (4.0 + float(i % 3) * 2.0)
		_shard(p, axis, 2.0 + float(i % 3), Color(tint.lerp(Color("#f4e4ad"), 0.3), fade))
		if summon:
			draw_line(p - velocity.normalized() * (12.0 * fade), p, Color(tint, fade * 0.65), 1.5, true)
