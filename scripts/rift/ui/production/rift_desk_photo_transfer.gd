## 正常切场中一直看到战果相纸。慢加载时短暂保留后还给原生进度提示。
extends CanvasLayer
## 尺寸与选关完全一致，支持在遮幕上调整窗口。
var _stage: Control

## [param source] 原生遮幕，[param visual] 源战果已落稳的姿态和印面。
func start(source: CanvasLayer,visual: Dictionary) -> void:
	name = &"DeskPhotoTransfer"
	layer = source.layer+1
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.size = RiftRouteConfig.DESIGN
	_stage.clip_contents = true
	add_child(_stage)
	var table := TextureRect.new() # 原战果已经显出的同一张木桌，GL 纹理直接复用。
	table.texture = RiftRouteConfig.texture("table")
	table.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	table.size = _stage.size
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(table)
	var photo := RiftRouteCard.new() # 原相片依旧使用透视纸边和接触影。
	photo.back_texture = RiftRouteConfig.texture(str(visual.face))
	photo.shadow_texture = RiftRouteConfig.texture("shadow")
	_stage.add_child(photo)
	photo.set_pose(visual.pose)
	get_viewport().size_changed.connect(_fit)
	_fit()
	source.connect(&"transition_failed",queue_free,CONNECT_ONE_SHOT)
	get_tree().scene_changed.connect(_receive,CONNECT_ONE_SHOT)
	# 在慢设备上，原切场器仍可按自己的条件给出加载提示。
	var fallback := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	fallback.tween_property(_stage,"modulate:a",0.0,.24).set_delay(.70)
	fallback.tween_callback(queue_free)

## 场景真正换过后，由目标可见首帧和揭幕信号决定释放。
func _receive() -> void:
	var target: Node = get_tree().current_scene.get_node_or_null("SceneTransition") # 目标可能由原生回城流程替换。
	if target==null or not bool(target.get("busy")):
		queue_free()
	else:
		target.connect(&"revealed",queue_free,CONNECT_ONE_SHOT)

## 同比调整整桌，窗口大小变化不会造成纸心跳位。
func _fit() -> void:
	var extent: Vector2 = get_viewport().get_visible_rect().size # 使用当前输出尺寸。
	var factor: float = minf(extent.x/_stage.size.x,extent.y/_stage.size.y) # 保持设计比例。
	_stage.scale = Vector2.ONE*factor
	_stage.position = (extent-_stage.size*factor)*.5
