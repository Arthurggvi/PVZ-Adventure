## 串台事件的唯一画布；不创建离屏视口。
extends CanvasLayer
const Surface = preload("res://scripts/adventure/skills/lilizi_crossover_draw.gd")
var _event: Node
var _surface: Control
func _init(event: Node) -> void:
	_event=event
func _ready() -> void:
	layer=65
	_surface=Surface.new()
	_surface.event=_event
	add_child(_surface)
func complete() -> bool:
	return is_instance_valid(_surface) and _surface.complete()
func refresh() -> void:
	if is_instance_valid(_surface): _surface.queue_redraw()
