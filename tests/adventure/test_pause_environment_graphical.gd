## 环境介质冻结合同：真实渲染完成后关闭视口，合法输入变化重新补绘。
extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _settle() -> void:
	for index: int in 4:
		await process_frame
	await RenderingServer.frame_post_draw

func _run() -> void:
	assert("performance" in OS.get_user_data_dir())
	assert(DisplayServer.get_name() != "headless")
	var profile = BattleEnvironmentProfile.new() # 独立真实环境资源。
	profile.screen_refraction_pixels = 2.0
	var renderer = BattleEnvironmentRenderer.new()
	root.add_child(renderer)
	renderer.configure(profile,null,null)
	await _settle()
	var event := Vector4(1,0,0.2,0.3) # 固定共享环境状态。
	var shape := Vector2(0.42,0.0)
	renderer.apply_state(1.0,1.0,event,shape,false)
	await _settle()
	assert(renderer._field.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	renderer.apply_state(1.0,1.0,event,shape,true)
	assert(renderer._field.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	var previous: PackedByteArray = renderer._field.get_texture().get_image().get_data()
	for index: int in 6:
		renderer.apply_state(1.0,1.0,event,shape,true)
		await process_frame
	assert(renderer._field.get_texture().get_image().get_data()==previous)
	# 真正的冻结参数变化必须使缓存失效，重复提交不能撤销待绘制请求。
	event.w=0.7
	renderer.apply_state(1.0,1.0,event,shape,true)
	assert(renderer._field.render_target_update_mode==SubViewport.UPDATE_ONCE)
	renderer.apply_state(1.0,1.0,event,shape,true)
	assert(renderer._field.render_target_update_mode==SubViewport.UPDATE_ONCE)
	await _settle()
	assert(renderer._field.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	assert(renderer._field.get_texture().get_image().get_data()!=previous,"updated field pixels")
	renderer._resize_field()
	renderer.apply_state(1.0,1.0,event,shape,true)
	assert(renderer._field.render_target_update_mode==SubViewport.UPDATE_ONCE)
	# 同帧恢复必须撤销旧回调，不让它关闭新的连续渲染。
	renderer.apply_state(1.0,1.0,event,shape,false)
	await _settle()
	assert(renderer._field.render_target_update_mode==SubViewport.UPDATE_ALWAYS)
	renderer.apply_state(1.0,0.0,event,shape,true)
	assert(renderer._field.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	for copy: BackBufferCopy in renderer._copies:
		assert(copy.copy_mode==BackBufferCopy.COPY_MODE_DISABLED)
	renderer.queue_free()
	await _settle()
	print("PASS PAUSE ENVIRONMENT INVALIDATION")
	quit()
