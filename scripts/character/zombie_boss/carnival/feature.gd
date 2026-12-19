## 压轴戏的三场固定摄影。起跳从钢琴的弱起数拍，跌跤故意慢一拍，哑场里只有一只眼睛动。
extends RefCounted

## 把立体台板投回当前战场坐标。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 实体剧院。
const House := preload("res://scripts/adventure/carnival/theatre.gd")
## 共用摄影机。
const Cinema := preload("res://scripts/adventure/carnival/cinema.gd")
## 乐池与舞台音轨。
const Orchestra := preload("res://scripts/adventure/carnival/orchestra.gd")
## 棋盘原画机。
const Ring := preload("res://scripts/character/zombie_boss/carnival/ringside.gd")
## 从后排传来的面具与亲笔签名。
const Signature := preload("res://scripts/character/zombie_boss/carnival/autograph.gd")
## 退场的透视片。摄影机揭穿她赖以维生的掌声机关。
const Heart := preload("res://scripts/character/zombie_boss/carnival/ovation.gd")
## 自己给到最后一击时，记住球上的表情。只传编号，过场不保留攻击实例。
var souvenir := -1
## 退场卷头片，跳过或退场时立即撤销。
var _heart: Heart
## 入场独占的遮幅内镜头。
var _sign: Signature
## 只在剧情段工作的总控，引用节点由场景负责释放。
var callboard: Node
## 实体舞台与上层主持人。
var room: House
## 过场摄影机。
var camera: Cinema
## 音响。
var audio: Orchestra
## 明星的全身换片机。
var actor: Ring
## 进入本镜时的实际脚点。
var mark := Vector2.ZERO
## 拍摄时钟，所有机关以穿越标记触发，掉帧不吞地板落点。
var t := 0.0
## 上一次曝光刻度，首格能命中零时刻。
var _last := -100.0
## 过场专用前景，节目单或破幕画格在此绘制。
var _paper: Node2D
## 逃场时现场选定的落座秒数，保留跑回台上的真实脚步。
var _dock := 5.531
## 踹进镜头时只点一次喘息。分镜先到时，等最后一个「播」字说完再接。
var _breath_due := false
## 翻车起跳前等到下一个半拍。
var _pickup := 0.0

## [param stage] 在拿到暂停后调度。脚点保留在当前行，半血不会突然瞬移到另一行。
func begin(stage: Node) -> void:
	callboard = stage
	room = stage.house
	camera = stage.film
	audio = stage.band
	actor = stage.rig
	mark = actor.global_position
	_last = -100.0
	t = 0.0
	callboard.follow = Vector2.INF
	callboard.dimmer = 0.0
	_pickup = fposmod(-audio.needle.beat,0.5)*0.451
	room.room.orbit = Vector3.ZERO
	room.relay.blackout = false
	match stage.reel:
		&"entrance":
			room.cut(&"script",0)
			room.lamps.cue = &"dead"
			room.dim = 0.41
			room.light = 0.23
			stage.charge = 0.08
			_sign = Signature.new()
			_sign.show_behind_parent = true
			camera.add_child(_sign)
		&"trip":
			stage.feeds.protest = false
			stage.feeds.loop = -1.0
			stage.feeds.wide = true
			stage.charge = 0.96
			room.light = 1.0
			room.dim = 0.22
			_paper = Node2D.new()
			_paper.show_behind_parent = true
			_paper.draw.connect(_draw_paper)
			camera.add_child(_paper)
		&"exit":
			_breath_due = false
			stage.charge = 0.83
			room.dim = 0.37
			room.light = 0.56
			audio.pause_for_laughs = 5.0
			# 负片用负的片头秒数。回到彩色那格，台词、兔导播关窗和逃跑仍从零秒对拍。
			stage.clock = -Heart.LENGTH
			_heart = Heart.new()
			_heart.ball = souvenir
			_heart.show_behind_parent = true
			camera.add_child(_heart)
			_heart.expose(0.0,callboard)

## 归还实景机位前撤下本段前景。
func clear() -> void:
	_clear_plate()
	if is_instance_valid(_sign):
		_sign.hide()
		_sign.queue_free()
		_sign = null
	if is_instance_valid(_paper):
		_paper.hide()
		_paper.queue_free()
		_paper = null
	callboard.feeds.wide = false

## 收起卷头片，避免抢占后的第一帧仍然遮住更衣室。
func _clear_plate() -> void:
	if is_instance_valid(_heart):
		_heart.hide()
		_heart.queue_free()
		_heart = null

## [param dt] 是实秒。只在第一轮开场锁定唱针，保留无声后端的独立时基。
func sample(dt: float) -> void:
	var reel: StringName = callboard.reel # 当前电影类型。
	_last = t if _last> -99.0 else -0.01
	t = callboard.clock
	camera.clean_gate()
	camera.black = 0.0
	match reel:
		&"entrance":
			if audio.needle.sheet!=null and audio.needle.loop==0:
				t = audio.needle.seconds
			_entry()
		&"trip":
			t = maxf(0.0,t-_pickup)
			_breakdown()
		&"exit":
			if t<0.0:
				_heart.expose(t+Heart.LENGTH,callboard)
				audio.pause_for_laughs = 6.8
			else:
				_clear_plate()
				_out()
	if _last== -0.01:
		_last = 0.0
	if is_instance_valid(_paper) and dt>0.0:
		_paper.queue_redraw()

## 跨过 [param x] 秒的这一格，即使掉了几帧也只执行一次。
func _cue(x: float) -> bool:
	return _last<x and t>=x

## 在 [param a] 到 [param b] 秒间取速度不对称的推轨进度。
func _u(a: float, b: float) -> float:
	return clampf((t-a)/(b-a),0.0,1.0)

## [param center] 取舞台坐标，[param width] 为可见像素数。横倾 [param roll] 和广角 [param lens] 只影响电影。
## [param drum] 是一记短促的片门抖动。
func _look(center: Vector2, width: float, roll := 0.0, lens := 0.0, drum := 0.0) -> void:
	camera.aim = Vector3(center.x,center.y,width)
	if absf(roll)+lens+drum>0.001:
		camera.dutch(roll,lens,0.0,drum)

## 同步脚点压力 [param power]、观众与柜体震动，跟灯应在落地的那格照亮地面。
func _land(power: float) -> void:
	room.impact = power
	room.relay.jolt(power)
	room.stalls.buck(mark,power)

## 出场的前八十拍以第一记电鼓为零。四个预备小节先照空位，下一小节看清落到自己地里的脚。
func _entry() -> void:
	if _cue(0.0):
		audio.fx(&"pickup",-10.0,0.83)
	if _cue(0.7464):
		audio.fx(&"latch",-9.1,0.95)
		callboard.mic.say(&"F01",5,true,[2.54,1.075,0.82])
		room.lamps.cue = &"money"
		room.light = 0.93
	if _cue(2.5516):
		audio.fx(&"paperwork",-11.0,1.44)
	if _cue(3.072):
		callboard.desk.cast.chorus(&"cough")
	if _cue(3.846):
		audio.fx(&"blink",-13.1,1.33)
	if _cue(4.3548):
		audio.fx(&"snap_zoom",-10.8,1.14)
		room.relay.jolt(0.66)
		room.lamps.cue = &"ruby"
	if _cue(5.263):
		callboard.descend()
		audio.fx(&"stretch",-10.3,1.07)
		room.relay.take = &""
	if _cue(5.684):
		audio.fx(&"sling",-10.1,1.15)
		callboard.mic.say(&"AC10",5,false,[0.58])
	if _cue(6.1711):
		audio.fx(&"through",-7.0,0.9)
		room.relay.jolt(0.81)
		room.light = 1.1
	if _cue(6.892):
		audio.fx(&"swoop",-9.4,1.27)
	if _cue(7.207):
		audio.fx(&"chomp",-4.7,0.62)
		room.relay.blackout = true
	if _cue(7.481):
		room.light = 0.49
		room.lamps.cue = &"dead"
		audio.fx(&"flyball",-13.0,1.09)
	if _cue(7.9902):
		room.relay.blackout = false
		room.light = 1.08
		room.lamps.cue = &""
		audio.fx(&"boot",-5.1,0.81)
		audio.fx(&"trapfloor",-10.4,1.26)
		_land(1.0)
	if _cue(8.439):
		audio.fx(&"twirl",-13.4,1.05)
		callboard.feeds.pop = 0.68
	if _cue(9.0):
		callboard.mic.say(&"F03",2,true,[1.23,1.42,1.58])
	if _cue(9.8003):
		callboard.desk.cast.chorus(&"ovation")
	if t>=9.718:
		_sign.expose(t)
	if _cue(9.776):
		audio.fx(&"bonbon",-9.9,0.86)
	if _cue(10.252):
		audio.fx(&"twirl",-11.3,1.42)
	if _cue(10.421):
		audio.fx(&"crayon",-7.0,0.94)
	if _cue(11.106):
		audio.fx(&"ding",-12.1,1.52)
	if _cue(11.284):
		audio.fx(&"through",-12.4,1.46)
	if t<0.7464:
		camera.black = 0.84-0.69*smoothstep(0.22,0.72,t)
		_look(Vector2(800,204),798)
	elif t<2.5516:
		var first := _u(0.7464,2.5516) # 大方地介绍舞台上根本不存在的客人。
		room.cut(&"welcome" if first<0.37 else &"point",5)
		callboard.follow = Vector2(800+283*smoothstep(0.19,0.67,first),324)
		callboard.charge = 1.24
		room.room.orbit = Vector3(-0.036+0.184*first,0.018,0.12*first)
		_look(Vector2(860+first*111,210),1193-155*first,1.7*first,0.03)
	elif t<3.706:
		room.cut(&"script",0)
		callboard.follow = Vector2(1076,324)
		room.room.orbit = Vector3(0.104,0.037,0.03)
		_look(Vector2(954,239),596+9*(t-2.55))
	elif t<4.3548:
		room.cut(&"shock",7)
		callboard.follow = Vector2(800,324)
		room.room.orbit = Vector3(-0.077,-0.042,0.1)
		_look(Vector2(799,175),309,-4.4,0.18)
	elif t<5.263:
		var snap := pow(1.0-_u(4.3548,4.612),3.0) # 反打扑到银幕上的笑脸。
		room.cut(&"broadway",3)
		room.relay.take = &"aside"
		room.room.orbit = Vector3(0.027,0.01,0)
		_look(Vector2(398,204),386+snapped_width(snap),4.3+snap*3.4,0.44,snap)
	elif t<7.9902:
		_dive()
	elif t<11.6096:
		_settle()
	else:
		callboard.resume()

## [param snap] 是击拍余量，向内推过眼睛后缓慢松开焦距。
func snapped_width(snap: float) -> float:
	return 106.0*snap+45.0*_u(4.612,5.263)

## 角色越过现有台唇，一次看清扑来的手，一次让靴跟把整片镜门压暗。
func _dive() -> void:
	var lip := room.room.actor(Plan.MARK) # 原生台口。
	room.room.orbit = Vector3.ZERO
	callboard.follow = Vector2.INF
	if t<5.684:
		var coil := _u(5.263,5.684) # 支撑腿压低。
		actor.travel(&"bounds1",lip,208,0.0,Vector2(1.0+coil*0.11,1.0-coil*0.09))
		_look(Vector2(804,231),581-102*coil,-2.0*coil,0.06)
	elif t<6.1711:
		var spring := _u(5.684,6.1711) # 起跳时先越过灯顶，再撞向近处。
		var feet := lip+Vector2(24*spring,-117*spring*(2.0-spring)) # 躯干走连续抛物线。
		actor.travel(&"bounds2" if spring<0.47 else &"bounds3",feet,211+193*spring*spring,0.11*spring)
		_look(feet-Vector2(-12,122+spring*59),545+spring*144,-4.0,0.25)
	elif t<6.892:
		var lunge := _u(6.1711,6.892) # 指尖追到画幅外停两拍。
		var size := 638.0+293.0*(1.0-pow(1.0-lunge,4.0)) # 画在原画里的手部透视代替平面缩放。
		var center := Vector2(847+50*lunge,289) # 向镜头右侧越轴。
		actor.travel(&"bounds4" if lunge<0.37 else &"outrun1",center+Vector2(0,size*0.31),size,-0.045)
		var peg := center+Vector2(64.0+11.0*lunge,-26.0+6.0*lunge) # 保持两张透视原画的眼睛在同一条运动线上。
		actor.star.global_position += peg-actor.star.to_global(actor.star.eyes)
		callboard.follow = center+Vector2(-42,168)
		camera.gap = 104.0-43.0*smoothstep(0.0,0.24,lunge)
		_look(center,633+77*lunge,-6.7+3.5*lunge,0.44,0.94*(1.0-smoothstep(0,0.23,lunge)))
	elif t<7.481:
		var rush := pow(_u(6.892,7.249),2.0) # 菱形靴底从前景占满片门。
		var h := 471+925*rush # 鞋底最近的一格仍保留内侧的钻石。
		var p := Vector2(918,371) # 靴面中心。
		actor.travel(&"outrun2",p+Vector2(-100+100*rush,0.33*h),h,-0.096+0.096*rush)
		camera.gap = 62.0
		camera.black = smoothstep(7.185,7.259,t)
		_look(p,632-194*rush,4.9,0.42)
	else:
		var drop := _u(7.481,7.9902) # 脚先进画，重拍才着地。
		var p := mark-Vector2(-74*drop*(1-drop),327*(1.0-drop*drop)) # 另一脚回收。
		camera.black = 1.0-smoothstep(0.0,0.19,drop)
		actor.travel(&"outrun3",p,259-43*drop,-0.1+0.1*drop)
		callboard.follow = mark
		_look(mark-Vector2(72,118),706,-6.0*(1-drop),0.08)

## 先给落地反应，再等她挨个盯到观众，鼓滚处还给玩家。
func _settle() -> void:
	var slam := 1.0-_u(7.9902,8.29) # 落靴震动。
	var key: StringName = &"floorbow2" # 只抬眼的一格留住近一秒。
	if t<8.096:
		key = &"outrun4"
	elif t<8.439:
		key = &"floorbow1"
	elif t>=9.8003:
		key = &"floorbow4"
	elif t>=9.62:
		key = &"floorbow3"
	actor.put(key,Vector2.ZERO,actor.HEIGHT,0.0,Vector2(1+0.14*slam,1-0.12*slam))
	if t<8.439:
		_look(mark-Vector2(69,70),634+89*slam,-2.2,0.134,slam)
	elif t<9.62:
		_look(actor.star.to_global(actor.star.eyes)+Vector2(-9,6),236+50*_u(8.439,9.62),-4.9,0.14)
	elif t<10.74:
		_look(mark-Vector2(72,116),642+47*_u(9.62,10.74),2.08,0.042)
	else:
		if camera.lens!=&"return":
			camera.cut(&"return",0.84)
		room.dim = 0.41*(1.0-_u(10.74,11.6096))

## 掌声停在半空，帽球砸头以后才笑。演员沉默时不替她念内心台词。
func _breakdown() -> void:
	if _cue(0.0):
		callboard.mic.say(&"B17",5,true,[1.32,1.09])
		audio.fx(&"twirl",-13.6,0.92)
	if _cue(1.356):
		audio.fx(&"guywire",-15.0,1.1)
		callboard.feeds.roll()
	if _cue(1.808):
		audio.fx(&"sling",-8.8,1.16)
	if _cue(2.486):
		audio.fx(&"tripwire",-5.7,0.97)
		audio.fx(&"clutch",-9.1,1.27)
		room.relay.jolt(0.72)
		audio.pause_for_laughs = 14.0
	if _cue(2.708):
		callboard.mic.say(&"AC09",7,true,[0.71])
		audio.fx(&"elastic",-11.2,1.31)
	if _cue(3.164):
		_land(0.86)
		audio.fx(&"squash",-4.4,0.83)
		audio.fx(&"boot",-8.8,0.59)
	if _cue(3.516):
		audio.fx(&"squeak",-9.8,1.32)
	if _cue(3.616):
		callboard.desk.cast.chorus(&"laugh",true)
		audio.pause_for_laughs = 7.0
		room.stalls.buck(mark,1.0)
		room.relay.jolt(0.7)
	if _cue(3.928):
		callboard.feeds.record = -1.0
	if _cue(4.068):
		callboard.feeds.loop = 0.0
		audio.fx(&"rewind",-9.5,1.31)
	if _cue(5.424):
		room.light = 0.46
		audio.fx(&"tap_mic",-13.4,0.71)
	if _cue(6.328):
		audio.pause_for_laughs = 11.0
		audio.fx(&"cough",-11.0,1.178)
	if _cue(6.754):
		audio.fx(&"paperwork",-7.8,0.84)
	if _cue(7.232):
		audio.fx(&"crayon",-11.0,1.21)
	if _cue(7.684):
		audio.fx(&"through",-8.6,1.56)
		audio.fx(&"flutter",-7.0,1.06)
		audio.pause_for_laughs = 18.0
	if _cue(8.136):
		callboard.feeds.loop = -1.0
		room.relay.blackout = true
		room.eyes.hide()
		room.light = 0.04
		audio.fx(&"click",-5.0,0.88)
	if _cue(8.588):
		audio.fx(&"openwire",-8.4,0.75)
		audio.fx(&"rupture",-6.5,0.8)
		audio.pause_for_laughs = 0.0
		room.lamps.cue = &"crime"
		callboard.feeds.blood = true
		room.key_color = Color("ff1a12")
		room.relay.blackout = false
		room.light = 1.09
		actor.angry = true
	if _cue(9.04):
		room.eyes.show()
		_land(0.94)
		callboard.feeds.pop = 1.0
		audio.fx(&"ballast",-8.5,0.82)
	if t<3.164:
		_foul()
	elif t<5.424:
		var squash := _tumble() # 短促的反冲只作用于近景。
		if t<3.616:
			_look(mark-Vector2(0,62),357+122*squash,-2.0,0.132,squash)
		elif t<4.068:
			_look(actor.star.to_global(actor.star.eyes),193,2.4,0.24)
		else:
			var track := Vector2(974,0.5*(mark.y+158)) # 把真身和刚倒过来的两块屏幕一起框住。
			_look(track,minf(1470,1225+(mark.y-468)*0.86),-1.9)
	elif t<8.588:
		_silence()
	elif t<9.04:
		var shock := _u(8.588,9.04) # 一记极窄的红色眼神切片。
		actor.put(&"discard4")
		callboard.dimmer = 0.0
		callboard.charge = 0.96
		camera.gap = 93.0+25.0*sin(shock*PI)
		camera.plate.expose(&"maskoff",Vector2(0.5,0.416),Vector3(1.28-0.18*shock,-0.009,0.23),0,floori(shock*10))
		camera.plate.burst(1.0-smoothstep(0.0,0.28,shock),0.03,0.0)
		camera.plate.lid(1.0,0.0,1.0-shock)
	elif t<10.170:
		if camera.lens!=&"return":
			camera.cut(&"return",0.91)
		var rise := _u(9.04,10.17) # 摄影机后退，大红舞台一直保持。
		actor.put(&"discard4",Vector2.ZERO,actor.HEIGHT,0,Vector2(1.0+0.07*(1.0-rise),1.0))
		room.dim = 0.27*(1.0-rise)
	else:
		callboard.resume()

## 触地余震随鞋底和发梢一起落下，返回当格的形变幅度。
func _tumble() -> float:
	var squash := 1.0-smoothstep(3.164,3.36,t) # 重重摔坐后用半拍空白给观众反应。
	var key: StringName = &"pratfall1" if t<3.516 else (&"pratfall2" if t<4.52 else &"pratfall3") # 眨不动的眼睛先停一拍。
	actor.put(key,Vector2.ZERO,actor.HEIGHT,0.0,Vector2(1.0+0.19*squash,1.0-0.18*squash))
	return squash

## 只有半途跳过才补完镜头。用正常的起跳和摔落重新取样，不播放音效，也不写入战斗。
func complete_take() -> void:
	if callboard.feeds.gag.size()>=60:
		return
	var previous := t # 恢复本段原有的实秒。
	callboard.feeds.gag.clear()
	for index: int in 62: # 取 1.356 至 3.9 秒间的摔倒全过程。
		t = 1.356+index/24.0
		if t<3.164:
			_foul()
		else:
			_tumble()
		actor.star.speak(0,7)
		callboard.feeds.gag.append(callboard.feeds._capture())
	t = previous

## 自己的绞盘勾住鞋跟。弹出、翻身、吊在空中、脱钩四种运动用不同的等身高和旋转中心。
func _foul() -> void:
	var live := _u(0,1.356) # 表演前先看一眼近机。
	if t<1.356:
		actor.put(&"floorbow4")
		_look(mark-Vector2(21,136),542-106*live,1.9*live)
	elif t<1.808:
		actor.put(&"highwire1")
		_look(mark-Vector2(0,124),662,-3.1)
	elif t<2.486:
		var u := _u(1.808,2.486) # 在这一圈藏掉倒置原画的接缝。
		var spin := u<0.54 # 前半踢高，后半收起。
		var p := mark+Vector2(-129*u,-175*sin(1.31*u)) # 腾空的轴。
		var turn := 1.4*u if spin else (u-1.0)*2.47 # 两张原画自身相差半圈。
		actor.travel(&"highwire2" if spin else &"highwire3",p,236,turn)
		var orbit := actor.star.offset+actor.star.region_rect.size*0.5 # 旋转动作沿整幅原画的质心摇移，避免托手把脸拖出画面。
		_look(actor.star.to_global(orbit.lerp(actor.star.eyes,0.26)),647-99*u,-10.0*u,0.12)
	elif t<2.824:
		var caught := _u(2.486,2.824) # 意外扯住她，僵住几格再松脱。
		actor.travel(&"highwire4",mark+Vector2(-97,-176+7*sin(caught*12)),246,-0.093)
		_look(actor.star.to_global(actor.star.eyes)+Vector2(46,4),400-60*caught,6.3,0.22,1.0-smoothstep(0.0,0.44,caught))
	else:
		var release := _u(2.824,3.164) # 真正自由落体的位移和时间平方成正比。
		actor.travel(&"butterfingers4",mark+Vector2(-96*(1.0-release),-175*(1.0-release*release)),232,-0.37+0.37*release)
		_look(mark-Vector2(58,144),735,-6.82*(1-release),0.132)

## 从半跪到直立，先恢复职业站姿，视线才转回镜头。中间整整三秒不说话。
func _silence() -> void:
	var key: StringName = &"pratfall4" # 膝盖先撑起来。
	if t>=8.136:
		key = &"discard3"
	elif t>=7.684:
		key = &"discard2"
	elif t>=7.232:
		key = &"discard1"
	elif t>=6.754:
		key = &"sulk4"
	elif t>=6.328:
		key = &"sulk3"
	elif t>=5.994:
		key = &"sulk2"
	elif t>=5.702:
		key = &"sulk1"
	actor.put(key)
	callboard.charge = 0.79-0.61*smoothstep(6.328,8.4,t)
	callboard.dimmer = 0.22+0.65*smoothstep(7.72,8.46,t)
	if t<6.328:
		_look(mark-Vector2(22,115),648-105*_u(5.424,6.328))
	elif t<7.684:
		var point := actor.star.to_global(actor.star.eyes) # 一只眼睛先亮相，移到胸前的纸。
		point.y += 27.0*smoothstep(6.754,7.232,t)
		_look(point,258+56*_u(6.328,7.684))
	else:
		_look(mark-Vector2(83,135),567)
		camera.black = 0.39*smoothstep(7.95,8.57,t)

## 把 [param point] 的实景米尺坐标投到过场片门，线、手和纸不能使用三个不同的相机。
func _project(point: Vector2) -> Vector2:
	var view := camera.view # 摄影机逻辑中心与水平视野。
	return Vector2(800,450)+(point-Vector2(view.x,view.y))*1600.0/view.z

## 从原画的实际掌心甩出印着方块的节目单，掠过镜头才落到屏幕之外。
func _draw_paper() -> void:
	if t>=2.284 and t<3.158:
		var knee := actor.star.to_global(Vector2(169,-374)) # 勾住白袜脚后跟的收线环。
		if t<2.486:
			knee = actor.star.to_global(Vector2(27,-384))
		elif t>=2.824:
			knee = mark-Vector2(38,348+285*_u(2.824,3.158))
		var anchor := _project(knee) # 压在靴口上的小黄铜钩。
		var end := Vector2(anchor.x-124,-72) # 打破边框的钢丝挂点。
		_paper.draw_line(end,anchor,Color("1d1022"),11,true)
		_paper.draw_line(end,anchor,Color("ffe6a9"),4.8,true)
		_paper.draw_arc(anchor,23,0.12,5.78,22,Color("2b0814"),13,true)
		_paper.draw_arc(anchor,23,0.12,5.78,22,Color("ffa12a"),7,true)
		return
	if t<7.684 or t>=8.314:
		return
	var u := _u(7.684,8.314) # 一次翻面，红色方块最后填满一半银幕。
	var grip := _project(mark+Vector2(-82,-149)) # 指尖的实景释放点。
	var center := grip+Vector2(-1866.0*u*u,-387.0*u+689.0*u*u) # 飞向摄影机，加快画幅内横移。
	var h := 49.0+1307.0*pow(u,2.54) # 透视接近。
	var aspect := 0.73*cos(2.63*PI*u) # 在近点露过一次背面。
	var shape := Vector2(maxf(absf(aspect),0.075),1.0) # 卡纸厚度兜底。
	_paper.draw_set_transform(center,0.1-2.47*u,shape)
	_paper.draw_rect(Rect2(-h,-h,2*h,2*h),Color("271021"))
	_paper.draw_rect(Rect2(-h,-h,2*h,2*h).grow(-0.05*h),Color("ffe7bd"))
	_paper.draw_rect(Rect2(-h,-h,2*h,2*h).grow(-0.143*h),Color("c89445"),false,0.035*h,true)
	if aspect<0.0:
		# 露出背面的节目单。前两项已经演完，后面全被她大笔划掉。
		for row: int in 3: # 隔着快速转纸的几格只剩三行墨条。
			var baseline := (-0.66+row*0.16)*h # 红色场号和对应的节目轮廓。
			_paper.draw_circle(Vector2(-0.62*h,baseline),0.043*h,Color("b51337"),true,-1,true)
			_paper.draw_line(Vector2(-0.46*h,baseline),Vector2((0.52+0.11*(row%2))*h,baseline),Color("462335"),h*0.051,true)
		var logo := center+Vector2(0,h*0.22).rotated(0.1-2.47*u) # 纸面下方的落款。
		_paper.draw_set_transform(logo,0.1-2.47*u,shape*h/307.0)
		Signature.crossed_off(_paper)
	else:
		_paper.draw_colored_polygon(PackedVector2Array([Vector2(0,-h*0.52),Vector2(0.36*h,0),Vector2(0,h*0.52),Vector2(-0.36*h,0)]),Color("b51337"))
	_paper.draw_set_transform(Vector2.ZERO)

## 退场先把她踢出停住的笑脸，再往最熟的台口跑，接回原本的两组谢幕。
func _out() -> void:
	if _cue(0.0):
		callboard.mic.say(&"AC12",7,true)
		audio.fx(&"clutch",-7.3,0.67)
		_land(0.74)
	if t<0.64:
		actor.put(&"butterfingers1" if t<0.23 else &"butterfingers3")
		_look(actor.star.to_global(actor.star.eyes)+Vector2(8,9),280,3.7,0.24,1.0-_u(0,0.21))
	elif t<1.46:
		var panic := _u(0.64,1.46) # 压着嗓子确认镜头是否还开着。
		actor.put(&"pratfall2" if panic<0.6 else &"pratfall3")
		_look(mark-Vector2(28,77),495+92*panic)
	else:
		if _cue(1.46):
			callboard.mic.say(&"B30",9,true,[1.16,1.59])
		if t<2.62:
			actor.put(&"pratfall4" if t<1.71 else &"floorbow3")
			_look(mark-Vector2(53,99),542,-1.58)
		elif t<4.21:
			actor.put(&"accuse" if t<3.21 else &"indignant")
			if t<3.31 or callboard.feeds.torn!=1:
				_look(mark-Vector2(42,154),375,4.7)
			else:
				# 最后一个词落在真正按了回放的家伙身上。两次硬切，窗口砰一声先于脚步合上。
				if _cue(3.53):
					audio.fx(&"plush",-6.9,1.52)
				if _cue(3.96):
					audio.fx(&"lidfall",-5.3,1.11)
				var panic := _u(3.53,3.91) # 兔子惊跳那一拍抢一点反打。
				var face := Vector2(callboard.operator.CENTER) # 喊到导播时画框在银幕后面。
				_look(face-Vector2(0,14),320-99*panic,2.4 if t<3.53 else -4.7,0.19)
		elif t<6.45 or _breath_due or callboard.mic.words.line in [&"B30",&"AC11"]:
			# 镜头先推进，提词器在本帧末才结清对白。脚步和备用机照原拍落下，喘息只接在闭口后。
			if _cue(4.21):
				_breath_due = true
				audio.fx(&"swish",-9.3,1.38)
				_dock = _next_contact()
			if _breath_due and callboard.mic.words.key.is_empty():
				_breath_due = false
				callboard.mic.say(&"AC11",7,true,[2.22])
			_shortcut()
		else:
			callboard.resume()

## 大脚踹进去，显像管吐出来，备用机撞上插座。用现场剩余的乐句找落点，实际击败她的时机不固定。
## 返回接通电源的本镜秒数，最多移动半拍。灯谱的回接点早于物理回环，拍内误差在同一小节里求。
func _next_contact() -> float:
	var target := 5.531 # 踩第 256 拍退场时，约在 272 拍接电。
	var chart := audio.needle.sheet # 静音或临时被别的播放器接管时，保留原片长。
	if not chart:
		return target
	var near := chart.count_at(audio.needle.seconds+target-t) # 预计落座处的带小数拍号。
	return target+chart.time_of(roundf(near))-chart.time_of(near)

## 保留两句台词和喘息的原长。只在一脚踩上镜头到冲出台口之间调整步频。
func _shortcut() -> void:
	var start := 4.21 # 兔导播把卷帘拉死后，切回棋盘。
	var ratio := (_dock-start)/1.321 # 临场可用时长相对于原片时长。
	var ink := start+0.425*ratio # 鞋底换成显像管上的鞋印。
	var launch := start+0.53*ratio # 从黑色鞋印中冲出。
	var burst := start+0.731*ratio # 第一只靴下台。
	if _cue(ink):
		room.relay.jolt(0.83)
		room.stalls.buck(Plan.HINGE-Vector2(Plan.SPAN,0),0.77)
		audio.fx(&"through",-8.4,1.21)
		audio.fx(&"boot",-6.7,0.69)
	if t<ink:
		_kick_in(_u(start,ink))
		return
	var left := Plan.monitor(-1,Vector2(0.5,0.53)) # 钻石鞋印烧在左屏，原画从鞋印里跃出。
	room.dim = 0.035 # 烙在电视上的鞋印点着了棚灯，右屏重新通电后也要看得清跌倒。
	room.light = 0.92
	callboard.feeds.heel = t-ink
	var leap := _u(launch,burst) # 近处玻璃和上台口之间的小跳。
	var rush := _u(burst,_dock) # 第一脚落地到跑过舞台正中。
	actor.visible = t>=launch
	if t<burst:
		if _cue(launch):
			audio.fx(&"swoop",-11.2,1.35)
		var feet := left+Vector2((Plan.MARK.x-302-left.x)*leap,38+(Plan.MARK.y-left.y-38)*leap*leap) # 最先出镜的是领跑的靴子。
		actor.travel(&"sprint1",feet,81+138*smoothstep(0.0,0.83,leap),0.22*(leap-1.0))
	elif t<_dock:
		_run_across(burst,rush)
	else:
		_brake()
	var pull := smoothstep(ink,burst+0.26*ratio,t) # 鞋印、左翼、右侧失去大屏的机房依次入画。
	var focus := left.lerp(Vector2(800,183),pull) # 回到台面以后观众能看到整个台口。
	var width := 225.0+973.0*pow(pull,0.65) # 快出特写，随后给跑动留下清楚的起点和终点。
	if callboard.feeds.torn==1:
		_standby(focus,width)
	else:
		_look(focus,width,2.3)

## [param u] 从压腿到鞋底盖住最后一丝画面。钻石在画稿里的中心相对靴底是（−44，−216）。
func _kick_in(u: float) -> void:
	var center := mark-Vector2(35,106) # 退后一步根本来不及。
	if u<0.227:
		actor.put(&"bounds1")
		_look(center,486,-3.8)
	elif u<0.51:
		var lean := (u-0.227)/0.283 # 只往镜头前扑一次。
		var h := 273.0+106.0*lean # 伸手的手掌先冲出取景框。
		actor.travel(&"outrun1",center+Vector2(23,h*0.38),h)
		_look(center,491,3.4,0.17)
	else:
		var foot := (u-0.51)/0.49 # 最后两格画面全是靴底。
		var height := 469+1228*foot*foot # 靴尖在画面外，星标定在光轴。
		actor.travel(&"outrun2",center+Vector2(44,216)*(height/694.0),height)
		_look(center,582.0-368*foot,2.3,0.22*(1.0-foot))

## 从 [param burst] 到卡座响，跑完两个换重心的半周。[param rush] 是这段的归一化时间。
func _run_across(burst: float, rush: float) -> void:
	var cycle := rush*12.0+2.0 # 从第一只脚踩实开始，两次落地。
	var step := floori(cycle)%12 # 菱格袜和黑袜轮流在前。
	var runner: StringName = callboard.desk.cast.FLIGHT[step] # 跟原谢幕冲进电视的方向一致。
	var air := maxf(0.0,fposmod(cycle-2.0,6.0)-1.8)/4.2 # 着地段之后才有腾空。
	var path := Plan.MARK-Vector2(302.0*(1.0-rush),18.0*sin(air*PI)) # X 方向始终向着右方机房。
	actor.travel(runner,path,211,0.0,Vector2.ONE,0.0)
	if _cue(burst) or _cue(lerpf(burst,_dock,0.5)):
		audio.fx(&"step",-7.6,1.24 if rush<0.5 else 1.42)

## 扑空，急停。备用机开始放她的脸，膝盖还在发抖。
func _brake() -> void:
	var age := t-_dock # 接电同时落靴。
	var settle := smoothstep(0.02,0.327,age) # 过冲后停在上台的靴印上。
	if _cue(_dock):
		audio.fx(&"squeak",-8.6,0.76)
	var stop := Vector2(34.0*sin(settle*PI),0.0) # 往右滑过一小截再纠正。
	var pose := &"floorbow2" if age<0.147 else &"floorbow3" # 屈膝缓冲。
	if age>=0.38:
		pose = &"mishap1" if callboard.feeds.torn==1 else &"floorbow4"
	actor.travel(pose,Plan.MARK+stop,202)

## 右屏真的砸了才换机。跑回台上最后三拍，镜头从 [param focus] 和 [param width] 拉向关闭的机房。
func _standby(focus: Vector2, width: float) -> void:
	var dock := _dock # 在真实乐曲中选到的最近整拍。
	var release: float = dock-callboard.feeds.FALL # 提前一拍松开吊闸。
	callboard.feeds.spare = t-release
	var open := smoothstep(release-0.082,release+0.293,t) # 镜头给出右侧柜子的完整落幅。
	var hit := 0.0 if t<dock else 1.0-smoothstep(dock,dock+0.203,t) # 落座把脚灯震亮一格。
	if _cue(release):
		callboard.feeds.cue_spare()
		audio.fx(&"latch",-8.1,0.81)
		audio.fx(&"hinge",-8.7,1.42)
	if _cue(dock):
		room.relay.jolt(1.08)
		room.stalls.buck(Plan.HINGE+Vector2(Plan.SPAN,0),0.76)
		room.impact = 0.83
		audio.fx(&"locker",-5.72,0.723)
		audio.fx(&"clack",-6.35,1.08)
	if _cue(dock+0.095):
		audio.fx(&"fuzz",-11.2,1.49)
	if _cue(dock+callboard.feeds.FALL):
		audio.fx(&"boot",-10.2,0.812)
		room.relay.jolt(0.78)
	var landing: float = dock+callboard.feeds.FALL # 重播里跌坐的那一格。
	var reveal := smoothstep(landing-0.092,landing,t) # 踩着第二声响，把左边的直播一刀切掉。
	var snap := reveal*(1.0-smoothstep(landing,landing+0.108,t)) # 推过两格再定住。
	var two_shot := focus.lerp(Vector2(939,178),open).lerp(Vector2(1064,193),reveal) # 真身站在左边，右边重播摔坐。
	var field := lerpf(width-16*open,852.0,reveal)-42.0*snap # 靴底压住画框，避开台下第一排的植物。
	var lean := (2.3-4.72*open+4.81*hit)*(1.0-reveal) # 人僵住的最后一格不要抖。
	_look(two_shot,field,lean,open*0.085*(1.0-reveal),hit*0.76+snap*0.21)
