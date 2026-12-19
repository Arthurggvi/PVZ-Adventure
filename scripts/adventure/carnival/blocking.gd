## 丑小狸的舞台调度。以 24 格时间表做有限动画，换姿、起跳、落靴与笑场各有自己的停帧。
extends RefCounted

## 乐队不同的独奏与换位。
const Rhythm := preload("res://scripts/adventure/carnival/rhythm.gd")
## 实景。
const Theatre := preload("res://scripts/adventure/carnival/theatre.gd")
## 正式脚本的短拍。
const Cues := preload("res://scripts/adventure/carnival/cues.gd")
## 叙事机位。
const Cinema := preload("res://scripts/adventure/carnival/cinema.gd")
## 实景声和观众声。
const Band := preload("res://scripts/adventure/carnival/orchestra.gd")
## 中央楼梯的承重、抬膝、伸腿、落脚。黑白两条腿各自走满四个阶段，不能镜像。
const DESCENT := [&"press_a",&"stride_b",&"swing_c",&"stride_c",
	&"press_c",&"stride_d",&"swing_a",&"stride_a"]
## 拍坏机器前向左跨一步，随后倒走回中线。横向步态与纵向走台不能共用。
const REACH := [&"walk1",&"dip1",&"walk2",&"push1",&"push2",&"walk4",&"dip2",&"walk3"]
## 奔跑半周只有六格。腾空两格，着地收腿两格，经过与蹬地各一格，鞋跟发声只打在收腿拍上。
const FLIGHT := [&"sprint1",&"sprint1",&"drive1",&"drive1",&"sprint2",&"kick1",
		&"sprint3",&"sprint3",&"drive2",&"drive2",&"sprint4",&"kick2"]
## 强音一整跳只伸一次手。两套落地分别收回黑袜腿和菱格腿，不翻转衣装。
const SKIP := [
	[&"springs1", &"skips1", &"hops2"],
	[&"springs3", &"skips3", &"hops4"],
]
## 四拍迪斯科。食指从麦克风越过脸，点亮右上方，压低扫向左下，最后一拍点观众。
const FINGER := [
	&"disco1", &"disco1", &"accent1", &"accent1", &"accent2", &"disco3", &"disco3", &"accent3",
	&"disco4", &"disco4", &"disco4", &"disco4", &"accent3", &"disco3", &"accent1", &"disco1",
	&"disco2", &"disco2", &"disco2", &"disco2", &"disco1", &"accent1", &"accent2", &"disco3",
	&"accent4", &"accent4", &"accent4", &"accent4", &"accent4", &"accent4", &"popquiz1", &"sink1",
]
## 四拍踢踏。先把重心送到支撑腿才收膝，白靴与黑靴各前踢一次，再用脚跟点地。
const CHARLESTON := [
	&"sink3", &"slide4", &"slide2", &"pocket3", &"toe1", &"tango1", &"toe2", &"staccato1",
	&"toe3", &"toe3", &"toe3", &"toe3", &"staccato2", &"toe4", &"pocket3", &"slide1",
	&"sink3", &"side4", &"side1", &"side2", &"heel1", &"tango3", &"heel2", &"staccato3",
	&"heel3", &"heel3", &"heel3", &"heel3", &"staccato4", &"heel4", &"side2", &"side4",
]
## 选择有整小节空间的切分问句。铜管鼓点给鞋底，手指与乐池的八拍问答错开。
const POINTS := [-44,-16,44,84,112,212,236]
## 同一侧连续两拍蓄力再出脚。这些小节不与大跳或翻盖相交。
const KICKS := [-24,48,76,108,164,228,260]
## 递麦的四拍。先要求台下安静，再把麦克风送到眼前，留足回应时间，冷场时笑容消失。
const OFFER := [
	&"popquiz1", &"popquiz1", &"popquiz2", &"popquiz2", &"popquiz2", &"popquiz3",
	&"popquiz3", &"popquiz3", &"popquiz4", &"dare1", &"dare1", &"dare2",
	&"dare2", &"dare2", &"dare2", &"dare2", &"dare2", &"dare2",
	&"dare3", &"dare3", &"dare3", &"dare3", &"dare3", &"dare1",
]
## 两版录音中有明确呼应空隙的小节。让出琴盖、指挥、甩门与最后的谢幕。
const RETURNS := [-48,16,56,80,104,124,160,184,208,224,240,256]
## 侧跳、交叉步转身和假递麦占用台心，离开闲场就放开机位。
var _revue := preload("res://scripts/adventure/carnival/revue.gd").new()
## 正在走的四拍手势或踢踏乐句。负千为未开演，插话结束后不能接到半段。
var _bar := -1000
## 上一次正拍落点。画面掉一格也不重复脚步声。
var _last_move := -1.0
## 舞台机位只引用本场三组物理设备。
var stage: Theatre
## 同台的字幕与过场相机。
var camera: Cinema
## 同台的现场声部。
var band: Band
## 台下上一拍的反应，供下一句主持词接住观众。角色自己领笑不算被起哄。
var echo: StringName
## 上次换片的动作帧，用来保证拍打和落足只响一次。
var _previous := -1
## 包厢应答只在手势到位后受理，逾时交回正常节目。
var calling := false
## 值为本次领唱所在小节的起拍，负千为不在领唱。不会接到半截口令。
var _offering := -1000
## 正在递话筒或收麦的手势。与电话求助无关，不影响奖惩和节目队列。
var at_mic := false
## 已有一侧观众接话。未响应留到最后一个切分再算冷场。
var _answered := false
## 上次抬腕时的拍数，用于只播一次递话筒的声音。
var _arm := -1.0
## 上一格在腾空时间表上的落点。暂停和中途插话不补播上一脚。
var _air := -1.0
## 舞步按表演节拍累计，保留小数给离地抛物线。
var _idle := 0.0
## 这次空拍里的小动作，随上个包袱改变，不消耗节目抽签的随机数。
var _routine := 0
## 已经触发音效和灯光的节拍，防止高刷重复打脚。
var _stamp := -1
## 上次跳到半空的舞步尚未落靴，插话前先收回主动跳跃。
var _dancing := false
## 只让第一次越过机关落点的一帧发声。
var _gesture := -1.0
## 全身原画的入拍位置。
var _from := Theatre.Plan.MARK.x

## 把 [param theatre]、[param camera_unit] 和 [param pit] 接到本次演出。
func setup(theatre: Theatre, camera_unit: Cinema, pit: Band) -> void:
	stage = theatre
	camera = camera_unit
	band = pit

## [param key] 控制反应声场，同时让观众先后动起来。
## [param at_host] 区分观众嘲笑主持人和主持人带头大笑，不改变观众音效。
func chorus(key: StringName, at_host := false) -> void:
	echo = &"jeered" if at_host else key
	var seconds := 2.15 # 冷场或单人反应。
	if Band.LIBRARY.has(key):
		seconds = Band.LIBRARY[key].get_length()
	elif key == &"wreath":
		seconds = 12
	stage.react(key,seconds)
	band.audience(key)

## 入拍先换机位，再换姿势；[param beat] 的事件在画面切换后才发生。
func enter(beat: Cues.Beat) -> void:
	if _dancing:
		_revue.reset()
		_close_offer()
		_air = -1.0
		_dancing = false
		_gesture = -1.0
		_stamp = -1
		_bar = -1000
		stage.height = 0.0
		stage.x = Theatre.Plan.MARK.x
	stage.relay.take = &""
	stage.relay.u = 0.0
	_previous = -1
	_idle = 0.0
	_from = stage.x
	stage.staff.answer(beat.code,beat.part)
	if not beat.shot.is_empty():
		camera.cut(beat.shot)
	if not beat.feed.is_empty():
		stage.screen.tune(beat.feed)
	if beat.pose != &"" or beat.face>=0:
		stage.cut(beat.pose if beat.pose != &"" else stage.posture,beat.face if beat.face>=0 else stage.expression)
	stage.screen.zoom = 1.0
	stage.screen.accent = false
	if beat.trigger.is_valid():
		beat.trigger.call()

## [param beat] 是当前演出项，[param time] 为拍内秒，[param duration] 为实际 take 或默剧时长。
## 动画根据重音分格；单个画格漏采时，落靴等关键声音也只补齐一次。
func sample(beat: Cues.Beat, time: float, duration: float) -> void:
	var u := clampf(time/maxf(0.001,duration),0,1) # 整句的语义位置。
	var frame := floori(time*24.0) # 跑跳按固定曝光，音频长短只影响入跑点。
	var motion := beat.motion # 同一台词允许不同录音时长。
	match motion:
		&"reveal":
			camera.title = 1.0-smoothstep(0,0.35,u)
			stage.aperture = smoothstep(0.11,1.0,u)
			stage.light = 0.42+0.75*stage.aperture
			if _crossed(4,frame):
				band.fx(&"curtain")
		&"walk":
			frame = floori(48.0*u)
			_strut(frame)
		&"vault":
			_leap(u,frame)
		&"downbeat",&"drive":
			if band.needle.sheet!=null:
				idle(0.0)
		&"intro":
			if _previous<0:
				chorus(&"ovation")
			if u>0.82:
				stage.cut(&"point",5)
			elif u>0.64:
				stage.cut(&"welcome",3)
			elif u>0.29:
				stage.cut(&"broadway",3)
			elif u>0.12:
				stage.cut(&"gather",1)
		&"taunt":
			if u>0.76:
				stage.cut(&"hair",5)
			elif u>0.35:
				stage.cut(&"accuse",2)
		&"guest":
			if u>0.89:
				stage.cut(&"accuse",0)
			elif u>0.51:
				stage.cut(&"point",3)
		&"lost":
			if u>0.42:
				stage.cut(&"script",8)
			elif u>0.26:
				stage.cut(&"shock",7)
			stage.screen.zoom = 1.17 if u>0.42 else 1.0
			if beat.code==&"O00" and u>0.51 and stage.screen.guest_card==&"named":
				stage.screen.guest_card = &"missing"
				stage.react(&"silence",1.27)
				camera.cut(&"credit")
				band.fx(&"ratchet",-6.0,1.27)
		&"pivot":
			if u>0.69:
				stage.cut(&"hair",4)
			elif u>0.36:
				stage.cut(&"left",14)
		&"glance":
			if u>0.68:
				stage.cut(&"host",0)
			elif u>0.27:
				stage.cut(&"left",2)
		&"snicker":
			if u>0.43:
				stage.cut(&"snigger",2)
		&"howl":
			if _previous<0:
				chorus(&"laugh")
			if u>0.84:
				stage.cut(&"hair",1)
			elif u>0.54:
				stage.cut(&"buckle",6)
			elif u>0.12:
				stage.cut(&"roar",6)
		&"choke":
			if u>0.82:
				stage.cut(&"live_mic",14)
			elif u>0.61:
				stage.cut(&"cover",13)
			elif u>0.34:
				stage.cut(&"buckle",6)
		&"resent":
			if u>0.52:
				stage.cut(&"lift",9)
		&"sob":
			if u>0.69:
				stage.cut(&"cackle",28)
			elif u>0.51:
				stage.cut(&"peep",27)
			elif u>0.22:
				stage.cut(&"wipe",11)
		&"plead":
			if u>0.89:
				stage.cut(&"host",14)
			elif u>0.42:
				stage.cut(&"cover",11)
		&"strain":
			if u>0.67:
				stage.cut(&"snap",10)
			elif u>0.38:
				stage.cut(&"lift",9)
		&"stomp":
			_stomp(frame)
		&"angry":
			if u>0.64:
				stage.cut(&"snap",10)
			elif u>0.23:
				stage.cut(&"accuse",9)
		&"closer":
			stage.screen.zoom = 1.32
		&"closest":
			stage.screen.zoom = 1.86
		&"slap":
			_whack(frame)
		&"pick":
			if u>0.80:
				stage.cut(&"left",2)
			elif u>0.54:
				stage.cut(&"script",0)
		&"blind":
			if u>0.62:
				stage.cut(&"tie",15)
			elif u>0.41:
				stage.cut(&"mask",15)
		&"scold":
			if u>0.28 and u<0.45:
				stage.cut(&"mask",15)
			elif u>0.45:
				stage.cut(&"listen",29)
		&"rummage":
			if u>0.81:
				stage.cut(&"magic",3)
			elif u>0.21:
				stage.cut(&"search_hat",8)
		&"hoist":
			if u>0.70:
				stage.cut(&"heave",9)
			elif u>0.27:
				stage.cut(&"trophy",3)
		&"bouquet":
			if u>0.63:
				stage.cut(&"rose",5)
		&"pass":
			if frame>7:
				stage.cut(&"point",3)
		&"humming":
			if u>0.86:
				stage.cut(&"collar",2)
			elif u>0.54:
				stage.cut(&"hum",1)
			elif u>0.36:
				stage.cut(&"hair",1)
		&"cast":
			if frame<4:
				stage.cut(&"windup",15)
			else:
				stage.cut(&"throw",15)
			if _crossed(4,frame):
				band.fx(&"swish")
		&"bow":
			if frame<6:
				stage.cut(&"salute",1)
			elif frame<10:
				stage.cut(&"bend",1)
			elif u<0.79:
				stage.cut(&"bow",1)
			elif u<0.87:
				stage.cut(&"bend",1)
			else:
				stage.cut(&"salute",5)
		&"hide":
			if u>0.79:
				stage.cut(&"right",8)
			elif u>0.43:
				stage.cut(&"back",14)
		&"run":
			_flee(time,duration,frame)
		&"blackout":
			if camera.chapter==Cinema.MIDNIGHT:
				if _previous<0:
					camera.cut(&"title",1.12)
				camera.title = smoothstep(0.84,1.0,u)
			stage.light = 1.0-smoothstep(0.1,0.82,u)
			stage.aperture = 1.0-smoothstep(0,1,u)
		&"sealed":
			# 最后一钉已全黑，等尾响自然消失再把画面交给结算。
			camera.black = 1.0
		&"night":
			if u>0.68:
				stage.cut(&"welcome",6)
			elif u>0.36:
				stage.cut(&"magic",3)
		&"retch":
			# 一格往上缩，接着压低捂嘴。最后一句末尾就切黑，不给第三次反应。
			stage.screen.zoom = 0.93 if frame<3 else (1.09 if frame<7 else 0.99)
		&"retake":
			if _previous<0:
				stage.screen.glitch = 0.46
				band.fx(&"zap")
			stage.screen.zoom = 1.08 if u<0.33 else 1.29
	stage.screen.accent = _emphasis(beat,u,frame)
	_previous = frame

## [param beat] 的重音在 [param u] 归一对白位置或 [param frame] 实际拍点出现。
## 换颌只做在笑声、假哭和彻底失态处，单个字的开口不能触发一张新脸。
func _emphasis(beat: Cues.Beat, u: float, frame: int) -> bool:
	if beat.code==&"W03":
		return u>=0.41 # 开口后硬切，不给她收起表情的机会。
	if beat.code==&"RE07":
		return u>0.32 and u<0.69
	if stage.expression==6 and beat.motion==&"howl":
		return u>=0.38 and u<0.67
	if stage.expression==10 and beat.motion==&"stomp":
		return frame>=16 and frame<24
	# 惊讶和生气的普通说话姿势保留眼神和口型，重画的变脸只给有落点的反应。
	return false

## [param target] 被 [param now] 首次越过时返回真，防止低帧率错过台口音效。
func _crossed(target: int, now: int) -> bool:
	return _previous<target and now>=target

## [param frame] 对应六次踏阶。每步八个曝光格。脚尖跨过下一级之前，重心仍留在原处。
func _strut(frame: int) -> void:
	var marker := clampi(frame,0,47) # 最后落靴留到起跳，不在换拍前倒退一级。
	var stair := floori(marker/8.0) # 六拍六步，由高向低。
	var tick := marker%8 # 承重两格，抬膝两格，向下伸腿一格，落台三格。
	var phase := 0 if tick<2 else (1 if tick<4 else (2 if tick<5 else 3)) # 中间画一闪而过。
	stage.x = Theatre.Plan.MARK.x
	stage.tread = Theatre.Plan.STEPS[stair+(1 if phase==3 else 0)]
	stage.height = 0.0
	stage.cut(DESCENT[(stair%2)*4+phase],0)
	if _crossed(8*stair,frame):
		band.fx(&"step",-8.0+stair,1.07-0.022*stair)

## [param u] 为整跳进度，[param frame] 是动画格。蓄力、拔身、抛物线滞空、压低落地。
func _leap(u: float, frame: int) -> void:
	if _crossed(10,frame):
		# 越过抛物线顶点才压低镜头，起跳时留出帽尖，落下时给靴底和台口留出净空。
		camera.cut(&"pedestal",0.33)
	stage.x = Theatre.Plan.MARK.x
	stage.tread = lerpf(Theatre.Plan.STEPS[-1],Theatre.Plan.MARK.y,smoothstep(0.17,0.6666667,u))
	if u<0.17:
		stage.height = 0.0
		stage.cut(&"crouch",1)
	elif u<0.6666667:
		var air := (u-0.17)/0.4966667 # 抛物线的标准时间。
		stage.height = 198.0*air*(1.0-air)
		stage.cut(&"rise" if air<0.28 else &"leap",3)
		if _previous<4 and frame>=4:
			band.fx(&"swish",-7)
	else:
		if stage.height>0:
			band.fx(&"boot",-3)
			stage.impact = 1
			stage.flash = 0.18
		stage.height = 0
		stage.cut(&"land" if u<0.91 else &"host",5)

## [param frame] 里的双跺脚不是循环动作，第一脚试探、第二脚连同表情爆发。
func _stomp(frame: int) -> void:
	if frame<5:
		stage.cut(&"lift",9)
	elif frame<12:
		stage.cut(&"stamp",10)
	elif frame<16:
		stage.cut(&"lift",9)
	elif frame<25:
		stage.cut(&"stamp",10)
	else:
		stage.cut(&"snap",10)
	if _crossed(5,frame) or _crossed(16,frame):
		band.fx(&"boot",-1.5,0.92)
		stage.impact = 1.0
		stage.flash = 0.14

## 按 [param frame] 让掌根接触机壳，拍打发生后才准许重抽。
func _whack(frame: int) -> void:
	var rim := Theatre.Plan.HINGE.x-Theatre.Plan.SPAN+Theatre.Plan.GLASS.x+Theatre.Plan.RUNOUT+78.0 # 掌根拍在机箱右翼，双足均在圆台上。
	if frame<6:
		var cel := mini(3,floori(frame*0.67)) # 一个短促的侧步。
		stage.x = lerpf(_from,rim,[0.0,0.25,0.69,0.89][cel])
		stage.cut(REACH[cel],9)
	elif frame<15:
		stage.x = rim
		stage.cut(&"slap",10)
	elif frame<23:
		var back := floori((frame-15)/2.0) # 回头瞪一眼还在抽的机器。
		stage.x = lerpf(rim,Theatre.Plan.MARK.x,[0.06,0.35,0.69,0.88][back])
		stage.cut(REACH[4+back],9)
	else:
		stage.x = Theatre.Plan.MARK.x
		stage.cut(&"lift",9)
	if _crossed(6,frame):
		stage.slap()
		band.fx(&"boot")
		band.fx(&"zap")

## [param time] 和 [param duration] 是本次致辞已过去的秒数和全长。负数为没开跑，0.45 为穿过屏面。
## 机位和台上演员共用这个公式，即使配音加长也会在最后一段才拔腿。
static func pursuit(time: float, duration: float) -> float:
	var interval := maxf(0.001,minf(duration*0.943,2.642)) # 为最后一声留下真实跑步时间。
	return 1.0-(duration-time)/interval

## [param time] 与 [param duration] 决定逃跑起点，[param frame] 负责停格和交替落脚。
func _flee(time: float, duration: float, frame: int) -> void:
	var u := pursuit(time,duration) # 从侧跑到钻进电视柜为止，后半程交给跟拍机。
	var takeoff := duration-minf(duration*0.943,2.642) # 侧身、点头各有一小拍。
	if u<0.0:
		stage.cut(&"turn" if time>takeoff*0.54 else &"salute",14 if time<takeoff*0.58 else 9)
		return
	if u>=0.45:
		stage.player.hide()
		stage.height = 0.0
		return
	var start := floori(takeoff*24.0) # 对齐离场原画的首格。
	var cel := maxi(0,frame-start) # 前半周伸左腿，后半周换另一只脚。
	var step := cel%6 # 每半周的一次落脚。
	var turn := u/0.45 # 快到右柜时加速。
	var breach := Theatre.Plan.monitor(1,Vector2(0.5,0.916)) # 让前台最后一步和屏内的靴子落在同一位置。
	var jump := smoothstep(0.653,0.942,turn) # 离开台面朝柜里钻。
	stage.x = lerpf(Theatre.Plan.MARK.x,breach.x,turn*0.636+turn*turn*0.364)
	stage.tread = Theatre.Plan.MARK.y+14.0*smoothstep(925,988,stage.x)
	stage.height = lerpf([13.0,19.0,0.0,0.0,0.0,2.0][step],stage.tread-breach.y,jump)+32*sin(jump*PI)
	stage.cut(FLIGHT[cel%12] if turn<0.812 else &"sprint1",10)
	var previous_cel := maxi(-1,_previous-start) # 迟到的帧也要保住落脚声。
	if turn<0.788 and floori((cel-2)/6.0)>floori((previous_cel-2)/6.0):
		band.fx(&"step",-3,1.25)

## 根据 [param last] 的落幕和现场反应选下一段无声动作。不给空拍排台词，也不抹掉闲聊所需的回声。
func settle(last: StringName) -> void:
	_revue.reset()
	_idle = 0.0
	if last in [&"opening",&"after_hours"]:
		_routine = 0 if not stage.late else 1
		return
	var next := 0 # 决定下一次回台先看哪侧观众，嘘声后给一小节浅蹲。
	if echo in [&"jeered",&"boo",&"cough"]:
		next = 3
	elif last in [&"award",&"memorial",&"reunion",&"knife"] or echo==&"laugh":
		next = 1
	elif last==&"chat" or echo in [&"ovation",&"clap"]:
		next = 2
	_routine = next if next!=_routine else (next+1)%4

## [param dt] 用来在选卡景独立计时。[param window] 给出下一节目开始前的剩余秒数。
## 有唱片就直接读当地拍号。任何速度都能从同一条原画弧线进入，灯光和脚步不会积累偏差。
func idle(dt: float, window := INF) -> void:
	if not stage.player.visible:
		return
	_dancing = true
	var dance := stage.music # 先标记舞者在场，灯架才会给她让路。
	dance.dancing = true
	var needle := band.needle # 只读主播放器的拍表。
	if needle.sheet!=null:
		_idle = fposmod(needle.beat,16.0)
	else:
		_idle = fposmod(_idle+dt*(2.2 if stage.late else 2.08),16.0)
	var step := floori(_idle) # 一轮四个小节。
	var awake := stage.aperture>0.99 and not stage._standby and not band.muted # 选卡景保留无声的身体节奏。
	var free := awake and stage.screen.channel in [&"live",&"late"] and stage.relay.take.is_empty() # 剪辑接管时不拉出乐池。
	stage.relay.beat = _idle
	stage.relay.foil = (_routine+floori(_idle/8.0))%2==1
	stage.x = Theatre.Plan.MARK.x
	stage.height = 0.0
	var room := _gesture>=0.0 or window>=3.78 # 一次指挥至少留出八拍。
	if free and room and dance.duet(needle):
		_revue.reset()
		_close_offer()
		_air = -1.0
		_conduct(dance.jazz)
		return
	_gesture = -1.0
	if free:
		match dance.swing_doors(window):
			&"hinge": band.fx(&"hinge",-17.4,0.91)
			&"turn": band.fx(&"turn",-14.7,1.32)
	if step!=_stamp and (needle.sheet==null or needle.struck):
		_stamp = step
		var strength := 0.17 if step%2==0 else 0.085 # 低鼓让机框轻响，侧步的力量留给靴跟。
		if dance.live and dance.bar in Rhythm.DOWN and dance.step==dance.bar:
			strength = 0.89
		stage.relay.jolt(strength*(0.39+0.82*dance.breadth))
	if free and dance.live and _call_back(dance,window):
		_air = -1.0
		return
	_close_offer()
	if dance.live and dance.figure==Rhythm.Figure.BOW:
		_air = -1.0
		_rest(dance)
		return
	if dance.live and dance.bar in Rhythm.DOWN and dance.elapsed<2.0:
		_bounce(dance,awake)
		return
	_air = -1.0
	if dance.live and dance.caesura:
		# 过门收住双脚。眼睛先睁开看台下，鼓滚到最后半拍才蹲下等起跳。
		var until := 4.0-fposmod(_idle,4.0) # 尾句都在完整小节上收束。
		stage.cut(&"lock4" if until>0.6 else (&"sink2" if until>0.29 else &"sink4"),2)
		return
	if free and dance.live and _solo(dance,window):
		return
	_bar = -1000
	if (free and dance.live) or (stage._standby and not dance.live):
		if _revue.play(stage,band,dance.beat if dance.live else _idle,window):
			# 假递麦不点包厢应答灯，也不能误把这个时机交给扔番茄的观众。
			at_mic = dance.shot in [&"feint",&"gotcha"]
			return
	else:
		_revue.reset()
	var quiet := not dance.live or dance.figure in [Rhythm.Figure.REST,Rhythm.Figure.ROLL] # 弱奏和选卡把两拍换重心舒展开到四拍。
	var easy := quiet or (_routine==3 and not stage.late and step<4) # 刚吃过倒彩，先维持一小节假笑。
	stage.cut(stage.player.groove(_idle,easy),2 if easy else 5)

## [param music] 给出完整的小节，[param window] 是下一节目的剩余秒数。
## 只从第一拍进入，跳过的节拍不会补响。返回真表示本小节的身体和追光都由这里指挥。
func _solo(music: Rhythm, window: float) -> bool:
	var start := floori(music.beat*0.25)*4 # 回环后允许重演同一乐句。
	var feet := start in KICKS # 选一段完整动作，手足不交叉剪辑。
	if not feet and start not in POINTS:
		return false
	var t := music.beat-start # 两首曲子同拍号，鼓点间的时长分别跟自己的录音。
	if start!=_bar:
		if t>0.24 or window<1.9 or stage.relay.on_set:
			return false
		_bar = start
		_last_move = -1.0
	var cell := mini(31,floori(t*8.0)) # 两次冲击都在整拍，留半拍看清轮廓。
	if feet:
		stage.cut(CHARLESTON[cell],5)
		music.shot = &"shoes"
		# 机身切到低角度，光柱先移到借力的一侧，出脚时跟着扣回鞋底。
		var mark := 800.0+142.0*sin(t*PI) # 反复偏移只作用在落点，主舞台中线不动。
		music.aim = music.aim.lerp(Vector2(mark-64,mark+64),0.73)
		if (_last_move<1.0 and t>=1.0) or (_last_move<3.0 and t>=3.0):
			band.fx(&"swish",-16.0,1.38 if t<2.0 else 1.26)
			stage.relay.jolt(0.65)
		if (_last_move<1.625 and t>=1.625) or (_last_move<3.625 and t>=3.625):
			band.fx(&"step",-12.8,1.04 if t<2.0 else 0.94)
			stage.relay.jolt(0.29)
	else:
		stage.cut(FINGER[cell],5)
		music.shot = &"point"
		# 两边追光跟着手指，最后一指落在观众眼前，光束收回主持台。
		var lift := smoothstep(0.49,1.0,t)-smoothstep(1.44,2.0,t) # 向右上伸到头。
		var sweep := smoothstep(1.65,2.0,t)-smoothstep(2.42,2.91,t) # 手背掠向左下。
		var focus := 800.0+196.0*lift-179.0*sweep # 身体不必跟着抡。
		music.aim = music.aim.lerp(Vector2(focus-25,focus+25),0.92*smoothstep(0.0,0.72,t)*(1.0-smoothstep(3.6,4.0,t)))
		if _last_move<1.0 and t>=1.0:
			band.fx(&"swish",-17.2,1.58)
			stage.relay.jolt(0.43)
		elif _last_move<2.0 and t>=2.0:
			band.fx(&"step",-16.1,0.85)
		elif _last_move<3.0 and t>=3.0:
			band.fx(&"tapglass",-13.4,1.22)
			stage.relay.jolt(0.76)
	_last_move = t
	return true

## [param dance] 的起音延续两拍，手臂一口气指向同一个方向。脚落在第二拍，余下的时间给膝盖吃力。
## [param audible] 为假只走表，不在拉幕或静音时播放鞋跟。
func _bounce(dance: Rhythm, audible: bool) -> void:
	var t := dance.elapsed # 起跳、滞空、触地都从同一位置计，不受渲染帧率影响。
	var kind := 1 if dance.bar in [0,64,152,216] else 0 # 全程只收一条腿。
	var poses: Array = SKIP[kind] # 同一只手由耳边伸直，再收回耳边。
	if t<1.0:
		var peak := 67.0 if stage.late else 56.0 # 舞台坐标像素，帽尖和上拱留一点距离。
		stage.height = peak*4.0*t*(1.0-t)
		var frame := 0 if t<0.135 or t>=0.896 else (1 if t<0.287 or t>=0.773 else 2) # 伸直手和抬膝占住整个顶点。
		stage.cut(poses[frame],5)
		if audible and _air<0.0 and t<0.16:
			band.fx(&"swish",-17.0,1.24)
	elif t<1.28:
		stage.cut(&"pocket2",3)
	elif t<1.46:
		stage.cut(&"sink3",3)
	elif t<1.61:
		stage.cut(&"sink2",3)
	else:
		stage.cut(&"sink1",3)
	if t>=1.0 and _air>=0.0 and _air<1.0:
		stage.relay.jolt(0.5)
		if audible:
			band.fx(&"boot",-12.2,1.07)
	_air = t

## [param music] 给出所在小节。[param window] 小于整段时长不启动新动作。返回真时独占这四拍。
func _call_back(music: Rhythm, window: float) -> bool:
	var start := floori(music.beat*0.25)*4 # 同一小节只能受理一次。
	var t := music.beat-start # 拍内时间允许跨过一两个漏帧。
	if start not in RETURNS:
		return false
	if _offering!=start:
		if window<2.07 or t>0.35 or stage.relay.on_set:
			return false
		_offering = start
		_arm = -1.0
		_answered = false
		at_mic = true
	var cell := mini(23,floori(t*6.0)) # 指头举起后给出两拍半，冷场留足五格才收麦。
	calling = cell>=3 and cell<18 and not _answered
	var pose: StringName = OFFER[cell] # 摆臂过程完整保留，伸出大话筒后才见分晓。
	if _answered and pose in [&"dare2",&"dare3"]:
		pose = &"dare4"
	stage.cut(pose,1 if _answered else (2 if cell<18 else 4))
	music.shot = &"answer"
	if _arm<1.62 and t>=1.62:
		band.fx(&"swish",-18.0,1.71)
	if _arm<3.0 and cell>=18 and not _answered and not band.seats.playing:
		stage.stalls.stare(0.94)
		band.fx(&"cough",-12.0,1.04)
	_arm = t
	return true

## [param point] 是经过银麦的空闲手势。只触发无词调侃，真正递麦时仍由包厢接话。
func near_mic(point: Vector2) -> void:
	if at_mic and stage.music.shot==&"feint":
		_revue.tempt(point)

## [param side] 为玩家按下的那侧包厢。接话只改变这次无词表演，不覆盖节目记忆或占用扔番茄的名额。
func join_in(side: int) -> void:
	if not calling or side==0:
		return
	calling = false
	_answered = true
	stage.stalls.snapshot(side)
	stage.relay.jolt(0.72)
	stage.react(&"clap",1.63)
	band.fx(&"clap",-9.0,1.046 if side>0 else 0.965)

## 插话打断、交接主持或返场时，包厢不能保留之前的热区。
func _close_offer() -> void:
	_offering = -1000
	at_mic = false
	calling = false
	_answered = false

## [param music] 的铜管三次吐音分别鞠躬、邀掌、赖着不走。同音的长尾留给她挑眉。
func _rest(music: Rhythm) -> void:
	var t := fposmod(music.elapsed,4.0) # 四拍内一记同音，急动之后留三拍表演停顿。
	var index := floori(music.elapsed*0.25) # 尾奏依次切向不同一边。
	if t<0.26:
		stage.cut(&"land" if index==0 else &"gather",5)
	elif t<0.51:
		stage.cut(&"bend" if index==0 else &"sweep3",3)
	elif t<2.43:
		stage.cut([&"bow",&"broadway",&"accuse"][index%3],[1,6,5][index%3])
	elif t<3.49:
		stage.cut([&"bend",&"squint",&"snigger"][index%3],2)
	else:
		stage.cut(&"lock4",5)

## [param t] 从预备拍开始计。抬手、炸场、左右点奏、抛棒、捞棒、跃起、谢幕八拍。
## 棒在空中的一拍交给台口道具画，起落以谱面为准，避免帧率变化使棍子和手错开。
func _conduct(t: float) -> void:
	if t<_gesture:
		_gesture = -1.0
	if _gesture<0.39 and t>=0.39:
		band.fx(&"counterweight",-13.6)
	elif _gesture<1.0 and t>=1.0:
		stage.relay.jolt(1.0)
		band.fx(&"step",-13.5,0.903)
	elif _gesture<4.08 and t>=4.08:
		band.fx(&"twirl",-14.0)
	elif _gesture<7.0 and t>=7.0:
		stage.relay.jolt(0.71)
		band.fx(&"step",-11.5,1.052)
	elif _gesture<7.14 and t>=7.14:
		band.fx(&"lidfall",-14.9)
	_gesture = t
	if t<0.32:
		stage.cut(&"swish1",2)
	elif t<0.78:
		stage.cut(&"swish2",1)
	elif t<1.0 or (t>5.69 and t<6.0):
		stage.cut(&"swish3",2)
	elif t<1.67:
		stage.cut(&"swish4",5)
	elif t<2.34:
		stage.cut(&"swingto1",6)
	elif t<2.61:
		stage.cut(&"swish2",1)
	elif t<3.54:
		stage.cut(&"swingto2",5)
	elif t<4.08:
		stage.cut(&"cadence1",2)
	elif t<5.04:
		stage.cut(&"cadence2",3)
	elif t<6.0:
		stage.cut(&"cadence3",6)
	elif t<7.0:
		var up := t-6.0 # 两只靴子都离开台面，落地的一格再切换重心。
		stage.height = 84.0*4.0*up*(1.0-up)
		stage.cut(&"swingto3",6)
	elif t<7.29:
		stage.cut(&"swish4",5)
	elif t<7.86:
		stage.cut(&"cadence4",1)
	else:
		stage.cut(&"swish1",2)
