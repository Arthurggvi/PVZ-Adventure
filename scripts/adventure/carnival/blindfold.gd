## 蒙眼这一段，舞台、观众和她的口供一起露馅。预警中的动作不改场地相机、机关或时钟。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## 拉紧、偷看、穿帮三格共用一张宽银幕底片。
var _peek := load("res://assets/adventure/carnival/rush/peekhole.webp") as Texture2D

## [param words] 从台词里挑「三天」和「休了」的停顿。[param move] 只在无声的演示段选择镜头。
func sample(words: Prompter, move: StringName) -> void:
	match words.key:
		&"K01_01":
			stage.lamps.cue = &"sugar"
			if u>0.69:
				stage.relay.take = &"double"
		&"K01_02":
			if hit(0.28):
				strike(0.86,&"hush",-8)
				cast.chorus(&"silence")
			if u>0.28:
				stage.lamps.cue = &"dead"
				stage.relay.take = &"peep"
		&"K01_03":
			if u>=0.328:
				_blind(smoothstep(0.328,0.466,u))
			if hit(0.328):
				pit.fx(&"satin",-3.7)
			if hit(0.493):
				stage.relay.jolt(1.25)
		&"K02_01",&"K07_01":
			if hit(0.0):
				cast.chorus(&"silence")
			stage.lamps.cue = &"dead"
			if u<0.27:
				_blind(1.0-u/0.27)
			else:
				stage.relay.expose_insert(_peek,0,Vector2i(1,3))
				if hit(0.27):
					pit.fx(&"elastic",-7.0,0.89)
		&"K02_02",&"K07_02":
			stage.lamps.cue = &"winter" if u<0.24 else &"crime"
			if hit(0.23):
				catch_you(2.36,1)
		&"K02_03",&"K07_03":
			if words.line==&"K02":
				stage.lamps.cue = &"sugar"
				if hit(words.position_of(words.text.find("掌声"))):
					cast.chorus(&"ovation")
			if hit(0.112):
				strike(1.01,&"iris",-5.7)
			if u<0.42:
				stage.relay.expose_insert(_peek,0,Vector2i(1,3))
			else:
				_blind(1.0)
		&"K03_01",&"K03_02":
			stage.relay.expose_insert(_peek,1 if words.key==&"K03_01" else 0,Vector2i(1,3))
		&"K03_03":
			if hit(0.0):
				strike(0.68,&"catchlight",-5.6,0.9)
			stage.relay.take = &"peep"
			if u>0.68:
				_blind(smoothstep(0.68,0.93,u))
		&"K04_01":
			if hit(0.03):
				strike(1.21,&"hush",-3.5)
			stage.relay.take = &"jab"
			if u<0.41:
				slice(&"gasp",Vector2(0.507,0.477),Vector3(1.29+u*0.66,-0.068,0.6),1.16,-1)
		&"K04_02":
			stage.lamps.cue = &"winter"
			if hit(0):
				cast.chorus(&"silence")
		&"K04_03":
			stage.lamps.cue = &"money"
			if hit(0.48):
				cast.chorus(&"ovation")
			if u>0.69:
				stage.cut(&"salute",1)
				stage.relay.take = &"parade"
		&"K05_01":
			stage.relay.take = &"recoil"
		&"K05_02":
			var relief := words.position_of(words.text.find("那没事")) # 刚才还替自己的演员心疼。
			if u<relief:
				stage.relay.take = &"peep"
				stage.cut(&"left",8)
			else:
				stage.lamps.cue = &"day"
				stage.cut(&"hair",5)
				stage.relay.take = &"double"
			if hit(relief):
				pit.fx(&"ding",-8.2,1.14)
				cast.chorus(&"laugh")
		&"K06_01":
			if hit(0.37):
				catch_you(1.47,-1)
			stage.relay.take = &"peep"
		&"K06_02":
			stage.lamps.cue = &"dead"
			if u<0.32:
				stage.cut(&"left",8)
		&"K06_03":
			if hit(0.334):
				strike(0.98,&"boot",-4)
			if u>0.336:
				stage.lamps.cue = &"sugar"
				stage.cut(&"hair",5)
				stage.relay.take = &"double"
		_:
			match move:
				&"hiss":
					_blind(1.0)
				&"no_peeking":
					_steal()
				&"cast":
					stage.relay.expose_insert(_peek,2,Vector2i(1,3))
				&"curtain_call":
					if hit(0):
						stage.relay.jolt(1.39)
					stage.relay.expose_insert(_peek,0,Vector2i(1,3))

## 让两侧镜头与楼上的缎带共用一个收紧程度 [param amount]。
func _blind(amount: float) -> void:
	stage.relay.take = &"hunt"
	stage.relay.tie = amount

## 表演时长来自同一段既有预警。每一个落点在本段开始前已经锁定，眼神不参与计算。
func _steal() -> void:
	var frame := 0 if u<0.224 else (1 if u<0.68 else 2) # 先偷看，再听见快门。
	stage.relay.expose_insert(_peek,frame,Vector2i(1,3))
	if hit(0.224):
		pit.fx(&"elastic",-6.5,1.24)
	if hit(0.653):
		strike(1.06,&"shutter",-5.5)
		cast.chorus(&"laugh",true)
	if frame==2:
		stage.lamps.cue = &"day"
		if u<0.87:
			stage.cut(&"tie",15)
