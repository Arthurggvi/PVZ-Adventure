## 杂技抛接。三颗脾气各异的球共用一条交叉抛物线，出手后才成为锁格的投射物。
extends "res://scripts/character/zombie_boss/carnival/turn.gd"

## 三张不同的笑脸和爆炸的第一张冲击画。
const SWEETS_PATH := "res://assets/adventure/carnival/rush/cherries.webp"
## 各原画紧框，刻意留出帽顶的火星。
const CEL := [Rect2(58,12,550,612),Rect2(650,12,560,612),Rect2(57,638,548,606),Rect2(608,633,640,615)]
## 每颗球在原图的圆心，体积参考直径 456 像素。
const HUB := [Vector2(317,384),Vector2(906,384),Vector2(312,1001),Vector2(933,942)]
## 三种引线，地上的标记使用同一种颜色。
const INKS := [Color("ff4166"),Color("e091ff"),Color("ffc635")]
## 不含后摇的三次落地时刻，每两拍一次。
const BANG := [12.0,14.0,16.0]
## 每个方框正好容纳九格。
const NINE := Vector2i(3,3)
## 第一拍到甩出首球前的打断线，单位为实损生命值。
var threshold := 6200
## 三处落点各自的左上角，允许交叠，但不能完全相同。
var sites: Array[Vector2i] = []
## 发射前和飞行中球的位置。一份最新的坐标同时给实景和追拍。
var balls := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
## 出手点或失误前最后一格的位置。
var starts := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
## 随远近变化的直径，零时从三路机位完全隐藏。
var sizes := PackedFloat32Array([0,0,0])
## 引线在弹起时朝后，靠近掌心时翻面。
var angles := PackedFloat32Array([0,0,0])
## 已甩出、因脱手丢失或随身爆炸的临界拍。
var miss := -1.0
## 自爆的第三响。脱手时跟唱针约好拍点，前两颗按三连音倒排。
var _crash := -1.0
## 本段有效实损。
var strain := 0
## 红场缩短抛接部分两拍，仍有三次分区预警。
var pickup := 0.0
## 候场时总是先从第一颗球开始。
var _start := false
## 最后一次接球的拍号，用于手套升调。
var _toss := -1
## 仅在演员和道具实例上保留本场贴图。
var _sweets := load(SWEETS_PATH) as Texture2D

## 引线可烧、镜头可以被打断的时间共用，期间给失手声留位置。
func interruptible() -> bool:
	return miss<0.0 and beat+pickup<10.95

## [param loss] 只计算抛接期间真正损失的生命值；重击不能跨动作累计。
func hurt(loss: int) -> void:
	if interruptible():
		strain += loss

## 一次抽好三处落点。只取完整的三乘三区域，绝不随机到半格。
func _open() -> void:
	_start = true
	pickup = 2.0 if red else 0.0
	threshold = 8900 if red else 6200
	length = 18.0-pickup
	handheld = true
	stage.feeds.wide = true
	stage.feeds.headroom = 66.0
	var options: Array[Vector2i] = [] # 关卡 5×9 的合法左上角都可入选。
	for corner: Vector2i in field.scatter(game.board.extent.x*game.board.extent.y): # 舞台随机洗牌。
		if tiles(corner,NINE).size()==9:
			options.append(corner)
	if options.size()<3:
		length = 0.0
		return
	for i: int in 3: # 从剩余的区域中优先挑出读得清边缘的组合。
		var chosen := 0 # 同一行相距两格以上的靶点仍可局部重叠。
		for j: int in options.size(): # 不依据当前的布阵作弊。
			var separated := true # 尽量让相邻靶心留够间距。
			for existing: Vector2i in sites: # 最多两次邻接判断。
				var gap := (existing-options[j]).abs() # 两个靶区的轴间距。
				if gap.x<2 and gap.y<2:
					separated = false
			if separated:
				chosen = j
				break
		sites.append(options.pop_at(chosen))
	stage.mic.say(&"B26" if red else &"B07",5,true,[1.6,0.56] if red else [1.61,1.34,1.38])
	stage.band.fx(&"satin",-11.5,1.28)

## 本拍先读实损，连续两格之间达到阈值也能在第一颗脱手前救下全场。
func sample() -> void:
	if not _start:
		_open()
	if sites.size()!=3:
		return
	if strain>=threshold and miss<0:
		miss = beat
		var down: float = stage.band.needle.beat # 预警立即撤下，球仍留在手边飞行。
		_crash = beat+roundf(down+2.39)-down
		length = _crash+4.05
		starts = balls.duplicate()
		for index: int in 3: # 一开始就被打断时，剩下的球从手心蹿出。
			if sizes[index]<1.0:
				starts[index] = host.global_position+Vector2((index-1)*39,-119)
		stage.feeds.pop = 1.0
		stage.feeds.headroom = 0.0
		stage.mic.say(&"AC07",7,true,[0.57])
		stage.band.fx(&"lostmarbles",-5.5,0.99)
	if miss>=0.0:
		_blunder()
		return
	var phrase := beat+pickup # 红场首球抛得更早。
	var at := phrase-11.0 # 首球甩出的时刻为零。
	if at< -0.72:
		_cascade()
	else:
		_pitch(at)
	if cue(10.59-pickup):
		stage.mic.say(&"B08",2,false,[0.9])
	for index: int in 3: # 跨帧逐球结算，重叠的区域也有三次独立的时间窗。
		var hit: float = BANG[index]-pickup # 先收臂再甩出一拍抛物。
		var target := point(sites[index]+Vector2i.ONE) # 预警中心一直固定在地板上。
		if cue(3.36+index*2.0-(1.35 if red else 0.0)):
			stage.band.fx(&"latch",-14.3,0.94+index*0.2)
		if cue(hit-1.0):
			starts[index] = rig.star.to_global(rig.star.palm)+Vector2(-12,-1)
			stage.band.fx(&"through",-10.7,1.24-index*0.12)
			stage.feeds.pop = 0.45
		if cue(hit):
			var lost := strike(tiles(sites[index],NINE),0,CombatHitScope.PlantImpact.EXPLOSION,true) # 真炸出空地才笑得出来。
			if index==1 and lost>=2:
				stage.mic.say(&"B01",6,false,[2.58])
			stage.band.fx(&"spitfire",-6.2 if index==2 else -8.2,1.17-index*0.17)
			punch(target,0.99 if index==2 else 0.68)
		if beat>=hit:
			sizes[index] = 0.0
		elif beat>=hit-1.0:
			var u := progress(hit-1.0,hit) # 前半拍贴镜，后半拍往靶心收缩。
			var front := sin(PI*u) # 球经镜前时短暂放大。
			balls[index] = starts[index].lerp(target,u)-Vector2(0,155*front)
			sizes[index] = 46+58*front+26*u
			angles[index] = -5.8*u

## 双手各自占用半个周期，抛球错开三分之一周期。同一球落入另一只手后再反向抛出。
func _cascade() -> void:
	var interval := 0.68 if red else 0.75 # 相邻出手相隔的拍数。
	var cadence := (beat-0.84)/interval # 交错着的双手共用这只节拍器。
	var turn := floori(cadence) # 抛球所在的动作。
	var key: StringName = &"flick1" # 双手先摊开，等观众看清空袖口。
	if beat>=0.34:
		key = &"flick2"
	if turn>=0:
		if turn>_toss:
			_toss = turn
			stage.band.fx(&"bonbon",-10.3 if turn<3 else -13.1,[0.91,1.12,1.32][turn%3])
		if fposmod(cadence,1.0)>0.66:
			key = &"flick4" if turn%2==0 else &"flick3"
		elif turn%2==0:
			key = &"juggler3" if turn%4==0 else &"juggler1"
		else:
			key = &"juggler4" if turn%4==3 else &"juggler2"
	rig.put(key)
	for index: int in 3: # 落手前停四分之一拍，下一次抛接才翻转转向。
		var age := cadence-index # 各球第一次升起的局部节拍。
		if age< -0.58:
			continue
		var toss := floori(maxf(age,0.0)/3.0) # 每次往返都从另一只手弹起。
		var u := clampf((age-3.0*toss)/2.67,0.0,1.0) # 接住时有一小段停顿。
		var side := -1.0 if (index+toss)%2==0 else 1.0 # 左起右落，下一颗反之。
		var rise := 4.0*u*(1.0-u) # 同一平面下的重力弧。
		var height := 119.0+13.0*index+9.0*float(red) # 三条轨迹有少许错落。
		var grip := rig.star.palm if side*(1.0-2.0*u)<0 else rig.star.glove # 靠近接触点时捕捉实画的手指。
		var hand := rig.star.to_global(grip)+Vector2(0,-15) # 指尖贴球的下沿。
		var p := host.global_position+Vector2(side*(47-94*u),-141-height*rise) # 交叉从两手传球。
		balls[index] = hand.lerp(p,smoothstep(0,0.49,rise))
		sizes[index] = (34.0+6.0*rise)*smoothstep(-0.58,-0.03,age)
		angles[index] = side*(0.14+u*TAU)

## [param at] 是距首次投掷的拍数。拉满弓以后依次压低到肩、手、膝盖。
func _pitch(at: float) -> void:
	var step := clampi(floori((at+0.72)/2.0),0,2) # 还有几颗没甩出去。
	var u := at-step*2.0 # 各投的局部前摇。
	var key: StringName = &"chuck2" # 举臂。
	if u< -0.45:
		key = &"chuck1"
	elif u>=1.55:
		key = &"floorbow4" if u>2.11 else &"floorbow3"
	elif u>=0.86:
		key = &"chuck1"
	elif u>=0.28:
		key = &"chuck4"
	elif u>=0:
		key = &"chuck3"
	rig.put(key)
	if cue(10.28-pickup):
		starts = balls.duplicate()
	for i: int in range(step,3): # 两颗尚未出手的球在高处接力，绝不提前砸地。
		var offset := i*2.0-at # 距此球出手的拍数。
		if offset<=0:
			continue
		var orbit := host.global_position+Vector2(55*cos(2.27*offset),-164-112*absf(sin(1.57*(offset-0.46)))) # 减少到一球后才收住左手。
		var grip := host.global_position+Vector2(106,-194) # 后仰原画的指尖。
		var wind := 1.0-smoothstep(0.43,0.78,offset) # 收到肩后。
		var rush := 1.0-smoothstep(0.0,0.27,offset) # 打到面前。
		var ready := orbit.lerp(grip,wind).lerp(host.global_position+Vector2(-28,-116),rush) # 最后的投掷从左手离开。
		balls[i] = starts[i].lerp(ready,smoothstep(-0.72,-0.36,at))
		sizes[i] = 40+8*rush
		angles[i] = offset*3.14

## [param index] 在第一响到第三响之间。爆炸、受击、银幕反打都采样同一瞬间。
func _impact_beat(index: int) -> float:
	return _crash-(2-index)/3.0

## 三球脱手、捞不住、捂耳朵、被最后一颗炸飞。爆破打在她身上，落空的九格不会补算。
func _blunder() -> void:
	var since := beat-_crash+2.39 # 仅伸缩第一段捞球的停顿，保留腾空和摔坐的时长。
	var key: StringName = &"butterfingers1" # 第一反应先空手接一下。
	var hop := 0.0 # 反冲的离地高度。
	if since>=5.73:
		key = &"sulk1"
	elif since>=4.66:
		key = &"pratfall4"
	elif since>=3.84:
		key = &"pratfall3"
	elif since>=3.3:
		key = &"pratfall2"
	elif since>=3.04:
		key = &"pratfall1"
	elif since>=2.33:
		key = &"butterfingers4"
		hop = 81*sin(PI*progress(_crash-0.06,_crash+0.65))
	elif since>=1.62:
		key = &"butterfingers3"
	elif beat-miss>=0.64:
		key = &"butterfingers2"
	rig.put(key,Vector2(0,-hop),rig.HEIGHT,-0.0023*hop,Vector2.ONE,1.0-hop/101.0)
	for i: int in 3: # 第一颗滚出指尖，第二、三颗从两侧夹击。
		var due := _impact_beat(i) # 每颗在抛物线末端单独结算。
		var u := progress(miss,due) # 当格可能已经越过落点。
		var end := _self_target(i) # 自食其果的固定落点。
		balls[i] = starts[i].lerp(end,u)-Vector2((i-1)*66,62+39*i)*sin(PI*u)
		angles[i] = i+u*8.18
		sizes[i] = 0.0 if beat>=due else 39.0+21.0*u
		if cue(due):
			stage.band.fx(&"spitfire",-10.8+i*1.58,1.48-0.32*i)
			punch(end,0.68+0.15*i)
			host.be_attacked_bullet(2800 if red else 2200,BulletRegistry.AttackMode.Real,true,false)
			if host.is_death:
				stage.book.souvenir = i
				return
			if i==2:
				caller.heckle()
	if cue(_crash+0.65):
		punch(host.global_position,0.93)
		stage.band.fx(&"squash",-6.5,0.88)
	if cue(_crash+1.06):
		# 同一个失手，红场已经笑不出来。先咽一下，再低声把刚才那句重复一遍。
		stage.mic.say(&"B34" if red else &"B09",8 if red else 9,false,[0.94,1.47] if red else [0.84,1.46])

## [param index] 是接连三颗弹到演员自己身上的球。
func _self_target(index: int) -> Vector2:
	return host.global_position+[Vector2(51,-84),Vector2(-48,-121),Vector2(4,-53)][index]

## [param canvas] 画实景或反打。[param relay] 只重投手上三颗球和意外，不复制棋盘预警。
func paint(canvas: Node2D, relay: bool) -> void:
	if sites.size()!=3:
		return
	for i: int in 3: # 炸点、标记、飞行中的实物在同一时刻互斥。
		var hit: float = BANG[i]-pickup # 这一颗球的入地节拍。
		var warn := 3.36+i*2.0-(1.35 if red else 0.0) # 提前多拍让玩家移栽。
		if not relay and miss<0 and beat>=warn:
			if beat<hit:
				var fill := progress(warn,hit) # 框的四角向边缘中心闭合。
				var focus := border(canvas,sites[i],NINE,INKS[i],fill) # 格心跟真实地板计算。
				var size := 49.0+8.0*(1.0-smoothstep(warn,warn+0.61,beat)) # 第一次现身时停一拍。
				Art.oval(canvas,focus,Vector2(30,24),Color("290e29b9"))
				canvas.draw_arc(focus,27,-PI*0.5,-PI*0.5+TAU*fill+0.01,40,Art.IVORY,3.3,true)
				sweet(_sweets,canvas,i,focus,size*0.72,0.0,0.93)
			else:
				_burst(canvas,point(sites[i]+Vector2i.ONE),beat-hit,341.0)
		elif miss>=0:
			_burst(canvas,_self_target(i),beat-_impact_beat(i),141.0 if i<2 else 201.0)
		if sizes[i]<=0.1 or (relay and beat>=hit-1.0 and miss<0):
			continue
		var radius := sizes[i] # 便于保持三个小丑脸不同的视觉重心。
		if beat>=hit-1 and miss<0:
			var tip := (balls[i]-starts[i]).normalized() # 朝着落点的运动拖尾。
			var wing := tip.orthogonal()*radius*0.28 # 尖尾收进身后，不让方形色块盖住格线。
			var trail := balls[i]-tip*radius*1.27 # 投影尾端。
			canvas.draw_colored_polygon(PackedVector2Array([balls[i]+wing,trail,balls[i]-wing]),Color(INKS[i],0.71))
		sweet(_sweets,canvas,i,balls[i],radius,angles[i],1.0)
	if not relay and interruptible():
		_fuse(canvas)

## [param canvas] 中央的倒彩台上，一根引线随玩家打出的实损缩短。爆破时立刻撤下。
func _fuse(canvas: Node2D) -> void:
	var at := Vector2(800,233) # 只挂在空台的灯下，避免随换行遮住牌面或双屏。
	var burn := clampf(float(strain)/threshold,0,1) # 玩家已经打掉的比例。
	var spark := at+Vector2(-86+172*burn,0) # 燃烧的引线从左向右缩短。
	var end := at+Vector2(86,0) # 引线末端。
	canvas.draw_line(at-Vector2(86,0),end,Art.INK,12,true)
	canvas.draw_line(spark,end,Color("ffc866"),5,true)
	canvas.draw_line(spark,end,Color("fff3b2"),1.8,true)
	Art.halo(canvas,spark,24,Color("ef404889"))
	Art.gleam(canvas,spark,10+4*cos(26*beat))
	Art.print_at(canvas,at-Vector2(0,31),"打断  %d" % maxi(0,threshold-strain),25,Art.IVORY,168,6)

## 向 [param canvas] 投射 [param sweets] 的第 [param index] 格，圆心在 [param p]，按 [param size] 直径、[param turn] 弧度和 [param alpha] 不透明度旋转。
static func sweet(sweets: Texture2D, canvas: Node2D, index: int, p: Vector2, size: float, turn: float, alpha: float) -> void:
	var src: Rect2 = CEL[index] # 独立片框，旋转时不卷进邻格。
	var center: Vector2 = HUB[index] # 帽顶和引线不计入球体直径。
	var radius := size/(456.0 if index<3 else 625.0) # 缩到画面尺寸。
	canvas.draw_set_transform(p,turn,Vector2.ONE*radius)
	canvas.draw_texture_rect_region(sweets,Rect2(src.position-center,src.size),src,Color(1,1,1,alpha))
	canvas.draw_set_transform(Vector2.ZERO)

## [param canvas] 在 [param p] 打出爆花。按 [param age] 拍先显示明暗反转的一格，再扩到 [param width] 后消散。
func _burst(canvas: Node2D, p: Vector2, age: float, width: float) -> void:
	if age<0 or age>1.05:
		return
	var r := width*0.51*(1.0-pow(1.0-age,4.0)) # 向外迅速张开的冲击波。
	var alpha := 1.0-smoothstep(0.22,0.89,age) # 不在下一次预警上方久留。
	if age<0.17:
		Art.gleam(canvas,p,width*0.64,Art.IVORY)
	sweet(_sweets,canvas,3,p-Vector2(0,age*width*0.24),width*minf(1.0,0.31+2.0*age),-0.19+0.32*age,alpha)
	canvas.draw_arc(p,maxf(2,r),0,TAU,55,Color(1.0,0.73,0.36,alpha),3.2,true)
	for j: int in 8: # 只留八条短促放射线。
		var step := Vector2.RIGHT.rotated(TAU*(j+0.15)/8.0) # 不与正横纵的格线重叠。
		canvas.draw_line(p+step*r,p+step*r*(1.22-age*0.21),Color(1.0,0.91,0.65,alpha),4,true)
