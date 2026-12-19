## 原生等离子球的外部电晕与拖尾；伤害容量比例只用于显示稳定电荷剩余能量。
extends Node2D

const Art = preload("res://scripts/fx/citron_fx_art.gd")
var _heading: float = 0.0
var _age: float = 0.0
var _energy: float = 1.0
var _size: float = 66.0

func _ready() -> void:
	z_index=-1
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR

func sync_flight(delta: float, direction: Vector2, energy: float) -> void:
	_age+=delta
	_heading=direction.angle()
	_energy=clampf(energy,0.0,1.0)
	queue_redraw()

func _sprite(kind: int, point: Vector2, size_: Vector2, angle: float, tint: Color, opacity: float) -> void:
	draw_set_transform(point,angle)
	draw_texture_rect(Art.tile(kind),Rect2(-size_*0.5,size_),false,Art.fade(tint,opacity))

func _draw() -> void:
	var power: float=lerpf(0.66,1.0,sqrt(_energy))
	var dir: Vector2=Vector2.from_angle(_heading)
	var flicker: float=0.88+0.12*sin(_age*44.0)
	_sprite(Art.Kind.TRAIL,-dir*_size*0.77,Vector2(155,58)*power,_heading,Color.WHITE,0.9*flicker)
	_sprite(Art.Kind.GLOW,Vector2.ZERO,Vector2.ONE*_size*2.25*power,0.0,Color.WHITE,0.80)
	_sprite(Art.Kind.AURA,Vector2.ZERO,Vector2.ONE*_size*1.42*power,_age*4.8,Color.WHITE,0.95)
	_sprite(Art.Kind.AURA,Vector2.ZERO,Vector2.ONE*_size*1.13*power,-_age*7.4,Color(0.84,0.96,1.0),0.58)
	_sprite(Art.Kind.STAR,dir*13.0,Vector2(52,27)*power,_heading,Color.WHITE,0.56*flicker)
	draw_set_transform(Vector2.ZERO)
