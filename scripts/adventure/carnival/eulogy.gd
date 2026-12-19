## 一台相机守着遗像，另一台负责揭穿哭戏。死者登场和亲属团聚均由战斗结果触发。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## [param words] 只由提词器决定，[param move] 负责归零的过门以及两次无对白的穿帮。
func sample(words: Prompter, move: StringName) -> void:
	stage.height = 0.0
	stage.lamps.cue = &"winter"
	if move==&"caught":
		_onion()
		return
	if move==&"gone":
		_empty()
		return
	match words.key:
		&"E01_01",&"E01_02",&"RE07": _weep(words.key)
		&"E02_01",&"E02_02",&"E08_01",&"E08_02",&"E08_03": _tribute(words)
		&"E03":
			if hit(0.17):
				pit.fx(&"curtain",-10.0,1.51)
			stage.lamps.cue = &"money"
			stage.relay.take = &"stunt"
			stage.light = 0.59+0.49*smoothstep(0.0,0.47,u)
		&"E04_01",&"E04_02",&"E05_01",&"E05_02": _funeral(words)
		&"E06_01",&"E06_02",&"E06_03": _still_here(words.key)
		&"E07":
			if u>words.position_of(4):
				stage.cut(&"roar",6)
				cackle((u-0.31)/0.69)
				stage.lamps.cue = &"day"
				if hit(words.position_of(4)):
					strike(1.27,&"popper",-5.2,1.24)
		_:
			if move==&"solemn" and hit(0):
				pit.fx(&"ballast",-13.5)
			if stage.posture==&"tearful1":
				portrait(&"weeper",Vector2(0.5,0.451),Vector3(1.085,0.0,0.09))

## [param key] 同时给大屏和实景换脸。第一句真诚地哭，第二句屈膝，过门时背对镜头。
func _weep(key: StringName) -> void:
	var shake: float = [-0.004,0.0,0.005,0.003,-0.003][int(tick/2.0)%5] # 两格一哭，轻轻抽动。
	if key==&"E01_01":
		portrait(&"weeper",Vector2(0.5,0.547+0.064*u),Vector3(1.087,0.0,0.14))
		if hit(0.61):
			pit.fx(&"satin",-12.0,0.82)
		if u>=0.657:
			stage.cut(&"tearful2",11)
	elif key==&"E01_02":
		if u<0.49:
			portrait(&"weeper",Vector2(0.506,0.616+shake),Vector3(1.18,shake,0.26))
		else:
			if hit(0.49):
				pit.fx(&"teardrop",-7.4)
			if u>0.85:
				stage.cut(&"tearful3",11)
			stage.strip.look = Vector2(-4,4)
			slice(&"weeper",Vector2(0.435,0.462+shake*1.2),Vector3(1.32+0.187*u,-0.061,0.41),1.29,-1)
			stage.strip.lid(1.0,0.0,(1.0-smoothstep(0.58,0.74,u))*0.61)
	else:
		portrait(&"weeper",Vector2(0.5,0.62+shake),Vector3(1.14,shake,0.28))
		if hit(0.03):
			strike(0.43,&"boot",-10.1,0.81)
		if u>0.77:
			stage.cut(&"bouquet1",16)

## 副机位着急追焦，先扫到手再对到脸。观众看到洋葱之后才准笑。
func _onion() -> void:
	if u<0.226:
		stage.relay.take = &"stunt"
		if hit(0):
			pit.fx(&"blink",-7.1,0.82)
	elif u<0.828:
		stage.lamps.cue = &"day"
		if hit(0.226):
			strike(1.39,&"shutter",-4.2)
			pit.fx(&"shallot",-5.3)
			stage.flash = 0.30
		stage.cut(&"bouquet2",8)
		if u<0.515:
			var jerk := 1.0-smoothstep(0.24,0.363,u) # 快门一过，半个洋葱先跳入画面。
			slice(&"onion",Vector2(0.521+0.109*jerk,0.557),Vector3(1.055+jerk*0.47,0.063,0.433))
			stage.strip.burst(0.53,0.95*jerk)
		else:
			portrait(&"onion",Vector2(0.507,0.553),Vector3(1.11,-0.041,0.46))
		if hit(0.456):
			cast.chorus(&"laugh",true)
	else:
		stage.cut(&"bouquet3",9)
		if hit(0.828):
			pit.fx(&"swish",-4.6,1.52)
		if hit(0.932):
			strike(0.61,&"squash",-8.3,1.52)
		stage.relay.take = &"stunt"

## [param words] 念完套话才转来敲棺材。顶光和镜头开度延用开场的主观机位。
func _tribute(words: Prompter) -> void:
	match words.key:
		&"E02_01":
			portrait(&"weeper",Vector2(0.51,0.605),Vector3(1.17,0.0,0.18))
		&"E02_02":
			stage.lamps.cue = &"dead"
			var restart := words.position_of(words.text.find("他")) # 两次「非常」之后实在找不到形容词。
			if u<restart:
				stage.cut(&"tearful4",8)
				stage.relay.take = &"aside"
				if hit(0.0):
					cast.chorus(&"silence")
				return
			if hit(restart):
				pit.fx(&"paperwork",-12.7,0.88)
			stage.cut(&"tearful1",16)
			stage.relay.take = &"stunt"
			if hit(words.position_of(words.text.find("员"))):
				cast.chorus(&"cough")
		&"E08_01":
			stage.lamps.cue = &"dead"
			stage.relay.take = &"peep"
			if hit(0):
				pit.fx(&"knock",-6.4)
			if u>0.36:
				slice(&"check",Vector2(0.491,0.49),Vector3(1.14,-0.01,0.31))
				stage.strip.lid(0.71,0.06,0.41)
		&"E08_02": stage.relay.take = &"aside"
		&"E08_03":
			stage.lamps.cue = &"sugar"
			if u>words.position_of(words.text.find("占")):
				stage.cut(&"snigger",2)
				stage.relay.take = &"hunt"
			if hit(words.position_of(words.text.find("占"))):
				pit.fx(&"hinge",-8.1,1.21)
				cast.chorus(&"laugh")

## 正常送葬和额外队伍由 [param words] 选择，上方仅按实际入场数量做反应。
func _funeral(words: Prompter) -> void:
	match words.key:
		&"E04_01":
			stage.relay.take = &"stunt"
		&"E04_02":
			if hit(0.19):
				strike(1.23,&"boot",-6.1)
				catch_you(1.29)
			stage.lamps.cue = &"crime"
			stage.relay.take = &"hunt"
			if u<0.6:
				stage.height = 39.0*sin(u*PI/0.6)
			else:
				stage.cut(&"accuse",3)
		&"E05_01":
			stage.relay.take = &"stunt"
			if hit(0.774):
				cast.chorus(&"clap")
		&"E05_02":
			stage.relay.take = &"jab"
			if hit(0.356):
				strike(0.7,&"blink",-6.0)
			if u>words.position_of(words.text.find("互相")):
				stage.cut(&"tearful4",27)
				if hit(words.position_of(words.text.find("认识"))):
					cast.chorus(&"laugh")

## 演员擅自复活。先拍空框，让右屏慢半拍跟上。
func _empty() -> void:
	stage.screen.vacate = u
	stage.lamps.cue = &"dead"
	if hit(0.07):
		pit.fx(&"squeak",-6.5,0.66)
	if u>0.52:
		stage.cut(&"shock",7)
		stage.relay.take = &"portrait"
		if hit(0.52):
			pit.fx(&"blink",-6.5,0.91)
	else:
		stage.relay.take = &"stunt"

## [param key] 一句比一句失态。返场的演员已经被释放到台下，不在上屏替换物种。
func _still_here(key: StringName) -> void:
	match key:
		&"E06_01":
			scream(u)
			if hit(0.17):
				strike(1.27,&"snap_zoom",-5.7)
		&"E06_02":
			stage.lamps.cue = &"crime"
			tantrum(u)
			if hit(0.28):
				strike(1.28,&"boot",-4.9)
				cast.chorus(&"laugh",true)
		&"E06_03":
			if u>0.38:
				stage.cut(&"tearful2",11)
				portrait(&"weeper",Vector2(0.477,0.613),Vector3(1.16,0.025,0.34))
				if hit(0.38):
					pit.fx(&"teardrop",-4.8,0.88)
			else:
				stage.relay.take = &"stunt"
