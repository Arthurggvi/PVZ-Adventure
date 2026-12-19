## 真雨天组件的冻结缓存与恢复合同；只由隔离图形验收使用。
extends RefCounted

var _field: Node
var _views: Array[SubViewport] = []
var _clock_before: float
var _pixels: Array[PackedByteArray] = []

## [param battle] 为真实战场；捕获已冻结的光场及两级扩散纹理。
func capture(battle: Node) -> void:
	var lens: Node = battle.background_manager.weather._lens
	assert(is_instance_valid(lens) and lens._light_field != null,"rain lens field present")
	_field = lens._light_field
	_views.assign([_field._field_view,_field._tight_view,_field._wide_view])
	_clock_before = _field._clock
	await RenderingServer.frame_post_draw
	for view: SubViewport in _views:
		assert(view.render_target_update_mode == SubViewport.UPDATE_DISABLED,"frozen light viewport")
		var img: Image = view.get_texture().get_image()
		assert(not img.is_empty())
		_pixels.append(img.get_data())

## 冻结期间原纹理不变化，合法失效后单帧重绘，随后继续停止刷新。
func verify_frozen() -> void:
	assert(_field._clock == _clock_before,"frozen light clock")
	for index: int in _views.size():
		assert(_views[index].render_target_update_mode == SubViewport.UPDATE_DISABLED)
		assert(_views[index].get_texture().get_image().get_data() == _pixels[index],"cached pixels unchanged")
	_field.set_strength(0.75)
	for view: SubViewport in _views:
		assert(view.render_target_update_mode == SubViewport.UPDATE_ONCE)
	await _settle()
	for view: SubViewport in _views:
		assert(view.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	_field.set_strength(1.0)
	_field._resize_views()
	await _settle()
	for view: SubViewport in _views:
		assert(view.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	print("PASS WEATHER_FROZEN_CACHE")

## 恢复战斗时三个视口重新获得连续更新权。
func verify_resume() -> void:
	for view: SubViewport in _views:
		assert(view.render_target_update_mode == SubViewport.UPDATE_ALWAYS,"weather resumes")

## 等待真实渲染完成，而非假设一帧 CPU 更新等于 GPU 绘制。
func _settle() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for index: int in 4:
		await tree.process_frame
	await RenderingServer.frame_post_draw
