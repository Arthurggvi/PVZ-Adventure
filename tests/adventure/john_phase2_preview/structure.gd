## 环境结构破坏与限制器实体；视觉原型，不改变棋盘碰撞。
extends Node2D
var clock: float=0.0
var failure: float=0.0
var crush: float=0.0
var core: Vector2
var foot: Vector2
var impact_time: float=-10.0
var breaker_time: float=3.0
var is_limiter: bool=false
var collapse_origin: Vector2=Vector2(670,322.5)
func rand(s:float)->float:return fposmod(sin(s*97.133+13.91)*43758.5453,1.0)
func update(t:float,f:float)->void:
	clock=t;failure=f;queue_redraw()
func steel(p:Vector2,ang:float,size:Vector2,alpha:float,kind:int)->void:
	draw_set_transform(p,ang)
	var dark:=Color(.17,.115,.14,alpha)
	var mid:=Color(.44,.32,.31,alpha)
	var rim:=Color(.94,.48,.31,alpha)
	var x:float=size.x*.5;var y:float=size.y*.5
	if kind%3==0:
		draw_colored_polygon(PackedVector2Array([Vector2(-x,-y),Vector2(x,-y*.70),Vector2(x*.66,y),Vector2(-x*.85,y*.80)]),dark)
		draw_line(Vector2(-x,-y),Vector2(x,-y*.70),rim,maxf(.6,y*.12),true)
		draw_line(Vector2(-x*.8,y*.46),Vector2(x*.67,y*.52),mid,maxf(.5,y*.16),true)
	elif kind%3==1:
		draw_rect(Rect2(-x,-y,size.x,size.y*.34),mid)
		draw_rect(Rect2(-x,-y*.2,size.x*.8,size.y*.36),dark)
		draw_rect(Rect2(-x,y*.6,size.x,size.y*.4),mid)
		draw_line(Vector2(-x,-y),Vector2(x,-y),rim,1.,true)
	else:
		var p2:=PackedVector2Array([Vector2(-x,-y),Vector2(-x*.45,y),Vector2(x*.10,-y*.15),Vector2(x,y*.2)])
		draw_polyline(p2,dark,maxf(2.,y*.52),true)
		draw_polyline(p2,rim,maxf(.6,y*.12),true)
	draw_set_transform(Vector2.ZERO)
func _draw()->void:
	if is_limiter:
		var age:float=clock-breaker_time
		if age<0.:
			# 独立的八段金属锁环与锁扣，受握力时向内压缩。
			var r:float=20.-crush*6.
			for i in range(8):
				var a:float=float(i)*TAU/8.+.2
				var p:Vector2=core+Vector2.from_angle(a)*r
				steel(p,a+PI*.5,Vector2(13,9),1.,i%2)
				draw_circle(p,1.8,Color(.90,.74,.50),true,-1.,true)
			draw_arc(core,r-5.,0.,TAU,40,Color(.12,.07,.15),3.,true)
		elif age<1.75:
			for i in range(23):
				var s:float=float(i)*23.8
				var dir:=Vector2.from_angle(rand(s)*TAU)
				var speed:float=90.+rand(s+1.)*250.
				var p:Vector2=core+dir*speed*age+Vector2(0,70.*age*age)
				steel(p,rand(s+2.)*TAU+age*(rand(s+4.)-.5)*16.,Vector2(8.+rand(s+5.)*13.,5.+rand(s+6.)*9.),1.-smoothstep(.8,1.75,age),i)
		return
	if failure<.001:return
	# Preserve the original first impact chips; sustained collapse is owned by CollapseDirector.
	var shock:float=clock-impact_time
	if shock>=0. and shock<4.0:
		for i in range(24):
			var seed:float=float(i)*3.761
			var dir:Vector2=Vector2.from_angle(rand(seed)*TAU)
			var p:Vector2=foot+dir*(30.+rand(seed+1.)*160.)*shock+Vector2(0,shock*shock*35.)
			steel(p,shock*(rand(seed+2.)-.5)*9.,Vector2(12.+rand(seed+3.)*24.,6.+rand(seed+4.)*12.),1.-smoothstep(1.,4.,shock),i)

