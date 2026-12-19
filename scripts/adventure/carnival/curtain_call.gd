## 主持人下班后的最后一个机位。胜负在入场前就由战斗裁决；这里没有第二套结算。
extends "res://scripts/adventure/carnival/montage.gd"

## 侧台到电视柜的走位表和投射坐标。
const Steps := preload("res://scripts/adventure/carnival/blocking.gd")
## 位于右侧柜门前的起跳点。
const GLASS := Theatre.Plan.HINGE+Vector2(Theatre.Plan.SPAN,0)
## 踩进走廊后的脚步，和四格跑姿同相。
var _last_step := -1

## 切镜也要撤掉藏在屏幕里的远程机位。跳过时导演会再拆掉后台。
func cut() -> void:
	super.cut()
	stage.relay.closeup.clear()
	camera.ticket.withdraw()

## [param text] 是本次胜负选中的一条差分，[param motion] 是相隔的哑剧。
func _shoot(text: Prompter, motion: StringName) -> void:
	if motion==&"run":
		_flight(text)
	elif text.line in [&"W01",&"W02"]:
		_break(text)
	elif text.line in [&"W03",&"W04"]:
		_illegal(text)
	elif motion==&"visitor":
		_visitor()
	elif text.line in [&"L05",&"L06",&"L07"]:
		_answer(text)
	elif motion==&"bite":
		_bite()
	elif text.line==&"L08":
		_credit(text)
	elif text.line in [&"L01",&"L02",&"L03",&"L04",&"L09",&"L10"]:
		_eulogy(text)
	elif motion==&"bow":
		stage.relay.take = &"portrait" if _u<0.386 else &"hunt"
		camera.aim = Vector3(800,206,1417-568*smoothstep(0.01,0.4,_u)+321*smoothstep(0.625,1.0,_u))
		camera.dutch(0,0.157,-0.21)
	elif motion==&"blackout":
		var lean := smoothstep(0.153,1.0,_u) # 闭幕时趴进丝绒缝，下一镜改从盖板里面仰拍。
		camera.aim = Vector3(800,198,1170-652*lean)
		camera.dutch(0.0,0.046+0.123*lean,0.017)
		camera.black = smoothstep(0.728,0.984,_u)
	elif motion==&"seal":
		_seal()
	elif motion==&"desert":
		camera.aim = Vector3(800,198,1456)
		camera.dutch(-1.77,0.116,-0.17)

## [param text] 是一段徒劳的公关词。说「停机」就先停掉她自己的大屏幕。
func _break(text: Prompter) -> void:
	stage.relay.backstage()
	if text.key==&"W01_01":
		camera.ticket.prepare()
		var stop := text.position_of(text.text.find("停机")) # 连喊三次停才轮到关机。
		var snap := text.position_of(text.text.find("翻脸")) # 说到翻脸时撞镜。
		if _u<stop:
			stage.relay.take = &"jab"
			var count := clampi(text.letter(),0,3) # 没时间挑好看的角度。
			stage.room.orbit = Vector3(0.067*count,-0.042,0.11)
			camera.aim = Vector3(800,190,1138-182*count)
			camera.dutch(-1.85*count,0.119*count,-0.14)
		elif _u<snap:
			if _hit(stop):
				pit.fx(&"fuzz",-3)
				stage.slap()
			stage.room.orbit = Vector3(0.182-0.49*(_u-stop),-0.064,-0.124)
			stage.relay.take = &"bars"
			camera.aim = Vector3(800,204,1318)
			camera.dutch(3.5,0.262,0.171)
		else:
			if _hit(snap):
				pit.fx(&"snap_zoom",-4.2,1.12)
			var panic := 1.0-smoothstep(snap,snap+0.119,_u) # 先看见白眼，再看见两侧攥紧的手。
			camera.gap = 51.0
			camera.plate.expose(&"howler",Vector2(0.523,0.501),Vector3(1.16+1.18*panic,0.09*panic,0.462),stage.mouth,_frame)
			camera.plate.burst(0.254+0.5*panic,0.74*panic)
	elif text.key==&"W01_02" or text.key==&"W02_01":
		stage.relay.take = &"bars"
		var cough := text.position_of(4 if text.line==&"W01" else 2) # 恢复仪容的假咳。
		if _u<cough:
			camera.aim = Vector3(800,187,389)
			camera.dutch(-4.0,0.38,-0.34)
		elif _u<0.725:
			stage.cut(&"script",14)
			if _hit(cough):
				pit.fx(&"coupon",-5.9)
			camera.plate.look = Vector2(5*sin(floor(_u*8.0)*11.0),0)
			camera.plate.expose(&"readout",Vector2(0.5,0.484),Vector3(1.04,0.018,0.08),stage.mouth,_frame)
		else:
			stage.cut(&"salute",14)
			camera.aim = Vector3(800,204,1427)
	elif text.key==&"W01_03":
		stage.relay.take = &"jab"
		var clause := text.position_of(text.text.find("退票")) # 当面盖一记红印。
		var entry := smoothstep(0.0,0.276,_u)*(1.0-smoothstep(0.847,1.0,_u)) # 票根从手上落下时露出她的脸。
		camera.plate.expose(&"readout",Vector2(0.5,0.573),Vector3(1.39,0.018,0.18),stage.mouth,_frame)
		if _hit(0.08):
			pit.fx(&"coupon",-5.2)
		if _hit(clause):
			pit.fx(&"stamp",-2.6,0.841)
		var hit := smoothstep(clause-0.04,clause,_u)*(1.0-smoothstep(clause,clause+0.165,_u)) # 橡皮章把纸按低。
		camera.ticket.lift(entry,0.56*hit,0.0,0.0,_age)
		camera.ticket.cancelled = _u>=clause

## 正面机跟到右柜，角色从台口落入屏里的真走廊。最后的步点分布在 [param text] 末尾。
func _flight(text: Prompter) -> void:
	var p := Steps.pursuit(_age,text.duration) # 0.45 为跨越玻璃的一格。
	stage.relay.backstage()
	stage.relay.take = &"bars"
	if p<0.0:
		var tuck := 1.0-smoothstep(-0.36,0.0,p) # 尴尬地转过身。
		camera.aim = Vector3(800,209,913-469*tuck)
		camera.dutch(-1.8,0.121,0.28)
		return
	if p<0.45:
		var lunge := smoothstep(0.013,0.45,p) # 机位在撞击前主动抢先到达。
		var pan := lerpf(stage.x+89.0,GLASS.x-39,smoothstep(0.211,0.44,p)) # 画面右侧留出彩条。
		camera.gap = 92.0
		camera.aim = Vector3(pan,227-24*lunge,737-224*lunge)
		camera.dutch(4.6*(1.0-lunge),0.174,0.08)
		return
	var t := clampf((p-0.45)/0.55,0.0,1.0) # 后半段的透视纵深。
	var stride := t*8.0 # 八次脚步，回声由走廊的声场绘制。
	var crash := 1.0-smoothstep(0,0.229,t) # 撞破电视柜的弹性。
	if _last_step<0:
		pit.fx(&"rupture",-4.39)
		stage.relay.jolt(0.791)
		stage.flash = 0.126
		stage.light = 0.43
	if _last_step<floori(stride) and stride<7.37:
		pit.fx(&"clack",-2.4-8*t,1.04-0.19*t+0.079*(floori(stride)%2))
	if _last_step<7 and stride>=7.0:
		pit.fx(&"locker",-2.1)
	_last_step = floori(stride)
	stage.relay.passage.track(t,stride)
	stage.relay.take = &"bolt"
	stage.relay.escape = Vector2(0.169+1.565*smoothstep(-0.01,0.278,t),t)
	camera.gap = 103.0
	camera.aim = Vector3(1167,203,481-68*smoothstep(0.083,0.716,t))
	camera.dutch(-3.5*crash,0.149+0.26*crash,-0.037,crash)

## [param text] 在逃跑之后才抽取。摄像机藏在金属柜里，左屏通电后才重新打进主观镜头。
func _illegal(text: Prompter) -> void:
	var retake := text.key in [&"W03",&"W04_01"] # 两个分支都从一小块重新亮起的荧光开始。
	var close := camera.plate # 直接打穿玻璃时的原画机位。
	if retake:
		var takeover := text.position_of(2) if text.line==&"W03" else 0.432 # 从「杂」开始，不再有礼貌的安全距离。
		if _hit(0.0):
			pit.fx(&"fuzz",-4.8,0.817)
		if _u<takeover:
			var lunge := smoothstep(0.187,0.417,_u) # 保留半拍全景，再冲向串频的左柜。
			var ghost := stage.relay.closeup # 只给左柜送信号。
			ghost.expose(&"breakroom",Vector2(0.492,0.524),Vector3(1.049,0.038,0.052),stage.mouth,_frame)
			ghost.broadcast(1.2)
			stage.light = 0.133
			camera.aim = Vector3(721-296*lunge,203,1428-885*lunge)
			camera.dutch(3.1-5.8*lunge,0.149,-0.09)
			return
	if text.line==&"W03":
		var yell := text.position_of(2) # 两个音中间更换抓眼皮的手。
		var tongue := text.position_of(3) # 「鱼」声落下立刻关机。
		var smack := 1.0-smoothstep(yell,yell+0.188,_u) # 对焦落在食指上。
		camera.gap = 44.0
		if _u<tongue:
			close.expose(&"tantrum",Vector2(0.525,0.568),Vector3(1.22+smack*0.71,-0.11*smack,0.51),stage.mouth,_frame)
		else:
			close.expose(&"bleh",Vector2(0.515,0.566),Vector3(1.142,-0.056,0.28),stage.mouth,_frame)
		close.burst(0.397,smack*0.762)
		close.broadcast(0.366,smoothstep(0.914,0.995,_u))
	elif text.key==&"W04_01":
		camera.gap = 82.0
		close.look = Vector2(-5.0+8.0*smoothstep(0.661,0.737,_u),0)
		close.expose(&"breakroom",Vector2(0.494,0.494),Vector3(1.04,-0.032,0.089),stage.mouth,_frame)
		close.broadcast(1.096)
	elif text.key==&"W04_02":
		_rant(text)
	else:
		camera.gap = 35.0
		# 同一个短音只演一次。两帧探头，停在嫌弃脸，再给观众看一眼破功的笑。
		var snap := 1.0-smoothstep(0.0,0.173,_u) # 扑过来的两格，手指落在画面右下。
		var release := smoothstep(0.433,0.615,_u) # 齿尖扯回嘴角时相机也让开一点。
		var wink := _u>=0.536 # 眨眼独立换片，不能把闭眼当成瞳孔推走。
		var focus := Vector2(0.544-0.017*release,0.551+0.039*snap-0.012*release) # 眼神落在镜头前。
		var lens := Vector3(1.275+0.242*snap-0.119*release,0.024-0.087*snap-0.05*release,0.216) # 保留帽檐和掩嘴的手。
		if _hit(0.536):
			pit.fx(&"blink",-13.5,1.29)
		close.look = Vector2(-3.4,2.8)*(1.0-release)
		close.expose(&"last_wink" if wink else &"queasy",focus,lens,0 if wink else stage.mouth,_frame)
		close.burst(0.43*snap,0.49*snap)
		close.broadcast(0.038+0.46*snap+0.32*smoothstep(0.878,0.962,_u),smoothstep(0.893,0.995,_u))

## [param text] 在她看清是谁在盯着她时换镜，保留小声嫌弃到彻底破防之间的反差。
func _rant(text: Prompter) -> void:
	var insult := text.position_of(text.text.find("死")) # 视线从柜内的摄像头落到观众身上。
	var point := text.position_of(text.text.find("对")) # 戳镜头。
	var tip := text.position_of(text.text.find("浪")) # 数落到最后自己也憋不住了。
	var tilt := 1.0-smoothstep(insult,insult+0.069,_u) # 短暂晃动。
	var close := camera.plate # 只有这一刻完全打穿第四面墙。
	if _u<insult:
		camera.gap = 79.0
		close.look = Vector2(0,1.0+4.0*smoothstep(0.025,0.177,_u))
		close.expose(&"breakroom",Vector2(0.489,0.486),Vector3(1.691+0.597*_u,-0.021,0.381),stage.mouth,_frame)
	elif _u<point:
		camera.gap = 58.0
		close.expose(&"tantrum",Vector2(0.529,0.597),Vector3(1.206+tilt*0.31,-0.06,0.394),stage.mouth,_frame)
		close.burst(0.19,tilt)
	else:
		if _hit(point):
			pit.fx(&"tapglass",-2.6,0.798)
		var knock := 1.0-smoothstep(point,point+0.115,_u) # 玻璃突然向内凹。
		var mouth := smoothstep(tip,tip+0.023,_u) # 镜头一直贴近到嘴角。
		camera.gap = 63.0-37.0*mouth
		close.look = Vector2(-3.1+9*knock,3.1)
		close.expose(&"tantrum",Vector2(0.481+0.082*mouth-0.197*knock,0.581+0.167*mouth),Vector3(1.329+0.788*knock+1.267*mouth,0.138+0.06*mouth-0.183*knock,0.504),stage.mouth,_frame)
		close.burst(0.287+knock*0.42,knock*0.742)
	close.broadcast(0.421)

## 先认出真正进屋的演员。两下敲门在同一条实录里，第二下迟四分之一秒。
func _visitor() -> void:
	if _hit(0):
		pit.fx(&"iris",-7.6,1.23)
	if _hit(0.504):
		pit.fx(&"knock",-4.7)
	var pull := smoothstep(0.055,0.431,_u) # 铜圈扣住那一行以后留三格静止。
	var knock := 0.0 # 保留门环回弹方向，只有第一格撼动整个镜头。
	for at: float in [0.504,0.504+0.263/1.44]: # 猫眼随实际两记拟音缩放。
		var since := (_u-at)*1.44 # 相对于这一击的秒数。
		if since>=0:
			knock += exp(-13.5*since)*cos(61.0*since)
	camera.gap = 31.0+54.0*pull
	camera.aim = camera.door.focus(pull,knock,0.0,1.0)
	var center := camera.door.center_uv() # 畸变绕真正敲门的人，不能把他挤出孔圈。
	camera.dutch(-5.4*sin(PI*pull)+0.62*knock,pull*0.286,-0.088*pull,
			0.42*sin(PI*pull)+0.29*absf(knock),center)

## [param text] 是门外演员抢先登场后的反应。视线由左边的来客转向正对着猫眼的观众。
func _answer(text: Prompter) -> void:
	camera.gap = 85.0
	var reveal := smoothstep(0.0,0.155,_age) if text.segment==0 else 1.0 # 门扇开足后再换脸。
	var bounce := sin(PI*reveal) # 门扇撞过来，猫眼在终点前先让出一小截。
	var hold := 0.092*smoothstep(0.05,0.84,_u) if text.segment==1 else 0.0 # 第二次回望，孔里的脸凑近一点。
	camera.aim = camera.door.focus(1.0,0.0,hold,1.0-reveal-0.086*bounce)
	camera.dutch(2.57*bounce,0.286,-0.088,0.25*bounce,camera.door.center_uv())
	var cut_in := lerpf(0.183,0.0,smoothstep(0.0,0.16,_age)) # 短暂冲过焦面。
	var face := &"breakroom" # 偷听一眼。
	var glass := Vector3(1.46+cut_in,-0.052,0.143) # 俯下身子，门缝剪掉右半张脸的一角。
	var eyes := Vector2(-9,1) # 左侧的来客。
	if text.segment==0 and _hit(0):
		pit.fx(&"clack",-9.0,0.797)
	match text.key:
		&"L05_02":
			face = &"check"
			glass = Vector3(1.87+cut_in+0.175*_u,-0.009,0.231)
			eyes.x += 12.0*smoothstep(0.59,0.66,_u)
		&"L06_01":
			face = &"genuine"
			eyes = Vector2(3,1)
			glass = Vector3(1.69+cut_in,0.009,0.169)
		&"L06_02":
			face = &"peek"
			glass = Vector3(1.84+cut_in,-0.10,0.213)
			eyes.x += 13.7*smoothstep(0.233,0.31,_u)
			if _hit(0):
				pit.fx(&"latch",-8.6,0.73)
		&"L07_01":
			face = &"small"
			glass = Vector3(1.63+cut_in,0.09,0.21)
		&"L07_02":
			face = &"tantrum"
			glass = Vector3(1.73+cut_in+0.19*_u,0.09+0.024*sin(_frame*2),0.34)
			if _hit(0):
				pit.fx(&"buckle",-8.9,1.15)
	camera.door.admit(face,glass,eyes,stage.mouth,_frame,reveal)

## 门框后的整个剧院就是一张嘴。琴键真正合拢后才切黑，半拍咀嚼留给观众反应。
func _bite() -> void:
	if _hit(0):
		pit.fx(&"swoop",-9.2,1.23)
	if _hit(0.405):
		pit.fx(&"chomp",-4.2,0.76)
	if _hit(0.828):
		pit.fx(&"chew",-12.0,1.136)
	camera.gap = 85.0-37.0*sin(PI*_u)
	camera.aim = camera.door.focus(1.0,0.0,0.092+0.908*smoothstep(0.0,0.45,_u),smoothstep(0.0,0.392,_u))
	camera.dutch(-2.0,0.37,-0.085,_u*0.56,camera.door.center_uv())
	camera.keys.swallow(_u)
	camera.black = smoothstep(0.679,0.891,_u)

## [param text] 是压轴被自己演员抢戏的四拍。先指自己、再指场外，撞进镜头后被迫恢复营业。
func _credit(text: Prompter) -> void:
	match text.segment:
		0:
			stage.relay.take = &"double"
			camera.aim = Vector3(800,186,843-241*smoothstep(0.06,0.225,_u))
			camera.dutch(2.81,0.079,0.197)
		1:
			stage.relay.take = &"hunt"
			camera.aim = Vector3(572,221,903)
			camera.dutch(-4.12,0.18,-0.086)
		2:
			var hands := text.position_of(text.text.find("鼓")) # 两手一合打破画幅。
			var rage := smoothstep(hands-0.153,hands,_u) # 咬到重音时已经贴上镜头。
			if _hit(hands):
				pit.fx(&"crashbar",-8.1,1.43)
			camera.plate.look = Vector2(-7.5+9.0*rage,0)
			camera.plate.expose(&"tantrum",Vector2(0.53,0.533),Vector3(1.011+0.299*rage,0.016+rage*0.071,0.325),stage.mouth,_frame)
			camera.plate.burst(rage*0.586,0.26*rage)
			camera.gap = 115-57*rage
		3:
			var smile := text.position_of(2) # 两拍无词，强装体面。
			if _u<smile:
				camera.plate.expose(&"grimace",Vector2(0.514,0.512),Vector3(1.21,0.037,0.131),0,_frame)
			else:
				if _hit(smile):
					pit.fx(&"snap_zoom",-9.7,0.87)
				camera.plate.expose(&"genuine",Vector2(0.518,0.512),Vector3(1.022,-0.035,0.053),stage.mouth,_frame)

## [param text] 让过早失守、下期预告和模仿警告各用自己的道别方式。最后回到第一幕棺内相同的镜位。
func _eulogy(text: Prompter) -> void:
	match text.key:
		&"L01_01",&"L02_01":
			var answer := text.position_of(text.text.find("死" if text.line==&"L01" else "至")) # 真正的受访对象。
			stage.relay.take = &"parade" if _u<answer else &"hunt"
			if _u<answer:
				stage.room.orbit = Vector3(0.269-0.268*_u,0.041,-0.166)
				camera.aim = Vector3(800,195,1198.0-347*_u)
				camera.dutch(4.5,0.052,-0.233)
			else:
				stage.room.orbit = Vector3.ZERO
				var retreat := 1.0-smoothstep(answer,answer+0.246,_u) # 跟宣布死亡的人拉开距离。
				camera.aim = Vector3(800,188,1344-857*retreat)
				camera.dutch(-3.7*retreat,0.338*retreat,0.13)
		&"L01_02",&"L02_02":
			stage.relay.take = &"double"
			if _u<0.619:
				camera.aim = Vector3(800,193,1218)
				camera.dutch(-4.7+5.8*_u,0.06,0.31)
			else:
				camera.plate.look = Vector2(8,0)
				camera.plate.expose(&"peek",Vector2(0.514,0.537),Vector3(1.21+0.159*_u,-0.059,0.424),stage.mouth,_frame)
		&"L01_03":
			stage.relay.take = &"portrait"
			camera.aim = Vector3(800,187,461-88*_u)
			camera.dutch(0.51,0.155,0.254)
		&"L01_04":
			var sting := text.position_of(text.text.find("连给我")) # 笑够了，贴近补上后半句。
			var bounce := 1.0-smoothstep(sting,sting+0.146,_u) # 重音顶近，镜头随后退半步。
			if _u<sting:
				camera.plate.expose(&"peek",Vector2(0.5,0.524),Vector3(1.14,-0.086,0.21),stage.mouth,_frame)
			else:
				if _hit(sting):
					pit.fx(&"snap_zoom",-6.4,1.24)
				camera.plate.expose(&"smile",Vector2(0.485,0.566),Vector3(1.24+0.61*bounce,0.079*bounce,0.48),stage.mouth,_frame)
		&"L10_01",&"L10_02":
			stage.relay.take = &"hunt"
			camera.aim = Vector3(800,206,1207)
			if text.segment>0:
				var serious := text.position_of(text.text.find("认真")) # 等嘉宾点头似的看看左边，又看看右边。
				camera.plate.look = Vector2(-7 if _u<serious else 5,1)
				camera.plate.expose(&"check",Vector2(0.496,0.525),Vector3(1.184,0.033,0.165),stage.mouth,_frame)
				if _hit(serious):
					pit.fx(&"blink",-7.5,0.87)
		&"L10_03":
			camera.aim = Vector3(800,210,764)
			camera.dutch(0.0,0.038,0.14)
			stage.relay.take = &"portrait"
		&"L10_04":
			var reveal := text.position_of(text.text.find("逗我")) # 最后半句话才笑出来。
			if _u<reveal:
				camera.plate.expose(&"weeper",Vector2(0.512,0.525),Vector3(1.24,-0.038,0.18),stage.mouth,_frame)
			else:
				if _hit(reveal):
					pit.fx(&"catchlight",-5.8)
					pit.audience(&"laugh")
					stage.react(&"laugh",1.1)
				camera.plate.expose(&"peek",Vector2(0.517,0.506),Vector3(1.46,0.088,0.354),stage.mouth,_frame)
		&"L03_01":
			camera.plate.expose(&"readout",Vector2(0.502,0.501),Vector3(1.025,0.008,0.041),stage.mouth,_frame)
		&"L03_02":
			stage.relay.take = &"portrait"
			camera.aim = Vector3(800,197,1268-774*smoothstep(0.43,0.783,_u))
		&"L03_03":
			var died := text.position_of(text.text.find("真死")) # 眼神转到镜头上。
			if _u<died:
				camera.plate.expose(&"readout",Vector2(0.5,0.518),Vector3(1.46,0,0.11),stage.mouth,_frame)
			else:
				camera.plate.expose(&"loophole",Vector2(0.513,0.602),Vector3(1.27,-0.047,0.156),stage.mouth,_frame)
				if _hit(died):
					pit.fx(&"glasses",-6.2)
		&"L04_01",&"L09_01":
			camera.black = 1.0-smoothstep(0.0,0.207,_u)
			if _hit(0):
				pit.fx(&"hinge",-7.2,0.802)
			camera.gap = 78.0
			camera.plate.expose(&"undertaker",Vector2(0.484,0.527),Vector3(1.172,0.034,0.228),stage.mouth,_frame)
			camera.plate.lid(0.81*smoothstep(0.0,0.246,_u)-0.18*smoothstep(0.782,0.948,_u),-0.073,0)
		&"L04_02",&"L09_02":
			camera.gap = 78.0
			var grin := smoothstep(0.38,0.487,_u) # 另一只眼睛最后又检查了一次。
			camera.plate.look = Vector2(-6.4+13.7*grin,2.0)
			camera.plate.expose(&"check",Vector2(0.519,0.567),Vector3(1.216+0.136*grin,-0.045,0.353),stage.mouth,_frame)
			camera.plate.lid(0.63-0.48*smoothstep(0.547,1.0,_u),-0.073+0.139*_u,0.39*grin)

## 三记榔头声。盖子每次回弹更小，最后一记之后只留黑场。
func _seal() -> void:
	var gap := 0.15-0.142*smoothstep(0.0,0.175,_u) # 盖板只剩细缝。
	var drift := 0.066 # 第三下敲平之前稍斜。
	var jolt := 0.0 # 两边受力相反。
	camera.gap = 88.0
	if _hit(0.0):
		pit.fx(&"lid",-5.5,0.84)
	for i: int in 3: # 最后一声迟半拍。
		var cue: float = [0.189,0.406,0.774][i] # 以音效里四十毫秒的抬手提前。
		var slap := _u-cue-0.023 # 声音真正打到木板的时刻。
		if _hit(cue):
			pit.fx(&"nail",-4.16+i*0.34,0.861+i*0.134)
		if slap>=0.0:
			var bounce := maxf(0.0,sin(32.0*slap))*exp(-13.0*slap) # 盖板迟半格弹起。
			gap -= 0.018
			gap += (0.14-0.051*i)*bounce
			drift -= 0.023
			jolt += exp(-39*slap)*(1 if i!=1 else -1)
	camera.plate.expose(&"check",Vector2(0.52+0.013*jolt,0.465),Vector3(1.09,jolt*0.05,0.281),0,_frame)
	camera.plate.lid(gap,drift,0)
	camera.black = smoothstep(0.822,0.981,_u)
