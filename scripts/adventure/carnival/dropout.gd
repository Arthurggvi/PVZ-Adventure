## 三段后台事故。场务不开口。亮灯、回授、等掌声和弹出门都是可以被真实胜负中断的哑剧。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## [param words] 是故障中仍在工作的那只话筒，[param move] 是三种播出事故之间真正停下来说不出话的时刻。
func sample(words: Prompter, move: StringName) -> void:
	stage.height = 0.0
	stage.lamps.cue = &"winter"
	if stage.screen.channel not in [&"bars",&"news"]:
		stage.light = 0.973
	match move:
		&"fault_card":
			if hit(0.31):
				cast.chorus(&"silence")
			if u>0.59:
				stage.cut(&"back",14)
		&"checking":
			stage.relay.take = &"stunt"
			if hit(0.19):
				pit.fx(&"click",-9.6,0.57)
		&"sulk":
			stage.lamps.cue = &"day"
			stage.relay.take = &"aside"
		&"feedback": _feedback()
		&"audit",&"clause",&"launch": _paper(move)
		&"hear",&"beg",&"ring",&"lonely",&"back_in": _wait(move)
		_:
			match words.line:
				&"X01",&"X02",&"X03",&"X04": _hot(words)
				&"X05",&"X06",&"X07": _boss(words)
				_: _call(words)

## [param words] 的最后一个字决定跳起和断麦时间。先看着直播灯骂，过几拍才发觉不对。
func _hot(words: Prompter) -> void:
	match words.key:
		&"X01":
			portrait(&"deadmic",Vector2(0.62,0.531),Vector3(1.35,0.024,0.22))
			if hit(0.269):
				pit.fx(&"tap_mic",-5.3,1.25)
		&"X02_01":
			stage.relay.take = &"stunt"
			if u>0.325:
				stage.cut(&"bloop2",13)
			if u>0.75:
				stage.cut(&"bloop1",4)
		&"X02_02":
			var swearing := words.position_of(words.text.find("傻")) # 只给被切掉的起音一张露馅大脸。
			var windup := words.position_of(words.text.find("找")) # 从抱怨变成指着镜头骂。
			if u<windup:
				portrait(&"deadmic",Vector2(0.634,0.618),Vector3(1.39,-0.053,0.3))
			elif u<swearing:
				stage.lamps.cue = &"crime"
				stage.relay.take = &"stunt"
				stage.cut(&"crouch",9)
				if hit(windup):
					pit.fx(&"swoop",-8.5,0.89)
			else:
				stage.cut(&"bloop3",10)
				stage.height = 48.0
				stage.lamps.cue = &"crime"
				slice(&"howler",Vector2(0.503,0.697),Vector3(1.14,-0.046,0.65))
				stage.strip.burst(0.81,0.74)
		&"X03":
			stage.lamps.cue = &"dead"
			var point := Vector2(-3,2) if u<0.54 else Vector2(4,-1) # 瞳孔迟疑地转一次。
			stage.relay.closeup.look = point
			portrait(&"ohdear",Vector2(0.5,0.58),Vector3(1.113,0.02,0.15))
			if hit(0.76):
				cast.chorus(&"cough")
		&"X04":
			stage.lamps.cue = &"sugar"
			stage.relay.take = &"parade"
			if u>0.231 and u<0.616:
				slice(&"peek",Vector2(0.524,0.569),Vector3(1.14,0.048,0.34))
			if u>=0.616:
				stage.relay.take = &"hunt"
				if hit(0.616):
					strike(1.15,&"popper",-6.5)

## 回授的前几格切成测试卡，两眼被上屏放得比人还大，接着才降回常规转播。
func _feedback() -> void:
	if age<0.594:
		var script: String = Prompter.Book.LINES[&"X02"][1][0] # 只把最后一页倒回字幕机，话筒已经断电。
		cast.camera.afterimage(script.substr(Prompter.Book.PUNCH[&"X02_02"][-1]),age,true)
	stage.lamps.cue = &"dead"
	stage.light = 0.93
	if u<0.18:
		stage.height = 48-42.0*u/0.18
		if hit(0):
			stage.slap()
		return
	if hit(0.188):
		strike(0.77,&"boot",-8.8,1.1)
		catch_you(2.43)
	if u>0.23:
		stage.cut(&"live_mic",8)
	stage.strip.look = Vector2(-6 if u<0.59 else 5,0)
	slice(&"ohdear",Vector2(0.509,0.411+0.097*u),Vector3(1.06+0.209*u,0.036,0.451),1.11,-1.0)

## [param words] 每念一个字，发条木偶就离舞台中央更近。盖下去的不是奖品。
func _boss(words: Prompter) -> void:
	match words.key:
		&"X05_01":
			stage.lamps.cue = &"crime"
			if hit(0.129):
				strike(0.94,&"paperwork",-6.0)
			if u<0.532:
				stage.relay.take = &"stunt"
			else:
				tantrum((u-0.532)/0.468)
		&"X05_02":
			stage.relay.take = &"stunt"
			if hit(0.26):
				pit.fx(&"lens",-5.8,1.39)
		&"X06":
			stage.relay.take = &"stunt"
			if hit(0.388):
				pit.fx(&"blink",-5.7,0.67)
			if u>0.54:
				stage.cut(&"company3",8)
		&"X07":
			var stamp := words.position_of(8) # 恰在「派」字出手。
			stage.relay.take = &"stunt"
			stage.trucks.drive(&"clerk",u-1.0)
			if u>words.position_of(5):
				stage.cut(&"company4",2)
				stage.height = 32.0*sin(PI*smoothstep(words.position_of(5),stamp,u))
			if u>=stamp:
				stage.screen.seal = clampf(0.07+(u-stamp)*13.4,0,1)
				stage.cut(&"accuse",4)
				stage.lamps.cue = &"crime"
				if hit(stamp):
					strike(1.43,&"stamp",-3.7)
					stage.flash = 0.16

## 丑小狸的视线停在那行小字上。[param move] 负责读、消化和兑现条款。
func _paper(move: StringName) -> void:
	stage.relay.take = &"stunt"
	match move:
		&"clause":
			if hit(0):
				strike(1.11,&"paperwork",-8.0,1.3)
		&"audit":
			stage.lamps.cue = &"dead"
			if hit(0):
				cast.chorus(&"silence")
			if hit(0.203):
				catch_you(1.87,1)
			if hit(0.71):
				pit.fx(&"click",-8.1,0.49)
		&"launch":
			stage.trucks.drive(&"clerk",age)
			if hit(0):
				pit.fx(&"eject",-4.7)
			if age<0.25:
				stage.relay.take = &"hunt"
			elif age<0.465:
				stage.cut(&"crouch",8)
			else:
				stage.cut(&"salute",5)
			if at_second(0.674):
				stage.relay.jolt(1.17)
				stage.impact = 0.68
				stage.stalls.snapshot(-1)
			stage.lamps.cue = &"sugar"

## [param move] 的静默完全没有电话另一头的人声。递出电话时大屏不抢走包厢的选择。
func _wait(move: StringName) -> void:
	stage.relay.take = &"stunt"
	match move:
		&"ring":
			if hit(0.26):
				stage.relay.jolt(0.92)
			if u>=0.71:
				stage.cut(&"homecall1",7)
		&"beg":
			if stage.screen.help==2:
				stage.cut(&"homecall3",3)
				stage.lamps.cue = &"money"
			else:
				stage.lamps.cue = &"dead"
				if hit(0.52):
					pit.fx(&"click",-10.7,0.62)
		&"lonely": stage.cut(&"dear2",14)
		&"back_in":
			# 等听筒放下才发现右屏还跟着自己。留半拍眼神，不能先替观众笑。
			stage.lamps.cue = &"foyer"
			stage.relay.take = &"aside"
			if hit(0.015):
				pit.fx(&"hangup",-8.1)
			if u<0.51:
				stage.cut(&"dear3",1)
			else:
				stage.cut(&"dear4",7)
				if hit(0.51):
					pit.fx(&"blink",-11.5,0.93)

## [param words] 的两条回应都在座机面前说完。只给「爱你」留一台干净的机位。
func _call(words: Prompter) -> void:
	stage.relay.take = &"stunt"
	match words.key:
		&"X08":
			if hit(0):
				pit.fx(&"pickup",-7.2)
			if u>=words.position_of(words.text.find("妈")):
				stage.cut(&"homecall1",8)
		&"X09":
			# 先听对面说，争辩从「上班」两个字才开始着急。
			var work := words.position_of(words.text.find("上班")) # 镜头始终留在电话旁。
			stage.cut(&"homecall1" if u<work else &"homecall2",8 if u<work else 9)
		&"X10_01":
			stage.lamps.cue = &"foyer"
			if u>=words.position_of(words.text.find("我这")):
				stage.cut(&"homecall2",9)
			else:
				stage.cut(&"homecall1",8)
		&"X10_02":
			var skirt := words.position_of(words.text.find("两块")) # 对着听筒慷慨陈词。
			var moral := words.position_of(words.text.find("你就")) # 得意到忘了自己穿着什么。
			if u>=skirt:
				stage.cut(&"homecall3",9)
				stage.lamps.cue = &"crime"
			if hit(skirt):
				pit.fx(&"swish",-9.7,1.22)
			if u>=moral:
				stage.cut(&"homecall1",2)
				stage.lamps.cue = &"sugar"
		&"X10_03":
			var answer := words.position_of(words.text.find("妈")) # 听母亲问完，低头认出自己的行头。
			stage.lamps.cue = &"dead"
			if hit(0):
				cast.chorus(&"silence")
			if u<answer:
				stage.cut(&"homecall4",8)
				stage.relay.closeup.look = Vector2(0,9)
				if hit(answer*0.31):
					pit.fx(&"blink",-10.8,0.72)
			else:
				stage.cut(&"dear2",14)
				portrait(&"ma",Vector2(0.503,0.62),Vector3(1.08,-0.062,0.12))
				stage.relay.closeup.look = Vector2(-6,1)
		&"X10_04":
			if u>=words.position_of(words.text.find("不信")):
				stage.cut(&"homecall3",3)
		&"X12",&"X13":
			if stage.screen.help==2:
				stage.lamps.cue = &"money"
				stage.cut(&"homecall3",3)
			elif words.line==&"X12":
				var clap := words.position_of(words.text.find("鼓")) # 先让观众看清手势再响一下话筒。
				stage.cut(&"homecall2" if u<clap else &"homecall3",9)
				if hit(clap):
					stage.relay.jolt(0.39)
					pit.fx(&"tap_mic",-6.5,1.35)
			elif words.line==&"X13":
				stage.lamps.cue = &"dead"
				if hit(0.111):
					catch_you(1.01)
				portrait(&"ma",Vector2(0.477,0.587),Vector3(1.08,-0.052,0.093))
		&"X14_02":
			if u>0.36:
				stage.cut(&"homecall1",4)
		&"X15":
			# 一声咳嗽就够她向妈妈交差了。没人替她救场，直到发现镜头还在才爆笑。
			stage.relay.take = &"aside"
			stage.cut(&"dear2",17)
		&"X16_01",&"X16_02":
			stage.lamps.cue = &"sugar"
			if u>0.195 and u<0.68:
				stage.cut(&"homecall3",3)
				stage.height = 33.0*sin(PI*(u-0.195)/0.485)
		&"X16_03":
			stage.lamps.cue = &"money"
			if hit(0.12):
				cast.chorus(&"silence")
		&"X17_01",&"X17_02":
			# 私话在右屏一镜到底，左边始终是电话，不抢到整个台口。
			if words.segment==0 and hit(0):
				cast.chorus(&"silence")
			stage.lamps.cue = &"foyer"
			portrait(&"ma",Vector2(0.516,0.589),Vector3(1.11,0.021,0.12))
			if words.segment==1 and u>=words.position_of(words.text.find("你先")):
				stage.relay.closeup.look = Vector2(-4,5)
		&"X11":
			var glare := words.position_of(words.text.rfind("看")) # 第二个「看」才瞪过来。
			stage.relay.take = &"aside"
			stage.lamps.cue = &"day"
			stage.cut(&"dear4" if u<glare else &"accuse",7 if u<glare else 9)
			if hit(0.86):
				cast.chorus(&"laugh",true)
