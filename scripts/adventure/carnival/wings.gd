## 上层穿场道具。行驶、碎冰、阵风都从演出播放头取进度，不能给棋盘对象施力。
extends Node2D

## 台车轮下与舞台木板一致的暗影和反光。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 两次接杯动作手心的实际位置。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 一辆车办三件事，车窗必须跟婚车同时驶入。
var _car_sheet := load("res://assets/adventure/carnival/rush/honeymoon.webp") as Texture2D
## 端盘、遮脸、拉索、仰倒。按赤金吊环对准舞台上的牵绳。
var _valet := load("res://assets/adventure/carnival/rush/jethro.webp") as Texture2D
## 服装的细线和纽扣外侧留出透明安全区。
const PRANK := [Rect2(16,64,510,596),Rect2(618,69,363,594),Rect2(997,99,541,567),Rect2(1575,128,594,544)]
## 合同起草人，四格分别是递卷宗、骇然、滚下、举起拇指报平安。
var _clerk_sheet := load("res://assets/adventure/carnival/rush/paperboy.webp") as Texture2D
## 同一个发条木偶，按帽子上的月亮和脚底板对齐。
const ORBIT := [Rect2(26,62,297,366),Rect2(413,65,245,365),Rect2(730,51,344,355),Rect2(1113,110,297,329)]
## 当前舞台上只出一套机关。
var job: StringName
## 由调度交给台车的局部时间或路线进度。
var position_in_act := 0.0
## 用于环境风的马力，碎片的散开幅度。
var force := 0.0
## 使用本场道具，绘制时不再查找纹理或向脚本常量挂图。
var _scenery := Art.new()

## 收道具。不积攒粒子和定时器。
func clear() -> void:
	if not job.is_empty():
		job = &""
		hide()

## 按 [param key] 上道具。[param t] 在暂停时不变，[param pressure] 由本拍的物理动作决定。
func drive(key: StringName, t: float, pressure := 1.0) -> void:
	job = key
	position_in_act = t
	force = pressure
	show()
	queue_redraw()

## 只在有实物的台口前绘制。向两侧离场的部分会被侧幕遮挡。
func _draw() -> void:
	match job:
		&"gust": _gust()
		&"crack": _ice()
		&"car": _car()
		&"clerk": _clerk()
		&"coin": _penny()
		&"trophy": _hoist()
		&"cardboard": _stand_in()
		&"beam": _reverse()
		&"bench": _bench()
		&"bath": _bath()

## 吹飞整叠播音稿。按纸张正反面和朝向改变明暗与透视，近处边长较大。
func _gust() -> void:
	for i: int in 29: # 对角飞出的十张纸与十九条力线。
		var distance := float((i*19)%31)/31.0 # 不同景深。
		var p := fposmod(position_in_act*(1.25-distance*0.96)+0.7531*i,1.0) # 从上风口到另一侧幕。
		var at := Vector2(1575.0-p*1550.0,111.0+float(i*73%190)+24.0*sin(i*2.0+p*11)) # 最低处仍在上舞台。
		var opacity := sin(PI*p)*force # 出生和离场都在暗处。
		if i>9:
			draw_line(at,at+Vector2(43+108*(1.0-distance),-6.0),Color(0.77,0.945,1.0,opacity*0.63),1.0+2.0*distance,true)
			continue
		var turn := cos(position_in_act*16+i) # 每次翻面从一张纸收到一根线。
		var size := (1.33-distance*0.81)*Vector2(1.0,maxf(0.045,absf(turn))) # 在原稿像素坐标绘制。
		draw_set_transform(at,sin(1.4*i+12*p)*0.74,size)
		draw_rect(Rect2(-17,-21,34,42),Color(0.914,0.865,0.925,opacity))
		if turn>0.13:
			for row: int in 4: # 划掉的几句稿子。
				draw_rect(Rect2(-12,-13+row*5,16+5*(row%2),2),Color(0.12,0.053,0.109,opacity))
			draw_line(Vector2(-12,12),Vector2(11,3),Color(0.93,0.0,0.23,opacity),1.8)
	draw_set_transform(Vector2.ZERO)

## 跟着冻住的外壳一起炸开，碎片弹回台面，单独的颗粒不进入战斗区域。
func _ice() -> void:
	for i: int in 39: # 各出发点在方形冰壳的四边里。
		var t := maxf(0.0,position_in_act-0.019*(i%6)) # 首破与慢落。
		var side := 1.0 if i%2 else -1.0 # 冰片的横向方向。
		var x := 800+side*(25.0+i*43%57+force*t*(105.0+i*79%389)) # 向两侧掀开。
		var y := 154+i*47%141+t*t*717.0-t*(179.0+i*61%247) # 自由落体。
		if y>=323.0:
			y = 323.0-(y-323.0)*0.17
		var fade := 1.0-smoothstep(0.42,0.88,t) # 落地后迅速化开。
		draw_set_transform(Vector2(x,y),i*0.75+t*12,Vector2.ONE*(0.69+i*23%19*0.045))
		var shard := PackedVector2Array([Vector2(0,-14),Vector2(7,2),Vector2(-6,9),Vector2(-5,0)]) # 淡蓝的薄冰。
		draw_colored_polygon(shard,Color(0.56,0.89,1.0,fade*0.83))
		draw_polyline(shard,Color(0.95,1.0,1.0,fade),1.57,true)
	draw_set_transform(Vector2.ZERO)

## 结婚、搬家、出殡共用一辆。后轴跨过中央轨道时，车厢带着后面的罐头颠一下。
func _car() -> void:
	var p := position_in_act # 连续经过三句对白。
	var x := 1850.0-p*2090.0 # 从右幕驶入。
	var bump := 17.0*sin(PI*clampf((p-0.496)*15.0,0,1)) # 抬轮到重新着地。
	var at := Vector2(x,320.0+2.83*sin(102.0*p)-bump) # 从钢轨表面确定后轴位置。
	Art.oval(self,Vector2(x-32.0,321.0),Vector2(177,11),Color("120814ce"))
	draw_set_transform(at,0.011*cos(p*93.0)+bump*0.004)
	draw_texture_rect(_car_sheet,Rect2(-208,-164,416,166),false)
	draw_set_transform(Vector2.ZERO)
	for i: int in 9: # 一路拖着的铁皮罐子擦出金色星点。
		var k := fposmod(31.0*p+i*0.839,1.0) # 只画贴地一段。
		var tail := at+Vector2(155+(i*7)%37+61.0*k,-4-sin(k*PI)*(11+i*4%19)) # 运动反向抛出。
		Art.gleam(self,tail,5.4*(1.0-k),Art.GOLD)
	Art.halo(self,at+Vector2(-187,-62),38.0,Color("ffe783e5"))

## 从右侧提词口调到台前的发条场务，落地后沿原来的两层舞台横穿，不进棋盘。
func _clerk() -> void:
	var t := position_in_act # 负值是听候发落的等待时间，此后 0.674 秒正好滚到台左。
	var cel := 0 # 地上的公文员。
	var point := Vector2(1367,286) # 提词口就在这个位置。
	var angle := 0.0 # 着地前转完一个跟头。
	var height := 142.0 # 发条到帽尖同一尺度。
	if t<0:
		var step := smoothstep(-1.0,-0.41,t) # 一开始从原来提词位置跳到最近的踏板。
		point += Vector2(-251.0*step,-42*absf(sin(PI*step))-20.0*step)
		angle = -0.11*sin(PI*step)+(-0.022 if int(t*24.0)%4<2 else 0.022)
		if t> -0.33:
			cel = 1
		height *= 1.0+step*0.16
	elif t<0.674:
		var u := t/0.674 # 从右侧弹射的抛物线。
		point = Vector2(1116.0-696.0*u,266.0-132*4.0*u*(1.0-u)+6.0*u)
		cel = 2 if u>0.19 and u<0.785 else 1
		angle = -u*TAU+(PI if cel==2 else 0.0)
		height = 165.0+18.0*sin(PI*u)
	else:
		var bounce := clampf((t-0.674)/0.256,0,1) # 铜扣碰一下地板，二次弹跳到坐姿。
		point = Vector2(420.0-14.0*bounce,274.0-24.0*sin(PI*bounce))
		cel = 3
		height = 141.0
		angle = -0.153*sin(PI*bounce)
	var source: Rect2 = ORBIT[cel] # 只取当前动作原画。
	var extent := source.size*(height/source.size.y) # 不在连续画之间扭曲关节。
	var opacity := 1.0-smoothstep(1.59,1.97,t) # 给谢场留空，不在中间扔回游戏下层。
	Art.oval(self,Vector2(point.x,337),Vector2(65,7),Color(0.11,0.063,0.095,0.66*opacity*smoothstep(103,270,point.y)))
	draw_set_transform(point,angle)
	draw_texture_rect_region(_clerk_sheet,Rect2(-extent*0.5,extent),source,Color(1.0,1.0,1.0,opacity))
	draw_set_transform(Vector2.ZERO)

## 零花钱从手掌抛向左屏的投币口。币沿不翻面，压片用深红和金两层做出厚度。
func _penny() -> void:
	var k := clampf(position_in_act,0.0,1.0) # 在投币口关闭前进入橱窗。
	var left := Vector2(428,202) # 投币口在左屏画心。
	var at := Vector2(738,127).lerp(left,k)+Vector2(-12*sin(k*PI),-61.0*sin(k*PI)) # 一次短抛，不盖住卡片。
	var slot := smoothstep(0.091,0.34,k)*(1.0-smoothstep(0.919,1.0,k)) # 开盖再闭合。
	if slot>0.01:
		Art.oval(self,left,Vector2(61*slot,52*slot),Art.INK)
		Art.oval(self,left,Vector2(57*slot,48*slot),Art.GOLD)
		Art.oval(self,left,Vector2(52*slot,43*slot),Color("950827"))
		draw_rect(Rect2(left-Vector2(7,34)*slot,Vector2(14,68)*slot),Art.INK)
	var scale_on_lens := (0.451+1.35*sin(k*PI))*(1.0-smoothstep(0.836,1.0,k)) # 飞近后迅速缩小。
	if scale_on_lens<0.018:
		return
	var phase := cos(k*PI*3.5) # 投币时与槽同向。
	Art.halo(self,at,78.0*scale_on_lens,Color("ff912287"))
	draw_set_transform(at,-0.31*sin(2*k*PI),Vector2(maxf(0.109,absf(phase)),1.0)*scale_on_lens)
	draw_circle(Vector2.ZERO,28.0,Art.INK,true,-1,true)
	draw_circle(Vector2.ZERO,26.0,Color("b54a08"),true,-1,true)
	draw_circle(Vector2.ZERO,24.0,Color("ffdb59"),true,-1,true)
	draw_circle(Vector2.ZERO,20.0,Color("ce7105"),true,-1,true)
	var star := PackedVector2Array() # 五角币上的冲压机关。
	for i: int in 10: # 保持外沿是五角星。
		star.append(Vector2.UP.rotated(i*PI*0.2)*(7.5 if i%2 else 18.5))
	draw_colored_polygon(star,Color("fff384"))
	draw_set_transform(Vector2.ZERO)
	Art.gleam(self,at+Vector2(22*phase,-21)*scale_on_lens,17.0*scale_on_lens,Art.IVORY)

## 两索把金杯垂直放到掌心。吊车失灵时，绳卡弹开，重量全压到她身上。
func _hoist() -> void:
	var foot := Vector2(Plan.HANDS.x,position_in_act) # 接杯帧用掌心高度。
	var tilt := 0.026*sin(force*23.1) # 另一手接住时有轻微反向力矩。
	for side: int in [-1,1]: # 杯耳两侧各挂一条绳。
		var pin := foot+Vector2(side*0.286,-0.617).rotated(tilt)*Plan.PRIZE # 桂枝底部的吊钩。
		var start := Vector2(foot.x+side*64,-18) # 吊索自台顶来。
		pin.y -= 116*smoothstep(0.0,0.23,force)
		if pin.y<start.y:
			continue
		draw_line(start,pin,Art.INK,5,true)
		draw_line(start,pin,Art.GOLD,1.7,true)
		draw_arc(pin,6.0,-0.83,PI+1.36,10,Art.GOLD,2.4,true)
	_scenery.trophy(self,foot,Plan.PRIZE,tilt,sin(force*9.5+0.66))

## 道具师一把举起纸板，连迎宾动作也是用手摇的。木棒末端不穿过台唇。
func _stand_in() -> void:
	var t := position_in_act # 向上弹出的时间取实际秒。
	var lever := Vector2(724,326) # 在本人左边半个身位。
	var beat := floorf(t*12) # 有意比真人再少一半中间格。
	var height := 179.0*smoothstep(0.005,0.157,t)+sin(32.0*t)*23.0*exp(-4.0*t) # 传动杆止动后的反冲。
	Art.oval(self,lever,Vector2(33,5),Color("1d071ed3"))
	if height>2:
		_scenery.paper(self,lever,height,0.12*sin(beat*0.57)-0.045,roundi(force))

## 追光员误将看台上的灯朝观众席转来，灯心从两侧推进到贴近镜片。
func _reverse() -> void:
	var k := smoothstep(0.42,1.23,position_in_act) # 从横扫到逆光。
	var reach := lerpf(604.0,192.0,k) # 给真人所在的正中留一条细缝。
	for signum: int in [-1,1]: # 避开卡槽上的真实阳光值。
		var p := Vector2(800+signum*reach,90+86*k) # 灯头由边厢摆进。
		Art.halo(self,p,128+212*k,Color("ffaf55c1"))
		Art.halo(self,p,55+122*k,Color("fff6ccfb"))
		Art.oval(self,p,Vector2(247,6.5)*k,Color("fff7d2b2"))
		draw_circle(p,15+16*k,Color("fffff5"),true,-1,true)
		for i: int in 3: # 沿相机轴的三次镜内反射。
			var ghost := p.lerp(Vector2(800,214),0.36+i*0.26) # 反光压低半档。
			draw_arc(ghost,(31-5*i)*k,0,TAU,28,Color("ffe98778"),1.9,true)

## 只要过场还未揭晓，右屏就故意糊掉端来的东西。舞台上可以偷看托盘。
func _bath() -> void:
	var run := smoothstep(0.0,0.42,position_in_act) # 快步跑上台，揭晓后一溜烟跑回去。
	var exit := smoothstep(0.75,1.0,position_in_act) # 放完挤压声才收盘。
	var heel := minf(run,1.0-exit) # 迈步时抬脚，在主持人右边停稳。
	var point := Vector2(1512-540.0*heel,336-6*heel) # 托盘靠近台口。
	var kick := absf(sin(PI*heel*5.0)) # 五个半步。
	var reach := Vector2(115.0,130.0) # 头顶约到丑小狸的肘部。
	Art.oval(self,point,Vector2(38,4.1),Color("160822ad"))
	draw_set_transform(point-Vector2(0,18*kick+force*8),0.041*sin(heel*10*PI))
	draw_texture_rect_region(_valet,Rect2(-reach*Vector2(0.55,0.97),reach),PRANK[0])
	draw_set_transform(Vector2.ZERO)

## 凳子有自己的行程。场务绷直绳子，椅脚离地，最后两件实物一同滑进侧幕。
func _bench() -> void:
	var t := position_in_act # 0 为入场，1 为环扣绷紧，2 为撤出。
	var lift := smoothstep(0.0,0.57,t) # 把脚凳先放在主持人身后。
	var yank := smoothstep(0.882,1.094,t) # 绳紧后再加速。
	var sweep := smoothstep(1.037,1.67,t) # 铜凳在台板上横滑。
	var stool := Vector2(453+314*lift-189*yank-637*sweep,323.5-23.0*sin(yank*PI)) # 凳脚横移时抬起。
	var man := Vector2(234+311*lift-146*yank-702*sweep,326) # 场务使劲后被反拖走。
	var tight := t>0.793 # 先憋足力。
	var drawing: Rect2 = PRANK[3 if tight else 2] # 从半蹲急切向后仰。
	var ring := man+(Vector2(55,-48) if tight else Vector2(39,-48)) # 铜环靠近绳索那端。
	var cord := PackedVector2Array() # 悬链只在未绷紧时有下垂。
	for i: int in 13: # 两端钩分开，细铜丝保留小弧度。
		var k := i/12.0 # 到凳面边缘的插值。
		cord.append(ring.lerp(stool-Vector2(29,37),k)+Vector2(0,4*k*(1-k)*23*(1.0-smoothstep(0.55,0.9,t))))
	draw_polyline(cord,Color("220818"),4.0,true)
	draw_polyline(cord,Color("ffce74"),1.8,true)
	Art.oval(self,man,Vector2(41,4),Color("120a21c5"))
	draw_set_transform(man,0,Vector2(-0.217,0.217))
	draw_texture_rect_region(_valet,Rect2(-drawing.size*Vector2(0.50,0.97),drawing.size),drawing)
	draw_set_transform(Vector2.ZERO)
	Art.oval(self,Vector2(stool.x,324),Vector2(42,4.1),Color("180922b2"))
	draw_set_transform(stool,0.21*sin(yank*PI)-0.37*sweep)
	for i: int in [-1,0,1]: # 镀铜凳脚，中央一根在后排。
		var boot := Vector2(i*27,-4 if i==0 else 0) # 落地的滚轮。
		var hinge := Vector2(i*19,-39) # 坐垫下的铰链。
		draw_line(boot,hinge,Art.INK,9,true)
		draw_line(boot,hinge,Color("bd5132"),6,true)
		draw_line(boot+Vector2(-1,0),hinge,Art.GOLD,3,true)
		draw_circle(boot,5.0,Art.INK)
		draw_circle(boot,3.6,Art.GOLD)
	draw_set_transform(Vector2.ZERO)
	var place := stool+Vector2(0,-39).rotated(0.21*sin(yank*PI)-0.37*sweep) # 坐垫保持在同一张台面上。
	Art.oval(self,place,Vector2(40,11),Art.INK)
	Art.oval(self,place,Vector2(38,9),Art.GOLD)
	Art.oval(self,place-Vector2(0,5),Vector2(39.1,9),Color("78112f"))
	Art.oval(self,place-Vector2(0,8),Vector2(37,7.5),Color("ee1d49"))
	Art.oval(self,place-Vector2(13,11),Vector2(18,2),Color("ff9675"))
