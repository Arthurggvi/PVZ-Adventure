## 每个真实黑洞仅持有一个局部着色四边形，动画由战斗年龄驱动。
extends Node2D

const VORTEX: Shader = preload("res://shaders/adventure/citron_vortex.gdshader")
var _material: ShaderMaterial
var _quad: ColorRect
var _size: Vector2 = Vector2.ZERO

func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = VORTEX
	_quad = ColorRect.new()
	_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quad.material = _material
	add_child(_quad)

func sync_field(point: Vector2, pitch: Vector2, age: float, duration: float) -> void:
	global_position = point
	var size_: Vector2 = pitch * Vector2(2.78, 2.45)
	if size_ != _size:
		_size = size_
		_quad.size = size_
		_quad.position = -size_ * 0.5
	_material.set_shader_parameter(&"age", age)
	_material.set_shader_parameter(&"lifetime", duration)
	_material.set_shader_parameter(&"seed_phase", fposmod(float(get_instance_id()) * 0.739, TAU))
