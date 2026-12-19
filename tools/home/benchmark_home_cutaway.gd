## 独立图形回归：裁切状态、实际像素、门洞和装修，不读写玩家存档。
extends SceneTree

const ATLAS = preload("res://scripts/home/world/home_wall_proxy_atlas.gd")
var _camera: Camera3D
var _world: HomeStarterWorld
var _scene: Node3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Graphical renderer required")
		quit(1)
		return
	Engine.max_fps = 0
	root.size = Vector2i(1280, 720)
	root.msaa_3d = Viewport.MSAA_2X
	_scene = load("res://scenes/home/home.tscn").instantiate()
	_scene.set_script(null)
	for name: String in ["UI", "SceneTransition", "HomeInput", "DecorEditor"]:
		_scene.get_node(name).free()
	_scene.get_node("CameraRig").set_script(null)
	root.add_child(_scene)
	_world = _scene.get_node("World")
	_camera = _scene.get_node("CameraRig/Camera3D")
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.fov = 28.0
	_camera.far = 90.0
	_camera.make_current()
	_world.select_view(&"")
	_pose(-40.0, 19.0, Vector3(0, 0.9, 0))
	var walls: Array = _world.get("_wall_sets")[&"living_room"]
	for wall: HomeWall in walls:
		var renderer = wall.get("_motion")
		assert(renderer.get("_proxy") != null)
		renderer.set_cutaway(false, 0.0, true)
		assert(renderer.get("_proxy").visible == false)
		assert(renderer.blocks())
	await _warm()
	var solid := await _image("solid")
	# 0.999 coverage is above every Bayer threshold: there must be no visual pipeline jump.
	for wall: HomeWall in walls:
		var renderer = wall.get("_motion")
		renderer.get("_materials").set_coverage(.999)
	await _warm()
	var start := await _image("dither_start")
	print("CUTAWAY_ENDPOINT ", _diff(solid,start))
	for wall: HomeWall in walls:
		var renderer = wall.get("_motion")
		renderer.get("_materials").set_coverage(1.0)
	_world.update_cutaway(_camera.global_position, true)
	await _measure("starter_far")
	await _image("starter_far")
	var count := 0
	for wall: HomeWall in walls:
		var renderer = wall.get("_motion")
		if wall.is_cut():
			assert(not renderer.blocks())
			assert(renderer.get("_proxy").visible)
			assert(renderer.get("_proxy").mesh.get_faces().size() == 6)
			for mesh: MeshInstance3D in renderer.get("_meshes"):
				assert(mesh.layers == 0)
				assert(mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			count += 1
	assert(count > 0)
	# 每面墙只使用实际立面代理，颜色及门洞状态不依赖实体透明队列。
	for wall: HomeWall in walls:
		var renderer = wall.get("_motion")
		if wall.is_cut():
			renderer.call("_paint_weight", .5)
	await _warm()
	await _image("transition_half")
	_world.update_cutaway(_camera.global_position, true)
	_pose(-40.0, 6.2, Vector3(0, 0.9, 0))
	_world.update_cutaway(_camera.global_position, true)
	await _warm()
	await _image("starter_near")
	for wall: HomeWall in walls:
		var renderer = wall.get("_motion")
		if wall.is_cut():
			assert(not renderer.get("_proxy").visible)
			assert(not renderer.get("_root").visible)
	# 连续360度、反向及不同俯角。检测切换次数和是否有双重实体渲染。
	_pose(-40.0, 19.0, Vector3(0, 0.9, 0))
	var counts := {}
	var previous := {}
	for step: int in range(361):
		_pose(float(step), 19.0, Vector3(0, 0.9, 0))
		_world.update_cutaway(_camera.global_position, true)
		for wall: HomeWall in walls:
			var key = wall.get("_visual").name
			var cut := wall.is_cut()
			if previous.has(key) and previous[key] != cut:
				counts[key] = counts.get(key, 0) + 1
			previous[key] = cut
		if step % 30 == 0:
			await RenderingServer.frame_post_draw
	print("CUTAWAY_ORBIT ", counts)
	for value: int in counts.values():
		assert(value == 2)
	_world.sync_unlocked(["living_wing", "kitchen_dining", "bedroom", "bathroom", "attic"], true)
	_world.select_view(&"")
	_pose(-35.0, 34.0, Vector3(0, 1.0, -1.7))
	_world.update_cutaway(_camera.global_position, true)
	await _measure("expanded_far")
	await _image("expanded_far")
	assert(_world.get("_wall_sets").size() == 6)
	var proxies := _world.find_children("CutawayProxy", "MeshInstance3D", true, false)
	assert(proxies.size() == 24)
	# 原客厅的两个独立门洞和跨房间饰面。
	var back = _world.get("_portals")[&"WallBack"]
	var renderer = back.get("_motion")
	assert(renderer.get("_portal_states") == Vector2i(1,1))
	_world.select_view(&"living_room")
	assert(renderer.get("_portal_states") == Vector2i(2,2))
	var palette := HomeFinishPalette.new()
	var finish := palette.material("wall","sea_glass")
	back.apply_reverse_section(&"Bath", finish)
	var tint_index: int = renderer.get("_paint_names").find("WallBackReverseFinishBath") + 1
	var tints: PackedVector4Array = renderer.get("_tints")
	assert(tints[tint_index].x < 1.0)
	back.apply_reverse_section(&"Bath", null)
	assert(renderer.get("_tints")[tint_index] == Vector4.ONE)
	# 固定真实材料及选取状态，房间交接不会再套一层材质。
	_world.begin_travel()
	var blend := HomeSurfaceFade.new(_world, true)
	_world.set_wall_stage_alpha(.45)
	blend.set_stage_alpha(.45)
	await _warm()
	await _image("room_stage")
	blend.set_stage_alpha(1.0)
	_world.set_wall_stage_alpha(1.0)
	_world.select_view(&"attic")
	_pose(35.0, 17.0, Vector3(0,4.2,0))
	_world.update_cutaway(_camera.global_position, true)
	_world.travelling = false
	await _measure("attic")
	await _image("attic")
	# 快速反转补间及恢复。
	var attic_wall: HomeWall = _world.get("_wall_sets")[&"attic"][0]
	var attic_renderer = attic_wall.get("_motion")
	attic_renderer.set_cutaway(false, 0.0, true)
	attic_renderer.set_cutaway(true, .26, false)
	await create_timer(.06).timeout
	attic_renderer.set_cutaway(false, 0.0, false)
	await create_timer(.36).timeout
	assert(attic_renderer.get("_weight") == 0.0)
	assert(attic_renderer.blocks())
	print("HOME_CUTAWAY PASS")
	_scene.free()
	await process_frame
	quit()

func _pose(yaw_degrees: float, distance: float, center: Vector3) -> void:
	var yaw := deg_to_rad(yaw_degrees)
	var pitch := .67
	_camera.position = center + Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	_camera.look_at(center)

func _warm() -> void:
	for i in 8:
		await RenderingServer.frame_post_draw

func _image(label: String) -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("res://.godot/tools/home_cutaway_" + label + ".png")
	return img

func _measure(label: String) -> void:
	await _warm()
	var draws := 0.0
	var objects := 0.0
	for i in 60:
		await RenderingServer.frame_post_draw
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	print("CUTAWAY_PERF ",label," draws=",draws/60.0," objects=",objects/60.0,
		" texture_MB=",Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1048576.0)

func _diff(a: Image, b: Image) -> Dictionary:
	var x := a.get_data()
	var y := b.get_data()
	var sum := 0
	var changed := 0
	var max_value := 0
	for i in x.size():
		var delta := absi(int(x[i])-int(y[i]))
		sum += delta
		max_value = maxi(max_value, delta)
		if delta > 10:
			changed += 1
	return {"mean":float(sum)/x.size(),"max":max_value,"over10_pct":100.0*changed/x.size()}