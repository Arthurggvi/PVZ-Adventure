## 保留原松果本体，沿真实飞行轨迹渲染琥珀色黏液拖尾；不增加弹体或碰撞。
extends Node2D

const Art=preload("res://scripts/fx/sapfling_fx_art.gd")
const COUNT:int=9
var _samples:PackedVector2Array=PackedVector2Array()
var _elapsed:float=0.0
var _tick:float=0.0

func _ready()->void:
	z_index=-1
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR

func sync_flight(delta:float,point:Vector2)->void:
	_elapsed+=delta
	_tick+=delta
	if _samples.is_empty() or _tick>=1.0/30.0:
		_tick=fmod(_tick,1.0/30.0)
		_samples.append(point)
		if _samples.size()>COUNT:
			_samples.remove_at(0)
		queue_redraw()

func _draw()->void:
	var total:int=_samples.size()
	for index:int in range(total):
		var f:float=float(index+1)/maxf(1.0,total)
		var at:Vector2=to_local(_samples[index])
		var angle:float=0.0
		if index>0:
			angle=(_samples[index]-_samples[index-1]).angle()
		var size_:Vector2=Vector2(18,10)*f
		draw_set_transform(at,angle)
		draw_texture_rect(Art.tile(Art.Kind.DROP),Rect2(-size_*0.5,size_),false,Color(1.0,0.96,0.75,0.70*f*f))
	draw_set_transform(Vector2.ZERO)
