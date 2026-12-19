## Presentation-only slide after the authoritative grid relocation has committed.
extends RefCounted

const TWEEN_KEY: StringName = &"ming_lantern_slide"

## 植物移动 [param steps] 格后滑行动画的战斗秒数。
static func duration_for_steps(steps: int) -> float:
	return 0.32 if steps == 1 else 0.48

## Capture each distinct resident once before moving a whole row or a support stack.
static func capture(cells: Array[PlantCell]) -> Dictionary:
	var positions: Dictionary = {}
	for cell: PlantCell in cells:
		for plant: Plant000Base in cell.living_plants(true):
			positions[plant] = plant.global_position
	return positions

## No additional nodes or textures; animate only plants whose root actually moved.
static func play(positions: Dictionary, steps: int) -> void:
	for candidate: Variant in positions:
		if not is_instance_valid(candidate):
			continue
		var plant: Plant000Base = candidate
		if plant.is_death or plant.is_queued_for_deletion() or not is_instance_valid(plant.body):
			continue
		var movement: Vector2 = positions[candidate] - plant.global_position
		if movement.is_zero_approx():
			continue
		var offset: Vector2 = plant.global_transform.affine_inverse().basis_xform(movement)
		_slide(plant, offset, duration_for_steps(steps))

## A second push interrupts the previous slide without a positional jump.
static func _slide(plant: Plant000Base, displacement: Vector2, duration: float) -> void:
	var body: BodyCharacter = plant.body
	var existing: Tween = body.get_meta(TWEEN_KEY) as Tween if body.has_meta(TWEEN_KEY) else null
	if existing != null and existing.is_valid():
		existing.kill()
	var start: Vector2 = body.relocation_pose_offset + displacement
	_apply(start, plant)
	var tween: Tween = plant.create_tween()
	body.set_meta(TWEEN_KEY, tween)
	tween.tween_method(_apply.bind(plant), start, Vector2.ZERO, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.finished.connect(func():
		if is_instance_valid(body):
			body.remove_meta(TWEEN_KEY))

## The sprite, shadow and sleep ornament slide together; occupancy and hitboxes do not.
static func _apply(value: Vector2, plant: Plant000Base) -> void:
	if not is_instance_valid(plant) or not is_instance_valid(plant.body):
		return
	var delta: Vector2 = value - plant.body.relocation_pose_offset
	plant.body.set_relocation_pose_offset(value)
	if is_instance_valid(plant.shadow):
		plant.shadow.position += delta
	if is_instance_valid(plant.sleep_component):
		plant.sleep_component.position += delta
