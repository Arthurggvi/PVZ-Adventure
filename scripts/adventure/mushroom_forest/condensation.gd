## 稀疏凝露的单一事件绘制；不接管时间、不创建粒子节点。
extends Node2D

## 可选菌体根部坐标，单位为原图像素。
var _roots: Array
## 本场表现随机数生成器。
var _rng: RandomNumberGenerator
## 下一次滴落开始的环境秒数。
var _next_at := 6.0
## 本次滴落年龄（秒）。
var _age := 5.0
## 本次地面落点。
var _origin := Vector2.ZERO

## [param roots] 为四组菌体落点；[param rng] 为本场随机数。
func configure(roots: Array, rng: RandomNumberGenerator) -> void:
	_roots = roots
	_rng = rng
	set_process(false)

## 由共享时钟传入 [param elapsed] 累计秒数及 [param dt] 模拟步长。
func advance(elapsed: float, dt: float) -> void:
	_age += dt
	if elapsed >= _next_at:
		_next_at = elapsed + _rng.randf_range(7, 14)
		_age = 0.0
		var root: Vector2 = _roots[_rng.randi_range(0, _roots.size() - 1)] # 当前所属菌体。
		_origin = root + Vector2(_rng.randf_range(-58,58), _rng.randf_range(-20,25))
	if _age < 1.8 or _age - dt < 1.8:
		queue_redraw()

## 凝露落地后以同一时钟绘制五枚衰减的短小水滴。
func _draw() -> void:
	if _age < 1.1:
		var h := 165.0 * (1.0 - pow(_age / 1.1, 2.0)) # 当前离地像素高度。
		var point := _origin - Vector2(0,h) # 水滴在画面的投影。
		draw_line(point-Vector2(0,5), point, Color(0.74,0.85,0.89,0.38),1.1,true)
	elif _age < 1.8:
		var u := (_age - 1.1) / 0.7 # 溅射的归一化时间。
		for j in range(5): # 固定五个水滴方向。
			var a := TAU * j / 5.0 # 溅射方向角。
			var pos := _origin + Vector2(cos(a)*14.0,sin(a)*5.5)*u - Vector2(0,sin(PI*u)*6.0) # 水滴投影。
			draw_circle(pos,1.1,Color(0.76,0.86,0.90,0.30*(1.0-u)))
