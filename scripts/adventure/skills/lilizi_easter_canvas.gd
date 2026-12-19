## 一个事件只拥有一层画布，独立演出共享低成本绘制接口。
extends CanvasLayer
const Base = preload("res://scripts/adventure/skills/lilizi_easter_draw_base.gd")
var _event: Node
var _surface: Control

class Surface extends "res://scripts/adventure/skills/lilizi_easter_draw_base.gd":
	const Motion = preload("res://scripts/adventure/skills/lilizi_easter_draw_motion.gd")
	const Terminal = preload("res://scripts/adventure/skills/lilizi_easter_draw_terminal.gd")
	const Inspector = preload("res://scripts/adventure/skills/lilizi_easter_draw_inspector.gd")
	var motion=Motion.new()
	var terminal=Terminal.new()
	var inspector=Inspector.new()
	func _draw() -> void:
		if not is_instance_valid(event) or not event.context.is_active(): return
		match event.kind:
			&"strike": motion.strike(self); motion.moves(self)
			&"tax": motion.tax(self)
			&"migration": motion.moves(self)
			&"console": terminal.console(self); motion.moves(self)
			&"debug": inspector.debug(self)
			&"delete": terminal.deletion(self)
			&"ascii": inspector.ascii(self)

func _init(event: Node) -> void:
	_event=event
func _ready() -> void:
	layer=65
	_surface=Surface.new()
	_surface.event=_event
	add_child(_surface)
func refresh() -> void:
	if is_instance_valid(_surface): _surface.refresh()
func frame() -> void:
	if is_instance_valid(_surface): _surface.queue_redraw()
