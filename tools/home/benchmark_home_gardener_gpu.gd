extends Node

const FARMER := preload("res://scenes/home/character/default_farmer.tscn")

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X
	var home: Node3D = load("res://scenes/home/home.tscn").instantiate()
	home.set_script(null)
	for name in ["UI", "SceneTransition", "HomeInput", "DecorEditor"]:
		home.get_node(name).free()
	get_tree().root.add_child(home)
	var world: HomeStarterWorld = home.get_node("World")
	var rig: HomeCamera = home.get_node("CameraRig")
	var daylight: Node = home.get_node("Daylight")
	daylight.set_preview_hour(12.0)
	rig.pose_changed.connect(world.update_cutaway)
	world.select_view(&"")
	var records: Array = []
	for i in 12:
		records.append({"id":"box_%d" % i, "asset":"starter_carton_sealed",
			"room":"living_room", "grid_x":(i % 4 - 2) * 4 * HomeStarterLayout.GRID_SCALE, "grid_z":(i / 4 - 1) * 4 * HomeStarterLayout.GRID_SCALE, "turns":i % 4,"support":""})
	world.furnishings.apply(records)
	var person: HomeCharacterVisual = FARMER.instantiate()
	world.add_child(person)
	person.global_position = Vector3(-1.7, 0.0, 1.65)
	person.animation_player.pause()
	var meshes: Array[MeshInstance3D] = []
	for mesh: MeshInstance3D in person.find_children("*", "MeshInstance3D", true, false):
		meshes.append(mesh)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var out := OS.get_environment("HOME_GPU_EVIDENCE")
	var bounds := world.ground_bounds()
	rig.overview(Vector3(bounds.get_center().x, 1.0, bounds.get_center().y), bounds.size, 3.2)
	rig.settle()
	world.update_cutaway(rig.camera.global_position, true)
	await _compare("overview", person, meshes, out)
	rig.follow(person.global_position + Vector3.UP * .72)
	rig.settle()
	world.inspect_object(person.global_position + Vector3.UP * .72, AABB(person.global_position+Vector3(-.31,0,-.3), Vector3(.62,1.2,.6)))
	world.update_cutaway(rig.camera.global_position, true)
	await _compare("close", person, meshes, out)
	rig.zoom(2.0)
	rig.settle()
	world.update_cutaway(rig.camera.global_position, true)
	await _compare("max_close", person, meshes, out)
	daylight.set_preview_hour(1.0)
	person.expression = HomeCharacterVisual.FaceExpression.CRYING
	await _compare("cry_night", person, meshes, out)
	# 服装偏置的边界及滞回，确保脸部与极近景不降级。
	assert(HomeCharacterVisual.outfit_lod_bias(80.0, .5) == .25)
	assert(HomeCharacterVisual.outfit_lod_bias(90.0, .25) == .25)
	assert(HomeCharacterVisual.outfit_lod_bias(93.0, .25) == .5)
	assert(HomeCharacterVisual.outfit_lod_bias(369.0, .5) == .5)
	assert(HomeCharacterVisual.outfit_lod_bias(370.0, .5) == 1.0)
	assert(HomeCharacterVisual.outfit_lod_bias(359.0, 1.0) == 1.0)
	assert(HomeCharacterVisual.outfit_lod_bias(357.0, 1.0) == .5)
	print("HOME_ADAPTIVE_LOD_PASS")
	home.free()
	get_tree().quit()

func _compare(label: String, person: HomeCharacterVisual, meshes: Array[MeshInstance3D], out: String) -> void:
	var original: Shader = load("res://gardener_baseline.gdshader")
	var candidate: Shader = HomeCharacterVisual.PAINT
	for sample: int in 4:
		var adapted: bool = sample in [1, 2]
		person.set_process(false)
		person._outfit_bias = 1.0
		for mesh in meshes:
			var face := mesh.get_blend_shape_count() != 0
			var mat := mesh.get_surface_override_material(0) as ShaderMaterial
			var paint = mat.get_shader_parameter("paint")
			var expression = mat.get_shader_parameter("expression_weights")
			mat.shader = candidate if adapted else original
			mat.set_shader_parameter("paint", paint)
			mat.set_shader_parameter("is_face", face)
			mat.set_shader_parameter("coverage", 1.0)
			mat.set_shader_parameter("expression_weights", expression if face else Vector3.ZERO)
			mesh.lod_bias = 1.0
		if adapted:
			person._update_outfit_lod()
			person.set_process(true)
		for mesh in meshes:
			print("POLICY ",label," ",sample," ",mesh.name," ",mesh.lod_bias)
			if mesh.get_blend_shape_count() != 0:
				assert(mesh.lod_bias == 1.0)
		await _measure(label + "_" + str(sample))
		if not out.is_empty():
			get_viewport().get_texture().get_image().save_png(out.path_join(label + "_policy_" + str(sample) + ".png"))

func _measure(label: String) -> void:
	for i in 40:
		await RenderingServer.frame_post_draw
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	var frames: Array[float] = []
	var gpu: Array[float] = []
	var visible_prims := 0.0
	var shadow_prims := 0.0
	var draws := 0.0
	var last := Time.get_ticks_usec()
	for i in 180:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append(float(now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		visible_prims += vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		shadow_prims += vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	frames.sort()
	gpu.sort()
	print("GPU_CASE ",label," frame_p50=",frames[90]," p95=",frames[171]," gpu_p50=",gpu[90],
		" visible=",visible_prims/180.0," shadow=",shadow_prims/180.0," draws=",draws/180.0)
