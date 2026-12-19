## Native pool shoreline regression; physical water contact and real animation, no manual state injection.
extends "res://tests/adventure/test_snorkel_garlic.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("snorkel-shore-audit"), "isolated save"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(12037)
	if await _open_board():
		# The left pool edge is covered by the mower/home defeat trigger; isolate locomotion.
		for node: Node in _game.find_children("*", "", true, false):
			if node is LawnMover:
				node.area_2d.monitoring = false
			elif node is MainGameHome:
				node.disable_home()
		await _frames(3)
		await _shore(false, &"")
		await _shore(true, &"")
		await _shore(true, &"tier5")
		await _entry(false)
		await _entry(true)
	print("SNORKEL_SHORE_RESULT failures=", _failures)
	get_tree().quit(int(_failures > 0))

func _shore(friendly: bool, tier: StringName) -> void:
	var z := _spawn_snorkel(2, 5, tier)
	if not _check(is_instance_valid(z), "native snorkel"):
		return
	if not _check(await _until(func(): return z.is_swimming and z.curr_be_attack_status == Zombie000Base.E_BeAttackStatusZombie.IsDownPool, 300), "native submersion"):
		await _clear()
		return
	if friendly:
		z.be_hypno()
		await _frames(5)
	_check(z.is_hypno == friendly, "real charm and facing")
	var area := z.swim_box_component.water_contact_area
	var boundary: float = -INF if friendly else INF
	for water: Area2D in area.get_overlapping_areas():
		if water is not WaterBodyArea:
			continue
		for child: Node in water.get_children():
			if child is CollisionShape2D and child.shape is RectangleShape2D:
				var half: float = child.shape.size.x * 0.5
				var a: float = child.to_global(Vector2(-half, 0)).x
				var b: float = child.to_global(Vector2(half, 0)).x
				boundary = maxf(boundary, maxf(a, b)) if friendly else minf(boundary, minf(a, b))
	if not _check(is_finite(boundary), "real shoreline from water geometry"):
		await _clear()
		return
	var direction: float = 1.0 if friendly else -1.0
	var shape: CollisionShape2D = area.get_node("CollisionShape2D")
	var half: float = (shape.shape as RectangleShape2D).size.x * 0.5
	var a: float = shape.to_global(Vector2(-half, 0)).x - z.global_position.x
	var b: float = shape.to_global(Vector2(half, 0)).x - z.global_position.x
	var trailing: float = minf(a, b) if friendly else maxf(a, b)
	z.global_position.x = boundary - trailing - direction * 3.0
	await _frames(5)
	if not _check(is_instance_valid(z) and z.is_swimming and area.touching_water, "start immediately inside actual shoreline"):
		await _clear()
		return
	var changes: Array[bool] = []
	var jumps: Array[StringName] = []
	area.water_contact_changed.connect(func(value: bool): changes.append(value))
	z.anim_component.animation_tree.animation_started.connect(func(name: StringName):
		if name == &"Zombie_snorkle_jumpinpool":
			jumps.append(name))
	var before: float = z.global_position.x
	z.move_component.update_move_factor(false, MoveComponent.E_MoveFactor.IsDisable)
	var exit_frame: int = -1
	var exit_x: float = 0.0
	var last_x: float = before
	var largest_reverse: float = 0.0
	for i: int in range(360):
		await get_tree().physics_frame
		if not is_instance_valid(z):
			break
		largest_reverse = maxf(largest_reverse, (last_x-z.global_position.x)*direction)
		last_x = z.global_position.x
		if exit_frame < 0 and not z.is_swimming:
			exit_frame = i
			exit_x = z.global_position.x
		if exit_frame >= 0 and i - exit_frame >= 90:
			break
	if _check(is_instance_valid(z), "actor remains on board"):
		print("SHORE friendly=", friendly, " tier=", tier, " changes=", changes, " jumps=", jumps.size(), " exit_frame=", exit_frame, " travel=", (z.global_position.x-before)*direction, " dry_travel=", (z.global_position.x-exit_x)*direction, " reverse=", largest_reverse, " state=", _state(z))
		_check(largest_reverse < 1.0, "no reverse root-motion impulse at pose handoff")
		_check(exit_frame >= 0 and changes == [false] and jumps.is_empty(), "exactly one exit, no second jump")
		_check(not area.touching_water and not z.is_swimming and z.curr_be_attack_status == Zombie000Base.E_BeAttackStatusZombie.IsNorm, "stable dry pose")
		_check(z.move_component.is_move and z.move_component.move_mode == MoveComponent.E_MoveMode.Ground and (z.global_position.x-exit_x)*direction > 8.0, "continues walking in original direction")
	await _clear()


## Enter from the opposite dry bank in each direction with actual authored jump travel.
func _entry(friendly: bool) -> void:
	var z := _spawn_snorkel(2, 5, &"")
	if not _check(is_instance_valid(z), "native entry actor"):
		return
	if not _check(await _until(func(): return z.is_swimming and z.curr_be_attack_status == Zombie000Base.E_BeAttackStatusZombie.IsDownPool, 300), "native initial submersion"):
		await _clear()
		return
	if friendly:
		z.be_hypno()
		await _frames(5)
	var area := z.swim_box_component.water_contact_area
	var boundary: float = INF if friendly else -INF
	for water: Area2D in area.get_overlapping_areas():
		if water is not WaterBodyArea:
			continue
		for child: Node in water.get_children():
			if child is CollisionShape2D and child.shape is RectangleShape2D:
				var half: float = child.shape.size.x * 0.5
				var a: float = child.to_global(Vector2(-half, 0)).x
				var b: float = child.to_global(Vector2(half, 0)).x
				boundary = minf(boundary, minf(a, b)) if friendly else maxf(boundary, maxf(a, b))
	if not _check(is_finite(boundary), "entry shoreline geometry"):
		await _clear()
		return
	var direction: float = 1.0 if friendly else -1.0
	var shape: CollisionShape2D = area.get_node("CollisionShape2D")
	var half: float = (shape.shape as RectangleShape2D).size.x * 0.5
	var a: float = shape.to_global(Vector2(-half, 0)).x - z.global_position.x
	var b: float = shape.to_global(Vector2(half, 0)).x - z.global_position.x
	var leading: float = maxf(a, b) if friendly else minf(a, b)
	z.global_position.x = boundary - leading - direction * 5.0
	if not _check(await _until(func(): return is_instance_valid(z) and not area.touching_water and not z.is_swimming, 120), "start on dry bank"):
		await _clear()
		return
	await _frames(5)
	var changes: Array[bool] = []
	var starts: Array[StringName] = []
	area.water_contact_changed.connect(func(value: bool): changes.append(value))
	z.anim_component.animation_tree.animation_started.connect(func(name: StringName):
		if name == &"Zombie_snorkle_jumpinpool":
			starts.append(name))
	var anchor := z.swim_box_component.position
	var root_before: float = z.global_position.x
	var water_x: float = INF
	var settle_x: float = INF
	var anchor_error: float = 0.0
	var largest_reverse: float = 0.0
	var last_x: float = root_before
	z.move_component.update_move_factor(false, MoveComponent.E_MoveFactor.IsDisable)
	for i: int in range(360):
		await get_tree().physics_frame
		if not is_instance_valid(z):
			break
		anchor_error = maxf(anchor_error, z.swim_box_component.position.distance_to(anchor))
		largest_reverse = maxf(largest_reverse, (last_x-z.global_position.x)*direction)
		last_x = z.global_position.x
		if is_inf(water_x) and z.is_swimming:
			water_x = z.global_position.x
		if is_finite(water_x) and z.curr_be_attack_status == Zombie000Base.E_BeAttackStatusZombie.IsDownPool:
			settle_x = z.global_position.x
			break
	if _check(is_instance_valid(z), "entry actor remains live"):
		var advance: float = (settle_x-water_x)*direction
		print("ENTRY friendly=", friendly, " changes=", changes, " jumps=", starts.size(), " authored=", z.swim_entry_travel, " advance=", advance, " probe_error=", anchor_error, " reverse=", largest_reverse)
		_check(changes == [true] and starts.size() == 1 and is_finite(settle_x), "one actual entry and one jump")
		_check(anchor_error < 0.001 and largest_reverse < 1.0, "stable collision anchor and monotonic movement")
		_check(is_equal_approx(z.swim_entry_travel, 40.0) and advance > 20.0, "authored jump travel is actual actor movement")
		_check(z.is_swimming and area.touching_water and z.move_component.move_mode == MoveComponent.E_MoveMode.Speed, "stable underwater mode")
	await _clear()
