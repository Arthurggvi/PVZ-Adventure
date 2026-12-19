## 小幸运的三次反打。查到自己、拿错奖品和不小心真的随机，每个包袱都落在实物上。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## [param words] 给出当前切片的发音位置，[param move] 在无声拍里选择转轮还是贴胶带。
func sample(words: Prompter, move: StringName) -> void:
	var booth := stage.screen # 搜索机和三个轮盘永远占左屏，右边可以给真实反应。
	match words.key:
		&"S01_01":
			if hit(0.0):
				pit.fx(&"underwood",-9.5,1.16)
			if u>0.66:
				stage.relay.take = &"peep"
		&"S01_02":
			stage.relay.take = &"parade"
			if hit(0.0):
				strike(0.76,&"rigged",-5.7)
			if u<0.57:
				stage.cut(&"sweep1" if u<0.19 else &"sweep2",3)
			else:
				stage.cut(&"point",3)
		&"S01_03":
			_search(words)
		&"S05_01",&"S06_01":
			stage.lamps.cue = &"dead"
			if hit(0.0):
				cast.chorus(&"silence")
			if hit(0.314):
				pit.fx(&"gaffer",-4.2)
			if at_second(words.duration*0.314+0.253):
				booth.page = 9
				booth.queue_redraw()
				stage.relay.jolt(0.97)
			if u>0.68:
				stage.cut(&"vouch",4)
		&"S05_02",&"S06_02":
			# 她先认出屏上的内容，点破「手机」才转头找人，左屏一直留着证据。
			var catch := words.position_of(words.text.find("手机" if words.line==&"S05" else "回收站"))
			stage.lamps.cue = &"crime" if u>=catch else &"dead"
			stage.cut(&"squint" if u<catch else &"accuse",8 if u<catch else 9)
			stage.relay.take = &"aside"
			if hit(catch):
				pit.fx(&"tap_mic",-8.7,1.18)
			if hit(0.84):
				cast.chorus(&"laugh",true)
		&"S02_01":
			if hit(0.0):
				strike(1.03,&"rigged",-4.8,1.1)
			stage.relay.take = &"parade"
		&"S02_02":
			var turn := words.position_of(words.text.find("我恭喜")) # 说到「他们」才把祝贺转给台下的演员。
			stage.relay.take = &"aside" if u<turn else &"peep"
			if hit(turn):
				cast.chorus(&"silence")
				catch_you(1.43)
			if u>=turn:
				stage.cut(&"aside",2)
		&"S02_03":
			# 「开饭」把整座剧场让给咬合，不再拿另一张脸盖住下颌。
			stage.relay.take = &"bite"
			if hit(0):
				pit.fx(&"snap_zoom",-9.4,1.18)
		&"S03_01":
			if hit(0):
				strike(0.7,&"rigged",-6.0,0.92)
			stage.relay.take = &"parade"
		&"S03_02":
			if hit(0.037):
				cast.chorus(&"silence")
				pit.fx(&"rewind",-6.9,1.42)
			stage.relay.take = &"peep"
			stage.lamps.cue = &"dead"
			if u>0.61:
				stage.cut(&"right",8)
		&"S03_03":
			if hit(0.31):
				strike(1.05,&"popper",-5.4)
			cackle(u)
		&"S04_01":
			stage.lamps.cue = &"fraud"
			for i: int in 3: # 扫到左边时，每个头像依次翻到背面。
				if hit(0.197+0.218*i):
					booth.caught = i+1
					booth.queue_redraw()
					strike(0.58+i*0.13,&"shutter",-6.8,1.0+0.127*i)
		&"S04_02":
			var protest := words.position_of(words.text.find("重来")) # 先漏出内定的事，喊重来才冲到镜头前。
			stage.lamps.cue = &"fraud" if u<protest else &"crime"
			if u<protest:
				stage.cut(&"squint",8)
				stage.relay.take = &"aside"
			else:
				scream(inverse_lerp(protest,1.0,u))
			if at_second(0.242):
				pit.fx(&"rigged",-3.9,0.86)
				booth.caught = 0
				booth.queue_redraw()
		_:
			_business(move)

## [param words] 走到「手机」再换台。按发音游标打字，若换用快速的整条录音，首尾仍与本段同步。
func _search(words: Prompter) -> void:
	var start := words.position_of(words.text.find("手机")) # 两个屏先把她刚提到的联系人打出来。
	var end := maxf(start+0.015,words.position_of(words.text.find("甜"))) # 等她笑完才把自拍送上屏。
	stage.relay.take = &"aside"
	if hit(start):
		stage.screen.tune(&"history")
	if u<start:
		return
	var progress := clampf((u-start)/(end-start),0,1) # 搜索条逐字出现，标点留出停顿。
	var amount := mini(6,floori(progress*9.0)) # 最后两个字读完整再按。
	if u>0.946:
		amount = 7
	if amount!=stage.screen.page:
		stage.screen.page = amount
		stage.screen.queue_redraw()
		pit.fx(&"mouse" if amount==7 else &"click",-6.0 if amount==7 else -11.0,1.26-amount*0.06)
	if u>0.95:
		stage.cut(&"oops",7)
		stage.relay.take = &""

## [param move] 包含搜索机的底片和三只滚筒之间的表演，特写让开三只轮盘的停留时间。
func _business(move: StringName) -> void:
	match move:
		&"toothbrush":
			stage.lamps.cue = &"winter"
			if hit(0):
				stage.screen.page = 8
				stage.screen.queue_redraw()
				strike(1.52,&"shutter",-3.8)
				pit.fx(&"brush",-4.7)
			if u>0.117 and u<0.712:
				var recoil := maxf(0.0,1.0-(u-0.117)*7) # 快门弹回，两三格后整张照片定住。
				slice(&"photo",Vector2(0.513,0.484),Vector3(1.054+recoil*0.27,-0.067,0.31),1.33,-1)
				stage.strip.burst(0.04,0.61*recoil)
			if u>=0.76:
				stage.cut(&"oops",8)
		&"walk_back":
			stage.relay.take = &"stunt"
			if hit(0):
				pit.fx(&"swish",-6.4,0.82)
		&"raffle":
			stage.relay.take = &"hunt"
			if hit(0):
				cast.chorus(&"laugh")
		_:
			if stage.screen.channel==&"slot":
				var lock := stage.screen.stopped # 每一停，机器抬头，镜头推近，最后一停退出。
				if lock>0 and hit(0):
					stage.relay.jolt(0.68+0.21*lock)
				if lock==2:
					stage.relay.take = &"jab"
				elif lock==3:
					stage.relay.take = &"stunt" if u>0.56 else &""
