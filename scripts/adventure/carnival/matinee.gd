## 压轴彩排。先看她亲手赌掉最后一枚钱，再看真演员开箱，或者一地空壳。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## 最近一次蛋壳撞窗的全场秒数，防止高帧率下挤占乐池。
var _knock := -1.0

## [param words] 是当前一个分句，[param move] 包括亲吻、出货、测量和导播重播等哑剧。
func sample(words: Prompter, move: StringName) -> void:
	_chatter()
	stage.relay.take = &"stunt"
	stage.height = 0.0
	match words.line:
		&"P01",&"P02",&"P03": _wager(words)
		&"P04",&"P11": _big(words)
		&"P05",&"P06",&"P07",&"P12",&"P13": _miniature(words)
		&"P08",&"P09",&"P10": _vacant(words)
		_: _pause(move)

## 从两只滚筒挑最近一小段时间的最强碰撞，接触力度同时改变音量和玻璃壳的音高。
func _chatter() -> void:
	var rack := stage.relay # 喷嘴和橱柜有各自的球阵。
	if stage.clock-_knock<0.143:
		return
	var impact := maxf(rack.drum.smack,rack.spray.smack) # 像素每秒。
	rack.drum.smack = 0.0
	rack.spray.smack = 0.0
	if impact<491.0:
		return
	_knock = stage.clock
	var strength := clampf((impact-491.0)*0.00143,0.0,1.0) # 热度过高时不再放大。
	pit.fx(&"tumbler",-17.0+6.37*strength,0.763+0.507*strength)

## 看着钱、亲吻钱、把钱抛出去。[param words] 使拆字镜头落在真正的「零花钱」上。
func _wager(words: Prompter) -> void:
	stage.lamps.cue = &"money"
	match words.key:
		&"P01_01":
			stage.relay.take = &"double" if u>0.58 else &"parade"
		&"P01_02":
			stage.cut(&"allowance1",9)
			if hit(0.09) or hit(0.46):
				pit.fx(&"brush",-12,1.12+0.2*u)
			if u<0.53:
				stage.height = 4.5 if tick%6<=2 else 0.0
			else:
				stage.cut(&"allowance2",7)
				if hit(0.53):
					strike(0.63,&"click",-9.0)
		&"P01_03":
			var cue := words.position_of(words.text.find("下个月")) # 提起下个月的预算时切到眼睛。
			var face := words.position_of(words.text.find("零")) # 「零」字开始把眼神光和钱对齐。
			if u<cue:
				stage.cut(&"allowance2",11)
			elif u<face:
				portrait(&"payday",Vector2(0.506,0.563),Vector3(1.02,-0.047,0.216))
			else:
				var rush := 1.0-smoothstep(face,face+0.11,u) # 切进白光后，一帧退到定格。
				slice(&"payday",Vector2(0.482,0.47),Vector3(1.274+0.43*rush,-0.068,0.44),1.073)
				stage.strip.lid(1.0,0.0,0.51+0.38*sin(age*17.0))
				stage.strip.burst(0.35+0.56*rush,0.46*rush)
			if hit(cue):
				pit.fx(&"catchlight",-9.1)
			if hit(face):
				strike(0.9,&"mint",-4.6,0.86)
		&"P02":
			stage.lamps.cue = &"winter"
			stage.cut(&"jack2" if u<0.31 else &"jack1",2 if u<0.31 else 11)
			if hit(0.33):
				cast.chorus(&"silence")
				pit.fx(&"hush",-7.6)
			stage.relay.take = &"stunt"
		&"P03_01",&"P03_02",&"P03_03":
			var count := stage.screen.count # 跟着计数窗反向数到一。
			stage.lamps.cue = [&"day",&"crime",&"money",&"winter"][count]
			if hit(0):
				stage.relay.jolt(1.35)
			stage.light = 0.73+0.105*(3-count)
			if count==3:
				if u>0.58:
					stage.cut(&"jack2",3)
			elif count==2:
				if u>0.71:
					stage.cut(&"jack1",10)
			else:
				stage.height = 61.0*sin(PI*minf(u,0.999))
				stage.cut(&"jack3",6 if u<0.64 else 10)

## 把 [param words] 的报幕声垫在真实开蛋录像上。人已经不在场时，改放倒片。
func _big(words: Prompter) -> void:
	stage.lamps.cue = &"money"
	match words.key:
		&"P04_01":
			if age<0.71:
				stage.cut(&"jack3",3)
				stage.height = 57*sin(PI*age/0.71)
			elif age<1.13:
				stage.cut(&"jack4",5)
			else:
				stage.cut(&"welcome",3)
				var f := clampf((age-1.13)/1.67,0.0,1.0) # 显影完整后，放给观众看。
				if at_second(1.13):
					strike(1.17,&"shutter",-6.1)
				replay(&"review",f,1.89+0.48*f)
		&"P04_02":
			stage.relay.take = &"hunt" if u>0.72 else &"parade"
			if hit(0.72):
				pit.fx(&"tap_mic",-7.4)
		&"P11_01":
			stage.lamps.cue = &"crime"
			if hit(0.0):
				pit.fx(&"rewind",-5.2,1.19)
			replay(&"echo",1-u,2.0,0.0,minf(1.0,u*1.91))
		&"P11_02":
			stage.lamps.cue = &"crime"
			if u<words.position_of(7):
				stage.cut(&"terms",9)
			else:
				stage.cut(&"point",10)
				tantrum((u-words.position_of(7))/maxf(0.01,1.0-words.position_of(7)))

## 当奖品小到两根手指就能捏住，观众只想听她重复那几个字。[param words] 决定剪掉哪部分前后文。
func _miniature(words: Prompter) -> void:
	var tape := stage.relay.tape # 左右屏正反片同源。
	match words.key:
		&"P05":
			stage.lamps.cue = &"dead"
			# 量完身高之后仍看同一台机位。只在「就」字上移一下眼睛。
			var doubt := words.position_of(words.text.find("就")) # 省略号留给台下的小鬼。
			portrait(&"small",Vector2(0.496,0.568),Vector3(1.04,0.082,0.09))
			stage.relay.closeup.look = Vector2(-7,2) if u<doubt else Vector2(1,2)
			if hit(0.0):
				tape.betray()
			if hit(doubt):
				pit.fx(&"plop",-11.4,1.4)
		&"P06_01":
			var big := words.position_of(words.text.find("大")) # 重音到来前保留侧眼。
			stage.lamps.cue = &"dead" if u<big else &"crime"
			stage.relay.take = &"aside"
			if u>=big:
				stage.cut(&"snap",10)
				slice(&"howler",Vector2(0.512,0.589),Vector3(1.17,-0.042,0.51),1.13,-1.0)
			if hit(big):
				strike(0.92,&"snap_zoom",-7.0)
				tape.pin(Vector2.ZERO,0.11)
		&"P06_02":
			stage.lamps.cue = &"crime"
			var cut_at := words.position_of(words.text.find("这么")) # 导播先放过她半句话，专截最后几个字。
			if u<cut_at:
				stage.cut(&"lift",9)
				stage.relay.take = &"stunt"
			else:
				if hit(cut_at):
					pit.fx(&"click",-9.6)
				replay(&"review",inverse_lerp(cut_at,1.0,u),1.51)
		&"P12_01":
			var boast := words.position_of(words.text.find("我说")) # 手指追着倒带走，她以为前一句能替自己解围。
			stage.lamps.cue = &"fraud"
			if u<boast:
				replay(&"echo",1.0-u/maxf(boast,0.01),1.25)
				if hit(0.03):
					strike(0.81,&"rewind",-8.9,1.38)
			else:
				stage.cut(&"point",9)
				stage.relay.take = &"aside"
				if hit(boast):
					pit.fx(&"click",-7.3,0.81)
		&"P12_02":
			var admission := words.position_of(words.text.find("没说")) # 回想报幕，她其实只说过「这位」。
			var name_at := words.position_of(words.text.find("演员")) # 这两个字第一次说出口，已经晚了。
			if hit(0.0):
				cast.chorus(&"silence")
			stage.lamps.cue = &"dead" if u<name_at else &"winter"
			stage.relay.take = &"peep"
			if u<admission:
				stage.cut(&"left",8)
			else:
				stage.cut(&"squint",8)
				if hit(admission):
					pit.fx(&"blink",-9.5)
			if u>=name_at:
				portrait(&"small",Vector2(0.48,0.493),Vector3(1.17,0.0,0.12))
				stage.strip.look = Vector2(7.0,2.0)
		&"P07_01",&"P13_01":
			stage.cut(&"cover",14)
			stage.lamps.cue = &"dead"
		&"P07_02",&"P13_02":
			stage.relay.take = &"aside"
			stage.lamps.cue = &"foyer"
			if hit(0.13):
				stage.relay.jolt(0.37)
				pit.sting(&"")
			if u>0.64:
				stage.cut(&"back",14)

## [param words] 从一场尴尬的空场变成一屋人盯着屏幕外的东西。
func _vacant(words: Prompter) -> void:
	stage.lamps.cue = &"dead"
	match words.key:
		&"P08":
			if u>0.4:
				stage.cut(&"script",14)
			if u>0.771:
				stage.cut(&"left",17)
				stage.relay.take = &"hunt"
				if hit(0.771):
					pit.fx(&"hinge",-13.2,0.73)
		&"P10_01":
			stage.relay.take = &"hunt"
			if hit(words.position_of(2)):
				catch_you(4.3)
				pit.fx(&"knock",-8.3,0.76)
		&"P10_02":
			stage.strip.look = Vector2(17.0,-9.0) if u<0.68 else Vector2(-6.0,0.0)
			slice(&"quiet",Vector2(0.537,0.565),Vector3(1.12,0.071,0.246),0.916,-1.0)
			if hit(0.676):
				pit.fx(&"tapglass",-7.7,0.799)
		&"P09":
			stage.lamps.cue = &"crime"
			tantrum(u)

## [param move] 为零花钱到手、演出事故和导播裸剪等默片停顿。
func _pause(move: StringName) -> void:
	match move:
		&"kiss":
			stage.lamps.cue = &"money"
			if hit(0.41):
				pit.fx(&"popper",-11.4,1.46)
		&"toss":
			stage.lamps.cue = &"money"
			stage.trucks.drive(&"coin",u)
			stage.height = 29.0*sin(PI*minf(1.0,u*1.266))
			if u>0.766:
				stage.cut(&"jack2",6)
			if hit(0):
				pit.fx(&"mint",-8.0,1.38)
			if hit(0.87):
				strike(1.09,&"lastcent",-6.7)
		&"vend":
			stage.lamps.cue = &"crime"
			stage.light = 0.558
			if hit(0.023):
				stage.relay.jolt(1.62)
			if hit(0.81):
				pit.fx(&"boot",-7.1,0.77)
		&"nobody",&"little":
			stage.lamps.cue = &"dead"
			if hit(0.04):
				pit.fx(&"puncture",-8.4,0.911 if move==&"nobody" else 1.23)
			if u>0.53:
				stage.cut(&"shock",8)
		&"measure":
			stage.lamps.cue = &"dead"
			if u>0.33:
				portrait(&"small",Vector2(0.496,0.568),Vector3(1.04,0.082,0.09))
		&"side_eye":
			stage.lamps.cue = &"dead"
			stage.relay.take = &"aside"
		&"bootleg":
			stage.lamps.cue = &"sugar"
			# 裸剪的字幕只从原句取，未来改词时也不会留下重复的旧台本。
			var raw: String = Prompter.Book.LINES[&"P06"][1][0] # 只重放这一小截，人物本身闭嘴。
			cast.camera.afterimage(raw.substr(raw.find("这么")),fmod(age,0.615),true)
			if hit(0.036):
				pit.fx(&"rewind",-6.8,0.83)
				cast.chorus(&"laugh",true)
			if u>0.59:
				stage.cut(&"back",14)
			replay(&"echo",u,1.07,0,1.0-u)
		&"listen":
			stage.relay.take = &"hunt"
			stage.lamps.cue = &"dead"
		&"boo":
			stage.lamps.cue = &"day"
			if hit(0.0):
				stage.stalls.recall()
				strike(1.09,&"shutter",-7.1)
