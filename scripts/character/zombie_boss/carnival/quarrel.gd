## 五层喝倒彩。第一次跟全场对骂，后来只质问第三排，最后都得亲手把笑脸按回去。
extends "res://scripts/character/zombie_boss/carnival/turn.gd"

## 第一次隔着包厢骂回去，第二次认出了熟人。同一场跨过半血仍记得他。
var recognized := false

## 此段的刻度是战斗秒，与破防倒计时共用。动作减速不得延长易伤。
func sample() -> void:
	if cue(0):
		length = 8.0
		recognized = stage.acts.disputes>0
		stage.mic.clear()
		stage.band.fx(&"pickup",-9.5,0.74)
		stage.band.pause_for_laughs = 6.7
		stage.feeds.pop = 0.29 if recognized else 0.8
		stage.feeds.loop = -1.0
		stage.house.lamps.cue = &"crime" if red else &"money"
	if cue(0.55):
		stage.band.fx(&"squeak",-12.0,0.82)
	if cue(1.19):
		stage.acts.disputes += 1
		if recognized:
			stage.mic.say(&"B32",8,true,[1.06,2.05,1.68])
			stage.band.fx(&"satin",-13.5,0.91)
			stage.feeds.pop = 0.18
		else:
			stage.mic.say(&"B22",9,true,[1.13,2.41,1.35])
			stage.band.fx(&"snap_zoom",-10.4,1.22)
			stage.feeds.pop = 1.0
		stage.band.pause_for_laughs = 1.7
	if recognized:
		# 她只盯住第三排那一席。台下空一拍，等她索回签名才有人笑。
		if cue(1.91):
			stage.house.stalls.buck(Vector2(1505,313),0.56)
		if cue(2.25):
			stage.desk.cast.chorus(&"silence")
		if cue(4.33):
			stage.band.fx(&"blink",-15.5,0.78)
	else:
		if cue(1.91):
			stage.band.fx(&"swish",-11.9,1.36)
			stage.house.stalls.buck(Vector2(75,435),0.94)
		if cue(2.55):
			stage.band.fx(&"swoop",-11.5,1.62)
			stage.house.stalls.buck(Vector2(1505,313),1.0)
		if cue(3.23):
			stage.desk.cast.chorus(&"silence")
		if cue(3.61) or cue(4.09) or cue(4.55):
			stage.band.fx(&"boot",-7.8,1.2-beat*0.068)
			punch(host.global_position,0.68)
	if cue(5.99 if recognized else 5.25):
		stage.desk.cast.chorus(&"laugh",true)
		stage.band.pause_for_laughs = 7.0
	# 三张挤脸画稿都遮住了嘴。等质问出口，才动手把嘴角掰回来。
	if cue(6.09):
		stage.band.fx(&"squash",-10.2,1.56)
		stage.feeds.pop = 0.31 if recognized else 0.88
	if cue(6.29):
		stage.band.fx(&"stretch",-8.6,1.12)
	if cue(6.49):
		stage.band.fx(&"elastic",-8.9,1.36)
	if cue(6.7):
		stage.band.seats.stop()
		stage.band.pause_for_laughs = 0.0
		stage.band.fx(&"ding",-8.6,1.21)
		stage.mic.say(&"B23",1,true,[2.3])
		stage.house.stalls.buck(Vector2(800,304),0.46)
	var pose: StringName = &"jeered1" # 后面的切换以鼻尖、视线和手势为先。
	var press := 0.0 # 跺脚或夹脸时短暂变形。
	var incline := 0.0 # 道谢时端正地向观众屈身。
	if beat>=6.7:
		pose = &"manners4"
		incline = -0.086*sin(PI*progress(6.96,7.82))
	elif beat>=6.49:
		pose = &"manners3"
	elif beat>=6.29:
		pose = &"manners2"
	elif beat>=6.09:
		pose = &"manners1"
	elif recognized and beat>=4.33:
		pose = &"rancor4"
		incline = -0.038*(1.0-smoothstep(4.33,4.59,beat))
	elif recognized and beat>=3.63:
		pose = &"rancor2"
	elif recognized and beat>=2.25:
		pose = &"spleen1"
	elif recognized and beat>=1.19:
		pose = &"hijack2"
		incline = 0.062*smoothstep(1.19,1.46,beat)
	elif beat>=4.71:
		pose = &"tantrum4"
		incline = sin(floorf(beat*17)*4.27)*0.041*(1.0-smoothstep(5.48,6.04,beat))
	elif beat>=3.23:
		var stomp := fposmod(beat-3.61,0.47) # 三下重音之间她还在空中举脚。
		pose = &"tantrum2" if stomp>0.26 else &"tantrum3"
		press = 0.13*(1.0-smoothstep(0,0.21,stomp))
	elif beat>=2.55:
		pose = &"tantrum1"
	elif beat>=1.91:
		pose = &"jeered4"
	elif beat>=1.19:
		pose = &"jeered3"
		press = -0.076*(1.0-smoothstep(1.19,1.41,beat))
	elif beat>=0.55:
		pose = &"jeered2"
	rig.put(pose,Vector2.ZERO,rig.HEIGHT,incline,Vector2(1.0+press,1.0-press))

## 离场或被半血镜头打断都必须归还音乐和追光。
func wrap() -> void:
	stage.band.pause_for_laughs = 0.0
	stage.house.lamps.cue = &"crime" if red else &""
