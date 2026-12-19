## 同一进程用原始五分件和网格分别渲染，对比实际像素、独立时钟以及单弹冻结。
extends Node

## 正式弹身和离屏夹具使用同一网格画布实现。
const NativePose = preload("res://scripts/fx/bullet_effect/fire_pea_flight_pose.gd")

## 正式火炬分件着色。
const PassVisual = preload("res://scripts/adventure/research/torchwood_pass_visual.gd")

## 等待根节点就绪后创建两个独立、透明的测试视口。
func _ready() -> void:
	_run.call_deferred()

## 返回160像素见方的离屏画布；显式打开更新以保证可读回每个测试帧。
func _view() -> SubViewport:
	var view := SubViewport.new()
	view.size=Vector2i(160,160)
	view.transparent_bg=true
	view.disable_3d=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(view)
	return view

## 在独立冷启动中登记所有火豆 GPU 输入；随后从正式弹种注册表获取场景并验证画布实际绑定。
func _check_resource_scope() -> bool:
	var paths: PackedStringArray = [
		"res://resources/fx/fire_pea_pose_mesh.res", "res://resources/fx/fire_pea_pose_atlas.res",
		"res://resources/fx/fire_pea_pose_keys.res", "res://resources/fx/fire_pea_pose_ink.tres",
		"res://shaders/adventure/fire_pea_native_pose.gdshader"] # 显式记录首次战斗不得提前常驻的五份资源。
	var early: PackedStringArray = [] # 不调用 load，避免检查本身引入资源。
	for path: String in paths:
		if ResourceLoader.has_cached(path):
			early.append(path)
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet006PeaFire) # 首次实际请求该弹种。
	var shot: Node = scene.instantiate()
	var body := shot.get_node(^"Body") as NativePose # 验证正式弹身绑定，包含材质的键纹理和着色器。
	var ink: ShaderMaterial = body.pose_ink # 缺失绑定也需要给出可定位的退出结果。
	var bindings: Array[Resource] = [body.pose_mesh, body.pose_atlas, ink.get_shader_parameter(&"pose_keys") if ink != null else null, ink, ink.shader if ink != null else null]
	var missing: PackedStringArray = []
	for index: int in paths.size():
		if bindings[index] == null or bindings[index].resource_path != paths[index] or not ResourceLoader.has_cached(paths[index]):
			missing.append(paths[index])
	shot.free()
	print("FIRE_PEA_POSE_RESOURCES ", JSON.stringify({"cold_loaded":early, "missing_after_request":missing, "checked":paths.size()}))
	return early.is_empty() and missing.is_empty()

## 用 221 对图像覆盖五种配色、两种朝向、四边裁切、纹理切换与连续插值。
func _run() -> void:
	var ready_assets: bool = _check_resource_scope()
	if not ready_assets or OS.get_cmdline_user_args().has("--resources-only"):
		get_tree().quit(0 if ready_assets else 1)
		return
	var a: SubViewport = _view()
	var b: SubViewport = _view()
	var source: Node2D = load("res://scenes/bullet/bullet_006_pea_fire.tscn").instantiate()
	var body: NativePose = source.get_node("Body")
	var parts: Node2D = source.native_flight_parts.instantiate()
	body.add_child(parts)
	source.remove_child(body)
	source.free()
	a.add_child(body)
	body.position=Vector2(80,80)
	var player: AnimationPlayer = body.get_node("BulletBodyCorrect/AnimLib")
	player.play(&"ALL_ANIMS")
	var proxy: NativePose = load("res://scenes/fx/fire_pea_flight_pose.tscn").instantiate()
	if body.pose_mesh == null or body.pose_mesh != proxy.pose_mesh or body.pose_atlas == null \
			or body.pose_atlas != proxy.pose_atlas or body.pose_ink == null or body.pose_ink != proxy.pose_ink:
		push_error("正式火豆与逐像素夹具的网格、图集或材质未对应")
		get_tree().quit(1)
		return
	b.add_child(proxy)
	proxy.position=body.position
	var twin: NativePose = load("res://scenes/fx/fire_pea_flight_pose.tscn").instantiate()
	b.add_child(twin)
	twin.hide()
	var split_errors: int = 0
	var frozen_phase: float = 0.0
	var clock_bad := 0
	var clock_samples: Array[Array] = []
	for frame: int in 125:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if frame == 12:
			if twin.material != proxy.material: split_errors += 1
			twin.process_mode = Node.PROCESS_MODE_DISABLED
			frozen_phase = twin.phase
			# 同帧授予相同火炬颜色仍不能让冻结的副本跟随原弹动画。
			proxy.set_flame_tint(Color("ffbd66"))
			twin.set_flame_tint(Color("ffbd66"))
		if frame == 22:
			if twin.material == proxy.material or twin.phase != frozen_phase: split_errors += 1
			if not is_equal_approx(twin.material.get_shader_parameter(&"shot_state").x,frozen_phase): split_errors += 1
			twin.process_mode = Node.PROCESS_MODE_INHERIT
		if frame == 30:
			if is_equal_approx(twin.phase,proxy.phase) or is_equal_approx(twin.phase,frozen_phase): split_errors += 1
		var delta: float = absf(player.current_animation_position-proxy.phase)
		delta=minf(delta,2.0-delta)
		if delta>0.00002: clock_bad+=1
		if frame<4: clock_samples.append([player.current_animation_position,proxy.phase])
	print("POSE_NATIVE_CLOCK ",JSON.stringify({"bad":clock_bad,"samples":125,"first":clock_samples}))
	print("POSE_SPLIT_ERRORS ",split_errors)
	twin.queue_free()
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	proxy.set_process(false)
	var phases: Array[float] = [0.0,0.025,0.125,0.166666,0.25,0.333332,0.5,0.625,0.75,0.9,1.125,1.25,1.33333,1.5,1.791665,1.91667,1.975]
	var index := 0 # 已比较的渲染对数。
	var saw_art: bool = false # 空白画布不能通过像素等价。
	var worst: int = 0 # 八位 RGBA 中任意通道的最大绝对误差。
	for mode: int in 13:
		var test_mode: int = mode if mode < 5 else (mode % 2)
		var anchors: Array[Vector2] = [Vector2(-10,80),Vector2(171,80),Vector2(80,-10),Vector2(80,170),Vector2(-20,78),Vector2(180,78),Vector2(78,-16),Vector2(78,177)]
		body.position = Vector2(80,80) if mode < 5 else anchors[mode-5]
		proxy.position = body.position
		var tint: Color = Color.WHITE if test_mode==0 else Color.WHITE.lerp([Color.TRANSPARENT,Color("ffbd66"),Color("73e4ff"),Color("d69aff"),Color("ff8252")][test_mode],0.35)*Color(1.12,1.12,1.12,1.0)
		var flame: Color = [Color.TRANSPARENT,Color("ffbd66"),Color("73e4ff"),Color("d69aff"),Color("ff8252")][test_mode]
		body.modulate=tint
		body.rotation=0.0 if test_mode==0 else PI
		proxy.modulate=tint
		proxy.rotation=body.rotation
		proxy.set_flame_tint(flame)
		var sprite: Sprite2D = body.get_node("BulletBodyCorrect/FirePea_flames")
		sprite.material=null if test_mode==0 else PassVisual.palette(flame)
		for t: float in phases:
			player.seek(t,true)
			proxy.set_phase(t)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var reference: PackedByteArray = a.get_texture().get_image().get_data() # 原始引擎动画的像素。
			var actual: PackedByteArray = b.get_texture().get_image().get_data() # 同相位同姿态的共享网格。
			if reference.size() != actual.size() or reference.is_empty():
				push_error("火豆姿态回读尺寸错误")
				get_tree().quit(1)
				return
			if not saw_art:
				for alpha: int in range(3, reference.size(), 4): # 原图必须实际进入画布。
					if reference[alpha] > 32:
						saw_art = true
						break
			for channel: int in reference.size(): # 包括透明边缘的 RGB 与 alpha。
				worst = maxi(worst, absi(int(reference[channel]) - int(actual[channel])))
			index+=1
	var passed: bool = saw_art and index == 221 and worst <= 2 and split_errors == 0 and clock_bad == 0 # 与原生的已验收八位采样误差。
	print("FIRE_PEA_POSE_PARITY ", "PASS" if passed else "FAIL", " pairs=", index, " max_channel=", worst, " clock_errors=", clock_bad, " freeze_errors=", split_errors)
	get_tree().quit(0 if passed else 1)
