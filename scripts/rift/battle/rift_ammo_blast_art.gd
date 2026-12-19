## 爆炸的火球、烟尘与弹片共享一套解析时间轨迹，无逐粒子节点。
extends RefCounted

static func draw(canvas: Node2D, center: Vector2, extent: Vector2, progress: float, heavy: bool) -> void:
	var t: float = clampf(progress,0.0,1.0)
	var power: float = 1.25 if heavy else 0.8
	var width: float = extent.x * 0.48
	var height: float = extent.y * 0.38
	var fade: float = 1.0-t
	# 不规则体积云团向上卷起；底部同时产生真实范围的横向喷焰。
	for index: int in (13 if heavy else 9):
		var angle: float = TAU*float(index)/float(13 if heavy else 9)
		var wobble: float = sin(index*19.7)*0.16+0.84
		var offset := Vector2(cos(angle)*width*wobble,sin(angle)*height*wobble)
		var travel: float = 1.0-pow(1.0-minf(t*2.8,1.0),3.0)
		var p: Vector2 = center+offset*travel+Vector2(0,-power*58.0*t*t)
		var radius: float = power*(12.0+26.0*sin(t*PI*0.85))*wobble
		var shade: Color = Color(0.23,0.19,0.16,fade*0.65)
		canvas.draw_circle(p+Vector2(2,4),radius*1.18,shade,true,-1,true)
		if t < 0.48:
			var fire: float = 1.0-t/0.48
			canvas.draw_circle(p,radius,Color(0.86,0.24,0.055,fire*0.85),true,-1,true)
			canvas.draw_circle(p+Vector2(-2,-4),radius*0.68,Color(1.0,0.68,0.15,fire),true,-1,true)
			canvas.draw_circle(p+Vector2(-4,-6),radius*0.32,Color(1.0,0.94,0.69,fire),true,-1,true)
	# 抛物线弹片：速度按真实覆盖范围分布；加农炮额外散落金色玉米粒。
	for index: int in (24 if heavy else 14):
		var direction: float = sin(index*83.21)
		var velocity := Vector2(direction*width*2.0,-(40.0+absf(cos(index*17.3))*140.0)*power)
		var p: Vector2 = center+velocity*t+Vector2(0,115.0*t*t)
		var trail: Vector2 = p-velocity.normalized()*minf(14.0,velocity.length()*0.09)*fade
		var color := Color(1.0,0.75,0.28,fade)
		canvas.draw_line(trail,p,Color(0.95,0.36,0.08,fade*0.8),3.0*power,true)
		canvas.draw_circle(p,(3.4 if heavy else 2.1)*fade,color,true,-1,true)
