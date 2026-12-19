## 年度典礼。提名时右屏从主持人切到台下，听感言时再退回奖杯落地前那一秒。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## 吊具与底座共用台板上的掌心位置。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")

## [param words] 控制封套、念名和变更奖项；[param move] 表示脱手、烟散与听取感言。
func sample(words: Prompter, move: StringName) -> void:
	stage.relay.take = &"stunt"
	stage.lamps.cue = &"money"
	stage.height = 0.0
	match words.line:
		&"AW01",&"AW02": _seal(words)
		&"AW03",&"AW10": _crush(words)
		&"AW04",&"AW08",&"AW09": _interview(words)
		&"AW05",&"AW06",&"AW07",&"AW11": _embarrassed(words)
		_: _drop(move)

## 从金框里拉出候选人的那一刻，他们就成了摄影机的主角。
func _audience() -> void:
	stage.relay.take = &"honor"
	stage.relay.tape.wind(1,1.0,1.978,0.0)

## 按 [param words] 的停顿拆信、停住、看镜头，用指头点出四格群戏。
func _seal(words: Prompter) -> void:
	match words.key:
		&"AW01_01":
			stage.relay.take = &"parade"
			if hit(words.position_of(7)):
				strike(0.59,&"shutter",-7.8)
				cast.chorus(&"clap")
		&"AW01_02":
			if u<0.25:
				stage.height = sin(PI*u*4)*18.0
			elif u>0.71:
				portrait(&"verdict",Vector2(0.509,0.541),Vector3(1.08,0.032,0.16))
				if hit(0.71):
					pit.fx(&"catchlight",-9.0,1.06)
		&"AW02_01":
			var open := words.position_of(5) # 念到「最佳」时拆得太快，差点儿把自己念出来。
			var prize := words.position_of(12) # 念完「表演奖」后空两拍。
			if hit(0.0):
				pit.fx(&"envelope",-6.1)
			if u>=open and u<prize:
				stage.cut(&"envelope3",12)
			elif u>=prize:
				var rush := maxf(0.0,1.0-(u-prize)*13.2) # 一停下来就冲进一双眼睛里。
				slice(&"verdict",Vector2(0.508,0.457),Vector3(1.23+0.76*rush,0.08,0.348),1.19,-1.0)
				stage.strip.lid(1.0,0.0,0.53+0.39*rush)
				stage.strip.burst(0.052+0.62*rush,0.38*rush)
				if hit(prize):
					strike(1.18,&"snap_zoom",-6.3,0.83)
		&"AW02_02":
			if hit(0):
				stage.screen.tune(&"nominees")
			_audience()
			stage.height = maxf(0.0,29.0*sin(PI*minf(1,u*2.47)))
			for i: int in stage.screen.nominees.size(): # 相纸摔到金框的时刻。
				if at_second(0.137+i*0.178):
					strike(0.68,&"shutter",-9.4,0.91+0.16*i)
			if hit(0.67):
				cast.chorus(&"ovation")

## [param words] 里的「沉」「甸」「甸」三下各压垮一层东西。第一次是绞盘，最后是膝盖。
func _crush(words: Prompter) -> void:
	var foot := Plan.HANDS.y # 两只手臂伸直时的高度。
	var swing := 0.0 # 弹簧脱钩从零开始，负数表示吊索仍在下放。
	_audience()
	match words.key:
		&"AW03_01":
			if hit(0.0):
				stage.staff.show_cel(stage.staff.Cel.PEEK,words.duration+0.68)
				pit.fx(&"capstan",-6.1,1.31/words.duration)
			stage.relay.take = &"stunt"
			foot = lerpf(-12.0,Plan.HANDS.y-23.0,smoothstep(0.14,0.96,u))
			swing = u-1.0
		&"AW03_02":
			var heavy := words.position_of(words.text.find("抬")) # 第一个重音压上摊开的手。
			var slip := words.position_of(words.text.find("对")) # 左手突然发滑。
			var knee := words.position_of(words.text.find("再高")+1) # 一下塌腰，底座从一双手掌落到另一张原画的手心。
			if hit(heavy):
				strike(1.16,&"guywire",-5.7)
			if hit(slip):
				strike(0.76,&"boot",-7.5,0.7)
			if hit(knee):
				strike(1.27,&"buckling",-4.2)
				stage.staff.show_cel(stage.staff.Cel.HORROR,0.49)
			swing = (u-heavy)*words.duration
			if u<heavy:
				foot -= 23*(1.0-smoothstep(heavy-0.136,heavy,u))
			elif u>=knee:
				foot = Plan.BURDEN.y
				stage.cut(&"honours3",11)
			elif u>=slip:
				swing *= 1.48
		&"AW10":
			stage.lamps.cue = &"crime"
			swing = 3.0+age
			foot = Plan.BURDEN.y
			stage.relay.take = &"stunt"
			if hit(words.position_of(4)):
				stage.relay.jolt(1.13)
				pit.fx(&"elastic",-7.2,0.831)
	var shake := sin(stage.clock*91)*stage.impact*5 # 沿用主持人在台板上受力的纵向抖动。
	stage.trucks.drive(&"trophy",foot+shake,swing)

## 先在右屏直播，再把话筒递给慢放的爆响。按 [param move] 调出同一卷，不再制造伤害。
func _drop(move: StringName) -> void:
	match move:
		&"award_drop":
			_audience()
			if hit(0):
				strike(1.18,&"guywire",-4.8,0.77)
			stage.height = 44.0*sin(PI*minf(1.0,u*1.37))
			if hit(0.728):
				pit.fx(&"boot",-5.7,0.91)
		&"dust":
			_audience()
			if hit(0):
				stage.relay.jolt(1.52)
				stage.impact = 1.26
			if u>0.34:
				stage.cut(&"condolences1",8)
			if u>0.71:
				stage.lamps.cue = &"dead"
		&"obituary":
			stage.lamps.cue = &"dead"
			var cursor := 0.23+0.68*u # 末尾留六格灰雾，撞击由十格前奏推到这一段约六成处。
			replay(&"echo",cursor,1.87,0,cursor)
			if hit(0.029):
				pit.fx(&"swish",-9.4,0.51)
			if hit(0.602):
				strike(0.54,&"bang",-5.9,0.408)
				stage.height = 7.0
			if u>=0.579:
				stage.lamps.cue = &"ghost"
				stage.height = 9.0*sin(PI*smoothstep(0.579,0.76,u))

## [param words] 是唯一的口型来源。感言播放时整台人停止讲话，直到翻译结束才让观众笑。
func _interview(words: Prompter) -> void:
	match words.key:
		&"AW04":
			var award := words.position_of(words.text.find("最佳")) # 「最佳」开口才露真名。
			if u>=award:
				if hit(award):
					stage.screen.tune(&"corpse")
					strike(1.42,&"stamp",-4.3,0.82)
					cast.chorus(&"ovation")
				stage.cut(&"envelope4",6)
				portrait(&"verdict",Vector2(0.526,0.712),Vector3(1.087,-0.113,0.384))
			elif u>0.387:
				stage.cut(&"envelope3",11)
		&"AW08_01":
			replay(&"review",0.704,1.83)
			if hit(0.21):
				pit.fx(&"tap_mic",-7.7)
		&"AW08_02":
			if hit(words.position_of(3)):
				pit.fx(&"rewind",-8.0,0.86)
			replay(&"echo",0.708-u*0.48,1.84,0,0.708-u*0.48)
		&"AW09_01":
			stage.lamps.cue = &"dead"
			if hit(0.21):
				pit.fx(&"teardrop",-8.6)
		&"AW09_02":
			stage.lamps.cue = &"ghost"
			portrait(&"weeper",Vector2(0.51,0.467),Vector3(1.12,-0.066,0.17))
		&"AW09_03":
			var neighbor := words.position_of(words.text.find("换")) # 她含着泪把话送到玩家面前。
			if hit(neighbor):
				catch_you(2.13)
				strike(0.88,&"shutter",-6.7)
			if u>=neighbor:
				slice(&"verdict",Vector2(0.511,0.562),Vector3(1.02,-0.05,0.41),0.991)
			if hit(words.position_of(words.text.find("养"))):
				cast.chorus(&"laugh")

## [param words] 区分撤空与没炸够两株。被拒奖的只好请镜头改拍自己。
func _embarrassed(words: Prompter) -> void:
	match words.key:
		&"AW06_01":
			if u>words.position_of(1):
				_audience()
		&"AW06_02":
			stage.lamps.cue = &"dead"
		&"AW06_03":
			stage.lamps.cue = &"foyer"
			stage.relay.take = &"peep"
			var please := words.position_of(words.text.find("留")) # 本来想发火，结果要央求人家留一位得奖者。
			if hit(please):
				strike(0.67,&"snap_zoom",-9.1)
			if u>please:
				stage.cut(&"please3",7)
			if hit(0.88):
				cast.chorus(&"laugh")
		&"AW11_01":
			stage.lamps.cue = &"dead"
			if hit(0.0):
				pit.fx(&"guywire",-9.0,0.86)
		&"AW11_02":
			stage.relay.take = &"peep"
			if hit(words.position_of(words.text.find("粘"))):
				stage.staff.show_cel(stage.staff.Cel.HORROR,0.74)
				pit.fx(&"squash",-7.4,0.91)
			if hit(0.87):
				cast.chorus(&"cough")
		&"AW05_01":
			stage.relay.take = &"peep"
			if hit(0.36):
				pit.fx(&"lens",-7.2,0.71)
			if u>0.6:
				stage.cut(&"squint",8)
		&"AW05_02":
			stage.lamps.cue = &"dead"
			if hit(0.28):
				cast.chorus(&"silence")
				pit.fx(&"blink",-6.1)
			stage.relay.take = &"hunt"
		&"AW07":
			if u>0.39:
				stage.lamps.cue = &"sugar"
				stage.relay.take = &"parade"
