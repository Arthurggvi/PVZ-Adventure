## 气象台的四次穿帮。冰雹从云朵发出，风吹走「室内」，演播室与战场使用同一张预报。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## [param words] 与 [param move] 分别表示新闻台词和两句之间发生的现场事故。
func sample(words: Prompter, move: StringName) -> void:
	stage.lamps.cue = &"foyer"
	stage.height = 0.0
	stage.x = stage.Plan.MARK.x
	match move:
		&"turbine": _gone_with_the_wind()
		&"serve",&"drops",&"cube": _hail(move)
		_:
			match words.line:
				&"T01": _on_air(words)
				&"T02": _fog(words)
				&"T03": _ice_news(words.key)
				&"T04": _wind_news(words.key)
				&"T05": _sun(words)
				&"T06":
					stage.relay.take = &"stunt"
					if u>0.56:
						stage.relay.take = &"hunt"
						stage.cut(&"meteors3",6)
						if hit(0.56):
							strike(1.08,&"tapglass",-5.0)
				&"T07": _traffic(words)
				&"T08":
					stage.lamps.cue = &"winter"
					stage.relay.take = &"stunt"
					if tick%8<3:
						stage.height = 3.0
					if words.key==&"T08_01":
						stage.trucks.drive(&"crack",0.669+age)
					if words.key==&"T08_02" and hit(0.44):
						cast.chorus(&"laugh",true)

## 摄影机先端端正正，直到 [param words] 提到她的名字才顶上眼镜。
func _on_air(words: Prompter) -> void:
	if words.key==&"T01_01":
		portrait(&"anchor",Vector2(0.525,0.477),Vector3(1.16,0,0.11))
		if hit(0.45):
			pit.fx(&"tapglass",-8.0,0.76)
		return
	var name_at := words.position_of(words.text.find("丑小狸")) # 一本正经报出自己的名字。
	if u<name_at:
		if u<0.33:
			stage.relay.take = &"stunt"
		else:
			portrait(&"anchor",Vector2(0.54,0.458),Vector3(1.34,0.025,0.23))
	else:
		if hit(name_at):
			strike(0.87,&"tapglass",-4.3,1.19)
		slice(&"anchor",Vector2(0.53,0.447),Vector3(1.28,-0.096,0.42),1.28,-1.0)
		stage.strip.lid(1,0,0.39*(1.0-smoothstep(name_at,name_at+0.14,u)))

## [param words] 念得越客气，下方雾气的眼神越近。
func _fog(words: Prompter) -> void:
	stage.lamps.cue = &"winter"
	match words.key:
		&"T02_01":
			if u<0.44:
				stage.relay.take = &"stunt"
			else:
				portrait(&"anchor",Vector2(0.518,0.473),Vector3(1.238,0.038,0.23))
		&"T02_02":
			portrait(&"anchor",Vector2(0.58,0.453),Vector3(1.628,-0.063,0.41))
			if hit(0.53):
				pit.fx(&"hush",-6.3)
		&"T02_03":
			if hit(0):
				strike(1.1,&"iris",-5.7)
				catch_you(words.duration)
			stage.lamps.cue = &"hunger"
			stage.relay.take = &"hunt"
			if u>0.697:
				slice(&"pupil",Vector2(0.502,0.504),Vector3(1.092,0.079,0.725))

## 冰雹袭击之前，按 [param key] 完成三句提示。地图镜头和实际掷出点全程保持同轴。
func _ice_news(key: StringName) -> void:
	match key:
		&"T03_01":
			if u<0.56:
				stage.relay.take = &"stunt"
			else:
				portrait(&"anchor",Vector2(0.54,0.466),Vector3(1.17,0.027,0.16))
		&"T03_02":
			portrait(&"anchor",Vector2(0.539,0.408),Vector3(1.268,0.013,0.17))
		&"T03_03":
			stage.relay.take = &"stunt"
			if hit(0.15):
				pit.fx(&"blink",-5.2,0.8)
		&"T03_04":
			stage.lamps.cue = &"crime"
			if u>0.54:
				stage.cut(&"meteors4",6)
			stage.relay.take = &"hunt"
			if hit(0.55):
				strike(1.29,&"swish",-5.2,0.77)

## [param move] 分三段，从指挥棒发力、举手护头到冻在原地，台下仍按原预警判定。
func _hail(move: StringName) -> void:
	stage.lamps.cue = &"winter"
	stage.relay.take = &"stunt"
	match move:
		&"serve":
			if u<0.71:
				stage.cut(&"meteors2",4)
				if u>0.47:
					portrait(&"anchor",Vector2(0.529,0.395),Vector3(1.404,0.036,0.32))
			else:
				stage.cut(&"meteors4",3)
				stage.height = 17.0*sin((u-0.71)*PI/0.29)
				if hit(0.8):
					pit.fx(&"swoop",-6.2,1.52)
		&"drops":
			if hit(0):
				strike(0.86,&"thwack",-7.7,1.38)
			if u>0.456:
				stage.cut(&"flurry2",7)
				if hit(0.456):
					pit.fx(&"blink",-5.0,1.32)
		&"cube":
			if hit(0):
				strike(1.06,&"rime",-5.2)
			if u<0.636:
				stage.relay.take = &"mascot"
			else:
				stage.cut(&"flurry4",4)
				if hit(0.636):
					strike(1.11,&"rime",-6.4,1.56)
					stage.flash = 0.16
				stage.trucks.drive(&"crack",(u-0.636)*1.84)

## [param key] 劝市民避风时，先让稿子自己动起来。风向跟台下的加速一致。
func _wind_news(key: StringName) -> void:
	match key:
		&"T04_01":
			portrait(&"anchor",Vector2(0.521,0.467),Vector3(1.194,0,0.146))
		&"T04_02":
			var power := smoothstep(0.05,0.94,u) # 第一阵风先卷起边上的纸片。
			stage.trucks.drive(&"gust",stage.clock,power*0.565)
			stage.relay.draft = power*0.41
			if u>0.54:
				stage.cut(&"beaufort1",4)
			stage.relay.take = &"stunt"
			if hit(0.37):
				pit.fx(&"fanbelt",-7.4)
		&"T04_03":
			portrait(&"anchor",Vector2(0.529,0.46),Vector3(1.355,-0.029,0.296))
			stage.trucks.drive(&"gust",stage.clock,0.95)
			stage.relay.draft = 0.49+u*0.51

## 稳住两拍，被卷到左侧翼、贴镜、滑下，再摔回中央。字幕最后一个字先动。
func _gone_with_the_wind() -> void:
	var power := 1.0-smoothstep(0.51,0.94,u) # 风停后让两边吊架落回原位。
	stage.relay.draft = power
	stage.trucks.drive(&"gust",stage.clock,power)
	if age<0.803:
		cast.camera.afterimage(Prompter.Book.LINES[&"T04"][2][0],age/0.8)
	if u<0.316:
		stage.relay.take = &"stunt"
		if hit(0.136):
			pit.fx(&"swoop",-4.6)
		if u>0.143:
			var leap := (u-0.143)/0.173 # 先后退，再被吹到翼侧。
			stage.cut(&"beaufort3",7)
			stage.height = 84.0*sin(PI*0.75*leap)
			stage.x = 800-498.0*leap*leap
		elif tick%4>1:
			stage.cut(&"beaufort1",4)
	elif u<0.777:
		if hit(0.316):
			strike(1.6,&"squeegee",-2.1)
			stage.flash = 0.25
		if hit(0.538):
			cast.chorus(&"laugh",true)
		var slide := smoothstep(0.512,0.777,u) # 玻璃上的整张脸往下滑。
		slice(&"squall",Vector2(0.491,0.543-slide*0.216),Vector3(1.027+maxf(0.0,0.416-u)*4.8,0.117-slide*0.086,0.54))
		stage.strip.burst(0.44*power,maxf(0.0,0.456-u)*4.0)
	else:
		var fall := (u-0.777)/0.223 # 眼镜落在脸上，镜头跟回台面。
		stage.relay.take = &"stunt"
		if fall<0.343:
			stage.cut(&"beaufort3",8)
			stage.height = 118.0*(1.0-fall/0.343)
		else:
			stage.cut(&"beaufort4",8)
			if hit(0.854):
				strike(1.16,&"boot",-4.8,0.77)

## [param words] 在最安静的时候说完路况。最后两个字再把撞窗播一次。
func _traffic(words: Prompter) -> void:
	stage.relay.take = &"stunt"
	stage.lamps.cue = &"winter"
	if words.key!=&"T07_02":
		return
	if hit(0.12):
		pit.fx(&"tapglass",-10.4,0.67)
	if u>words.position_of(10):
		portrait(&"squall",Vector2(0.491,0.546),Vector3(1.077,0.029,0.243))
		if hit(words.position_of(10)):
			pit.fx(&"squeegee",-8.4,1.34)
			cast.chorus(&"laugh",true)
		stage.relay.take = &"mascot"

## [param words] 连续四番吉利话。一辆车先过电视画面，再从侧幕开出来，不发放额外道具。
func _sun(words: Prompter) -> void:
	stage.lamps.cue = &"money"
	match words.key:
		&"T05_01":
			portrait(&"anchor",Vector2(0.514,0.437),Vector3(1.17,0.016,0.16))
			if u>words.position_of(words.text.find("出殡")):
				stage.cut(&"meteors1",4)
				stage.lamps.cue = &"winter"
				if hit(words.position_of(words.text.find("出殡"))):
					pit.fx(&"ballast",-13.7,1.14)
			elif u>words.position_of(words.text.find("嫁娶")):
				stage.cut(&"meteors2",1)
		&"T05_02":
			stage.relay.take = &"stunt"
			stage.screen.motorcade = u
			if hit(0.77):
				pit.fx(&"klaxon",-6.1)
		&"T05_03":
			stage.trucks.drive(&"car",0.54*u)
			stage.relay.take = &"stunt"
			if hit(0.43):
				cast.chorus(&"ovation")
		&"T05_04":
			portrait(&"anchor",Vector2(0.53,0.479),Vector3(1.24,-0.024,0.22))
			stage.trucks.drive(&"car",0.54+0.46*u)
