## 场边插嘴。战况先发生，解说员再决定拿哪一截旧画面折腾嘉宾。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## [param words] 是录音播放头。[param _move] 只交给走位部门，不靠屏幕表现猜战斗结果。
func sample(words: Prompter, _move: StringName) -> void:
	match words.line:
		&"R01",&"R02",&"R03",&"R04",&"R05",&"R06":
			_blast(words.key)
		&"R07",&"R08",&"R09",&"R10",&"R11",&"R12":
			_wake(words.key)
		&"R13",&"R14",&"R15",&"R16":
			_money(words.key)
		&"R17",&"R18",&"R19",&"R20":
			_last_row(words.key)
		&"R21",&"R22",&"R23",&"R24",&"R25",&"R26":
			_company(words)
		&"R27",&"R28",&"R29",&"R30",&"R31",&"R32":
			_lineup(words.key)
		&"R33",&"R34":
			_pickup(words.key)
		&"R35",&"R36",&"R37",&"R38",&"R39",&"R40":
			_mishap(words.key)
		&"B02":
			_not_for_air(words)
		&"B03",&"B04":
			if words.key!=&"B04_01":
				tantrum(u)
				if hit(0.17):
					strike(0.88,&"swoop")
		&"B01":
			cackle(u)

## [param key] 对应真正的引爆结果。空炸时两台机位专门放大一块木头。
func _blast(key: StringName) -> void:
	match key:
		&"R01_01",&"R02_01":
			if u>0.45:
				stage.relay.take = &"aside"
		&"R01_02":
			replay(&"review",minf(0.85,u*1.8),1.24+1.1*minf(0.74,u),smoothstep(0.48,0.68,u))
			if hit(0.48):
				pit.fx(&"crayon",-3)
		&"R02_02":
			replay(&"echo",u*1.4,1.42,0,clampf(u*1.56-0.39,0,1))
			if hit(0.0):
				strike(0.87,&"rewind")
			if hit(0.55):
				pit.fx(&"popper",-7.6)
		&"R03_01":
			stage.relay.take = &"peep"
		&"R03_02":
			if u>0.52:
				stage.relay.take = &"hunt"
			if hit(0.73):
				pit.fx(&"mouse",-9.5)
		&"R04":
			if u<0.16:
				stage.relay.take = &"double"
			elif u>0.55:
				tantrum((u-0.55)/0.45)
			else:
				stage.relay.take = &"jab"
			if hit(0.62):
				strike(1.17,&"swoop",-5.5,0.84)
			if hit(0.87): # 等她喊到捂耳朵，观众才听明白刚才的爆响。
				cast.chorus(&"laugh")
		&"R05_02",&"R06_02":
			replay(&"review",0.5*u,1.34+1.3*u)
			if hit(0.0):
				strike(0.65,&"snap_zoom")
		&"R05_03",&"R06_03":
			replay(&"echo",0.56+0.44*minf(1.0,u*1.8),2.65,smoothstep(0.02,0.35,u))
			if hit(0.0):
				pit.fx(&"crayon",-6)
			if hit(0.5):
				cast.chorus(&"cough")

## [param key] 读价、机械快进默哀、铲完又倒回去。时间刻在表演上，不往战斗回写。
func _wake(key: StringName) -> void:
	match key:
		&"R07_01",&"R08_01",&"R12_01":
			if age>0.72:
				var push := smoothstep(0.71,1.19,age) # 先交代价格，再从头看尸体。
				replay(&"review",0.49*push,1.0+1.66*push,smoothstep(1.16,1.56,age))
			if at_second(0.72):
				strike(0.62,&"rewind",-7,1.13)
			if at_second(1.16):
				pit.fx(&"crayon",-8.5)
		&"R07_02":
			replay(&"boomerang",0.686,2.9,1.0)
			if hit(0.0):
				strike(1.0,&"click",-3,0.7)
		&"R07_03":
			if u<0.48:
				replay(&"echo",0.65+0.35*u/0.48,2.9,0,0.65)
			else:
				stage.relay.take = &"hunt"
			if hit(0.5):
				strike(0.84,&"lastcent",-7.3,0.85)
		&"R08_02":
			if hit(0.47):
				catch_you(1.77,-1)
			replay(&"boomerang",minf(1.0,0.45+u*0.79),2.82+u*0.41,1.0)
			if hit(0.0):
				strike(1.17,&"snap_zoom",-5.6,1.24)
			if u>0.74:
				_loupe(0.11)
		&"R08_03":
			_loupe(u)
			if hit(0.0):
				strike(1.45,&"iris",-4.9)
		&"R08_04":
			cackle(u)
			if hit(0.19):
				strike(0.96,&"swoop",-8.5)
		&"R09_01":
			if u>0.43:
				stage.relay.take = &"peep"
		&"R09_02":
			if hit(0.0):
				stage.screen.tune(&"count")
			stage.screen.count = clampi(3-floori(u*4.4),1,3)
			if hit(0) or hit(0.23) or hit(0.455):
				pit.fx(&"click",-5,1.14+u*0.42)
		&"R09_03":
			if hit(0.0):
				stage.screen.tune(&"news")
				strike(1.0,&"popper",-5.3)
			stage.relay.take = &"double"
		&"R10_01":
			replay(&"review",u,1.15)
		&"R10_02":
			if hit(0.27) or hit(0.47):
				pit.fx(&"crayon",-8.7,1.25)
			stage.relay.take = &"jab"
		&"R11_01",&"R11_02":
			stage.relay.take = &"peep"
		&"R11_03":
			if hit(0.0):
				catch_you(1.8,1)
				pit.fx(&"rewind",-4.9)
			if hit(0.49):
				pit.fx(&"crayon",-7)
				cast.chorus(&"laugh")
			replay(&"echo",u*1.35,2.77,smoothstep(0.49,0.69,u),maxf(0.0,u*1.71-0.58))
		&"R12_02":
			replay(&"review",0.18+u*0.83,2.14+0.6*u)
			if u>0.61:
				stage.cut(&"peep",27)
			if hit(0.23):
				pit.fx(&"shutter",-9.3)
				stage.stalls.snapshot(-1)

## 在第二声追问里，贵价植物最后一幕倒映在她指尖圈起的眼珠上。[param k] 从环指向瞳心猛推。
func _loupe(k: float) -> void:
	stage.relay.take = &"hunt"
	var strip := stage.strip # 只盖上舞台，即使追问也不遮盖正在移动的上路敌人。
	var tape := stage.relay.tape # 先展示出事前，第二次冲镜才让它在眼中消失。
	var push := smoothstep(0.142,0.32,k) # 先趴在手缝里看，突然撞上瞳孔。
	tape.wind(0,0.53+0.47*smoothstep(0.27,0.73,k),3.02,0.0)
	if k<0.785:
		var center := Vector2(0.507,0.502).lerp(Vector2(0.3564,0.4793),push) # 眼睛随手指移至中心。
		slice(&"loupe",center,Vector3(1.086+0.646*push,0.05-0.114*push,0.64),1.29,-1.0)
		var shut := smoothstep(0.609,0.743,k) # 植物被吃的那一格之后，小舞台连同倒影一起合起来。
		strip.mirror(tape,Vector3(596,450,93.0*(1.0-shut)))
		strip.burst(0.37+0.55*push,0.84*push)
	elif k<0.932:
		slice(&"peek",Vector2(0.5,0.715),Vector3(1.62,0.064,0.46))
		strip.burst(0.17,0.26)

## [param key] 与手头的阳光余量相符。对钱越亲热，对本人越冷。
func _money(key: StringName) -> void:
	match key:
		&"R13_02":
			stage.relay.take = &"peep"
		&"R13_03":
			# 眼睛还盯着数字就嫌对方舍不得花。留在半身机位，不当吼叫处理。
			stage.relay.take = &"aside"
		&"R14_02":
			if u>0.57:
				stage.relay.take = &"hunt"
		&"R15":
			if u>0.53:
				stage.relay.take = &"aside"
		&"R16_01",&"R16_02":
			stage.relay.take = &"aside"
		&"R16_03":
			if hit(0):
				pit.fx(&"lastcent",-9.4,1.21)
			stage.relay.take = &"peep"

## [param key] 含告急、化险。眼前有险情时严禁大幅插镜，视线交给最前一名入侵者。
func _last_row(key: StringName) -> void:
	match key:
		&"R17_01",&"R17_02",&"R18_01",&"R18_02":
			stage.relay.take = &"hunt"
			if hit(0.0) and key in [&"R17_01",&"R18_01"]:
				strike(0.79,&"click",-5,0.63)
		&"R19_01",&"R19_02":
			replay(&"review",u*0.54 if key==&"R19_01" else 0.54+u*0.46,2.31,0.0)
			if hit(0.0) and key==&"R19_01":
				pit.fx(&"rewind",-9)
		&"R19_03":
			stage.relay.take = &"aside"
			if hit(0.57):
				pit.fx(&"hush",-10.2)
		&"R20_01":
			replay(&"review",u*0.88,2.47)
			if hit(0.06) or hit(0.31) or hit(0.54):
				pit.fx(&"hand",-4.7,1.03-u*0.14)
		&"R20_02":
			stage.relay.take = &"peep"
		&"R20_03":
			if hit(0.21):
				catch_you(1.66,1)
			if hit(0.27):
				cast.chorus(&"laugh",true)
			stage.relay.take = &"jab"

## [param words] 含演员过早夭折的追问、无损战斗的观众倒戈和额外停顿。
func _company(words: Prompter) -> void:
	match words.key:
		&"R21_01",&"R22_01",&"R23_01":
			replay(&"review",smoothstep(0.22,0.99,u),2.04)
			if hit(0.36):
				pit.fx(&"rewind",-9)
		&"R21_02":
			stage.relay.take = &"peep"
		&"R21_03":
			if hit(0.51):
				cast.chorus(&"cough")
		&"R22_03":
			if hit(0.41):
				pit.fx(&"lastcent",-8.2)
			stage.relay.take = &"aside"
		&"R25_03",&"R26_03":
			stage.relay.take = &"aside"
		&"R23_02":
			if hit(0.0):
				pit.fx(&"rewind",-6,1.24)
			replay(&"review",1.0-abs(fmod(u*3.0,2.0)-1.0),2.24)
		&"R24":
			var turn := words.position_of(10) # 脱离礼貌的那个字才冲近。
			if u<turn:
				replay(&"review",0.6*u/turn,2.18)
			else:
				tantrum((u-turn)/maxf(1.0-turn,0.001))
			if hit(turn):
				strike(1.14,&"swoop",-5.9,1.21)
		&"R25_01",&"R25_02":
			stage.relay.take = &"peep"
		&"R26_01":
			if hit(0.49):
				cast.chorus(&"clap")
			stage.relay.take = &"aside"
		&"R26_02":
			stage.relay.take = &"peep"

## [param key] 对应阵型、进场和破关。真心服气时，留在回放上看清楚那次出手。
func _lineup(key: StringName) -> void:
	match key:
		&"R27",&"R28_02":
			if hit(0.49):
				strike(0.83,&"shutter",-6)
			if u>=0.49:
				replay(&"review",0.73,1.03)
			if key==&"R28_02" and hit(0.78): # 先看清那排植物，后听见起哄。
				cast.chorus(&"laugh")
		&"R29",&"R30_01":
			replay(&"review",smoothstep(0.24,0.82,u),1.73)
		&"R30_02":
			stage.relay.take = &"aside"
		&"R31_02":
			stage.relay.take = &"aside"
		&"R31_03":
			tantrum(u)
			if hit(0.26):
				strike(1.33,&"iris",-6.1)
			if hit(0.72): # 全场一起看她，等她拒绝下场才哄笑。
				cast.chorus(&"laugh")
		&"R32_02":
			replay(&"review",1.0-u,1.03)
			if hit(0.02):
				pit.fx(&"rewind",-5.9)
		&"R32_03":
			replay(&"review",u,1.01)

## [param key] 对应不同剪法。要求补拍时让画面真倒带，「活了」则从事发后倒回被毁前。
func _pickup(key: StringName) -> void:
	match key:
		&"R33_01":
			if hit(0):
				strike(1.02,&"shutter",-5.7)
			stage.relay.take = &"double"
		&"R33_02":
			if hit(0):
				catch_you(2.1,-1)
				strike(0.57,&"click")
			stage.relay.take = &"peep"
		&"R33_03":
			if hit(0):
				pit.fx(&"rewind",-5)
			var index := smoothstep(0.0,0.32,u) # 倒转、停住，在「再死」时重新正放。
			replay(&"review",1.0-index+smoothstep(0.42,0.92,u),1.17+1.75*index,smoothstep(0.41,0.64,u))
			if hit(0.41):
				pit.fx(&"crayon",-8.0)
		&"R33_04":
			if hit(0.0):
				cast.chorus(&"laugh")
			replay(&"echo",0.51+0.49*minf(1,u*1.7),2.82,1.0,u)
		&"R34_01":
			if age>0.65:
				replay(&"review",1.0,1.34+1.2*u)
		&"R34_02":
			if hit(0):
				strike(0.71,&"rewind",-5.3)
			replay(&"echo",1.0-u,2.57,0,1.0-u)
		&"R34_03":
			if hit(0.04):
				strike(0.71,&"popper",-6.3)
			replay(&"review",0.23,2.48,smoothstep(0.04,0.46,u))
		&"R34_04":
			replay(&"review",minf(1.0,u*1.91),2.48,1.0)
			if hit(0.43):
				strike(1.27,&"chomp",-5.1)
			if hit(0.68):
				cast.chorus(&"laugh")

## [param words] 的「我说了」指定禁播点。两台同步拧回刚录到的颜艺，右边晚半拍再来一次。
func _not_for_air(words: Prompter) -> void:
	var tape := stage.relay.tape # 录下名字与观众笑声之间的一截。
	if hit(0.0):
		tape.betray()
	var turn := words.position_of(5) # 「我」在第二次命令开头。
	if u<turn:
		scream(u/maxf(0.01,turn))
	if hit(turn):
		tape.pin(Vector2.ZERO,0.12)
		pit.fx(&"rewind",-4.9,1.3)
	if u>=turn:
		var f := (u-turn)/maxf(0.01,1.0-turn) # 反转之后分别正向再播。
		replay(&"echo",abs(1.0-2.55*f),1.03,0.0,abs(1.0-1.96*f))
		if hit(turn+0.17):
			cast.chorus(&"laugh",true)

## [param key] 先播演员自己的失手画面，再交给主持人补刀。左右两盘反向运转，不更改战斗时间。
func _mishap(key: StringName) -> void:
	match key:
		&"R35_01":
			stage.relay.take = &"double"
			if hit(.10):
				strike(.79,&"snap_zoom")
		&"R35_02":
			var back := smoothstep(0.0,.43,u) # 不倒回刚才那条腿，只要最后四分之一秒的轮子。
			replay(&"review",1.0-.54*back+.54*smoothstep(.43,.85,u),2.64+back,smoothstep(.7,.93,u))
			if hit(.04):
				pit.fx(&"rewind",-6.0,.91)
			if hit(.69):
				strike(.53,&"crayon")
		&"R35_03":
			stage.relay.take = &"peep"
			if hit(.16):
				cast.chorus(&"laugh")
		&"R36_01":
			var point := fposmod(u*2.16+.09,1.0) # 一块反弹，另一块落回去。
			replay(&"echo",point,1.03,0.0,1.0-point)
			if hit(.31) or hit(.73):
				strike(.75,&"mouse",-6.0,1.21 if u>.6 else 1.0)
		&"R36_02":
			if hit(0):
				catch_you(1.5,1)
			stage.relay.take = &"aside"
		&"R36_03":
			replay(&"boomerang",.13+.60*smoothstep(.15,.57,u),1.39,smoothstep(.35,.53,u))
			if hit(.43):
				pit.fx(&"crayon",-7)
			if hit(.64):
				cast.chorus(&"laugh")
		&"R37_01":
			if hit(.12):
				strike(.57,&"shutter")
			replay(&"review",.44+.56*u,2.37)
		&"R37_02":
			if hit(0):
				catch_you(1.1,-1)
			stage.relay.take = &"peep"
		&"R37_03":
			if u<.34:
				replay(&"boomerang",1.0,2.95,1.0)
			else:
				tantrum((u-.34)/.66)
			if hit(.34):
				strike(.91,&"unsnap",-6.5)
				cast.chorus(&"laugh")
		&"R38_01":
			replay(&"review",.35+.65*u,2.22)
		&"R38_02":
			if hit(.08):
				pit.fx(&"rewind",-7)
			replay(&"echo",1.0-u,2.58,0.0,u)
		&"R38_03":
			if u<.38:
				replay(&"echo",.91,2.52,0.0,.91)
			else:
				stage.relay.take = &"hunt"
			if hit(.38):
				catch_you(1.3)
				strike(.68,&"mouse",-7.2,.69)
			if hit(.81):
				cast.chorus(&"cough")
		&"R39_01":
			replay(&"review",.13+.87*smoothstep(.12,.92,u),1.56+.40*u)
			if hit(.27):
				strike(.68,&"rewind",-8.0,1.23)
		&"R39_02":
			var pitch := smoothstep(.24,.79,u) # 把飞走的那张脸拽回识别区。
			replay(&"echo",1.0-.32*pitch,2.21+pitch,0,.52+.32*pitch)
			if hit(.57):
				pit.fx(&"snap_zoom",-6)
		&"R39_03":
			replay(&"echo",.87,2.83,smoothstep(.03,.58,u),.78)
			if hit(.59):
				strike(.61,&"sag",-8.9,1.37)
		&"R39_04":
			cackle(u)
			if hit(.09):
				pit.fx(&"squash",-7.9)
			if hit(.55):
				cast.chorus(&"laugh")
		&"R40_01":
			replay(&"review",.52+.48*u,2.68)
			if hit(.77):
				strike(.39,&"iris",-5)
		&"R40_02":
			# 左边继续看最后一次摆姿势。右边已经换成主持人自己的遗照，嘴还在动。
			replay(&"mistaken",.85,2.85)
			if hit(.02):
				strike(.71,&"shutter",-4.6)
		&"R40_03":
			stage.relay.take = &"paired" if u<.64 else &"jab"
			if hit(.03):
				strike(.76,&"stamp",-6.1,.84)
			if hit(.64):
				strike(1.32,&"snap_zoom",-5,.94)
				cast.chorus(&"laugh")
