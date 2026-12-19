## 日场闭幕到深夜开演之间的两条胶片。观众的选择和声音只改表演，共享原有的入夜和跳过事务。
extends "res://scripts/adventure/carnival/montage.gd"

## 从听诊到拔线的最近一次心音。用曲谱整拍跨线，低帧只合并一次回声。
var _last_pulse := -128
## 上格在本段的时间，用来算手腕回弹的秒差。
var _local := 0.0

## 重置电影道具。检票动作可跨越一次换句；结束或跳过由摄影机关机总清。
func cut() -> void:
	super.cut()
	camera.ticket.withdraw(false)
	_local = 0.0

## [param point] 已换算到影院的 1600 像素画幅。抓住票根会多一次角力，不扣费也不改变存档。
func tap(point: Vector2) -> bool:
	if camera.ticket.catch_stub(point):
		pit.fx(&"clutch",-4.1)
		return true
	return false

## [param text] 的印刷字和 [param motion] 的机关表共用开场剪辑台的当前格。
func _shoot(text: Prompter, motion: StringName) -> void:
	camera.ticket.settle(maxf(0.0,_age-_local))
	_local = _age
	if text.line==&"N01":
		_notice(text)
	elif text.line==&"N02":
		_examination(text)
	else:
		match motion:
			&"inspection":
				_check()
			&"doctor":
				_monitor(0.0)
				camera.aim = Vector3(800,209,1490-260*smoothstep(0.11,0.81,_u))
				camera.dutch(-1.8,0.184,-0.34)
			&"blackout":
				stage.relay.take = &"hunt"
				camera.name_time = -1.0
				var snatch := smoothstep(0.0,0.919,_u) # 幕布先吃掉屏幕，再吞下她。
				stage.room.orbit = Vector3(0.142,-0.078,-0.18)*snatch
				camera.aim = Vector3(800,226-43*snatch,1389.0-878*snatch)
				camera.dutch(-5.0*snatch,0.42*snatch,0.32)
				camera.gap = lerpf(92.0,139.0,snatch)
			&"curfew":
				stage.relay.take = &"shut"
				camera.title = 1.0
				camera.name_time = 4.0*_u
				if _hit(0.0):
					pit.fx(&"hand",-4.0,0.627)
			&"reveal":
				_wake()
			&"spring":
				_climb()
			&"downbeat":
				_downbeat()

## 宣布停播前，听众先听见翻纸。第一记铜管才让灯全部打开。
func _check() -> void:
	camera.ticket.prepare()
	if _hit(0.0):
		pit.fx(&"coupon",-8.0,0.79)
		stage.react(&"silence",3.05)
	stage.relay.take = &"shut" if _u<0.71 else &"portrait"
	stage.light = 0.32+0.68*smoothstep(0.25,0.79,_u)
	stage.room.orbit = Vector3(0.196,-0.083,-0.22)*(1.0-_u)
	camera.aim = Vector3(800,211,1504-472*smoothstep(0.15,0.812,_u))
	if _u>=0.61:
		stage.cut(&"script",0)
	if _hit(0.715):
		pit.fx(&"click",-5.6,0.79)

## [param text] 是本次电视台声明。眼睛在稿纸两端走行，最后一次移开就再也不回来看稿。
func _notice(text: Prompter) -> void:
	match text.key:
		&"N01_01":
			stage.relay.take = &"portrait"
			if _u<0.47:
				camera.aim = Vector3(800,215,1293)
			else:
				camera.aim = Vector3(800,174,376)
				camera.dutch(0,0.12,0.19)
		&"N01_02":
			if _hit(0.0):
				pit.fx(&"coupon",-9.2)
			_news(text,1.006)
			if _u>0.783:
				_news(text,1.214)
		&"N01_03":
			var shelter := text.position_of(text.text.find("陪")) # 「陪同」时从最后一排伸手。
			var turn := text.position_of(text.text.find("家")) # 两边都开始找孩子。
			if _u<turn:
				if _u<0.36:
					_news(text,1.26)
				else:
					stage.relay.take = &"hunt"
					camera.aim = Vector3(800,227,1288)
					camera.dutch(-2.6,0.386,-0.349)
			else:
				var approach := smoothstep(turn,turn+0.19,_u) # 逼近小丑眼瞳。
				_news(text,1.237+0.51*approach)
			if _hit(shelter):
				pit.fx(&"satin",-3.5,0.73)
			if _hit(shelter+0.075):
				pit.fx(&"hush",-4.3)
			camera.ticket.shield(smoothstep(shelter,shelter+0.104,_u),0.0)
		&"N01_04":
			_censor(text)
		&"N01_05",&"N01_06":
			_admit(text)
		&"N01_07":
			_change(text)

## [param text] 的瞳孔由读行位置控制。[param scale_up] 表示固定机位或切到同轴近景。
func _news(text: Prompter, scale_up: float) -> void:
	var k := maxi(0,text.letter()) # 以六个字一行为固定阅读量。
	camera.gap = 92.0
	camera.plate.look = Vector2(-6.0+1.91*(k%6),1.4)
	camera.plate.expose(&"readout",Vector2(0.502,0.491),Vector3(scale_up,0,0.063),stage.mouth,_frame)

## [param text] 停在「最后一排」后，纸挡着镜头，她先偷看后排再贴近查看座位底下。
func _censor(text: Prompter) -> void:
	var row := text.position_of(text.text.find("家长")) # 先扫到单个座位。
	var peer := text.position_of(text.text.find("孩子")) # 低头找藏起来的孩子。
	var catch := text.position_of(text.text.find("底下")) # 观众假装什么都没发生。
	var crack := 0.36*smoothstep(0.04,row,_u)+0.47*smoothstep(row,peer,_u) # 在两只手间开一条缝。
	if _u<row:
		_news(text,1.29)
	elif _u<peer:
		if _hit(row):
			stage.stalls.snapshot(-1)
			pit.fx(&"chairs",-7.1,1.16)
		camera.plate.look = Vector2(-11,3)
		camera.plate.expose(&"readout",Vector2(0.47,0.515),Vector3(1.32,0.041,0.13),stage.mouth,_frame)
	elif _u<catch:
		if _hit(peer):
			pit.fx(&"hinge",-8.8,1.26)
		camera.plate.look = Vector2(4,9)
		camera.plate.expose(&"check",Vector2(0.509,0.463),Vector3(1.28,-0.166,0.29),stage.mouth,_frame)
	else:
		if _hit(catch):
			pit.fx(&"blink",-6.3,0.86)
			stage.stalls.buck(Vector2(135,333),1.0)
			pit.audience(&"cough")
		var lunge := 1.0-smoothstep(catch,catch+0.101,_u) # 停一拍再让镜头退回去。
		crack += 0.362*smoothstep(catch,catch+0.069,_u)
		camera.plate.look = Vector2(0,6)
		camera.plate.expose(&"peek",Vector2(0.51,0.532),Vector3(1.266+0.66*lunge,0.074,0.433),stage.mouth,_frame)
	camera.ticket.shield(1.0,crack+0.018*sin(_age*13.6))

## [param text] 确认门关好才露真面目。抢票会使撕裂推后几格。
func _admit(text: Prompter) -> void:
	var voucher := camera.ticket # 票面是刚才举起来的同一张纸。
	if text.key==&"N01_05":
		var rise := text.position_of(text.text.find("走")) # 手从下方探进来。
		var full := text.position_of(text.text.find("门")) # 名字和票根这时完全可读。
		var entry := smoothstep(rise-0.165,full-0.023,_u) # 平时不过度变形，抢票后竖起。
		if _hit(rise-0.119):
			pit.fx(&"coupon",-4.8,1.13)
		if _hit(full):
			pit.fx(&"click",-8.1)
		camera.ticket.shield(1.0-smoothstep(0.0,0.156,_u),1.192)
		_news(text,1.08)
		if entry>0.0:
			camera.plate.expose(&"readout",Vector2(0.504,0.491+0.077*entry),Vector3(1.08+0.32*entry,0.0,0.133),stage.mouth,_frame)
			voucher.lift(entry,0.16*smoothstep(0.771,0.99,_u),0.0,0.0,_age)
		return
	var catch := voucher.resisted # 保留上句的选择。
	var trap := text.position_of(text.text.find("操")) # 清场之后脱口而出。
	var slash := minf(text.position_of(text.text.find("憋")),0.681)+(0.023 if catch else -0.054) # 撕票的第一牙。
	var snap := smoothstep(slash,slash+0.132,_u) # 一遍纤维裂响约三分之一秒。
	var flee := smoothstep(slash+0.103,slash+0.31,_u) # 两手把票抛出画。
	var flex := 0.16+smoothstep(0.04,slash-0.073,_u)*(0.86 if catch else 0.37) # 紧握使纸张拱起。
	var lunge := (1.0-smoothstep(trap,trap+0.133,_u)) if _u>=trap else 0.0 # 眼镜降下来。
	camera.gap = 86.0-22*snap
	camera.plate.look = Vector2(-7+12*smoothstep(trap-0.016,trap+0.083,_u),-1)
	if flee<0.314:
		camera.plate.expose(&"readout",Vector2(0.504,0.568),Vector3(1.4+0.31*lunge,-0.043*lunge,0.133),stage.mouth,_frame)
	else:
		camera.plate.expose(&"loophole",Vector2(0.512,0.567),Vector3(1.26+0.15*(1.0-flee),0.0,0.392),stage.mouth,_frame)
	if _hit(trap):
		pit.fx(&"glasses",-4.3,0.854 if not catch else 1.26)
	if _hit(slash):
		pit.fx(&"perforate",-1.5,1.06 if catch else 0.959)
	if _hit(slash+0.107):
		pit.fx(&"swish",-5.7,1.38)
	if flee<0.999:
		voucher.lift(1.0,flex,snap,flee,_age+2.684)
	else:
		voucher.withdraw(false)

## 心音每两拍一次。两块屏一起收缩到台口，[param zero] 增大时轨迹逐渐拉平。
func _monitor(zero: float) -> void:
	var needle := pit.needle # 录制与实机使用同一个拍相。
	var beat := needle.beat if needle.sheet!=null else stage.clock*2.2 # 没有唱片时只用于排演。
	var beat_id := floori(beat*0.5) # 少一帧也不会重复播放前一次跳动。
	stage.relay.take = &"pulse"
	stage.relay.monitor = Vector2(fposmod(beat*0.5,1.0),zero)
	if _last_pulse!=beat_id and zero<0.01 and stage.relay.monitor.x<0.26:
		_last_pulse = beat_id
		pit.fx(&"ribcage",-4.3)
		pit.fx(&"blip",-11.4)
		stage.impact = 0.284

## [param text] 记录台下起哄的另一版夜场。她先查脉搏，台下欢呼才意识到自己弄反了。
func _examination(text: Prompter) -> void:
	match text.key:
		&"N02_01":
			_monitor(0.0)
			var answer := text.position_of(3) # 「想看点刺激的」。
			if _u<answer:
				camera.aim = Vector3(800,184,422)
				camera.dutch(-9.1,0.552,-0.35)
			else:
				var arc := smoothstep(answer,0.85,_u) # 台口转向喝倒彩的一边。
				stage.room.orbit = Vector3(0.33-arc*0.58,-0.086,-0.169)
				camera.aim = Vector3(800,190,1152-287.0*arc)
				camera.dutch(3.2-arc*6.4,0.36,0.21)
			if _u>0.812:
				stage.cut(&"listen",14)
		&"N02_02":
			_monitor(0.0)
			var focus := text.position_of(3) # 「还」字把听诊器贴到摄像机上。
			var fly := 1.0-smoothstep(focus,focus+0.151,_u) # 放下铜膜，从瞳孔确认。
			var breathe := 1.0-smoothstep(0.0,0.49,stage.relay.monitor.x) # 一次心音内的两次小抖动。
			var echo := 0.019*cos(42.0*stage.relay.monitor.x)*breathe # 镜片被铜膜轻轻碰动。
			if _hit(0.0):
				pit.fx(&"tapglass",-3.7,0.88)
			camera.gap = 68.0
			camera.plate.look = Vector2(6-13*fly,3.0)
			camera.plate.expose(&"pulse",Vector2(0.505,0.514).lerp(Vector2(0.196,0.604),fly*fly),Vector3(1.113+fly*1.974+echo,0.046*fly,0.337+fly*0.19),stage.mouth,_frame)
			camera.plate.burst(0.053,0.17*fly)
		&"N02_03":
			var stop := text.position_of(text.text.find("死")) # 「死」字让心电图变直。
			var greet := text.position_of(text.text.find("你")) # 转给台下。
			var dead := smoothstep(stop,stop+0.047,_u) # 撤走心电图。
			_monitor(dead)
			if _u<greet:
				if _hit(0.025):
					stage.react(&"laugh",1.45)
					pit.audience(&"laugh")
				camera.plate.look = Vector2(-5.0 if _u>0.169 else 5.0,0)
				camera.plate.expose(&"pulse",Vector2(0.618,0.541),Vector3(1.941,-0.093,0.321),stage.mouth,_frame)
			elif _u<stop-0.062:
				stage.room.orbit = Vector3(0.174,-0.091,-0.22)
				camera.aim = Vector3(800,205,1410-605*(_u-greet))
				camera.dutch(3.4,0.191,0.58)
			else:
				if _hit(stop):
					pit.fx(&"flatline",-7.1)
					pit.audience(&"ovation")
					stage.react(&"ovation",2.1)
					stage.slap()
				stage.cut(&"snigger",2)
				stage.room.orbit = Vector3.ZERO
				camera.aim = Vector3(800,216,1364)
				camera.dutch(-0.7,0.083,0.14,dead*(1.0-smoothstep(stop+0.047,stop+0.167,_u)))
		&"N02_04":
			_change(text)

## [param text] 按不同版本的关键词在最后三拍进入同一段幕间过门。
func _change(text: Prompter) -> void:
	var snarl := text.line==&"N02" # 更短更尖的一次换台。
	var call := text.position_of(text.text.find("欢迎") if snarl else text.text.find("到")) # 对后台或观众。
	var key := text.position_of(text.text.find("深")) # 两版的「深」字都要实实在在敲到后墙上。
	if _u<call:
		stage.relay.take = &"jab"
		stage.room.orbit = Vector3(-0.196,0.02,-0.18)
		camera.aim = Vector3(800,183,477)
		camera.dutch(-3.6,0.48,-0.382)
	elif _u<key:
		stage.relay.take = &"scream"
		stage.room.orbit = Vector3(0.24,-0.096,0.18)
		camera.aim = Vector3(774,193,1006)
		camera.dutch(4,0.24,0.419)
	else:
		var rush := 1.0-smoothstep(key,key+0.105,_u) # 入镜停两格，口型仍在。
		if _hit(key):
			pit.fx(&"snap_zoom",-4.1)
		camera.gap = 51.0
		camera.plate.expose(&"peek",Vector2(0.506,0.494),Vector3(1.23+0.61*rush,-0.081+0.119*rush,0.51),stage.mouth,_frame)
		camera.plate.burst(0.29+0.51*rush,0.84*rush)

## 夜场开门时没有下楼镜头。玻璃琴轮指把主角从竖瞳里挤出来，画幅逐拍放开。
func _wake() -> void:
	camera.name_time = 4.0+4.0*_u
	camera.gap = 115.0
	var swing := 1.0-smoothstep(0.0,0.97,_u) # 镜柜的倾角和镜头焦段同时变化。
	stage.relay.fold = 0.276*swing
	stage.room.orbit = Vector3(0.324,-0.149,-0.24)*swing
	stage.relay.take = &"hunt"
	camera.aim = Vector3(800,191,1287-891*swing)
	camera.dutch(7.6*swing,0.34*swing,-0.373*swing)
	stage.cut(&"crouch" if _u<0.64 else &"rise",3)
	if _hit(0.562):
		pit.fx(&"iris",-9.4,0.925)

## 尾奏九个三连音，把嘴、鞋、眼睛和整座建筑用同一记踩踏连起来。
func _climb() -> void:
	var t := 4.0+pit.needle.beat if pit.needle.sheet!=null else _u*4.0 # 四拍上弦。
	var n := clampi(floori((t-0.99)*3.0),0,8) # 末九次换势。
	var corner := -1 if n%2==0 else 1 # 左右甩动。
	var angle := 0.188 if n<2 else (0.351 if n<5 else 0.269) # 甩动幅度在中段最大。
	var depth := 1.0 if t<1.0 else 1.0-smoothstep(1.0,3.77,t) # 弹簧被逐步压短。
	stage.cut([&"gather",&"broadway",&"hops2",&"hops3",&"hops4",&"stamp",&"rise",&"crouch",&"crouch"][n],3)
	stage.relay.take = &"hunt"
	if n<5:
		camera.aim = Vector3(800,214,532+611*depth+121*(n%2))
		stage.room.orbit = Vector3(corner*angle,-0.101,-0.114)
		stage.relay.fold = 0.18*(1.0-depth)
		camera.dutch(-3.4*corner,0.23,0.15)
	else:
		var eye := 1.0-smoothstep(2.673,3.94,t) # 先看见笑，再掉进左眼。
		var pan := Vector2(0.385,0.509).lerp(Vector2(0.517,0.56),eye) # 与镜片下的亮点对齐。
		camera.gap = 87*eye
		camera.plate.expose(&"loophole",pan,Vector3(1.64+16.3*pow(1.0-eye,2.61),0.26*eye,0.71),0,_frame)
		camera.plate.burst(0.26,0.52*(1.0-eye))
		if _hit(0.717):
			pit.fx(&"swoop",-5.7,1.16)
		if t>3.883:
			camera.black = 1.0
