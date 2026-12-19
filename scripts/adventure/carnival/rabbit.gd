## 大变活人。主持人的袜子、脚底和帽缝逐张登记，台下依旧只对原来选中的演员揭帽。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## 倒扣的帽子有独立的脚高和停帧，不能把演员整张缩进舞台。
const STUCK := [&"gulp1",&"gulp2",&"gulp3",&"gulp4",&"muffle1",&"muffle2",&"muffle3",&"muffle4"]
## 四张带帽脸，按发愣、恼怒、硬撑、高兴的顺序。
var _faces := load("res://assets/adventure/carnival/rush/plush.webp") as Texture2D
## 从礼帽内部看她探头。
var _inner := load("res://assets/adventure/carnival/rush/brim.webp") as Texture2D
## 四张近景的绝对唇心和口线遮盖半径。
const LIPS := [Vector4(524,325,8,6),Vector4(1510,337,80,31),Vector4(551,632,75,17),Vector4(1518,686,121,51)]

## [param words] 是本次变人的实际结果，[param move] 选择尚未揭晓时的无声段。
func sample(words: Prompter, move: StringName) -> void:
	stage.height = 0.0
	stage.relay.blackout = false
	match move:
		&"swallow": _gulp()
		&"under_hat":
			stage.relay.blackout = true
			stage.lamps.cue = &"dead"
		&"hatch": _pop()
		&"rabbit_bow": _thanks()
		_:
			match words.line:
				&"M01": _premise(words)
				&"M02",&"M03",&"M04",&"M05": _verdict(words.key)

## [param words] 说到「给他们」时，观众才发现自己也在帽子里面。
func _premise(words: Prompter) -> void:
	match words.key:
		&"M01_01":
			if hit(0):
				strike(0.78,&"swish",-6.5,0.86)
			stage.relay.take = &"peep"
		&"M01_02":
			stage.lamps.cue = &"winter"
			var from_hat := words.position_of(words.text.find("给")) # 她一边念稿，一边把帽子往镜头上压。
			if hit(from_hat):
				pit.fx(&"swoop",-6.4,0.97)
			if u>from_hat:
				var a := (u-from_hat)/maxf(0.01,1.0-from_hat) # 先看进来，再移到抬手方向。
				stage.strip.look = Vector2(-7 if a<0.36 else 7,2)
				slice(&"brim",Vector2(0.51,0.477),Vector3(1.0+0.19*a,0.056,0.56),1.14,-1)
				stage.strip.lid(smoothstep(0.0,0.258,a),-0.07,0.37)
		&"M01_03":
			if hit(0.0):
				strike(1.36,&"iris",-3.6,0.86)
			if u<0.73:
				slice(&"brim",Vector2(0.538,0.681),Vector3(1.16-0.19*u,-0.054,0.43))
			else:
				stage.relay.take = &"hunt"
		&"M01_04":
			stage.relay.take = &"stunt"
			stage.relay.expose_insert(_inner,0,Vector2i.ONE,0.022)
			stage.relay.voice_insert(Vector4(892,660,124,24),472,-8.9,8,stage.mouth)
			if hit(0.26):
				cast.chorus(&"cough")

## 帽沿从手里窜到脸上。起跳和回落各用一张明确的受力画，末五格扣在地上蓄力。
func _gulp() -> void:
	var index := 0 # 每格可停留不等长时间。
	for at: int in [3,8,12,15,19,23,27]: # 预备、咬住、套头、踩空、掉下去。
		index += int(tick>=at)
	stage.cut(STUCK[index],7 if index in [2,3] else 8)
	stage.height = [0.0,0.0,3.0,9.0,0.0,18.0,0.0,0.0][index]
	stage.relay.take = &"stunt"
	if hit(0.122):
		pit.fx(&"bottomless",-5.1)
	if index<=2:
		stage.relay.expose_insert(_inner,0,Vector2i.ONE)
		if index==2:
			stage.relay.outrage = 2
	elif index<7:
		stage.relay.take = &"parade"
	if index>=7:
		stage.lamps.cue = &"dead"
		stage.relay.blackout = true
	if at_second(0.503):
		strike(1.13,&"boot",-5.8,0.72)
	if at_second(1.105):
		strike(0.81,&"hush",-5.0)

## 保持出场的五格空白，兔耳先上、脚底后落。
func _pop() -> void:
	stage.relay.blackout = false
	if hit(0):
		pit.fx(&"plop",-3.5)
		stage.flash = 0.24
	if u<0.09:
		stage.relay.blackout = true
		return
	if u<0.39:
		stage.cut(&"bunny4",3)
		stage.height = 39.0-absf(u-0.23)*139.0
		_face(3)
	elif u<0.62:
		stage.cut(&"bunny3",9)
		_face(1)
	else:
		stage.cut(&"bunny1",8)
		_face(0)
	if hit(0.398):
		strike(1.18,&"squeak",-4.0,1.18)

## [param index] 是另一侧相机此刻的口型原画。咬牙和挤笑两幅只用于无词的定格。
func _face(index: int) -> void:
	stage.relay.take = &"mascot"
	stage.relay.expose_insert(_faces,index)
	if index==0 or index==2:
		stage.relay.voice_insert(LIPS[index],239 if index==0 else 301,0.0 if index==0 else 3.0,8 if index==0 else 2,stage.mouth)

## 把四档结果还给真实发生的 [param key]，兔子换动作但不会替台下判定。
func _verdict(key: StringName) -> void:
	var face := 2 # 嘴角扬起来，先继续营业。
	match key:
		&"M02_01",&"M03_01",&"M04_01",&"M05_02":
			face = 0
			stage.lamps.cue = &"winter"
			if hit(0.0):
				pit.fx(&"blink",-6.8,0.74)
			if u>0.53 and key==&"M04_01":
				stage.cut(&"bunny2",8)
		&"M02_02",&"M05_01":
			stage.lamps.cue = &"money"
			if hit(0.18):
				strike(0.71,&"catchlight",-6.8)
		&"M02_03":
			if u<0.52:
				face = 0
				stage.cut(&"bunny2",8)
			else:
				stage.cut(&"carrot1",4)
			if hit(0.57):
				cast.chorus(&"laugh",true)
		&"M03_02",&"M04_02":
			if hit(0.06):
				strike(0.96,&"squeak",-3.3,0.78)
			if key==&"M03_02" and hit(0.47):
				cast.chorus(&"ovation")
			if u<0.22 or u>0.81:
				face = 1
				if u>0.81:
					stage.cut(&"carrot2",10)
			else:
				stage.cut(&"carrot1",9)
				face = 0
		&"M04_03":
			face = 0
			if hit(0.3):
				catch_you(1.4)
		&"M04_04":
			if hit(0.49):
				strike(1.17,&"plop",-4.8,1.43)
				cast.chorus(&"laugh",true)
			if u>0.49:
				face = 3
				stage.cut(&"bunny4",3)
				stage.height = 53.0*sin(PI*(u-0.49)/0.51)
		&"M05_03",&"M05_04":
			stage.lamps.cue = &"dead"
			if key==&"M05_03":
				face = 0
				if hit(0):
					cast.chorus(&"silence")
			if key==&"M05_04" and u>0.52:
				stage.cut(&"carrot3",4)
				stage.lamps.cue = &"sugar"
				if hit(0.52):
					strike(0.68,&"popper",-5.9)
					cast.chorus(&"laugh",true)
	_face(face)

## 演完先礼貌鞠躬才拔头套，原服装在幕上硬切回场。
func _thanks() -> void:
	if hit(0.167):
		pit.fx(&"unzip",-4.4)
	if u<0.256:
		_face(3)
	elif u<0.577:
		stage.cut(&"carrot2",10)
		_face(1)
	else:
		stage.cut(&"crouch" if u<0.75 else &"salute",1)
		stage.relay.take = &"parade"
		if hit(0.577):
			strike(1.07,&"poof",-7.2,1.28)
			stage.flash = 0.25
