## 阴霾从仰拍连续过渡到可操作的俯角。选择与过场不提前接手原生波次。
extends AdventurePhasePresentation

## 镜头归位交回原生操作。
signal handoff
## 暴露的战场。
var field := preload("res://scripts/adventure/haze/field.gd").new()
## 本次交战的地块与武装。
var war := preload("res://scripts/adventure/haze/orders.gd").new()
## 本次交战的声部。
var score := preload("res://scripts/adventure/haze/score.gd").new()
## 烟幕、曳光与战损。
var fx := preload("res://scripts/adventure/haze/smoke.gd").new()
## 位于战斗界面之下的战场合成。
var air := CanvasLayer.new()
## 关卡自己的开场时长。
const LENGTH := 17.6
## 是否已经开始第一次过场。
var started := false
## 局内原生管理器。
var game: MainGameManager
## 开场秒数，负值表示选卡或实战。
var intro := -1.
## 首波接管锁。
var count_in := false
## 选卡时只在右侧展示各岗位，开场时移除。
var muster := Node2D.new()
## 保留实际战斗时间，暂停时镜头和烟幕不推进。
var active := false
## 沿用不日城的成组淡入。指针、手柄或触屏接近时恢复卡槽和菜单。
var hud := preload("res://scripts/adventure/haze/hud.gd").new()

## 与 [param host] 的战斗生命周期同步。
func install(host: MainGameManager) -> void:
	game = host
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(field)
	add_child(hud)
	hud.setup(game)
	air.layer = 4
	add_child(air)
	field.setup(self,air)
	add_child(score)
	add_child(war)
	war.install(host,self)
	air.add_child(fx)
	fx.setup(self)
	add_child(muster)
	field.frame(-1.)
	field.flight(-1.,-90.)
	field.illuminate(-1.,false)
	field.expose(0.)
	war.visibility()

## 正式过场起点。所有已有卡片保留原位置，在镜头返回后显示。
func open() -> void:
	started = true
	muster.queue_free()
	intro = 0.
	layer = 52
	air.layer = 53
	score.cue(&"distant",Vector2(77,345),-9.1)
	score.cue(&"lancaster",Vector2(505,201),-5.1,1.015)

## 原生开局只接收一次倒数替代。
func take_count_in() -> bool:
	var result := count_in # 二次请求使用原生规则。
	count_in = false
	return result

## 续战必须保留原生阶段 [param phase]。
func prepare_phase(phase: StagePhaseDefinition) -> bool:
	return phase!=null and started and intro<0.

## 在同一阵地提交 [param phase]，保留参战卡和伤痕。
func play_phase(phase: StagePhaseDefinition) -> void:
	if not prepare_phase(phase):
		return
	war.cease()
	war.night = phase.kind==StagePhaseDefinition.Kind.NIGHTMARE
	war.flare = war.now-.37
	war.whistle = -10.
	score.decay = 0.
	await get_tree().process_frame

## 当 [param event] 为双击或空格时跳过长镜头，不把同一次输入传给植物卡。
func _input(event: InputEvent) -> void:
	if intro<.56 or not started or get_tree().paused:
		return
	if (event is InputEventKey and event.pressed and event.keycode==KEY_SPACE) \
			or (event is InputEventMouseButton and event.pressed and event.double_click) \
			or (event is InputEventScreenTouch and event.pressed and event.double_tap):
		get_viewport().set_input_as_handled()
		intro = LENGTH
		field.wrecked = true
		if not score.song.playing:
			score.song.play()

## 选卡时在火线前展示全部兵种，不受单个原生物种的随机展示数量影响。
func _choose() -> void:
	var seats := [Vector2(926,263),Vector2(742,276),Vector2(827,333),Vector2(987,361),Vector2(718,396),Vector2(903,441),Vector2(772,501),Vector2(971,529)] # 半履带车压在后方，前列错开枪管和呼吸面具。
	var roles := [6,5,1,0,4,3,7,2] # 后方载具和电台，前排喷火兵和重机枪。
	if muster.get_child_count()==0:
		for i: int in roles.size(): # 展示层只有战斗骨架和阴影，不参与索敌和全清。
			var at: Vector2 = seats[i] # 每位角色的落脚处。
			var shade := Sprite2D.new() # 接触阴影。
			shade.texture = fx.halo
			shade.modulate = Color(.0,.0,.0,.96)
			shade.scale = Vector2(2.23,.29) if roles[i]==6 else Vector2(.91,.19)
			shade.position = at
			muster.add_child(shade)
			var man := preload("res://scripts/adventure/haze/infantry.gd").new() # 与实战使用相同的姿态库。
			man.preview(roles[i],i)
			man.bind(field,fx)
			man.position = at
			man.scale = Vector2.ONE*(.89 if roles[i]==6 else .958+.037*i)
			muster.add_child(man)
	for i: int in roles.size(): # 掩体中的轻微呼吸和头部晃动。
		var actor := muster.get_child(i*2+1) as Node2D # 不修改正式敌军。
		actor.idle(field.time)
	muster.visible = game.main_game_progress==MainGameManager.E_MainGameProgress.CHOOSE_CARD

## [param delta] 只在战斗可处理时抵扣。音乐入点在机腹第一次压过镜头时。
func _process(delta: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(fx.field):
		return
	field.time += delta
	var filming := intro>=0. # 开场不读取真实战斗时钟。
	var live := game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME # 不消费选卡和结算时间。
	if filming:
		var before := intro # 跨过指定事件时刻才命中一次。
		intro += delta
		for s: float in [.71,1.04,1.27,2.68,4.26,4.51,5.41,5.836,6.257,7.06,7.63,8.14,8.34,8.85,9.16,9.37,9.88,10.65,11.33,12.55,13.21,14.51,15.97]: # 机群越过头顶，三次落弹由远及近。
			if before>=s or intro<s:
				continue
			if s==.71:
				score.cue(&"beyond",Vector2(23,313),-19.5,.873)
			elif s==1.04:
				score.cue(&"lumber",Vector2(560,120),-7.2,.949,-3.29)
			elif s==1.27:
				score.cue(&"whip",Vector2(927,351),-12.1,.91)
			elif s==2.68:
				score.song.play()
			elif s==4.26:
				score.cue(&"fly",Vector2(653,241),-9.7,1.16,3.71)
			elif s==4.51:
				score.cue(&"onslaught",Vector2(471,182),-12.6,.953)
			elif s==5.41:
				score.cue(&"razor",Vector2(869,189),-9.7,1.13,1.22)
			elif s==5.836:
				score.cue(&"fall",Vector2(302,188),-9.8)
			elif s==6.257:
				score.cue(&"shell",Vector2(1056,299),-10.73,1.12)
			elif s==7.06:
				score.cue(&"shell",Vector2(325,285),-6.,.82)
				fx.shock = .37
			elif s==7.63:
				score.cue(&"scatter",Vector2(471,291),-10.1)
			elif s==8.14:
				score.cue(&"rubble",Vector2(165,339),-11.1,.81)
			elif s==8.34:
				score.cue(&"razor",Vector2(191,253),-10.4,1.17,1.34)
			elif s==8.85:
				score.cue(&"break",Vector2(460,311),-7.8,.853)
				fx.shock = .52
			elif s==9.16:
				score.cue(&"onslaught",Vector2(561,168),-10.9,1.14,-3.12)
			elif s==9.37:
				score.cue(&"shell",Vector2(780,346),-6.3,1.17)
				fx.shock = .59
			elif s==9.88:
				score.cue(&"outcry",Vector2(731,395),-13.1,.903)
			elif s==10.65:
				score.cue(&"razor",Vector2(187,198),-9.1,.81,1.17)
			elif s==11.33:
				score.cue(&"fall",Vector2(663,292),-5.7)
			elif s==12.55:
				score.cue(&"break",Vector2(617,384),-3.8)
				fx.shock = .97
				score.concussion()
			elif s==13.21:
				score.cue(&"wounded",Vector2(241,419),-10.8,.967)
			elif s==14.51:
				score.cue(&"boots",Vector2(733,323),-6.4)
			else:
				score.cue(&"whistle",Vector2(602,256),-10.)
		if intro>=LENGTH:
			intro = -1.
			count_in = true
			layer = -9
			air.layer = 4
			handoff.emit()
	elif live:
		active = true
		war.advance(delta)
		var duck := 11. if war.now<war.quiet_until else 0. # 接敌之间让呼吸和雨声露出来。
		score.decay = move_toward(score.decay,duck,delta*7.)
	elif not started:
		_choose()
	elif active:
		active = false
		war.cease()
		score.decay = 16.
	score.brace = smoothstep(11.95,12.38,intro) if intro<12.55 else .0
	field.frame(intro)
	var sortie := war.sortie() if live else -90. # 警报到机影和地面返照共用战斗时钟。
	field.flight(intro,sortie)
	field.illuminate(intro-8.62 if intro>=0. else war.now-war.flare,intro>=0.)
	if intro>=0.:
		field.red = .084+smoothstep(3.51,9.46,intro)*.96-.66*smoothstep(12.7,17.55,intro)
	else:
		var glow := smoothstep(1.981,4.923,sortie)*(1.-smoothstep(7.25,11.25,sortie)) # 机影略过后城区火光才反射到灰雾。
		field.red = .38+.051*sin(field.time*1.23)+.59*glow
		field.air.set_shader_parameter(&"redout",glow*(.54-.127*field.white))
	field.air.set_shader_parameter(&"sortie",sortie)
	fx.advance(delta,intro)
	if intro<0.:
		war.visibility()
		if not started:
			field.air.set_shader_parameter(&"veil",.16+.063*sin(field.time*1.75))
	else:
		field.air.set_shader_parameter(&"veil",.0)
	field.expose(maxf(war.shock,fx.shock))

## 切出时只释放当前场景拥有的阵地状态。
func _exit_tree() -> void:
	if is_instance_valid(war):
		war.cease()
