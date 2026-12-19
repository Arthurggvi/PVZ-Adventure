## 三维建筑屏幕的延迟新闻信号。继续复用原生战斗画布，不再创建
## 覆盖建筑的二维电视面板；双面屏均直接读取同一条 GPU 信号。
extends Node

const FRAME_COUNT := 6
const FRAME_SIZE := Vector2i(320,180)
const FRAME_INTERVAL := 1.0/12.0
var _capture_rect := Rect2()
var _screens: Array[Rect2] = []
## 全城联播时，主屏转到镜头背面也必须继续摄录。
var citywide := false
var _live: bool = false
var _reduced: bool = false
var _film: Array[SubViewport] = []
var _source_canvases: Array[RID] = []
var _write_index: int = 0
var _available: int = 0
var _accumulator: float = FRAME_INTERVAL
var _on_air: Texture2D
var _previous_air: Texture2D

func set_capture_rect(bounds: Rect2) -> void:
	_capture_rect=bounds

func set_screen_rects(bounds: Array[Rect2]) -> void:
	_screens=bounds

func set_live(enabled: bool) -> void:
	if _live!=enabled:
		_live=enabled
		if not enabled:
			_clear_history()

func set_reduced(enabled: bool) -> void:
	_reduced=enabled
	if enabled:
		_release_film()

func get_frame_texture() -> Texture2D:
	return _on_air if _live and not _reduced else null

func get_previous_frame_texture() -> Texture2D:
	return _previous_air if _live and not _reduced else null

func get_frame_blend() -> float:
	return smoothstep(0.0,1.0,clampf(_accumulator/FRAME_INTERVAL,0.0,1.0))

func _process(delta: float) -> void:
	if not _live or _reduced or (not citywide and _screens.is_empty()) or not _capture_rect.has_area():
		if _available>0:
			_clear_history()
		return
	_accumulator+=minf(delta/maxf(Engine.time_scale,0.001),0.15)
	if _accumulator>=FRAME_INTERVAL:
		_accumulator=fposmod(_accumulator,FRAME_INTERVAL)
		_record_frame()

func _prepare_film() -> void:
	var host := get_parent() as Node2D
	var actor_canvas: RID=get_viewport().world_2d.canvas
	if host!=null and host.get_canvas()!=actor_canvas:
		_source_canvases.append(host.get_canvas())
	_source_canvases.append(actor_canvas)
	var light := host.get_node_or_null(^"MidnightLocalLight") as CanvasLayer
	if light!=null:
		_source_canvases.append(light.get_canvas())
	for slot: int in range(FRAME_COUNT):
		var camera := SubViewport.new()
		camera.name="PhysicalNewsFrame%d"%slot
		camera.size=FRAME_SIZE
		camera.disable_3d=true
		camera.gui_disable_input=true
		camera.render_target_update_mode=SubViewport.UPDATE_DISABLED
		add_child(camera)
		_film.append(camera)
		for index: int in range(_source_canvases.size()):
			var canvas: RID=_source_canvases[index]
			RenderingServer.viewport_attach_canvas(camera.get_viewport_rid(),canvas)
			RenderingServer.viewport_set_canvas_stacking(camera.get_viewport_rid(),canvas,index-_source_canvases.find(actor_canvas),0)

func _record_frame() -> void:
	if _film.is_empty():
		_prepare_film()
	var camera: SubViewport=_film[_write_index]
	var scale_factor := minf(FRAME_SIZE.x/_capture_rect.size.x,FRAME_SIZE.y/_capture_rect.size.y)
	var offset := Vector2(FRAME_SIZE)*0.5-_capture_rect.get_center()*scale_factor
	camera.global_canvas_transform=Transform2D(Vector2(scale_factor,0),Vector2(0,scale_factor),offset)
	camera.render_target_update_mode=SubViewport.UPDATE_ONCE
	_write_index=(_write_index+1)%FRAME_COUNT
	_available=mini(_available+1,FRAME_COUNT)
	# 正在写入的缓冲永远不是当前建筑读取的缓冲。
	if _available==FRAME_COUNT:
		_previous_air=_film[(_write_index+1)%FRAME_COUNT].get_texture()
		_on_air=_film[(_write_index+2)%FRAME_COUNT].get_texture()

func _clear_history() -> void:
	_available=0
	_write_index=0
	_accumulator=FRAME_INTERVAL
	_on_air=null
	_previous_air=null

func _release_film() -> void:
	_clear_history()
	for camera: SubViewport in _film:
		if not is_instance_valid(camera):
			continue
		for canvas: RID in _source_canvases:
			RenderingServer.viewport_remove_canvas(camera.get_viewport_rid(),canvas)
		camera.queue_free()
	_film.clear()
	_source_canvases.clear()

func _exit_tree() -> void:
	_release_film()
