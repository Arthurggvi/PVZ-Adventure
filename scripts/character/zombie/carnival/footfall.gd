## 大力士的落点和震波。预告只占地面四角，击中时短促地掀起星形碎屑。
extends Node2D

## 同一场的彩纸火花原画。
const Burst := preload("res://scripts/character/zombie/carnival/paper_burst.gd")
## 一次重击的地面冲击点。伤害先结算，绘制不能再调用攻击入口。
var _sites := PackedVector2Array()
## 已经过去的战斗秒。
var _time := 0.0
## 冲击爆点的半径。
var _size := 1.0
## 保留一份本场彩纸原画，供同次冲击的各个爆点共用。
var _burst := Burst.new()

## 把 [param points] 列出的世界脚点一次交给本场实体层。[param amount] 按像素定主星的半径。
static func land(points: PackedVector2Array, amount: float) -> void:
	if points.is_empty():
		return
	var puff := new() # 冲击可能与施放者死亡同帧，不能挂到其身体上。
	puff.z_as_relative = false
	puff.z_index = 272
	puff.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Global.main_game.zombie_manager.add_child(puff)
	puff.global_position = points[0]
	for p: Vector2 in points: # 先主冲击，后侧翼。
		puff._sites.append(puff.to_local(p))
	puff._size = amount

## [param canvas] 当前绘制层上用 [param point] 作为预警的中心。[param progress] 是从零到一的收紧比例，
## [param big] 为真时增加靶心和四枚灯泡，给炮车等远程演员的单格落点使用。
static func warn(canvas: Node2D, point: Vector2, progress: float, big := false) -> void:
	var u := clampf(progress,0,1) # 重击在最后一成才转成明黄。
	var width := 46.0-9.0*u # 每侧臂长。
	var tint := Color("ff374b") if u<.82 else Color("fff29a") # 亮色只落在边缘，留出格内角色。
	canvas.draw_set_transform(point,0,Vector2(1.0,.58))
	if big:
		canvas.draw_arc(Vector2.ZERO,width,0,TAU,48,Color("3e0c23"),9.0,true)
		canvas.draw_arc(Vector2.ZERO,width,0,TAU,48,tint,5.0,true)
		canvas.draw_arc(Vector2.ZERO,6.0+u*17,0,TAU,32,Color("ffb43f"),2.0,true)
	for sign_x: int in [-1,1]: # 两边开口，避免把四角连成挡住植物的整框。
		for sign_y: int in [-1,1]: # 同一角以暗底托亮边。
			var corner := Vector2(sign_x,sign_y)*width # 俯视投影由外层压缩。
			if big:
				var tip := corner.rotated(u*PI)*.66 # 四颗黄灯轮转。
				canvas.draw_circle(tip,6,Color("360929"))
				canvas.draw_circle(tip,3.8,Color("fff5ac"))
			else:
				var edge := PackedVector2Array([corner-Vector2(0,sign_y*19),corner,corner-Vector2(sign_x*17,0)]) # 角标。
				canvas.draw_polyline(edge,Color("2d051c"),9.0,true)
				canvas.draw_polyline(edge,tint,5.5,true)
	canvas.draw_set_transform(Vector2.ZERO)

## 用 [param delta] 游戏秒控制纸屑消散。
func _process(delta: float) -> void:
	_time += delta
	if _time>.53:
		queue_free()
		return
	queue_redraw()

## 从中心向两侧弹起，每一格只描一次冲击波。
func _draw() -> void:
	for i: int in _sites.size(): # 外圈比主点延后不足两帧。
		var t := _time if i==0 else _time-.047 # 时间差仅用于视觉。
		if t<0.0:
			continue
		var u := clampf(t/.436,0.0,1.0) # 接近尾端收窄。
		var c := _sites[i] # 目标格世界脚点已换算到绘图层。
		var r := _size if i==0 else _size*.67 # 仅主点全尺寸。
		draw_set_transform(c,0,Vector2(1,.47))
		draw_arc(Vector2.ZERO,r*(.41+1.13*sqrt(u)),0,TAU,36,Color(1.0,.76,.42,(1-u)*.85),maxf(.6,10-10*u),true)
		draw_set_transform(Vector2.ZERO)
		_burst.paint(self,c-Vector2(0,r*.44),t,r,i*1.24)
