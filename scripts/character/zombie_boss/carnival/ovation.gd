## 压轴的最后一张透视片。人已经倒了，胸腔里那双小白手还在给自己鼓掌。
extends Node2D

## 从镜头前飞来的，正是失手的那一只。
const Balls := preload("res://scripts/character/zombie_boss/carnival/juggle.gd")
## 灯晕和四角星与剧院共用。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 透视片按二十四格拍摄，最后几格把声音单独留在暗处。
const LENGTH := 39.0/24.0
## 底片的暗部。
const INK := Color("0a0c25")
## 骨瓷亮部。
const BONE := Color("c9fffc")
## 透光边缘。
const EDGE := Color("4cbbdf")
## 小机关的内衬。
const WINE := Color("740938")
## 小机关发热时的红色。
const RED := Color("ff2360")
## 手套和击掌瞬间的亮光。
const MILK := Color("fff8d1")
## 金属转轴。
const GOLD := Color("ffbd46")
## 只有自己的球给出最后一击才有弹回镜头的特写。其他击败方式直接照见胸廓。
var ball := -1
## 胸针轴心是全片坐标原点，摄影机换成特写后，丝杠和扣子也不变形。
var _lens := Transform2D.IDENTITY
## 已经拍过的格子，只在换画时重绘。
var _cel := -1
## 前后两次开合共用一套姿势，单独规定每张画稿的持帧。
const PRESS := [0.75,0.72,0.52,0.3,0.12,0.0,0.0,0.0,0.25,0.84,1.0,1.0,1.0,0.85,0.59,
	0.37,0.27,0.27,0.19,0.11,0.05,0.0,0.0,0.0,0.0,0.21,0.81,1.0,1.0,1.0,1.0,0.86,
	0.8,0.76,0.72,0.72,0.72,0.72,0.72]
## 谢幕时飞出的那一颗与杂技共用图集。
var _sweets := load(Balls.SWEETS_PATH) as Texture2D

## [param seconds] 是相对最后一张底片的实秒。[param desk] 在掉帧时仍然补齐两次掌声。
func expose(seconds: float, desk: Node) -> void:
	var cel := clampi(floori(seconds*24.0),0,PRESS.size()-1) # 保留合掌前的一拍空响。
	if cel==_cel:
		return
	if _cel<0:
		desk.band.fx(&"tapglass",-10.0,0.58)
		desk.band.fx(&"snap_zoom",-10.0,0.76)
	if _cel<15 and cel>=15:
		desk.band.fx(&"clutch",-9.9,1.41)
	for at: int in [10,27]: # 末响略慢。台下的掌声交给真正的谢幕。
		if _cel<at and cel>=at:
			desk.band.fx(&"hand",-5.9,1.14 if at==10 else 0.91)
			desk.band.fx(&"clack",-11.7,1.52 if at==10 else 1.22)
	_cel = cel
	queue_redraw()

## [param at] 为局部原点。[param tilt] 是纸片转角。[param size] 允许手套沿中线反向放置。
func _place(at: Vector2, tilt := 0.0, size := Vector2.ONE) -> void:
	draw_set_transform_matrix(_lens*Transform2D(tilt,at).scaled_local(size))

## 用短骨节收拾手和摇杆。连接 [param a] 与 [param b]，以 [param width] 决定两端的关节半径。
func _bone(a: Vector2, b: Vector2, width: float) -> void:
	var across := (b-a).normalized().orthogonal()*width*0.45 # 关节两端特别膨大。
	draw_line(a,b,EDGE,width*1.18,true)
	draw_line(a,b,BONE,width*0.78,true)
	for p: Vector2 in [a,b]: # 双头骨，亮部往轮廓内藏。
		draw_circle(p+across,width*0.61,BONE,true,-1,true)
		draw_circle(p-across,width*0.61,BONE,true,-1,true)

## [param side] 是左右半架，肋骨各自由脊背绕到胸前，急停时肩胛往后抬。
func _bones(side: float) -> void:
	var kick := 13.0 if _cel<6 or _cel==11 else 0.0 # 两格反冲。
	_place(Vector2.ZERO,0.0,Vector2(side,1))
	var shoulder := Vector2(231,-99-kick) # 管弦木偶的肩轴。
	var elbow := Vector2(346,67-kick*2.4) # 画得略尖，让伸手的方向能读清。
	var wrist := Vector2(444,-62-kick*4) # 肘部冲力传到手背。
	_bone(Vector2(29,-69),shoulder,19.0)
	_bone(shoulder+Vector2(12,23),elbow,23.0)
	_bone(elbow+Vector2(21,-3),wrist,13.0)
	_bone(elbow+Vector2(5,-18),wrist-Vector2(20,12),10.0)
	draw_circle(shoulder,21,BONE,true,-1,true)
	draw_circle(shoulder,11,EDGE,true,-1,true)
	for digit: int in 5: # 五指被炸开，拇指向内收。
		var ray := Vector2.UP.rotated(-1.23+0.55*digit+kick*0.016) # 指根。
		var joint := wrist+ray*48 # 掌骨。
		var tip: Vector2 = joint+ray.rotated(0.2)*[29,48,61,50,38][digit] # 依次为拇指至小指。
		_bone(wrist+ray*19,joint,8)
		_bone(joint+ray*11,tip,6.7)
	for i: int in 5: # 肋弓像琴键一样从亮到暗。
		var rail := PackedVector2Array() # 外侧掠过，朝胸口收窄。
		var y := -88.0+45*i # 骨架的上限。
		var x := 166.0+17.0*sin(i*1.08) # 从上至下逐渐收拢。
		for j: int in 22: # 贝塞尔曲线允许肋端离开后背。
			rail.append(Vector2(4,y+21).bezier_interpolate(Vector2(x*1.33,y-55),Vector2(x*1.65,y+26),Vector2(x*0.43,y+74),j/21.0))
		draw_polyline(rail,INK,25,true)
		draw_polyline(rail,EDGE,19,true)
		draw_polyline(rail,BONE,11,true)

## 小丑帽、菱形吊坠、泪痣和发夹也会在底片上留下轮廓。
func _grin() -> void:
	_place(Vector2(2,-250),-0.095 if _cel<10 else 0.086)
	for side: int in [-1,1]: # 两边不同的垂度，左边保留棋格。
		var bell := Vector2(224*side,29 if side<0 else -29) # 帽尖的金属铃。
		var bend := Vector2(199*side,-193 if side<0 else -211) # 帽子往后扬。
		var last := Vector2.ZERO # 每个菱形由上一个折点与当前折点夹成。
		for i: int in 13: # 沿尖帽拱形依次排出菱格。
			var u := i/12.0 # 沿帽子的比例。
			var p := Vector2(0,-31).bezier_interpolate(Vector2(101*side,-140),bend,bell,u) # 中缝。
			if i>0:
				var center := p.lerp(last,0.5) # 两片之间的菱心。
				var arm := (p-last).normalized().orthogonal()*(48-36*u) # 越靠近铃铛越窄。
				draw_colored_polygon(PackedVector2Array([p,center+arm,last,center-arm]),BONE if side<0 and i%2==0 else EDGE)
			last = p
		draw_circle(bell,22,BONE,true,-1,true)
		draw_circle(bell,14,INK,true,-1,true)
		draw_circle(bell+Vector2(1,6),6,BONE,true,-1,true)
		draw_colored_polygon(PackedVector2Array([Vector2(128*side,25),Vector2(146*side,50),Vector2(127*side,80),Vector2(110*side,50)]),EDGE)
	draw_circle(Vector2(0,-29),103,BONE,true,-1,true)
	draw_circle(Vector2(-54,4),56,BONE,true,-1,true)
	draw_circle(Vector2(54,4),56,BONE,true,-1,true)
	draw_colored_polygon(PackedVector2Array([Vector2(-88,12),Vector2(91,11),Vector2(61,93),Vector2(14,109),Vector2(-26,109),Vector2(-67,86)]),BONE)
	draw_arc(Vector2.ZERO,121,-3.42,0.16,62,EDGE,5,true)
	for side: int in [-1,1]: # 左眼叉号，右眼眨一下，保留花押的表情。
		var center := Vector2(52*side,-18) # 眼窝。
		draw_circle(center,35,INK,true,-1,true)
		if side>0:
			draw_polyline(PackedVector2Array([center+Vector2(15,-15),center+Vector2(-15,side*5),center+Vector2(15,14)]),BONE,7,true)
		if side<0:
			draw_line(center+Vector2(-13,-16),center+Vector2(14,14),BONE,8,true)
			draw_line(center+Vector2(14,-16),center+Vector2(-13,14),BONE,8,true)
			draw_line(Vector2(-109,-65),Vector2(-76,-96),RED,12,true)
			draw_line(Vector2(-106,-100),Vector2(-72,-62),RED,12,true)
			draw_line(Vector2(-118,-50),Vector2(-77,-44),RED,9,true)
	draw_colored_polygon(PackedVector2Array([Vector2(-11,23),Vector2(0,6),Vector2(11,23)]),INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-92,15),Vector2(-64,22),Vector2(-81,45)]),INK)
	draw_arc(Vector2(0,6),57,0.48,2.65,33,INK,27,true)
	for tooth: int in 6: # 一格一格倒插的牙。
		var ray := Vector2.from_angle(0.66+tooth*0.358) # 用射线分牙。
		draw_line(Vector2(0,6)+ray*40,Vector2(0,6)+ray*73,BONE,5,true)
	for side: int in [-1,1]: # 撑到嘴角的虎牙。
		draw_colored_polygon(PackedVector2Array([Vector2(23*side,38),Vector2(36*side,27),Vector2(41*side,52)]),BONE)
		draw_arc(Vector2(135*side,-19),22,0.0,PI,18,BONE,3,true)
		draw_circle(Vector2(128*side,24),6,BONE,true,-1,true)

## [param size] 是包住手套的发条心匣大小。[param fill] 沿底片从外到内分三次上色。
func _heart(size: float, fill: Color) -> void:
	var shape := PackedVector2Array() # 两片圆弧都从缺口向外起。
	for side: int in [-1,1]: # 以下半尖为两半的共有边，避免反折处的重复顶点。
		var half := PackedVector2Array() # 大弧到心尖。
		var a := Vector2(0,-72) # 缺口。
		var b := Vector2(150*side,-27) # 外缘。
		for j: int in 23: # 半边上弧。
			half.append(a.bezier_interpolate(Vector2(31*side,-132),Vector2(148*side,-127),b,j/23.0)*size)
		for j: int in 16: # 半边下弧。
			half.append(b.bezier_interpolate(Vector2(150*side,35),Vector2(62*side,73),Vector2(0,138),j/16.0)*size)
		half.append(Vector2(0,138)*size)
		draw_colored_polygon(half,fill)
		if side<0:
			half.reverse()
		if side>0:
			half.remove_at(0)
		shape.append_array(half)
	draw_polyline(shape,fill,1.4,true)
	draw_line(Vector2(0,-71)*size,Vector2(0,137)*size,fill,1.8,true)

## [param side] 为拍手的左右摇臂。[param closed] 合掌量控制手腕和铰链共用的销钉，手套本身不缩放。
func _hand(side: float, closed: float) -> void:
	_place(Vector2.ZERO,0.0,Vector2(side,1))
	var shaft := Vector2(82,46) # 心形外壳上的固定轴。
	var hinge := Vector2(50-37*closed,52+8*sin(closed*PI)) # 袖口上可动的第二根轴。
	draw_line(shaft,hinge,WINE,18,true)
	draw_line(shaft,hinge,GOLD,10,true)
	draw_circle(shaft,15,INK,true,-1,true)
	draw_circle(shaft,11,GOLD,true,-1,true)
	draw_circle(shaft,6,WINE,true,-1,true)
	draw_arc(shaft,20,0.46+closed,3.15+closed,27,GOLD,3,true)
	_place(Vector2(hinge.x*side,hinge.y),side*(0.27-0.36*closed),Vector2(side*(1.0-0.22*closed),1))
	var finger := [Vector2(-14,-112),Vector2(-3,-120),Vector2(9,-115),Vector2(20,-101)] # 食指靠拢，小指收一节。
	for ink: int in 2: # 内外两套笔触让掌骨与手指连成一块轮廓。
		var radius := 4.8 if ink==0 else 0.0 # 整只手套的勾线。
		var paint := INK if ink==0 else MILK # 亮部。
		draw_circle(Vector2(0,-52),24+radius,paint,true,-1,true)
		draw_line(Vector2(0,-55),Vector2(1,-16),paint,39+radius*1.95,true)
		for f: int in 4: # 内翻的小指扣住掌心。
			var tip: Vector2 = finger[f] # 指尖。
			var base := Vector2(tip.x*0.91,-54) # 指根。
			draw_line(base,tip,paint,14+2*radius,true)
			draw_circle(tip,7+radius,paint,true,-1,true)
	for i: int in 3: # 三道缝，合掌后内缘收短。
		var edge: Vector2 = finger[i].lerp(finger[i+1],0.5) # 指缝。
		draw_line(edge+Vector2(0,3),edge+Vector2(-2,29-4*i),WINE,2.2,true)
	draw_arc(Vector2(-4,-46),18,-0.72,1.17,21,Color("c77f68"),2.4,true)
	draw_line(Vector2(-14,-38),Vector2(-24,-65),INK,20,true)
	draw_circle(Vector2(-24,-65),10,INK,true,-1,true)
	draw_line(Vector2(-10,-36),Vector2(-24,-65),MILK,14,true)
	draw_circle(Vector2(-24,-65),7,MILK,true,-1,true)
	var cuff := PackedVector2Array([Vector2(-27,-26),Vector2(29,-24),Vector2(16,10),Vector2(-18,10),Vector2(-27,-26)]) # 喇叭袖口。
	draw_colored_polygon(cuff.slice(0,4),GOLD)
	draw_polyline(cuff,INK,5,true)
	for i: int in 3: # 袖口金色棋格。
		var p := Vector2((i-1)*13,-10) # 每格菱形的中点。
		draw_colored_polygon(PackedVector2Array([p+Vector2(-6,0),p+Vector2(0,-10),p+Vector2(6,0),p+Vector2(0,11)]),WINE)
	draw_circle(Vector2(0,7),8,INK,true,-1,true)
	draw_circle(Vector2(0,7),4,MILK,true,-1,true)

## 手套的击掌点和心形匣子的弹性共用切点，不让描线快于声音。
func _motor() -> void:
	var contact := _cel-10 if _cel<20 else _cel-27 # 最近一次攻音。
	var ink := 1.12 if contact==0 else (1.067 if contact==1 else (0.94 if contact==3 else 1.0)) # 心匣跳两次。
	_place(Vector2.ZERO)
	Art.halo(self,Vector2.ZERO,363,Color("f900445c"))
	_heart(1.12*ink,INK)
	_heart(1.053*ink,MILK)
	_heart(ink,RED)
	_heart(ink*0.87,WINE)
	for side: int in [-1,1]: # 两列铆钉。
		for i: int in 3: # 心尖到摇杆的一侧。
			draw_circle(Vector2((13+i*13)*side,98-i*11)*ink,3,MILK,true,-1,true)
	_hand(-1,PRESS[_cel])
	_hand(1,PRESS[_cel])
	_place(Vector2.ZERO)
	if contact>=0 and contact<4:
		for j: int in 5: # 掌声像发条小鸟一样从两只手中间跳出来。
			var v := Vector2.UP.rotated((j-2)*0.412) # 落在上方的一束。
			var spring := Vector2(0,-66) # 起音点。
			draw_line(spring+v*(22+10.0*contact),spring+v*(61+16.0*contact+11*(j%2)),MILK,6.4-contact,true)
		Art.gleam(self,Vector2(0,-51),16.0-contact*3.2)
		for side: int in [-1,1]: # 谱面上的重音向机身两边炸开。
			for k: int in 3: # 横向宽，夹角小于袖口活动范围。
				var ray := Vector2(side,0.0).rotated(0.24*(k-1)) # 端点避开铰链。
				var tip := 91+12*contact+21*(k%2) # 第二条线冲向外圈。
				draw_line(Vector2(0,-6)+ray*(48+20*contact),Vector2(0,-6)+ray*tip,MILK,5.4-contact,true)

## 冲击负片、全身和胸口三次换景，每帧仍然只画一套机构。
func _draw() -> void:
	draw_rect(Rect2(-16,-16,1632,932),INK)
	if _cel<3 and ball>=0:
		var cel: Rect2 = Balls.CEL[ball] # 抓住使她退场的那一颗。
		var hub: Vector2 = Balls.HUB[ball] # 从球心冲进镜头。
		draw_set_transform(Vector2(800,462),-0.17+0.11*_cel,Vector2.ONE*(1.19+0.79*_cel))
		draw_texture_rect_region(_sweets,Rect2(cel.position-hub,cel.size),cel)
		return
	var close := _cel>=15 # 第二次才看清是两只手。
	var focus := Vector2(800,447) if close else Vector2(805,548) # 胸腔轴。
	var size := 2.41 if close else 0.908 # 跳切后肋骨越过构图左右。
	var tilt := 0.065 if close else -0.124 # 两个方向对切。
	if _cel==15 or _cel==16:
		size = 1.77 if _cel==15 else 2.17
	if _cel>=35:
		tilt += 0.37*(_cel-34)
		size += 1.81*(_cel-34)
		focus.y += 95*(_cel-34)
	_lens = Transform2D(tilt,focus).scaled_local(Vector2.ONE*size)
	Art.halo(self,Vector2(801,430),985,Color("0c8cbe77"))
	for i: int in 2: # 暗片定心环。
		draw_arc(focus,471+9*i,-PI,PI,132,Color("4fe9ff30"),3,true)
	_place(Vector2.ZERO)
	for i: int in 14: # 椎节在胶片上夸张成一串风琴键。
		var w := 23.0+5.0*cos(i*1.4) # 每一片起伏不同。
		draw_rect(Rect2(-w,-146+i*27,2*w,20),EDGE)
		draw_rect(Rect2(-w,-146+i*27,2*w,8),BONE)
	_bones(-1.0)
	_bones(1.0)
	if not close:
		_grin()
	_motor()
