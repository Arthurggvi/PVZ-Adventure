## 串场短喜剧。台上的物件、双屏的审查信号和台口机关使用同一段落的表演时间。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## 只在没有节目机关占用时使用。[param words] 是当前开麦的一句，[param move] 也包括救不了场的几秒钟。
func sample(words: Prompter, move: StringName) -> void:
	if move==&"contraband":
		_unwrap()
	elif move==&"silence":
		stage.relay.take = &"stunt" if u>0.071 else &"wilt"
		stage.lamps.cue = &"dead"
		pit.pause_for_laughs = 4.0*(1.0-smoothstep(0.41,0.93,u))
		if hit(0.21):
			stage.stalls.stare(1.91,-1)
	elif words.line==&"I01":
		_censors(words)
	elif words.line==&"I02":
		_tray(words)
	elif words.line==&"I04":
		_chair(words)
	elif words.line==&"I05":
		_grin(words)
	elif words.line in [&"I06",&"I07",&"I08"]:
		_ringside(words)
	elif words.line==&"I15":
		_lighting(words)
	elif move==&"mirror":
		stage.lamps.cue = &"sugar"
		portrait(&"genuine",Vector2(0.51,0.51),Vector3(1.06,-0.064,0.16))
		if hit(0.18):
			pit.fx(&"catchlight",-9.1)
	elif words.line==&"I16" or move in [&"watch",&"snap_guest"]:
		_look_up(move)
	elif words.line in [&"ST03",&"ST04",&"ST05"]:
		_encore(words)

## 挤在左右两路的审查员永远慢半拍。[param words] 提供黑条第一次冲上脸的时刻。
func _censors(words: Prompter) -> void:
	var ban := words.position_of(words.text.find("节目")) # 还没说到“毙”就先出手。
	if u<ban:
		if hit(0.0):
			pit.fx(&"paperwork",-8.0,1.21)
		stage.relay.take = &"stunt" if u<0.315 else &"double"
		return
	if hit(ban):
		strike(0.73,&"stamp",-6.1,1.194)
	var second := words.position_of(words.text.find("毙")) # 右屏又晚了一拍。
	if hit(second):
		strike(1.0,&"stamp",-5.4,0.819)
		cast.chorus(&"laugh",true)
	stage.lamps.cue = &"siren"
	stage.relay.take = &"banned"
	stage.relay.u = 1.0 if u>=second else 0.0

## 观众能比导播更早看到实物。[param words] 给出招呼场务的呼声。
func _tray(words: Prompter) -> void:
	var call := words.position_of(3) # 说完“后台”才出场。
	var entrance := smoothstep(call,call+0.314,u) # 场务的运动减速先于紧张特写。
	if hit(call):
		pit.fx(&"chairs",-8.4,1.52)
	if u<call:
		stage.relay.take = &"aside"
		return
	stage.trucks.drive(&"bath",0.43*entrance,0.0)
	stage.relay.take = &"taboo"
	stage.lamps.cue = &"crime"
	if hit(0.641):
		pit.fx(&"openwire",-7.0,1.36)
		cast.chorus(&"silence")
	if u>=0.637:
		stage.cut(&"point",2)
	if u>0.866:
		stage.cut(&"left",8)

## 一声响，一口回气。丑小狸还在等正主登场，右柜先给一只橡皮鸭独占镜头。
func _unwrap() -> void:
	var gasp := 1.0-smoothstep(0.0,0.21,u) # 被挤响的瞬间托盘颠一下。
	if hit(0.0):
		strike(0.87,&"bath",-5.1)
	if hit(0.428):
		cast.chorus(&"laugh",true)
	stage.trucks.drive(&"bath",0.43+0.57*u,gasp)
	stage.lamps.cue = &"sugar" if u<0.35 else &"winter"
	stage.relay.take = &"toy" if u<0.57 else &"blush"
	if u>=0.57:
		stage.cut(&"cover",14)

## [param words] 从举手示意开始。凳子在上一句话抽走，人落地先停帧，再伸指头。
func _chair(words: Prompter) -> void:
	stage.lamps.cue = &"money"
	if words.segment==0:
		stage.relay.take = &"stunt"
		var sit := words.position_of(words.text.find("坐")) # 主持人从伸手往后摸到踩空。
		var pull := maxf(0.735,words.position_of(words.text.find("吗"))) # 抽凳子时让观众抢先看到绷紧的环扣。
		if hit(0.013):
			pit.fx(&"chairs",-7.1,1.24)
		if u>=sit:
			stage.cut(&"sitdown2",1)
		if hit(pull):
			pit.fx(&"tripwire",-2.5)
		stage.trucks.drive(&"bench",0.827*minf(1.0,u/pull)+0.31*smoothstep(pull,1.0,u))
		if u>=pull+0.063:
			stage.cut(&"sitdown3",7)
			stage.height = 12.0+24.0*smoothstep(pull+0.058,1.0,u)
			stage.relay.take = &"double"
		return
	var contact := minf(0.182/words.duration,words.position_of(2)*0.59) # 在反问之前先摔一跤。
	stage.trucks.drive(&"bench",1.137+minf(0.92,age*1.73))
	stage.height = 36.0*(1.0-pow(minf(1.0,u/maxf(contact,0.001)),2.0))
	stage.relay.take = &"double"
	if u<contact:
		return
	if hit(contact):
		strike(1.54,&"trapfloor",-3.4)
		stage.slap()
		cast.chorus(&"laugh",true)
	var point := words.position_of(words.text.find("这")) # 为指责观众保留一个休止。
	stage.cut(&"sitdown4",9)
	stage.lamps.cue = &"siren" if u>=point else &"day"
	stage.relay.take = &"jab" if u<point else &"stunt"
	if hit(point):
		strike(0.91,&"snap_zoom",-6.3)
		catch_you(1.823)
	if u>=point and u<point+0.183:
		slice(&"tantrum",Vector2(0.501,0.548),Vector3(1.32+0.32*(u-point),-0.061,0.491),1.197)
		stage.strip.burst(0.591,1.0-smoothstep(point,point+0.03,u))

## 在 [param words] 的省略号里挤笑。左右眼、手指、两颗大牙同步失去力气。
func _grin(words: Prompter) -> void:
	if words.segment==0:
		var show := words.position_of(2) # 她喊完“啊”才腾出两只手来。
		stage.lamps.cue = &"hunger"
		if u<show:
			stage.relay.take = &"stunt"
			if hit(0):
				strike(0.84,&"swoop",-6.0)
			return
		var reach := smoothstep(show,show+0.12,u) # 笑容在拉满后硬停。
		stage.cut(&"sweets2",3)
		stage.relay.take = &"teeth"
		if hit(show):
			pit.fx(&"stretch",-3.8)
		if u<show+0.41*(1.0-show):
			portrait(&"cheese",Vector2(0.502,0.604),Vector3(1.006,0,0.084))
			stage.relay.take = &"clench"
		pit.pause_for_laughs = 4.0*reach
		return
	var speak := words.position_of(2) # 省略号结束后恢复说话的口型，不在两指之间叠嘴片。
	var break_at := speak*0.452 # 没等到掌声。
	if hit(break_at):
		pit.fx(&"sag",-5.1)
		catch_you(1.98)
	pit.pause_for_laughs = 5.0-3.0*smoothstep(break_at,speak+0.085,u)
	stage.lamps.cue = &"winter" if u>=break_at else &"hunger"
	if u<speak:
		var broken := u>=break_at # 原位换画，前后两次手指都按在同一侧。
		stage.cut(&"sweets3" if broken else &"sweets2",8)
		var close := stage.relay.closeup # 整张脸在两侧电视上停一小会儿。
		close.look = Vector2(-4.0 if tick<9 else 4.0,0)
		portrait(&"grimace" if broken else &"cheese",Vector2(0.502,0.604),Vector3(1.006,0,0.084))
		if u<break_at*0.61 or u>break_at+0.106:
			stage.relay.take = &"wilt" if broken else &"teeth"
		else:
			stage.relay.take = &"quiver" if broken else &"clench"
		return
	stage.cut(&"sweets4",11)
	stage.relay.take = &"wilt"
	if u>0.776:
		pit.pause_for_laughs = 2.0+2.0*smoothstep(0.79,1.0,u)

## [param words] 由观众的上一声反应挑选，观众席也要在台词里回头。
func _ringside(words: Prompter) -> void:
	match words.key:
		&"I06":
			var blow := words.position_of(words.text.find("哪")) # 跺脚后才发现他们在看自己。
			if u<blow:
				stage.relay.take = &"peep"
			else:
				if hit(blow):
					catch_you(1.96)
				tantrum(inverse_lerp(blow,1.0,u))
		&"I07_01":
			stage.relay.take = &"parade" if u<0.405 else &"portrait"
			if hit(0.49):
				stage.stalls.snapshot(-1)
			if u>0.73:
				stage.cut(&"please1",2)
		&"I07_02":
			var free := words.position_of(words.text.find("买")) # 导播从前排找出了逃票人。
			stage.relay.take = &"portrait" if u<free else &"blush"
			if hit(free):
				strike(0.751,&"shutter",-4.1)
				catch_you(2.315,-1)
			if u>0.7:
				stage.cut(&"snigger",4)
			if hit(0.7):
				stage.staff.show_cel(stage.staff.Cel.HORROR,0.821)
		&"I08":
			stage.relay.take = &"double" if u<0.61 else &"hunt"
			if hit(words.position_of(words.text.find("差"))):
				strike(1.04,&"thwack",-5.0,0.836)
				stage.stalls.snapshot(0)
				stage.cut(&"point",2)

## [param words] 控制台板上的追光。左灯越过头顶才被喊停，再移回她的眼睛上方。
func _lighting(words: Prompter) -> void:
	stage.lamps.cue = &"foyer"
	var spot := 800.0 # 台口的中心标记，两个灯最终对到同一位置。
	match words.segment:
		0:
			stage.relay.take = &"aside"
			spot = lerpf(468.0,1082.0,smoothstep(0.43,0.96,u))
			if hit(0.43):
				pit.fx(&"swish",-10.9,0.83)
		1:
			stage.relay.take = &"stunt"
			spot = 1082.0
			if hit(0.08):
				pit.fx(&"click",-9.1,0.82)
		2:
			stage.relay.take = &"stunt"
			spot = lerpf(1082.0,800.0,smoothstep(0.08,0.76,u))
			if hit(0.73):
				pit.fx(&"click",-10.2,1.32)
	stage.lamps.retouch = Vector2(spot,800.0)

## [param move] 为招手、等人和抓拍。只有抬头的玩家才会听见快门。
func _look_up(move: StringName) -> void:
	stage.lamps.cue = &"foyer"
	stage.relay.take = &"peep"
	if move==&"snap_guest":
		if hit(0.0):
			strike(0.71,&"shutter",-8.0)
		if u>0.23:
			stage.relay.take = &"aside"
			stage.lamps.cue = &"sugar"

## 哼唱和吹口哨只做口型。以 [param words] 区分哼唱与短音，跳步偏移来自同一个音乐播放头。
func _encore(words: Prompter) -> void:
	var beat := stage.music.phase # 主曲的小节内拍位。
	if words.line==&"ST05":
		stage.relay.take = &"portrait"
		return
	stage.relay.take = &"parade" if u<0.693 else &"aside"
	stage.height = floorf(11.0*maxf(0.0,sin((beat-0.066)*PI*1.48)))
