## 过场剪辑台。催场只换拍，不积攒计时器。音轨若有实际录音，跟随本段的发音游标走。
extends RefCounted

## 台口、演员和灯控。
const Theatre := preload("res://scripts/adventure/carnival/theatre.gd")
## 真实相机、画幅和字幕。
const Cinema := preload("res://scripts/adventure/carnival/cinema.gd")
## 音效在视觉节点的第一次过零时播放。
const Band := preload("res://scripts/adventure/carnival/orchestra.gd")
## 对白也可从长录音切段，字幕和取景都读同一轴。
const Prompter := preload("res://scripts/adventure/carnival/prompter.gd")
## 舞台引用不延长战斗节点的生存期。
var stage: Theatre
## 当前战斗的真机位和主观原画机位。
var camera: Cinema
## 音响座席，静音预演不读麦克风。
var pit: Band
## 每次持麦只听一次玩家点按。
var interrupted := false
## 最近一次在台上的脚点，用于把镜头对准真实踏板。
var _foot := Theatre.Plan.MARK
## 当段的格号与时间位置。24 格摄影表，不按显示帧率跳动画。
var _frame := 0
## 上一格，负数为刚接过这一条。
var _last := -1
## 归一时间。和对白有关的手势可以跟随未来干音伸缩。
var _u := 0.0
## 在连续滚动中记录镜头越过了哪个动作点。
var _prev := -1.0
## 当前拍的实际时间，单位秒。
var _age := 0.0

## [param house] 不能在剪辑中重建。[param film] 管理过场可见性，[param band] 借用战斗的声道。
func setup(house: Theatre, film: Cinema, band: Band) -> void:
	stage = house
	camera = film
	pit = band

## 由过场总控在每一拍开始时调用。禁止上一段的橡皮嘴和镜头倾角污染下一段。
func cut() -> void:
	_last = -1
	_prev = -1.0
	interrupted = false
	camera.keys.close()
	stage.loge.hide()
	stage.room.orbit = Vector3.ZERO
	stage.relay.fold = 0.0
	camera.clean_gate()
	stage.strip.clear()

## [param point] 是摄影机画幅中的手指位置。仅在递麦镜头敲响麦克风，返回这一击有没有被她听见。
func tap(point: Vector2) -> bool:
	if interrupted or not camera.plate.visible:
		return false
	if camera.plate._cel not in [&"sayit",&"deadmic",&"yourturn"]:
		return false
	if ((point-Vector2(338,840))/Vector2(478,390)).length()>1.0:
		return false
	interrupted = true
	pit.fx(&"tap_mic",-2.8)
	stage.slap()
	return true

## [param text] 是当前录音段，[param motion] 是无词镜头的动作编号，[param seconds] 为段内实秒。
## 调用在舞台走位之后，保留落脚与追光。这里不调战斗、不创建另一份时钟。
func expose(text: Prompter, motion: StringName, seconds: float) -> void:
	_age = seconds
	_frame = floori(seconds*24.0)
	_u = clampf(seconds/maxf(text.duration,0.001),0.0,1.0)
	_foot = Vector2(stage.x,stage.tread)
	stage.relay.u = _u
	camera.clean_gate()
	_shoot(text,motion)
	_last = _frame
	_prev = _u

## 各场共用按格驱动的放映机。[param text] 为实时时码与台词，[param motion] 为场记指定的动作。
func _shoot(text: Prompter, motion: StringName) -> void:
	if motion in [&"lid",&"crest",&"reveal",&"walk",&"vault"]:
		_entrance(motion)
	elif motion==&"ivory":
		var needle := pit.needle # 原声的最后一组音符，尾部从轮指转为三连音。
		var t := 8.0+needle.beat if needle.sheet!=null else 8.0*_u # 无设备排演也能走完全程。
		camera.gap = 82.0+34.0*smoothstep(6.8,7.75,t)
		camera.keys.pose(t)
		if _hit(7.32/8.0):
			pit.fx(&"chomp",-7.6,0.698)
		if _hit(0.988):
			camera.black = 1.0
	elif motion==&"downbeat":
		_downbeat()
	elif text.line in [&"O00",&"O01",&"O02",&"O03"]:
		_welcome(text)

## 第一次踩响底鼓，看到整座舞台。这四拍收回片门之前不插战况解说。
func _downbeat() -> void:
	camera.black = 0.0
	var first := 1.0-smoothstep(0.0,0.22,_u) # 从眼睛贴脸退到剧场的横断面。
	var close := pit.needle.phase # 其余三拍的大幅舞步保留画面位置。
	stage.relay.take = &"hunt" if _u<0.50 else &"parade"
	camera.gap = 103.0-85.0*first
	stage.room.orbit = Vector3(-0.16,0.066,-0.26)*first
	stage.relay.fold = 0.143*first
	camera.aim = Vector3(800,217-31*first,1427.0-first*630.0-36.0*exp(-8.0*close))
	camera.dutch(-5.2*first,0.57*first,0.65*first,first)
	if _hit(0.0):
		stage.impact = 1.0
		stage.flash = 0.18
		stage.react(&"ovation",1.83)
		pit.fx(&"boot",-6.7,0.83)

## [param mark] 是声明在台词内的停顿。快进一小段仍补齐当前拍内的关键声。
func _hit(mark: float) -> bool:
	return _prev<mark and _u>=mark

## [param motion] 包括试探棺盖、打出片名、拉幕、踏步和扑镜五个动作。
func _entrance(motion: StringName) -> void:
	match motion:
		&"lid":
			camera.title = 0.0
			camera.black = 0.0
			if _hit(0.0):
				pit.fx(&"knock",-3)
				pit.fx(&"underwood",-12.2)
			var wedge := smoothstep(0.23,0.88,_u) # 木板抽开第一道细缝。
			camera.plate.look = Vector2(11-20*wedge,0)
			camera.plate.expose(&"check",Vector2(0.5,0.465),Vector3(1.28,-0.04,0.57),0,_frame)
			camera.plate.lid(-0.027+0.148*wedge,0.017+0.054*wedge,0.0)
		&"crest":
			stage.relay.take = &"hunt"
			camera.title = 1.0
			camera.gap = 73.0+32.0*smoothstep(0.12,0.49,_u)
			camera.name_time = _age
			if _hit(0.0):
				pit.fx(&"stamp",-4.0)
		&"reveal":
			camera.name_time = 1.22+_age
			stage.relay.take = &"hunt" if _u>=0.51 and _u<0.922 else (&"shut" if _u<0.51 else &"peep")
			if not stage.late:
				_boxes()
			if _u>0.12 and _u<0.82:
				var lift := sin(PI*(_u-0.12)/0.70) # 开帘中央的反弧。
				camera.dutch(2.4*lift,0.31*lift,-0.38*lift)
		&"walk":
			var stair := floori(_u*6.0) # 一步八格，镜头踩着脚步切。
			match stair:
				0,1:
					stage.room.orbit = Vector3(-0.27+_u*1.06,-0.137+_u*0.35,-0.19)
					camera.aim = Vector3(800,_foot.y-61,441-42*_u)
					camera.dutch(-6.0+4.6*_u,0.32,0.68)
					stage.relay.take = &"peep"
				2:
					stage.room.orbit = Vector3(0.196,-0.117,-0.21)
					camera.aim = Vector3(800,_foot.y-22,201)
					camera.dutch(9,0.08,-0.33)
				3:
					stage.relay.take = &"hunt"
					stage.room.orbit = Vector3(-0.34+(_u-0.5)*0.95,-0.08,0.09)
					camera.aim = Vector3(800,_foot.y-82,1168)
					camera.dutch(0.0,0.71,-0.54)
				_:
					stage.relay.take = &"aside"
					stage.room.orbit = Vector3(0.185-(_u-0.67)*0.57,0.042,-0.105)
					camera.aim = Vector3(800,_foot.y-79,659-449*(_u-0.67))
					camera.dutch(1.4-8.0*_u,0.45,0.24)
		&"vault":
			_kick()

## 开幕先从侧面穿过包厢。第二拍的反光要有一次停格，随后镜片和银幕的两只眼睛在切点交换。
func _boxes() -> void:
	var u := _u # 镜头先走到望远镜跟前，停四格，再从后排荡出去。
	if u>=0.41 and u<0.47:
		u = lerpf(0.41,0.446,smoothstep(0.41,0.47,_u))
	elif u>=0.47 and u<0.54:
		u = 0.446
	elif u>=0.54:
		u = lerpf(0.446,1.0,clampf((_u-0.54)/0.46,0,1))
	var wing := 1.0-smoothstep(0.27,0.97,u) # 横移时先看到实物后盖，再从近侧机箱擦入中轴。
	stage.room.orbit = Vector3(0.47*wing,-0.119*wing,-0.176*wing)
	stage.loge.glance(stage.room,_u)
	if _hit(0.38):
		pit.fx(&"glasses",-7.1)
	stage.relay.fold = 0.24*wing
	camera.aim = Vector3(800-70*wing,192-32*wing,1268-377*wing)

## 三幅分别画过透视和重心的扑镜，镜底菱形在下一格接落下的实靴。
func _kick() -> void:
	var gate := camera.plate # 保持声画都依同一次跃起，不重复触发。
	stage.relay.take = &"hunt"
	if _hit(0.24):
		pit.fx(&"swoop",-3.5)
	if _u<0.21:
		stage.room.orbit = Vector3(-0.011,0.038,-0.126)
		camera.aim = Vector3(800,248,451)
		camera.dutch(0,0.22,-0.21)
	elif _u<0.6666667:
		var k := clampf((_u-0.21)/0.4566667,0,1) # 髋先收后弹，镜头向鞋底转换。
		camera.gap = 96.0-94.0*smoothstep(0.12,0.75,k)
		if k<0.27:
			gate.expose(&"vault",Vector2(0.506,0.488),Vector3(1.17+0.99*k,0.03,0.39),0,_frame)
		elif k<0.46:
			gate.expose(&"fist",Vector2(0.52,0.491),Vector3(1.08+0.76*(k-0.27),-0.028,0.33),0,_frame)
		else:
			var fall := smoothstep(0.655,0.959,k) # 先给完整姿势停格，再把鞋底往镜头里搡。
			var pan := Vector2(0.507,0.461).lerp(Vector2(0.803,0.496),smoothstep(0.0,0.61,fall)) # 鞋底的菱形坐标。
			gate.expose(&"impact",pan,Vector3(1.084+15.2*fall*fall,-0.094*fall,0.18+0.78*fall),0,_frame)
		gate.burst(0.6,0.4+0.54*k,1.0 if k>0.947 else 0.0)
	else:
		var hit := 1.0-smoothstep(0.6666667,1.0,_u) # 落靴后抽回舞台全景。
		camera.gap = 115.0-43.0*hit
		if _hit(0.6666667):
			stage.relay.jolt(1.4)
			pit.fx(&"stamp",-3.5,0.79)
		stage.room.orbit = Vector3(0.09*hit,-0.054*hit,-0.21*hit)
		camera.aim = Vector3(800,214+21*hit,1244-233*hit*hit)
		camera.dutch(-2.4*hit,0.75*hit,-0.31,hit)

## [param text] 当前的语音键。不同于镜头变焦的画面冲击以音节或停顿定位。
func _welcome(text: Prompter) -> void:
	match text.key:
		&"O03_01",&"O03_02",&"O03_03":
			_wake_up(text.key)
		&"O00_01":
			if _u<0.21:
				stage.relay.take = &"double"
				camera.aim = Vector3(800,197,1222)
				camera.dutch(4.1,0.38,-0.78)
			elif _u<0.43:
				stage.relay.take = &"jab"
				camera.aim = Vector3(800,214,762)
				camera.dutch(-8,0.68,0.48)
			elif _u<0.76:
				stage.relay.take = &"aside"
				camera.aim = Vector3(796,193,511)
				camera.dutch(3.8,0.47,0.51)
			else:
				stage.relay.take = &"hunt"
				camera.aim = Vector3(800,196,1348)
			if _hit(0.21) or _hit(0.43):
				pit.fx(&"snap_zoom",-9.0,1.2 if _u<0.43 else 0.95)
		&"O00_02":
			stage.relay.take = &"double" if _u>0.42 else &"hunt"
			if _u>0.71:
				camera.gap = 76
				camera.plate.expose(&"peek" if _u<0.85 else &"smile",Vector2(0.5,0.557),Vector3(1.31-0.164*_u,0.004,0.55),stage.mouth,_frame)
				camera.plate.burst(0.27,0.44)
			else:
				camera.dutch(0.0,0.22+0.4*_u,0.17)
			if _hit(0.71):
				pit.fx(&"snap_zoom",-6.7)
		&"O00_03":
			if _u<0.45:
				camera.aim = Vector3(798,207,1324-266*_u)
				camera.dutch(2.1-3.6*_u,0.28,-0.27)
			else:
				camera.aim = Vector3(1035+22*_u,213,861)
				camera.dutch(-2,0.073,0.22)
		&"O00_04":
			if _u<0.39:
				camera.aim = Vector3(395,207,502)
			elif _u<0.51:
				camera.aim = Vector3(399,208,264)
				camera.dutch(-4,0.56,-0.17,0.17)
			else:
				var t := smoothstep(0.51,0.69,_u) # 忘词之后摄像机追到提词口戛然而止。
				camera.aim = Vector3(1207,204,610-139*t)
				camera.dutch(1.3-1.3*t,0.094,0.0,0.34*(1.0-t))
		&"O00_05":
			_interview(text)
		&"O00_06":
			stage.relay.take = &"hunt" if _u<0.85 else &""
			if _u<0.28:
				camera.aim = Vector3(800,168,417)
				camera.dutch(-5.4+5*_u,0.41,0.39)
			else:
				var release := 1.0-smoothstep(0.29,0.64,_u) # 大笑后看见第一整座会咬人的剧院。
				camera.aim = Vector3(800,206,1369-373*release)
				camera.dutch(0.0,0.38*release,-0.11,release)
				camera.gap = 93.0+22.0*release
			if _hit(0.28):
				pit.fx(&"swoop",-6,1.34)
		&"O01_01",&"O02_02":
			stage.relay.take = &"peep"
			if _u<0.43:
				_silence()
		&"O01_02",&"O02_01":
			stage.relay.take = &"hunt" if _u>0.63 else &""
			camera.aim = Vector3(800,208,1240)

## [param mark] 按下意识观察、吩咐后台和决定拿玩家试演三段切换。
func _wake_up(mark: StringName) -> void:
	var gate := camera.plate # 醒来时世界里只有她。
	var blink := &"quiet" if _u>0.345 and _u<0.433 else &"check" # 一格眨眼后，从左眼看到右眼。
	var point := Vector2(0.516,0.525) # 棺内光轴。
	var tongue := stage.mouth # 说话时保留当前元音。
	var follow := stage.get_viewport().get_mouse_position()/camera.scale # 棺外这双眼看的是玩家的指针，不取系统摄像头。
	var mouse := (follow/Vector2(800,450)-Vector2.ONE).clamp(Vector2(-1,-1),Vector2.ONE) # 相对画幅中心的位置。
	camera.gap = 91.0
	match mark:
		&"O03_01":
			if _hit(0.0):
				pit.fx(&"hinge",-4.3)
			if _hit(0.348):
				pit.fx(&"blink",-9.2)
			if _hit(0.43):
				pit.fx(&"catchlight",-9.0)
			var rise := smoothstep(0.032,0.356,_u) # 第一次抽开顶盖。
			var examine := smoothstep(0.54,0.68,_u) # 凑近再确认棺材里有人喘气。
			gate.look = Vector2(10.0-21.0*examine,4.0)+mouse*Vector2(5.8,3.7)
			point.y = 0.467+0.078*rise
			gate.expose(blink,point,Vector3(1.28-0.12*rise+0.102*examine,-0.04+0.067*rise,0.43),tongue,_frame)
			gate.lid(0.12+0.81*rise,0.07-0.1*rise,0.97*(1.0-smoothstep(0.43,0.65,_u))*rise)
		&"O03_02":
			var step := smoothstep(0.84,0.96,_u) # 说完才收起弯眉。
			gate.look = Vector2(-9.0+18.0*step,-5)
			gate.expose(&"quiet" if _u>0.62 else &"check",point+Vector2(-0.02,-0.004),Vector3(1.41,0.083,0.72),tongue,_frame)
			gate.lid(0.86,-0.13,0)
		&"O03_03":
			if _hit(0.14):
				pit.fx(&"catchlight",-6,0.77)
			var snap := 1.0-smoothstep(0.07,0.39,_u) # 先把嘴巴凑到跟前，再缩回去喊人开幕。
			var cel := &"quiet" if _u<0.14 else &"gasp" # 换整张下颌、眉眼和正面补光。
			gate.expose(cel,point,Vector3(1.12+0.43*snap,-0.028+0.073*snap,0.31),tongue,_frame)
			gate.lid(0.94-1.06*smoothstep(0.78,0.93,_u),0.036,0)
			gate.burst(0.13,0.67*snap)
			if _hit(0.805):
				pit.fx(&"lid",-3.0)

## 忘词后连同话筒撞向镜头。[param text] 的停顿即交给观众的那一拍，点击麦头能抢拍。
func _interview(text: Prompter) -> void:
	var handover := text.position_of(text.text.find("算")) # 抢走话筒的字和字幕翻页用一个时间。
	var interval := text.position_of(text.text.find("？")) # 只留一个问号给嘉宾开口。
	if _hit(0.0):
		pit.fx(&"snap_zoom",-3,0.89)
	if _u<handover:
		if _u>=interval or interrupted:
			_silence()
		else:
			var lean := 1.0-smoothstep(0.0,0.109,_u) # 冲出画面后停在镜前。
			var high := text.letter() in [1,4] and stage.mouth in [1,4,6] # 在“叫”和“着”上换一整张开口。
			camera.gap = 64
			camera.plate.look = Vector2(-8.0,2.0)
			camera.plate.expose(&"yourturn" if high else &"sayit",Vector2(0.53,0.518),Vector3(1.12+0.26*lean,-0.093*lean,0.24),stage.mouth,_frame)
			camera.plate.burst(0.08+0.68*lean,lean)
	else:
		if _hit(handover):
			stage.screen.guest_card = &"dismissed"
			stage.relay.jolt(1.2)
			pit.fx(&"click",-5.0,0.83)
		if _u<handover+0.12:
			camera.aim = Vector3(1203,207,515)
		else:
			camera.aim = Vector3(1055,210,851)
			camera.dutch(0,0.047,0.13)

## 极静的反打，不许摄像机缓动。只留她的短促唇音。
func _silence() -> void:
	camera.gap = 76
	camera.plate.expose(&"deadmic",Vector2(0.56,0.54),Vector3(1.23,0.0,0.036),stage.mouth,_frame)
