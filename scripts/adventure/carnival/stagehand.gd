## 从右方提词口钻出来的哑剧场务。来电、举证、抢救话筒都由主持人的同一只表驱动。
## 他从不上下层战场，不占敌人名额，也没有自己的对白或倒计时节点。
extends Node2D

## 八张铜皮木偶，图集每格 304 像素。所有底边裁在同一道铜门之后。
var _sheet := load("res://assets/adventure/carnival/house/stagehand.webp") as Texture2D
## 与主持台共用嵌金、铜灯与实心阴影。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 依次为探头、噤声、红灯、吓呆、卷宗、条款、来电、报平安。
enum Cel { PEEK, QUIET, LIVE, HORROR, SCROLL, FINE_PRINT, PHONE, SOOT }
## 此处只存姿态。开门幅度由独立的棘轮决定。
var _cel := Cel.PEEK
## 等上句落完才开口，单位为演出秒。
var _wait := 0.0
## 倒计到零后立即收场。换镜、暂停与跳过均不使用场景外的定时器。
var _left := 0.0
## 铜台顶升的实际行程，零为收起，一为展示。
var _rise := 0.0
## 这张原画的曝光格数，微小惯性在亮相后四格结束。
var _age := 0.0
## 上一次实际曝光的台口格号，闭合时完全停止绘制。
var _last := -1

## 在吊牌右下角留提词口。帽檐不遮主持人，出口位于圆台右前方。
func _init() -> void:
	position = Vector2(1367,346)
	scale = Vector2.ONE*0.82
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visible = false

## 只接与后台真正有关的 [param code]、从零起的 [param part]。没有事的时候提词口就是一块地板。
func answer(code: StringName, part: int) -> void:
	match code:
		&"X01": show_cel(Cel.QUIET,3.2,0.21)
		&"X02":
			if part==0:
				show_cel(Cel.QUIET,15.0)
			else:
				show_cel(Cel.PEEK,15.0)
		&"X03": show_cel(Cel.LIVE,1.71)
		&"X04": show_cel(Cel.HORROR,0.57)
		&"X05": show_cel(Cel.SCROLL if part else Cel.PEEK,10.0,0.0 if part else 0.38)
		&"X06": show_cel(Cel.FINE_PRINT,6.0)
		&"X07": clear() # 发条木偶的上下半身由同一张图接上，接着从台前飞出去。
		&"X08": show_cel(Cel.PHONE,7.0)
		&"X09": show_cel(Cel.PHONE,2.05)
		&"P08": show_cel(Cel.PEEK,4.0)
		&"P09":
			if part==0:
				show_cel(Cel.HORROR,0.68)
		&"R03",&"R04": show_cel(Cel.SOOT,1.32,1.1)
		&"R24": show_cel(Cel.QUIET,1.76,0.64)
		&"I01": show_cel(Cel.SCROLL,1.48,0.86)

## 台本要 [param pose] 亮相 [param seconds] 秒。指定 [param delay] 秒时，先留出在后台翻找道具的时间。
func show_cel(pose: Cel, seconds: float, delay := 0.0) -> void:
	if _rise>0.0 and _cel==pose:
		_left = seconds
		return
	_age = 0.0
	_cel = pose
	_wait = delay if _rise<=0.0 else 0.0
	_left = seconds
	_last = -1

## 关停时撤掉还未展开的公文和所有迟到的反应。
func clear() -> void:
	_left = 0.0
	_rise = 0.0
	_wait = 0.0
	visible = false

## 使用 [param dt] 演出秒，木偶一拍二。先开门，随后帽子才从地板下露出来。
func advance(dt: float) -> void:
	if _left<=0 and _rise<=0:
		return
	_wait -= dt
	if _wait>0:
		return
	_age += dt
	_left = maxf(0.0,_left-dt)
	_rise = move_toward(_rise,1.0 if _left>0 else 0.0,dt*(3.8 if _left>0 else 5.6))
	visible = _rise>0.0
	var step := floori(_age*16.0) # 睁眼、递道具和关门共用的画格。
	if step!=_last or _rise<1.0:
		_last = step
		queue_redraw()

## 先画后沿，再用缩短的采样窗让身子从门下升上来；收回时不缩放木偶本身。
func _draw() -> void:
	if _rise<=0.0:
		return
	var door := smoothstep(0.0,0.37,_rise) # 上升最初两格打开暗门。
	var open := smoothstep(0.15,0.97,_rise) # 胸前衣扣最后入画。
	var lip := Vector2(78,11)*door # 黄铜门槛随暗门闭合。
	if lip.x<1.0:
		return
	Art.oval(self,Vector2(0,4),lip+Vector2(4,1),Color("1e0b1a"))
	Art.oval(self,Vector2.ZERO,lip,Art.GOLD)
	Art.oval(self,Vector2.ZERO,lip*Vector2(0.95,0.83),Color("260e21"))
	var kick: float = [0.0,5.0,-4.0,1.0,0.0][clampi(_last,0,4)] # 手套和帽子在换姿时滞后两格。
	var y := roundf(open*142.0+open*(kick+6.0*sin(PI*open))) # 从帽尖到腰线。
	var x := -76.0 # 每格原画放大或缩小一律保持同一比例。
	if _cel in [Cel.PHONE,Cel.LIVE,Cel.FINE_PRINT]:
		x -= 10.0 # 留出手端托盘，头还在提词口正中。
	if _cel==Cel.HORROR and _last in [1,2,4]:
		x += 4.0 if _last==2 else -3.0
	if y>1:
		var origin := Vector2(_cel%4,floori(_cel/4.0))*304 # 原图无相邻帧漏色。
		draw_texture_rect_region(_sheet,Rect2(x,-y,152,y),Rect2(origin,Vector2(304,2.0*y)))
		if _cel==Cel.LIVE and open>0.95:
			var bulb := Vector2(x+29,-y+31) # 指向仍然通电的话筒红灯。
			Art.gleam(self,bulb,10.0+sin(_age*10)*4.2,Color("ffecd9"))
			Art.halo(self,bulb,29,Color("ff123aa3"))
	# 亮边必须压在腰下，格子里的节目道具在其他层运行。
	for radius: float in [1.0,0.96]: # 双重铜线，避免描边吃掉暗门的深度。
		draw_set_transform(Vector2.ZERO,0,Vector2(1.0,0.14))
		draw_arc(Vector2.ZERO,maxf(1.0,lip.x*radius),0.0,PI,32,Art.GOLD if radius==1.0 else Art.INK,3.0,true)
		draw_set_transform(Vector2.ZERO)
