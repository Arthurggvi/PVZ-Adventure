## 后排把头递到场内，签好后沿原来那条抛物线送去空台口。一笔一响都跟随开场唱针。
extends Node2D

## 同一枚可翻面的观众席标记。
const Seats := preload("res://scripts/character/zombie_boss/carnival/peanut_gallery.gd")
## 片门高光。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 签字时的近景右手。
var _pen := load("res://assets/adventure/carnival/rush/autograph.webp") as Texture2D
## 在手稿坐标中登记实际的毡头，运笔围绕接触点转动。
const TIP := Vector2(135,837)
## 耳朵、叉号眼、眨眼、虎牙和穿过自己下巴的花押。相邻两行之间为提笔。
const SEAL := [
	[Vector2(-134,35),Vector2(-146,-26),Vector2(-145,-125),Vector2(-61,-71),Vector2(-21,-81),Vector2(21,-79),Vector2(58,-68),Vector2(145,-142),Vector2(133,-38),Vector2(156,4),Vector2(152,42),Vector2(124,75),Vector2(58,99),Vector2(-8,105),Vector2(-77,94),Vector2(-125,72),Vector2(-153,34),Vector2(-144,3)],
	[Vector2(-93,-32),Vector2(-51,13)],
	[Vector2(-56,-34),Vector2(-97,11)],
	[Vector2(92,-37),Vector2(52,-11),Vector2(101,-3)],
	[Vector2(-22,14),Vector2(-12,55),Vector2(2,66),Vector2(18,55),Vector2(34,13),Vector2(8,21),Vector2(-22,14)],
	[Vector2(7,84),Vector2(-109,110),Vector2(-170,144),Vector2(-166,163),Vector2(-133,166),Vector2(-71,146),Vector2(-4,135),Vector2(149,115),Vector2(201,104)]
]
## 每一笔的下笔时刻与结束时刻。先绕耳尖，再一口气点出五官。
const INK := [Vector2(10.431,10.674),Vector2(10.706,10.742),Vector2(10.75,10.781),
	Vector2(10.822,10.872),Vector2(10.9,10.979),Vector2(11.003,11.11)]
## 翻过来的红牌是画布。
const PAGE := Vector2(619,449)
## 音乐时间，压轴戏跳过时直接拆掉整张前景。
var t := 0.0
## 签名板上的脸和观众席取自同张底片。
var _plates := load(Seats.PLATES_PATH) as Texture2D

## [param seconds] 来自控制镜头的同一条主时钟。
func expose(seconds: float) -> void:
	t = seconds
	queue_redraw()

## [param a] 和 [param b] 之间的线性进度。
func _u(a: float, b: float) -> float:
	return clampf((t-a)/(b-a),0.0,1.0)

## 转到背面那格直接切换布景，退场由中心向外收走一圈圆幕。圆心 [param center] 随脸走，不能落在棋盘上。
func _print_room(center: Vector2) -> void:
	var lift := 1.0-smoothstep(11.238,11.393,t) # 抛回去那格露出真正的剧院。
	if t<10.282 or lift<=0:
		return
	var radius := 1390.0*lift # 不透明布景，平滑出画的几帧只露红心。
	if radius<1.0:
		return # 合拢到不足一像素就让出画面，避免在远离原点的位置把扇片压成共线点。
	var wheel := minf(447.0,radius) # 象牙色的聚光盘。
	if radius>wheel: # 光盘已经铺满圆幕时，不在下方再画一整圈放射纹。
		draw_circle(center,radius*0.994,Color("300721"),true,-1,true)
		for i: int in 11: # 海报只保留深樱桃色的两档印刷色。
			var ray := (i+0.29)*TAU/11.0+(t-10.28)*0.31 # 一拍转过四分之一道光。
			var points := PackedVector2Array([center]) # 随圆幕同步收走。
			for j: int in 5: # 外缘圆弧。
				points.append(center+Vector2.from_angle(ray+j*0.071)*radius)
			draw_colored_polygon(points,Color("801138"))
	draw_circle(center,wheel,Color("ffb45d"),true,-1,true)
	draw_circle(center,wheel*0.958,Color("fff0bb"),true,-1,true)
	draw_circle(center,wheel*0.973,Color("530c28"),false,minf(4.7,wheel),true)

## [param sheet] 上的一段 [param path] 只露到 [param u]，返回最后一滴墨的位置。固定笔迹避免播放帧率改变字形。
static func _stroke(sheet: Node2D, path: Array, u: float) -> Vector2:
	var length := u*(path.size()-1) # 钢笔字在转弯处自然慢下来。
	var last := floori(length) # 已完成的折线数。
	var end: Vector2 = path[last] # 接触点。
	var ink := PackedVector2Array() # 先描一层洋红黑，接着是明金和留白。
	for j: int in last+1: # 包括下笔点。
		ink.append(path[j])
	if length>last and last+1<path.size():
		end = end.lerp(path[last+1],length-last)
		ink.append(end)
	if ink.size()>1:
		for i: int in 3: # 画面中央转折有亮漆包边。
			var line: Color = [Color("440e34"),Color("ffc52d"),Color("fffcdc")][i] # 三色套印。
			var width: float = [25.0,14.0,5.0][i] # 近景实际像素。
			for k: int in ink.size(): # 笔触经过的端点以同宽圆头收住。
				sheet.draw_circle(ink[k],width*0.5,line,true,-1,true)
				if k>0:
					sheet.draw_line(ink[k-1],ink[k],line,width,true)
	return end

## 她刚才签的就是今晚的节目单。翻到单据一面 [param sheet] 后能看见被她勾掉的花押。
static func crossed_off(sheet: Node2D) -> void:
	for stroke: Array in SEAL: # 观众看见同一个叉眼和勾。
		_stroke(sheet,stroke,1.0)
	var cancel := Color("bb0032") # 红墨水在纸面被急急拉过两回。
	sheet.draw_line(Vector2(-195,158),Vector2(162,-148),cancel,28,true)
	sheet.draw_line(Vector2(162,-148),Vector2(201,-165),cancel,9,true)
	sheet.draw_line(Vector2(-168,-159),Vector2(192,176),cancel,16,true)

## 笔在手前。花押依附于牌面，手腕独立飞出。
func _writing() -> Vector2:
	var nib: Vector2 = SEAL[0][0] # 背景跳切时的笔尖。
	for i: int in SEAL.size(): # 逐笔揭开，用真实最后一笔去牵手腕。
		var window: Vector2 = INK[i] # 这笔的始末。
		if t<window.x:
			if i>0:
				nib = nib.lerp(SEAL[i][0],_u(INK[i-1].y,window.x))
			break
		nib = _stroke(self,SEAL[i],_u(window.x,window.y))
	var flash := sin(_u(11.069,11.263)*PI) # 收笔的金星。
	if t>=11.069 and t<=11.263:
		Art.gleam(self,Vector2(207,102),96*flash,Color("ffaf22"))
		Art.gleam(self,Vector2(207,102),73*flash)
	return nib

## 以 [param nib] 为画布接点，手从镜框右上抢进，到金星时朝观众挥开。
func _write(nib: Vector2) -> void:
	if t<10.298 or t>11.284:
		return
	var snatch := pow(1.0-_u(10.298,10.431),2.0) # 入画抢提前半拍。
	var fling := pow(_u(11.11,11.284),1.54) # 收尾顿一下再挥出去。
	var arc := 0.32+0.00049*nib.y-0.00037*nib.x-0.56*fling # 让笔头贴住，手肘在画外。
	var place := PAGE+nib+Vector2(1218,-240)*snatch+Vector2(995,-483)*fling # 飞离台板。
	var ratio := 0.874+0.24*fling+0.14*snatch # 出画时再逼近眼睛。
	draw_set_transform(place,arc,Vector2.ONE*ratio)
	draw_texture_rect(_pen,Rect2(-TIP,_pen.get_size()),false)
	draw_set_transform(Vector2.ZERO)

## 从台下冲上来的半颗头。边缘转过视线后才允许露出背面的菱形。
func _draw() -> void:
	if t<9.718:
		return
	var arrive := 1.0-pow(1.0-_u(9.718,10.186),2.0) # 正脸冲起来后有短暂停顿。
	var spread := smoothstep(10.157,10.404,t) # 交给右手。
	var return_to_seat := _u(11.19,11.6096) # 舞台前沿留一席。
	var shrink := pow(1.0-return_to_seat,2.42) # 近大远小。
	var gaze := Vector2(106,1035).lerp(Vector2(411,457),arrive) # 画幅左边留给观众，右侧露出主持人。
	gaze = gaze.lerp(PAGE,spread).lerp(Vector2(800,301),1.0-shrink)
	gaze += Vector2(142,-196)*sin(return_to_seat*PI)
	var size := lerpf(164,578,arrive)+157*spread # 谢绝用半透明缩放过渡。
	size = lerpf(33.0,size,shrink)
	var facing := cos(PI*(spread+3.0*smoothstep(11.206,11.57,t))) # 旋回台上时翻三次。
	var flip := Vector2(maxf(absf(facing),0.039),1.0) # 亮侧边留厚度。
	var roll := lerpf(-0.91,-0.09,arrive)*(1.0-spread)+0.72*sin(TAU*return_to_seat) # 轴向摆动。
	_print_room(gaze)
	draw_set_transform(gaze,roll,flip)
	var cel := 3 if facing<0.0 else (2 if t<10.216 else 0) # 收去营业笑脸。
	var ink := Color.WHITE.lerp(Color("9c7585b5"),smoothstep(11.464,11.6096,t)) # 接回未亮灯的原色。
	Seats.face(_plates,self,Vector2.ZERO,cel,size,ink)
	var pen := Vector2.ZERO # 绘制花押时登记正在触纸的金色笔尖。
	if facing<0.0:
		draw_set_transform(gaze,roll,flip*size/735.0)
		pen = _writing()
	draw_set_transform(Vector2.ZERO)
	_write(pen)
