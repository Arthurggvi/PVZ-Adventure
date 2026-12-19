## Lightweight procedural fungal mist for the universal conversion and missing-art development mode.
extends Node2D

var _elapsed: float = 0.0
var _duration: float = 1.1
var _radius: Vector2 = Vector2(75,45)
var _birth: bool = false

func start(pitch: Vector2, birth: bool) -> void:
	_birth = birth
	_duration = 0.65 if birth else 1.8
	_radius = Vector2(pitch.x*0.55,pitch.y*0.45) if birth else pitch*1.45
	z_index = maxi(z_index,2)
	queue_redraw()

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _duration:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var p: float = clampf(_elapsed/_duration,0.0,1.0)
	var alpha: float = sin(PI*p)*(1.0-p*0.5)
	for index: int in range(32):
		var a: float = TAU*float(index)/32.0
		var drift: float = 0.8+0.22*sin(float(index)*7.13)
		var q: Vector2 = Vector2(cos(a),sin(a))*_radius*pow(p,0.55)*drift
		q.y -= 38.0+18.0*p
		var size: float = 5.0+10.0*p+2.0*sin(float(index)*3.1)
		draw_circle(q,size,Color(0.42,0.61,0.23,alpha*0.12))
		draw_circle(q+Vector2(3.0*sin(a*2.0),-4.0),maxf(1.2,2.6-p),Color(0.73,0.91,0.37,alpha*0.72))
		if _birth:
			draw_circle(q*0.5+Vector2(0,-25),size*0.75,Color(0.56,0.83,0.29,alpha*0.14))
