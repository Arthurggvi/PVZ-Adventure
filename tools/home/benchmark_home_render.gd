## 独立家园渲染压力、行为和画质一致性验证；不读取或写入正式存档。
extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Engine.max_fps = 0
	root.size = Vector2i(1280, 720)
	root.msaa_3d = Viewport.MSAA_2X
	var scene = load("res://scenes/home/home.tscn").instantiate()
	scene.set_script(null)
	scene.get_node("UI").free()
	scene.get_node("SceneTransition").free()
	scene.get_node("HomeInput").free()
	scene.get_node("DecorEditor").free()
	scene.get_node("CameraRig").set_script(null)
	root.add_child(scene)
	var world: HomeStarterWorld = scene.get_node("World")
	var camera: Camera3D = scene.get_node("CameraRig/Camera3D")
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 28
	camera.position = Vector3(-12, 20, 32)
	camera.look_at(Vector3(0, 1, 0))
	camera.far = 90
	camera.make_current()
	world.select_view(&"")
	world.update_cutaway(camera.global_position, true)
	await _measure("starter")
	world.sync_unlocked(["living_wing", "kitchen_dining", "bedroom", "bathroom", "attic"], true)
	world.select_view(&"")
	world.update_cutaway(camera.global_position, true)
	await _measure("expanded_empty")
	var records: Array = []
	var seq := 0
	for room_id: StringName in HomeStarterLayout.ROOM_NAMES:
		for i in 12:
			seq += 1
			records.append({"id":"piece_%d" % seq, "asset":"starter_carton_sealed",
				"room":String(room_id), "grid_x":(i % 4 - 2) * 4 * HomeStarterLayout.GRID_SCALE, "grid_z":(i / 4 - 1) * 4 * HomeStarterLayout.GRID_SCALE,
				"turns":i % 4, "support":""})
	world.furnishings.set_batch_suspended(true)
	world.furnishings.apply(records)
	await _measure("72_boxes_individual")
	var individual := root.get_texture().get_image()
	world.furnishings.set_batch_suspended(false)
	await _measure("72_boxes_instanced")
	var instanced := root.get_texture().get_image()
	_compare_images("unlit", individual, instanced)
	var batch_nodes := world.find_children("*", "MultiMeshInstance3D", true, false)
	var instance_total := 0
	for batch: MultiMeshInstance3D in batch_nodes:
		instance_total += batch.multimesh.instance_count
	print("BATCH_COUNT ", batch_nodes.size(), " INSTANCES ", instance_total)
	assert(batch_nodes.size() == 6 and instance_total == 72)
	var holder: Node3D = world.room(HomeStarterLayout.LIVING_ID).get_node("Furniture")
	var object: HomeInteractable = holder.get_node("piece_1")
	assert(not object.static_render_mesh().visible)
	var ray_body := object.find_children("*", "StaticBody3D", true, false)[0] as StaticBody3D
	assert(ray_body.collision_layer == HomeInteractable.GROUND_LAYER)
	var first_shape := ray_body.get_child(0) as CollisionShape3D
	var second_shape := holder.get_node("piece_2").find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D
	assert(first_shape.shape == second_shape.shape)
	world.furnishings.set_carried("piece_1", true)
	assert(not object.visible and ray_body.collision_layer == 0)
	var total_after_carry := 0
	for batch: MultiMeshInstance3D in world.find_children("*", "MultiMeshInstance3D", true, false):
		total_after_carry += batch.multimesh.instance_count
	assert(total_after_carry == 71)
	world.furnishings.set_carried("piece_1", false)
	assert(object.visible and not object.static_render_mesh().visible)
	world.begin_travel()
	var retained := world.find_children("*", "MultiMeshInstance3D", true, false)
	assert(retained.size() == 6)
	for batch: MultiMeshInstance3D in retained:
		assert(not batch.visible)
	assert(object.static_render_mesh().visible)
	var blend := HomeSurfaceFade.new(world, true)
	blend.set_stage_alpha(0.5)
	blend.set_stage_alpha(1.0)
	world.select_view(&"kitchen_dining")
	world.update_cutaway(camera.global_position, true)
	world.travelling = false
	assert(world.find_children("*", "MultiMeshInstance3D", true, false) == retained)
	for batch: MultiMeshInstance3D in retained:
		assert(batch.visible)
	assert(ray_body.collision_layer == 0)
	await _measure("isolated_12_boxes")
	world.select_view(&"")
	world.update_cutaway(camera.global_position, true)
	records[0].room = "attic"
	world.furnishings.apply(records)
	assert(object.room_id == &"attic" and object.get_parent() == world.room(&"attic").get_node("Furniture"))
	assert(not object.static_render_mesh().visible)
	records.append({"id":"piece_73","asset":"harbor_floor_lamp","room":"living_room","grid_x":0,"grid_z":0,"turns":0,"support":""})
	world.furnishings.apply(records)
	assert(holder.get_node("piece_73").static_render_mesh() == null)
	world.furnishings.set_batch_suspended(true)
	for i in 8:
		await RenderingServer.frame_post_draw
	var lit_individual := root.get_texture().get_image()
	world.furnishings.set_batch_suspended(false)
	for i in 8:
		await RenderingServer.frame_post_draw
	var lit_instanced := root.get_texture().get_image()
	_compare_images("local_light", lit_individual, lit_instanced)
	records.remove_at(0)
	world.furnishings.apply(records)
	assert(not is_instance_valid(object) or not object.is_inside_tree())
	world.furnishings.apply([])
	assert(world.find_children("*", "MultiMeshInstance3D", true, false).is_empty())
	for id: StringName in HomeDecorCatalog.ASSETS:
		assert(world.furnishings.definition(id) != null)
	assert(world.furnishings.get("_definitions").size() <= 6)
	var preview := HomeDecorPreview.new()
	scene.add_child(preview)
	var definition := world.furnishings.definition(&"starter_carton_open")
	preview.carry(definition)
	var ghost: Node3D = preview.get("_ghost")
	var patch: MeshInstance3D = preview.get("_patch")
	var rid := patch.mesh.get_rid()
	preview.indicate(Vector3.ZERO, Vector2(0.67, 0.51), 0.0, true)
	preview.indicate(Vector3.ONE, Vector2(1.2, 0.9), PI * 0.5, false)
	assert(patch.mesh.get_rid() == rid)
	assert(patch.scale.is_equal_approx(Vector3(1.29, 1.0, 0.99)))
	preview.carry(definition)
	assert(preview.get("_ghost") == ghost)
	preview.release_ghost()
	assert(not is_instance_valid(ghost))
	preview.free()
	print("HOME_PERF_BEHAVIOR PASS")
	scene.free()
	await process_frame
	quit()

func _measure(label: String) -> void:
	for i in range(30):
		await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	var samples: Array[float] = []
	var sum_draws := 0.0
	var sum_primitives := 0.0
	var sum_objects := 0.0
	for i in range(150):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		samples.append(float(now-last)/1000.0)
		last=now
		sum_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum_primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		sum_objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	samples.sort()
	print("HOME_PERF ", label, " p50_ms=", samples[75], " p95_ms=", samples[142],
		" draws=",sum_draws/150," primitives=",sum_primitives/150," objects=",sum_objects/150,
		" video_MB=",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0)
## 对齐实际帧缓冲，比较相同机位下的颜色、透明物体和投影。
func _compare_images(label: String, first: Image, second: Image) -> void:
	assert(first.get_size() == second.get_size())
	first.convert(Image.FORMAT_RGBA8)
	second.convert(Image.FORMAT_RGBA8)
	var a := first.get_data()
	var b := second.get_data()
	var changed := 0
	var sum_diff := 0
	var max_diff := 0
	for index: int in a.size():
		var delta := absi(int(a[index]) - int(b[index]))
		sum_diff += delta
		max_diff = maxi(max_diff, delta)
		if delta > 5:
			changed += 1
	print("HOME_PERF_PIXELS ", label, " mean=", float(sum_diff)/a.size(),
		" channels_over_5_pct=", 100.0*changed/a.size(), " max=", max_diff)
	# GPU 的批次排序/深度边缘可带来很小的舍入差异；防止大面积物件丢失。
	assert(float(sum_diff)/a.size() < 0.5)
	assert(float(changed)/a.size() < 0.01)