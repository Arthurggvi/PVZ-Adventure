## 无存档的家园索引、实时避障和直达决策回归测试。
extends Node

const Navigation = preload("res://scripts/home/character/home_resident_navigation.gd")

func _ready() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		get_tree().quit(1)
	return condition

## 原实现：遍历全屋字典并分配数组。
func _legacy_room(setup: HomeFurnitureSet, id: StringName) -> Array[HomeInteractable]:
	var result: Array[HomeInteractable] = []
	for piece: HomeInteractable in setup._placed.values():
		if piece.room_id == id:
			result.append(piece)
	return result

func _measure(setup: HomeFurnitureSet, legacy: bool, count: int) -> int:
	var begin := Time.get_ticks_usec()
	var total := 0
	for i in count:
		var room: StringName = HomeStarterLayout.ROOM_NAMES.keys()[i % 6]
		var pieces := _legacy_room(setup, room) if legacy else setup.room_pieces(room)
		total += pieces.size()
	print("ROOM_QUERY_COUNT ", total, " LEGACY ", legacy, " US ", Time.get_ticks_usec() - begin)
	return Time.get_ticks_usec() - begin

func _record(id: String, room: StringName, x: int, z: int) -> Dictionary:
	return {"id": id, "asset": "starter_carton_sealed", "room": String(room),
		"grid_x": x * HomeStarterLayout.GRID_SCALE, "grid_z": z * HomeStarterLayout.GRID_SCALE, "turns": 0, "support": ""}

func _check_index(setup: HomeFurnitureSet) -> bool:
	for id: StringName in HomeStarterLayout.ROOM_NAMES:
		var pieces := setup.room_pieces(id)
		if not _check(pieces == _legacy_room(setup, id), "Index differs for " + String(id)):
			return false
		pieces.clear()
		if not _check(setup.room_pieces(id) == _legacy_room(setup, id), "Caller altered index"):
			return false
	return true

func _run() -> void:
	var scene: Node = load("res://scenes/home/home.tscn").instantiate()
	scene.set_script(null)
	scene.get_node("UI").free()
	scene.get_node("SceneTransition").free()
	scene.get_node("HomeInput").free()
	scene.get_node("DecorEditor").free()
	scene.get_node("CoastalBackdrop").free()
	scene.get_node("CameraRig").set_script(null)
	get_tree().root.add_child(scene)
	var world: HomeStarterWorld = scene.get_node("World")
	world.sync_unlocked(["living_wing", "kitchen_dining", "bedroom", "bathroom", "attic"], true)
	var setup := world.furnishings
	var records: Array = []
	var seq := 0
	for id: StringName in HomeStarterLayout.ROOM_NAMES:
		for i in 24:
			seq += 1
			records.append(_record("piece_%d" % seq, id, (i % 6 - 3) * 2, (i / 6 - 2) * 2))
	setup.apply(records)
	if not _check_index(setup):
		return
	for trial in 3:
		_measure(setup, trial % 2 == 0, 12000)
		_measure(setup, trial % 2 != 0, 12000)
	records[0].room = "attic"
	records.remove_at(1)
	setup.apply(records)
	if not _check_index(setup):
		return
	setup.apply(records, [&"attic"])
	if not _check_index(setup):
		return
	setup.apply([_record("obstacle", &"living_room", 0, 0)])
	if not _check_index(setup):
		return
	var piece := setup.placed_piece("obstacle")
	var nav := Navigation.new(world)
	nav.read_floor(&"living_room")
	var initial := nav.furniture_obstacles(&"living_room")
	if not _check(initial.size() == 1, "Missing obstacle"):
		return
	var old_position := piece.position
	piece.position.x += .75
	var moved := nav.furniture_obstacles(&"living_room")
	if not _check(moved.size() == 1 and moved[0] != initial[0], "Movement not observed"):
		return
	piece.set_carried(true)
	if not _check(nav.furniture_obstacles(&"living_room").is_empty(), "Hidden item still blocks"):
		return
	piece.set_carried(false)
	piece.position = old_position
	nav.read_floor(&"living_room")
	if not _check(nav.furniture_obstacles(&"living_room") == initial, "Restoration changed obstacle"):
		return
	if not _check(nav._slot_bounds.has(piece), "Interaction bounds missing"):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var pairs: Array[Vector3] = []
	var detours := 0
	var direct_count := 0
	for i in 1800:
		var a := Vector3(rng.randf_range(-2.0, 2.0), nav._height, rng.randf_range(-2.0, 2.0))
		var b := Vector3(rng.randf_range(-2.0, 2.0), nav._height, rng.randf_range(-2.0, 2.0))
		if not nav.can_stand(a) or not nav.can_stand(b):
			continue
		var legacy := nav.floor_path(a, b)
		nav._grid = null
		var direct := nav.can_walk_direct(a, b)
		if not _check(direct == (legacy.size() == 1) and nav._grid == null, "Direct result mismatch"):
			return
		if direct:
			direct_count += 1
		elif legacy.size() > 1:
			detours += 1
			pairs.append(a)
			pairs.append(b)
	if not _check(detours > 10 and direct_count > 10, "Insufficient detour/direct cases"):
		return
	print("DIRECT_EQUIVALENCE direct=", direct_count, " detours=", detours)
	for trial in 3:
		var before := Time.get_ticks_usec()
		for i in range(0, pairs.size(), 2):
			nav._grid = null
			nav.floor_path(pairs[i], pairs[i + 1])
		var legacy_us := Time.get_ticks_usec() - before
		before = Time.get_ticks_usec()
		for i in range(0, pairs.size(), 2):
			nav.can_walk_direct(pairs[i], pairs[i + 1])
		print("BLOCKED_STROLL_CASES ", detours, " LEGACY_US ", legacy_us, " DIRECT_US ", Time.get_ticks_usec() - before)
	# 验证真实家具候选快照与现场座位操作；不接入正式档案。
	var chair_record := _record("chair", &"living_room", -6, 2)
	chair_record.asset = "starter_desk_chair"
	setup.apply([chair_record, _record("far_box", &"living_room", 6, -4)])
	var chair := setup.placed_piece("chair")
	var resident := HomeResident.new()
	world.add_child(resident)
	world.select_view(&"")
	resident.configure(world)
	var seat_nav := resident._nav
	seat_nav.read_floor(&"living_room")
	var feet := seat_nav._house.to_local(resident.global_position)
	print("CHAIR ", chair.global_position, " feet ", feet, " floor ", seat_nav._floor, " actions ", HomeResidentFurniture.actions(chair))
	for slot: Dictionary in HomeResidentFurniture.slots(chair, &"sit"):
		var door := seat_nav._house.to_local(slot.approach)
		door.y = feet.y
		print("SLOT ", door, " can_stand ", seat_nav.can_stand(door), " use ", seat_nav.can_use_slot(chair, &"sit", door, slot), " path ", seat_nav.floor_path(feet, door))
	if not _check(resident.request_furniture_action(chair, &"sit"), "Real chair order rejected"):
		return
	var seated := false
	for i in 720:
		await get_tree().physics_frame
		if resident.using_furniture(chair) and resident._visual.furniture_world_point(&"support").is_finite():
			seated = true
			break
	if not _check(seated, "Resident did not reach chair and solve pose"):
		return
	resident.finish_furniture_action()
	for i in 180:
		await get_tree().physics_frame
		if not resident.using_furniture(chair):
			break
	if not _check(not resident.using_furniture(chair), "Chair action did not release"):
		return
	print("RESIDENT_SEAT_PASS")

	scene.free()
	print("HOME_NAVIGATION_PASS")
	get_tree().quit(0)
