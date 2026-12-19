## 无须报幕的几秒钟。跟着她的兴致切机位，离场仍能让下一档自然接上。
extends "res://scripts/adventure/carnival/entracte.gd"

## [param words] 是串词或即兴反应，[param move] 包括无声投花和花落空以后的停顿。
func sample(words: Prompter, move: StringName) -> void:
	if stage.screen.channel==&"rose":
		_ceremony(words,move)
	elif words.line in [&"I03",&"I09",&"I10",&"I11",&"I12",&"I14"] or move in [&"ballot",&"recruit",&"parcel",&"elected"]:
		_survey(words,move)
	else:
		super.sample(words,move)

## 送玫瑰的手法按台下的实况转播。用 [param words] 区分三句邀约和逃婚，用 [param move] 推动投花动作。
func _ceremony(words: Prompter, move: StringName) -> void:
	stage.lamps.cue = &"sugar"
	stage.relay.take = &"stunt"
	stage.height = 0.0
	var zoom := 1.239+0.01275*sin(stage.clock*7.31) # 花心占左屏四成，拍到整株的身量。
	stage.relay.tape.wind(0,1.0,zoom,0)
	match words.line:
		&"RO01",&"RO02",&"RO03": _woo(words)
		&"ST06":
			stage.relay.take = &"portrait"
			stage.relay.tape.wind(0,1.0,zoom+0.2225*u,0)
			if hit(0.268):
				pit.fx(&"catchlight",-10.5,1.23)
		&"RO04":
			stage.lamps.cue = &"dead"
			stage.relay.tape.wind(0,1.0,zoom,1.0)
			match words.key:
				&"RO04_01":
					if hit(0.31):
						cast.chorus(&"cough")
				&"RO04_02":
					if hit(0):
						stage.staff.show_cel(stage.staff.Cel.PEEK,0.97)
					stage.relay.take = &"hunt"
				&"RO04_03":
					if u>=words.position_of(4):
						stage.lamps.cue = &"day"
						stage.cut(&"welcome",3)
						stage.relay.take = &"parade"
						if hit(words.position_of(4)):
							strike(0.82,&"crockery",-6.2)
							cast.chorus(&"laugh")
		&"LA02":
			if hit(0):
				cast.chorus(&"clap")
			stage.height = 3.6 if tick%5<2 else 0.0
		_: _pitch(move)

## [param words] 由抛花先说退婚，或者叮嘱对方要说自己愿意。
func _woo(words: Prompter) -> void:
	if hit(0.0) and words.key!=&"RO02_02":
		pit.fx(&"satin",-7.2,0.754)
		pit.fx(&"flutter",-8.2)
	match words.key:
		&"RO01":
			var gift := words.position_of(words.text.find("接")) # 交代完条件才递花。
			var glance := words.position_of(2) # 抢在开价之前装委屈。
			if u>=glance and u<gift:
				if hit(glance):
					strike(0.69,&"flutter",-6.3)
				slice(&"bride",Vector2(0.492,0.466),Vector3(1.41-0.39*u,-0.057,0.26),0.98,-1)
				stage.strip.lid(1.0,0.0,0.67)
			elif u>=gift:
				stage.cut(&"trousseau2",24)
				portrait(&"bride",Vector2(0.512,0.554),Vector3(1.03,0.036,0.19))
		&"RO02_01":
			if u>0.39:
				stage.cut(&"trousseau2",24)
				portrait(&"bride",Vector2(0.514,0.514),Vector3(1.09,0.088,0.19))
		&"RO02_02":
			stage.lamps.cue = &"sugar"
			if hit(words.position_of(words.text.find("女孩子"))):
				strike(0.84,&"flutter",-6.7,1.21)
			if u>0.49:
				portrait(&"bride",Vector2(0.507,0.718),Vector3(1.19,0.027,0.46))
		&"RO03":
			var tease := words.position_of(words.text.find("待会")) # 先递花，等他伸手才开始耍人。
			var away := words.position_of(words.text.find("自愿")) # 说到自愿时不敢看人。
			if u<tease:
				stage.cut(&"trousseau2",24)
			elif u<away:
				portrait(&"bride",Vector2(0.511,0.55),Vector3(1.04,-0.011,0.14))
			else:
				stage.relay.take = &"blush"
				stage.cut(&"trousseau2",24)
				if hit(away):
					pit.fx(&"catchlight",-8.1,1.29)

## 玫瑰改投快速球。[param move] 的每张原画都只在真正过拍时换，花的速度独立。
func _pitch(move: StringName) -> void:
	match move:
		&"windup":
			stage.lamps.cue = &"crime"
			stage.screen.accent = true
			if hit(0):
				strike(1.36,&"boot",-5.6)
		&"fastball":
			stage.lamps.cue = &"crime"
			stage.screen.accent = true
			if hit(0):
				stage.relay.jolt(1.45)
			if u>=0.196 and u<0.67:
				stage.cut(&"homerun2",10)
			elif u>=0.67:
				stage.cut(&"homerun3",7)
				stage.screen.accent = false
			stage.relay.tape.wind(0,1.0,1.025+0.18*u,0.0)
		&"vacant",&"bonk":
			stage.lamps.cue = &"dead"
			stage.relay.tape.wind(0,1.0,1.3225,1.0 if move==&"vacant" else 0.0)
			if hit(0):
				stage.relay.jolt(0.94)
		&"society":
			stage.screen.accent = true
			stage.height = 2.7 if tick%6<3 else 0.0

## [param words] 区分纸板和真人；[param move] 接住两句之间的投票和关闸。
func _survey(words: Prompter, move: StringName) -> void:
	stage.height = 0.0
	stage.relay.take = &"stunt"
	match words.line:
		&"I03": _ask(words)
		&"I09",&"I10",&"I11": _mail_order(words)
		&"I12": _count_vote(words)
		&"I14": _abstain(words)
		_:
			match move:
				&"ballot":
					stage.lamps.cue = &"foyer"
					var poll := stage.relay.ballot # 只用画面提示倒计时，不抢字幕。
					poll.closing = u
					var chosen := poll.choice # 空手按下才有明确答复。
					var side := poll.hover if chosen==0 else chosen # 在观众移动时用身体引导它。
					if chosen!=0:
						# 锁票时只改纸面，先读清问题，开票后才给输赢反应。
						stage.cut(&"please3",7)
					elif side<0:
						stage.cut(&"please2",8)
					else:
						stage.cut(&"please3",7)
					if chosen==0 and (hit(0) or hit(0.33) or hit(0.66)):
						pit.fx(&"ratchet",-8.3,0.87+u)
				&"recruit":
					stage.lamps.cue = &"day"
					stage.x = lerpf(800.0,875.0,smoothstep(0.03,0.4,u))
					stage.height = 22.0*sin(PI*smoothstep(0,0.45,u))
					stage.trucks.drive(&"cardboard",age,0)
					if hit(0):
						strike(1.07,&"plop",-6.4,0.83)
				&"parcel":
					stage.lamps.cue = &"money"
					stage.trucks.drive(&"cardboard",stage.clock,0)
					if hit(0):
						cast.chorus(&"laugh",true)
				&"elected":
					stage.lamps.cue = &"day"
					stage.relay.take = &"aside"

## [param words] 第二句问出口前不让误触选中。答题中手不断指向对自己有利的一侧。
func _ask(words: Prompter) -> void:
	stage.lamps.cue = &"sugar"
	if words.segment==0:
		stage.relay.take = &"parade"
		if hit(0):
			pit.fx(&"ding",-6.3)
		return
	if hit(0):
		stage.relay.ballot.begin()
		pit.fx(&"latch",-7.2)
	var vote := stage.relay.ballot.choice # 锁键瞬间连脸都僵住，问题仍然念完。
	if vote!=0:
		stage.cut(&"please3",7)
		return
	if u>0.31 and u<0.78:
		stage.cut(&"please2",4)
	elif u>=0.78:
		stage.cut(&"please3",7)
	stage.height = maxf(0,24.0*sin(PI*smoothstep(0.21,0.46,u)))

## 纸板自报家门。[param words] 给两件道具用同一组唇形，台上的人只张大嘴，不对纸板的词。
func _mail_order(words: Prompter) -> void:
	var tube := stage.screen # 制作方已经在左屏打起广告。
	stage.lamps.cue = &"money"
	if words.line==&"I09":
		# 左边留给即将入场的纸板，右边一直看她。先听完大话，再揭价签。
		stage.relay.take = &"aside"
		if words.segment==0:
			stage.lamps.cue = &"dead"
			if hit(0):
				cast.chorus(&"silence")
		return
	tube.cardboard = stage.mouth if words.line==&"I10" else 0
	stage.trucks.drive(&"cardboard",stage.clock,tube.cardboard)
	if words.line==&"I10":
		stage.mouth = 0
		tube.price = words.segment
		tube.accent = words.segment>0
		if hit(0):
			if words.segment==0:
				pit.fx(&"jaws",-9.1)
			if words.segment==1:
				strike(1.41,&"pricegun",-5.4)
			if words.segment==2:
				strike(1.17,&"stamp",-5.4,1.27)
		if words.segment==0 and (hit(0.24) or hit(0.47) or hit(0.76)):
			pit.fx(&"jaws",-10.9,0.91+u*0.37)
	else:
		stage.lamps.cue = &"crime"
		if words.segment==0:
			if hit(0.4):
				pit.fx(&"hush",-7.4)
		else:
			if hit(0):
				pit.fx(&"folding",-8.4)
			stage.height = 21*sin(PI*smoothstep(0.0,0.49,u))
			if u>=words.position_of(words.text.find("八")):
				stage.cut(&"carton4",9)

## [param words] 数到一就结束唱票。右屏锁键只出现一次，最后一锤落在「全」字上。
func _count_vote(words: Prompter) -> void:
	var gavel := words.position_of(words.text.find("全")) # 与字幕翻页共用第一音节。
	stage.lamps.cue = &"day" if u>=gavel else &"foyer"
	if u<gavel:
		stage.relay.take = &"aside"
		return
	stage.cut(&"salute",5)
	stage.relay.take = &"aside"
	if hit(gavel):
		strike(0.67,&"stamp",-7.7,1.18)

## [param words] 决定什么时候把追光摇到嘉宾脸上，镜框以下的玩家输入和植株不受影响。
func _abstain(words: Prompter) -> void:
	stage.lamps.cue = &"dead"
	if words.segment==1:
		if hit(words.position_of(words.text.find("打"))):
			catch_you(4.0)
			strike(1.54,&"shutter",-6.0)
		if u>=words.position_of(words.text.find("打")):
			stage.relay.take = &"hunt"
			stage.trucks.drive(&"beam",u)
	elif words.segment==2:
		stage.lamps.cue = &"day"
		if u>0.57:
			slice(&"quiet",Vector2(0.481,0.523),Vector3(1.12,-0.057,0.25),1.034)
		else:
			stage.trucks.drive(&"beam",1+u)
		if hit(0.56):
			cast.chorus(&"laugh")
