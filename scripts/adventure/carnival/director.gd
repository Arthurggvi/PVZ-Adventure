## 今夜马戏团的导播。故事与节目抢占空场，不保留会过期的战况台词，不在场景外安装计时器。
extends AdventurePhasePresentation

## 戏剧段落真正完毕或观众跳过后，才把控制权交还给冒险流程。
signal finished
## 录音段开始。[param key] 对应实际切片号，[param caption] 为本段字幕，[param seconds] 为本段秒数。
signal line_started(key: StringName, caption: String, seconds: float)
## 录音段离开。[param key] 与开始信号配对，跳过、切幕、胜负抢占或退出时 [param interrupted] 为真。
signal line_ended(key: StringName, interrupted: bool)
## 一场八个节目的调度和叙事共用同一条台本。
const Cues := preload("res://scripts/adventure/carnival/cues.gd")
## 演出中的动作和摄影，不能更改开奖、变身或伤害。
const CutSheet := preload("res://scripts/adventure/carnival/cut_sheet.gd")
## 下包厢的边界与美术共用同一个投影。
const Seats := preload("res://scripts/adventure/carnival/auditorium.gd")
## 优先整条干音 O00，也可逐段绑定 O00_01、O00_02 等。为空时无声音替身。
@export var takes: Dictionary[StringName, AudioStream] = {}
## 同一条干音里依次填写从零开始的每段切镜秒数，允许附最后的硬切出点。
@export var segment_starts: Dictionary[StringName, PackedFloat32Array] = {}
## 每条录音按字位写入秒数，并在最后附闭口点。字数不合则回退到整体节律。
@export var syllable_starts: Dictionary[StringName, PackedFloat32Array] = {}
## 可选的战况尾句表。把选定的 R01 至 R40 键指向 LA、IN、RE、ST 库中的一个编号。
@export var coda_after: Dictionary[StringName, StringName] = {}
## N01、N02 均可用。默认按台下起哄的实际情况选稿，允许编排时指定一组。
@export_enum("依现场反应","N01","N02") var night_script := 0
## 本局唯一的压轴机位，只有主持人亲自踏上棋盘才接手。
var finale: Node
## 真实战斗，所有生命期跟随此节点。
var game: MainGameManager
## 主舞台及裁切后的显像管。
var house := preload("res://scripts/adventure/carnival/theatre.gd").new()
## 原生战斗卡片的剧票皮肤。
var tickets := preload("res://scripts/adventure/carnival/tickets.gd").new()
## 原生菜单里独立曝光的电话画面。只在真实暂停时开机，不占用舞台的提词器。
var phone := preload("res://scripts/adventure/carnival/intercom.gd").new()
## 排入后台等待下一拍的段落。
var cues := Cues.new()
## 本次提词器。
var speech := preload("res://scripts/adventure/carnival/prompter.gd").new()
## 本场混音台。
var band := preload("res://scripts/adventure/carnival/orchestra.gd").new()
## 镜头与字幕。
var film := preload("res://scripts/adventure/carnival/cinema.gd").new()
## 冷开场、撞镜和过场间的摄影表，与节目和语音共享播放头。
var edit := preload("res://scripts/adventure/carnival/montage.gd").new()
## 战斗中的场边反打与解说。和过场共享演员、面板和音效。
var inserts := preload("res://scripts/adventure/carnival/heckle.gd").new()
## 每档节目单独登记摄影表。广播被抢占时和演出队列同拍切断。
var numbers: Dictionary[StringName,CutSheet] = {
	&"rehearsal": preload("res://scripts/adventure/carnival/matinee.gd").new(),
	&"award": preload("res://scripts/adventure/carnival/laurels.gd").new(),
	&"chat": preload("res://scripts/adventure/carnival/sideshow.gd").new(),
	&"fault": preload("res://scripts/adventure/carnival/dropout.gd").new(),
	&"weather": preload("res://scripts/adventure/carnival/forecast.gd").new(),
	&"memorial": preload("res://scripts/adventure/carnival/eulogy.gd").new(),
	&"magic": preload("res://scripts/adventure/carnival/rabbit.gd").new(),
	&"knife": preload("res://scripts/adventure/carnival/blindfold.gd").new(),
	&"slot": preload("res://scripts/adventure/carnival/jackpot.gd").new(),
}
## 包厢的抢答台，普通输入松手后才掀开。
var pavilion := preload("res://scripts/adventure/carnival/pavilion.gd").new()
## 实景演员和机械的调度。
var cast := preload("res://scripts/adventure/carnival/blocking.gd").new()
## 机关绘制在战斗实体之上、卡槽之下。
var rig := preload("res://scripts/adventure/carnival/machinery.gd").new()
## 参演者与伤害结算。
var field := preload("res://scripts/adventure/carnival/contestants.gd").new()
## 战场信号和近期战况的同场记录。
var reporter := preload("res://scripts/adventure/carnival/floor_reporter.gd").new()
## 八档正式节目。
var programmes := preload("res://scripts/adventure/carnival/programmes.gd").new()
## 主持人与观众的空场表演。
var chat := preload("res://scripts/adventure/carnival/interludes.gd").new()
## 当前段落名，空名可开始新节目。
var playing: StringName
## 当前章是否已经演过片头。
var opened := false
## 首次开幕最后四拍已经给过入场信号，原生开战只消费一次。
var _counted_in := false
## 结局后不再开启战场节目。
var closed := false
## 观众听完开场「别钉上」，谢幕才允许接「接着钉」。
var _lid_promised := false
## 已经完整听到的回访包袱，便于谢幕接住遗照或禁令。
var _return_line: StringName
## 暂停时确实说过回家吃饭，本局失守才接下半句。
var supper := false
## 颁奖时她亲口要求过慢放，拆屏时才会被导播用自己的话堵回来。
var asked_for_replay := false
## 只有正式战斗才能开始发节目签。
var _floor_live := false
## 原生手持会在棋盘外左击时自行放手。只有按下前后都空手才能把同一次点击交给舞台。
var _free_press := 0
## 离下一次节目单抽签的实际秒数。
var _next_show := 12.0
## 空场开始后给真实战况预留的时间。
var _idle := 0.0
## 自开幕或换场后完整演过的节目数。零和偶数场间留给主曲，奇数场间最多开一次麦。
var _bills := 0
## 连续空拍中只插入一次闲聊或真实解说。
var _commented := false
## 仅在节目和战争间的演出状态运行；不改变敌人、掉落的随机源。
var rng := RandomNumberGenerator.new()
## 当前演出是否可由玩家主动跳过。
var _skip := false
## 台词优先于会场音效，避免进场时同帧播放。
var _first_frame := true
## 本段进入前的游戏暂停是否属于剧情切换。
var _owns_pause := false
## 当前镜头的实时时钟。没有声卡或后端丢流时也能收回控制权。
var _elapsed := 0.0
## 已按音乐对齐的这一个镜头的实际入点，负数表示用普通节目时钟或独立 CV。
var _onset := -1.0

## 让 [param battle] 持有舞台，摄像机、包厢和棋盘使用同一世界比例。
func install(battle: MainGameManager) -> void:
	game = battle
	rng.randomize()
	house.name = &"Theatre"
	house.z_index = -2
	game.get_node(^"CanvasLayerBG").add_child(house)
	house.build(battle)
	rig.name = &"Machinery"
	game.get_node(^"CanvasLayerFG").add_child(rig)
	rig.build(house.deck.rake)
	add_child(reporter)
	add_child(tickets)
	tickets.setup(game)
	add_child(band)
	house.grin.bite.connect(_on_bite)
	add_child(film)
	film.setup(game)
	phone.install(game,self)
	film.still_here.connect(band.fx.bind(&"knock",-10.8,0.862))
	edit.setup(house,film,band)
	cast.setup(house,film,band)
	inserts.setup(cast)
	pavilion.setup(cast)
	for unit: CutSheet in numbers.values(): # 只为本场演出装台。
		unit.setup(cast)
	pavilion.mount(cues)
	programmes.setup(self)
	chat.setup(self)
	var stage := AdventureSession.get_active_phase(game.game_para) # 重开仍从会话取真实阶段。
	house.change_set(stage != null and stage.kind == StagePhaseDefinition.Kind.NIGHTMARE)
	if game.game_para.can_choosed_card and game.game_para.look_show_zombie:
		house.casting(true)

## 台口咬合和轻微的挡光反弹同一帧。选卡时只有轮廓动作。
func _on_bite() -> void:
	if house._standby or house.aperture<0.23:
		return
	band.fx(&"chomp",-7.1 if film.active else -14.2,0.87 if house.late else 1.0)
	house.relay.jolt(0.76)

## 预检由正式续场流程传入的 [param phase]，不在此处动钥匙或切画面。
func prepare_phase(phase: StagePhaseDefinition) -> bool:
	return is_instance_valid(house) and phase != null and phase.kind == StagePhaseDefinition.Kind.NIGHTMARE and not closed

## 和战斗控制器同序取出 [param phase] 的正式音乐。提前在舞台上放唱针，原生开战接手时仍是同一条流。
func _play_record(phase: StagePhaseDefinition) -> void:
	var track := game.bgm_main_game # 兼容独立试演的默认战斗曲。
	if phase!=null:
		if phase.battle_music!=null:
			track = phase.battle_music
		elif game.game_para.battle_music_profile!=null:
			var selected: AudioStream = game.game_para.battle_music_profile.resolve(phase.kind,false) # 续战先提交再播，所以使用目标阶段。
			if selected!=null:
				track = selected
	band.needle.start(track)

## 序幕。六个台阶落在连续六拍，扑镜落在下一小节线上。
func _promenade() -> void:
	cues.hold(1.36,&"stride_a",0,&"crest")
	cues.hold(1.82,&"stride_a",0,&"reveal",&"",&"",film.cut.bind(&"house",1.25))
	cues.hold(2.74,&"stride_a",0,&"walk",&"open",&"entry")
	cues.hold(1.37,&"crouch",1,&"vault")

## 玻璃跳音的八拍在牙床上独演，乐队落下整拍才第一次完整亮相。
func _ivories() -> void:
	cues.hold(3.66,&"land",5,&"ivory",&"live")
	cues.hold(1.83,&"crouch",1,&"downbeat",&"live",&"house")
	cues.then(_give_floor)

## 交还战场后立即可种植。跳过本场开幕也跳过这次倒数，后续选卡与重入不共享。
func take_count_in() -> bool:
	var taken := _counted_in # 只有开幕执行完才会写入。
	_counted_in = false
	return taken

## 压轴独立彩排沿用节目收场后的站位。让原生终末遭遇在第一个战斗帧也能安全接过话筒。
func open_rehearsal() -> void:
	if opened or not AdventureSession.is_stage_preview:
		return
	opened = true
	band.seat_orchestra()
	house.casting(false)
	house.change_set(true)
	_counted_in = true
	tickets.hold_rack()
	_battle_clock(0.0,0.0)
	field.late = true

## 第一幕选卡结束后的戏。已通关回访时采用重试台词，不对存档附加私人字段。
func open_show() -> void:
	if opened:
		return
	opened = true
	band.seat_orchestra()
	house.casting(false)
	var returning := false # 预览和初见一律使用原始台词。
	if not AdventureSession.is_stage_preview and Global.save_service.is_current_profile_loaded():
		returning = AdventureStageCatalog.is_cleared(Global.global_game_state.adventure_state,&"carnival.tonight",StagePhaseDefinition.Kind.NORMAL)
	_story(&"opening","今夜嘉年华")
	house.aperture = 0.0
	house.tread = house.Plan.STEPS[0]
	house.cut(&"stride_a",0)
	house.screen.tune(&"open")
	house.dim = 0.23
	film.title = 0.0
	film.black = 1.0
	_play_record(AdventureSession.get_active_phase(game.game_para))
	if returning or house.late:
		# 回访直接从萨克斯答句进场。这次她已经认得嘉宾，棺材留给败北谢幕。
		film.black = 0.0
		band.needle.hurry(-40.05)
		_promenade()
		var portrait := rng.randi_range(0,1)==0 # 给老熟人看遗照，或把最后一条入场须知单独念给他听。
		if portrait:
			cues.say(&"O01",[["shock",7,"lost","pedestal"],["accuse",2,"taunt","house"]])
		else:
			cues.say(&"O02",[["script",0,"glance","duet"],["hair",2,"snicker","monitor"]])
		_ivories()
		cues.arrange([-37,-33,-27,-24,-19.5 if portrait else -14.5,-8,0,4])
	else:
		cues.hold(0.88,&"stride_a",0,&"lid")
		cues.say(&"O03",[["stride_a",7],["stride_a",4],["stride_a",3]])
		_promenade()
		cues.say(&"O00",[["host",0,"intro","pedestal"],["welcome",6,"","house"],
			["point",3,"guest","right"],["host",0,"lost","monitor"],["script",4,"pivot","right"],
			["welcome",3,"","house"]])
		_ivories()
		cues.arrange([-68,-64,-62,-59,-56,-52,-46,-43,-37,-32,-24,-19,-12,-8,0,4])
	await finished

## 只在事务提交后转向 [param phase]，保留台下全部原生植物和卡槽。
func play_phase(phase: StagePhaseDefinition) -> void:
	if not prepare_phase(phase):
		return
	_story(&"after_hours")
	_play_record(phase)
	film.chapter = film.MIDNIGHT
	house.screen.tune(&"live")
	house.dim = 0.30
	var use_heckles := night_script==2 or (night_script==0 and programmes.heckles>=2) # 由表演实际走向选稿，不设置临时概率。
	if use_heckles:
		band.needle.hurry(-44.05)
	cues.hold(2.81,&"listen",4,&"doctor" if use_heckles else &"inspection",&"live",&"duet")
	if use_heckles:
		cues.say(&"N02",[["left",2,"","duet"],["point",14,"","pedestal"],["hair",2,"taunt","monitor"],
			["welcome",6,"night","house"]],&"open",cast.chorus.bind(&"boo"))
	else:
		cues.say(&"N01",[["script",0,"","house"],["script",0,"glance","duet"],["host",4,"","pedestal"],
			["script",0,"","monitor"],["point",2,"","duet"],["accuse",2,"closer","monitor"],["welcome",3,"night","house"]])
	cues.hold(1.22,&"magic",6,&"blackout",&"",&"house",band.fx.bind(&"curtain"))
	cues.then(_late_set)
	cues.hold(1.12,&"",-1,&"curfew")
	cues.hold(1.72,&"magic",3,&"reveal",&"",&"",film.cut.bind(&"house",1.47))
	cues.hold(1.82,&"hair",5,&"spring",&"late",&"house")
	cues.hold(1.82,&"crouch",1,&"downbeat",&"late",&"house")
	cues.then(_give_floor)
	if use_heckles:
		cues.arrange([-40,-35,-31,-23,-16,-12,-8,-4,0,4])
	else:
		cues.arrange([-64,-60,-52,-43,-34,-28,-22,-16,-12,-8,-4,0,4])
	await finished

## 大幕合拢时才整套替换后台，开放真实深夜天气与节目的入口。
func _late_set() -> void:
	house.change_set(true)
	house.key_color = Color("ffa4db")
	house.flash = 0.2
	band.sting(&"")
	cast.chorus(&"ovation")

## [param actor] 已通过正式登记。清空旧节目的延迟攻击和反应，返回本回合唯一的独角戏控制器。
## 外场独立召唤不抢正在演的故事或本场另一个本体。
func give_microphone(actor: ZB000Base) -> Node:
	if not _floor_live or closed or not house.late or film.active or is_instance_valid(finale):
		return null
	_reset_take()
	field.reset()
	reporter.reset()
	house.park()
	band.needle.release()
	playing = &"prima"
	finale = actor.make_show()
	finale.name = &"PrimaDonna"
	add_child(finale)
	finale.install(self,actor)
	return finale

## [param player_won] 只决定谢幕内容。胜负、保存、掉落一律由战斗宿主判断。
## [param visitor] 仅在失守时由真实家门事件传入。缺少来客的预演只播谢幕。
func close_show(player_won: bool, visitor: Zombie000Base = null) -> void:
	if closed:
		return
	var duel := is_instance_valid(finale) # 下台参战前后的失守绝不能互相串词。
	if duel:
		var prior := finale # 失守抢占时不再生成任何攻击。
		prior.disband()
		prior.queue_free()
	closed = true
	_story(&"victory" if player_won else &"defeat")
	house.dim = 0.21
	if player_won:
		band.sting(&"victory")
		if rng.randi_range(0,1)==0:
			cues.say(&"W01",[["shock",7,"angry","punch"],["cover",14,"","house"],
				["accuse",9,"","monitor"],["salute",14,"run","run"]],&"win")
		else:
			cues.say(&"W02",[["cover",14,"strain","pedestal"],["turn",9,"run","run"]],&"win")
		cues.hold(0.98,&"",0,&"desert",&"blank",&"duet",_vanish)
		# 恼羞成怒与干呕只回屏一次，不互相拼接，也不规定首通结果。
		if rng.randi_range(0,1)==0:
			cues.say(&"W03",[["",10,"retake","monitor"]],&"solo")
		else:
			cues.say(&"W04",[["",9,"retake","monitor"],["",13,"closer","monitor"],["",12,"retch","portrait"]],&"solo")
		cues.hold(0.46,&"",0,&"",&"blank",&"",_cut_signal)
		cues.hold(0.53,&"",0,&"",&"blank",&"house",_empty_stage)
		cues.then(_give_floor)
	else:
		_breach(visitor,duel)
	await finished

## [param visitor] 是原生判负接纳的角色。[param duel] 表示主持人上一秒还在台下。
## 先让两次敲门落在真实失守一侧。只有牙琴完全咬黑画面后，才允许她回到上台主持。
func _breach(visitor: Zombie000Base, duel: bool) -> void:
	if is_instance_valid(visitor):
		film.door.identify(visitor,house.stalls)
		film.door.aside(game.game_item_manager.gim_lawn_mover.lawn_movers)
		for other: Zombie000Base in game.zombie_manager.all_zombies_1d: # 门边重叠时，只有触发判负的那一位敲门。
			if is_instance_valid(other) and other!=visitor and other.global_position.x<407.0:
				film.door.aside(other)
		film.aim = Vector3(800,450,1600)
		film.gap = 31.0
		film.advance(0.0)
		house.player.visible = not duel
		house.cut(&"shock",7)
		house.screen.tune(&"blank")
		house.light = 0.34
		cues.hold(1.44,&"shock",7,&"visitor")
		var reply := &"L07" if duel else (&"L06" if supper else &"L05") # 没听过暂停笑话就不提吃饭。
		cues.say(reply,[["shock",7],["snigger",2]])
		cues.hold(0.829,&"",0,&"bite")
	cues.then(_applause)
	var waves := game.zombie_manager.zombie_wave_manager # “短暂”只说给开局就失守的嘉宾。
	if duel:
		cues.say(&"L08",[["indignant",9,"","pedestal"],["point",10,"","duet"],
			["stamp",9,"","house"],["salute",5,"","monitor"]],&"loss")
	elif not house.late and waves.curr_wave<12:
		if rng.randi_range(0,1)==0:
			cues.say(&"L01",[["shock",7,"","house"],["script",8,"glance","pedestal"],
				["roar",6,"howl","duet"],["accuse",2,"taunt","monitor"]],&"loss")
		else:
			cues.say(&"L10",[["listen",4,"","pedestal"],["squint",8,"","monitor"],
				["salute",1,"","house"],["snigger",2,"snicker","monitor"]],&"loss")
	elif _return_line==&"O01_02" or (_return_line.is_empty() and not house.late):
		cues.say(&"L02",[["welcome",0,"guest","duet"],["point",5,"snicker","monitor"]],&"loss")
	else:
		cues.say(&"L03",[["script",0,"","house"],["host",5,"","pedestal"],["accuse",2,"taunt","monitor"]],&"loss")
	cues.hold(1.32,&"salute",5,&"bow",&"loss",&"house",_bow)
	cues.hold(1.06,&"salute",1,&"blackout",&"blank",&"wide",band.fx.bind(&"curtain"))
	cues.say(&"L04" if _lid_promised else &"L09",[["",1,"","house"],["",2,"","house"]],&"blank")
	cues.hold(1.53,&"",1,&"seal")
	cues.hold(0.16,&"",1,&"sealed")

## 直到咬下去，才有第一声掌声。压轴时先把掌声给进屋的演员，给她留下发作的理由。
func _applause() -> void:
	film.door.restore()
	film.black = 0.0
	house.player.show()
	house.light = 1.0
	house.aperture = 1.0
	band.sting(&"lastcall")
	cast.chorus(&"ovation")

## 乐队在弯腰的一拍倒奏开场主题。
func _bow() -> void:
	band.sting(&"bow")
	cast.chorus(&"laugh")

## 逃出侧幕后，大屏先灭一次。只有导播回屏，没有第二个舞台人物。
func _vanish() -> void:
	house.player.hide()
	house.light = 0.27
	band.stop_band()
	band.fx(&"click")

## 呕吐或气话最后一格即断信号，故障底噪不能覆盖后续结算。
func _cut_signal() -> void:
	film.black = 1.0
	band.fx(&"click")

## 极短黑场后只见一块空台和熄灭的电视框。
func _empty_stage() -> void:
	film.black = 0.0

## 回落机位并还原台下照度。
func _give_floor() -> void:
	film.black = 0.0
	film.cut(&"return",0.74)
	house.dim = 0
	cues.hold(0.76,&"",-1,&"drive" if not closed else &"")

## 叙事 [param mode] 覆盖普通节目，片头依据 [param title] 决定是否投影在幕上。
func _story(mode: StringName, title: String = "") -> void:
	_reset_take()
	house.park()
	field.reset()
	reporter.reset()
	band.needle.release()
	SoundManager.bgm_play.stop()
	playing = mode
	match mode:
		&"after_hours": edit = preload("res://scripts/adventure/carnival/after_hours.gd").new()
		&"victory",&"defeat": edit = preload("res://scripts/adventure/carnival/curtain_call.gd").new()
		_: edit = preload("res://scripts/adventure/carnival/montage.gd").new()
	edit.setup(house,film,band)
	_skip = false
	_owns_pause = mode!=&"opening"
	film.enter(title)

## 包厢、投票和猜帽子都给手持物、技能、选卡、暂停和结算让出输入。
func _free_hands() -> bool:
	if not _floor_live or closed or film.active or game._round_end_claimed or _frozen():
		return false
	if not is_instance_valid(game.hand_manager) or game.hand_manager.curr_hm_status!=HandManager.E_HandManagerStatus.Null:
		return false
	if game.character_skill_runtime!=null and game.character_skill_runtime.has_eve_slice():
		return false
	return game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME

## 电话求援与递出话筒各自等一次掌声。两者均不消耗番茄。
func _can_clap() -> bool:
	if playing.is_empty():
		return cast.calling and _free_hands()
	return playing==&"fault" and programmes.waiting and programmes.support==0 and _free_hands()

## 只在真正的空拍接下番茄，末波近景和家门告急时都不再招手。
func _can_lob() -> bool:
	if pavilion.rounds>=2 or not _free_hands():
		return false
	if playing==&"pavilion":
		return pavilion.listening
	return playing.is_empty() and house.relay.take!=&"witness" and not cast.at_mic and _idle>0.55 and _next_show>2.7 and not field.reunited \
			and (reporter.vanguard.is_zero_approx() or reporter.vanguard.x>528.0)

## [param event] 经过正常控件和手势后，才检查打票键、礼帽和包厢。仅吞舞台真正接手的按下。
func _unhandled_input(event: InputEvent) -> void:
	if game==null or not is_instance_valid(house):
		return
	var vote := house.relay.ballot # 两块大屏亮键时，才把空闲点击交给节目。
	if house.stalls.hint==0 and not house.stalls.appeal and not vote.listening and not is_instance_valid(finale):
		return
	var touch: bool = event is InputEventScreenTouch and event.pressed # 真触点与鼠标模拟按下最多被接收一次。
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT # 只接左键。
	if not (touch or click) or event.get_instance_id()!=_free_press:
		return
	var point: Vector2 = event.position/film.scale # 舞台全景里的按下位置。
	if is_instance_valid(finale):
		if _free_hands() and finale.acts.tap(point):
			get_viewport().set_input_as_handled()
		return
	if vote.listening and playing==&"chat" and _free_hands() and vote.submit(point):
		band.fx(&"latch",-5.8,1.131 if vote.choice>0 else 0.91)
		house.stalls.snapshot(vote.choice)
		get_viewport().set_input_as_handled()
		return
	var side := Seats.box_at(point) # 下一次投掷从玩家按下的包厢出发。
	if side==0:
		return
	if house.stalls.appeal and _can_clap():
		if playing.is_empty():
			cast.join_in(side)
		else:
			programmes.applaud(side)
		house.stalls.appeal = false
		get_viewport().set_input_as_handled()
		return
	if house.stalls.hint==0 or not _can_lob() or not pavilion.request(side):
		return
	if playing.is_empty():
		playing = &"pavilion"
		reporter.cool()
		_commented = true
	house.stalls.hint = 0
	get_viewport().set_input_as_handled()

## 过场按 [param event] 跳过或敲响银麦克风。战斗中记录原生控件处理前的状态。
## 假递麦时旁听空手经过屏幕的动作，不占用原生输入。
func _input(event: InputEvent) -> void:
	if game==null:
		return
	if not film.active:
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
			_free_press = event.get_instance_id() if _free_hands() else 0
		if playing==&"chat" and cues.current!=null and (cues.current.code==&"I16" or cues.current.motion==&"watch"):
			# 等她问完再回答。触屏也能抬眼，旁听不会截走卡牌或菜单的输入。
			if event is InputEventMouseMotion or event is InputEventScreenDrag or (event is InputEventScreenTouch and event.pressed):
				if _free_hands():
					chat.notice_look(event.position/film.scale)
		if cast.at_mic and playing.is_empty() and (event is InputEventMouseMotion or event is InputEventScreenDrag or (event is InputEventScreenTouch and event.pressed)) and _free_hands():
			cast.near_mic(event.position/film.scale)
		return
	if film.skips(event):
		_skip = true
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if edit.tap(event.position/film.scale):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and event.pressed and edit.tap(event.position/film.scale):
		get_viewport().set_input_as_handled()

## 以 [param dt] 实秒推进，录音在播时以扬声器实际听到的位置同步字卡、动作和口型。
func _advance_take(dt: float) -> void:
	_elapsed += dt
	if speech.recording == null:
		if _onset>=0 and band.needle.sheet!=null and _elapsed<speech.duration+0.3:
			cues.time = maxf(cues.time,band.needle.seconds-_onset)
		else:
			cues.time += dt
		if cues.current!=null and cues.current.motion==&"ballot" and cues.time>0.13 and house.relay.ballot.stamped():
			cues.time = speech.duration
	elif band.voice.playing and _elapsed<speech.duration+0.4:
		var playhead := band.voice.get_playback_position()+AudioServer.get_time_since_last_mix() # 音频线程的写入位置。
		cues.time = maxf(cues.time,playhead-AudioServer.get_output_latency()-speech.offset)
	else:
		cues.time = maxf(cues.time+dt,_elapsed)

## 依据已接纳的演出取表。即时战报和幕间对白由同一台摄影机临场应答。
func _live_edit() -> CutSheet:
	if playing==&"pavilion":
		return pavilion
	return numbers.get(&"memorial" if playing==&"reunion" else playing,inserts)

## 所有机位读取同一只段内时钟。
func _playhead() -> void:
	house.mouth = speech.sample(cues.time)
	cast.sample(cues.current,cues.time,speech.duration)
	if film.active:
		edit.expose(speech,cues.current.motion,cues.time)
	else:
		_live_edit().expose(speech,cues.current.motion,cues.time)
	film.subtitle(speech.caption())

## 按顺序交给提词器，零长回调在同一帧处理完。换段时没有多余的嘴形和字幕。
func _next() -> void:
	while not playing.is_empty():
		var beat := cues.take() # 结果可能是根据上一拍撞击即时生成的。
		if beat == null:
			_finish(true)
			return
		edit.cut()
		_live_edit().cut()
		cast.enter(beat)
		if cues.current != beat:
			return # 回调若触发胜负，当前节目已被撤销。
		if beat.code.is_empty() and beat.seconds<=0:
			continue
		_elapsed = 0.0
		_onset = -1.0
		var span := beat.seconds # 无声画面可以对齐下一记鼓。带有干音时，提词器始终保留录音自己的时长。
		if is_finite(beat.cut_at) and band.needle.sheet!=null and band.needle.loop==0:
			var room := band.needle.sheet.time_of(beat.cut_at)-band.needle.seconds # 避免继承上一镜掉帧的余数。
			if room>0.08 and (beat.code.is_empty() or room>=0.61):
				span = room
				_onset = band.needle.seconds
		speech.start(beat.code,beat.part,takes,syllable_starts,span,segment_starts)
		reporter.on_line(beat.code,beat.part)
		if film.active:
			_underscore(speech.key)
		if beat.code==&"P03":
			programmes.count(beat.part)
		if speech.offset == 0.0:
			band.speak(speech.recording)
		else:
			_advance_take(0.0)
		if not speech.key.is_empty():
			line_started.emit(speech.key,speech.text,speech.duration)
		return

## [param mark] 决定观众与字幕机的反应。节目转场不能覆盖唱针，只有谢幕时才接短乐。
func _underscore(mark: StringName) -> void:
	match mark:
		&"O00_03": house.screen.guest_card = &"named"
		&"O00_05": cast.chorus(&"cough")
		&"O00_06":
			house.screen.guest_card = &""
			cast.chorus(&"clap")
		&"N01_06":
			band.take_breath()
			cast.chorus(&"silence")
		&"N01_07", &"N02_04": band.sting(&"",true)
		&"W01_04", &"W02_02": band.sting(&"wings")
		&"L01_01",&"L10_01": cast.chorus(&"silence")
		&"L01_03": cast.chorus(&"laugh",true)
		&"L08_03": cast.chorus(&"clap")
		&"L08_04": cast.chorus(&"silence")
		&"L04_01",&"L09_01":
			band.stop_band()
			cast.chorus(&"silence")

## 清除一切尚未执行的入拍动作。战斗中断时不能留下延后投掷的飞刀。
## [param tails] 在完整节目结束后保留笑声、落地声和仍有实际效果的天气。
func _reset_take(tails := false) -> void:
	cues.clear()
	if not tails or rig.kind not in [&"fog",&"wind"]:
		rig.clear()
	house.staff.clear()
	pavilion.stop()
	house.relay.reset()
	house.trucks.clear()
	film.afterimage()
	house.stalls.appeal = false
	programmes.waiting = false
	house.lamps.cue = &""
	edit.cut()
	house.grin.close()
	band.clear(tails)
	_end_line(true)
	film.subtitle("")
	house.x = house.Plan.MARK.x
	house.tread = house.Plan.MARK.y
	house.height = 0.0
	house.mouth = 0
	house.screen.zoom = 1.0
	house.screen.glitch = 0
	house.screen.accent = false
	house.light = 1.0
	house.dim = 0.0
	house.key_color = Color("ffa4db") if house.late else Color("ffd68d")
	if not tails:
		house.stalls.recall()
		house.react(&"",0)

## 戏结束或跳过的状态完全相同。结算以后只亮台口，不再把演员招回。
## [param natural] 区分自然说完和中途打断，换幕与关场永远先收台。
func _finish(natural := false) -> void:
	var last := playing # 保留已完成的章节，避免 finished 唤回时串场。
	playing = &""
	_owns_pause = false
	_skip = false
	if last == &"after_hours" and not house.late:
		house.change_set(true)
	if last==&"opening":
		_counted_in = true
		tickets.hold_rack()
	var tails := natural and not film.active and not closed and not game._round_end_claimed # 中间场只收话筒。
	if film.active:
		if not natural and last in [&"opening",&"after_hours"]:
			band.needle.hurry(-0.105)
		film.leave(last==&"defeat",natural)
	_reset_take(tails)
	house.aperture = 0.0 if last==&"defeat" else 1.0
	house.player.visible = not closed
	house.cut(&"host",0)
	if not closed:
		cast.settle(last)
	house.screen.tune(&"blank" if closed else (&"late" if house.late else &"live"))
	if closed:
		house.light = 0.33
	if not closed and _commented and last not in programmes.SHOWS and last not in [&"opening",&"after_hours"] and _next_show<4.0:
		# 串场和战况都从最后一格算起，留一段完整舞步才允许下个节目入场。
		_next_show = band.needle.intermission(4.5,4.0,6.0)
	if last in programmes.SHOWS or last in [&"opening",&"after_hours"]:
		var first := 9.8 if house.late else 12.0 # 最短间歇，单位为实秒。
		var limit := 13.5 if house.late else 16.0 # 只对下次闲场报幕取拍，不缩短预警或对白。
		_next_show = band.needle.intermission(rng.randf_range(first,limit),first,limit)
		_idle = 0.0
		_bills = _bills+1 if last in programmes.SHOWS else 0
		_commented = false
	finished.emit()
	band.needle.hand_back()

## 正式节目 [param name] 只在空场独占播出。导演不直接决定抽奖、命中或变身结果。
func present(name: StringName) -> bool:
	if not _floor_live or not playing.is_empty() or closed or not programmes.eligible(name):
		return false
	reporter.cool()
	playing = name
	programmes.start(name)
	return true

## 独立排演四条 [param code] 对应的反应。正式压轴由同一台提词器在动作命中时接入。
func finale_response(code: StringName) -> bool:
	if code not in [&"B01",&"B02",&"B03",&"B04"] or not _floor_live or closed or not playing.is_empty():
		return false
	playing = code
	reporter.cool()
	chat.respond(code)
	return true

## 在 [param code] 所指的战况解说之后，容许编剧明确指定一条独立反应，默认没有尾句。
## 先编排后接在同一个队列里，正在播的长句不会被切断。不接收剧情或节目编号。
func _append_pickup(code: StringName) -> void:
	var tail: StringName = coda_after.get(code,&"") # 只从常规拟声库取一个，不能递归追加。
	if chat.PICKUPS.has(tail):
		cues.say(tail,[chat.PICKUPS[tail]])

## [param code] 是拟声库的台词号。只在真实战斗允许闲聊的窗口接收，播出成功则占用这一次闲聊。
## 无档时也按同样的口型和动作静默排练。当前在演、暂停或已结算时拒绝，不缓存这次请求。
func request_pickup(code: StringName) -> bool:
	if not chat.PICKUPS.has(code) or not _floor_live or closed or not playing.is_empty():
		return false
	if game._round_end_claimed or _frozen() or not reporter.ready_to_chat() or _commented:
		return false
	playing = code
	reporter.cool()
	_commented = true
	cues.say(code,[chat.PICKUPS[code]])
	return true

## 末波演员全部进场后只剩一两人，收起还没抽出的节目，让两台摄影机等他走。
## 普通清场看所有在场敌人，深夜压轴只等自然波。已开演的节目仍由原来的收场逻辑接管。
func _waiting_in_the_wings() -> bool:
	var actors := game.zombie_manager # 读取战斗自己的计数，摄影机不参加清场判定。
	var waves := actors.zombie_wave_manager # 波序从零开始，生成进度以一开始。
	if waves.max_wave<=0 or waves.curr_wave+1!=waves.max_wave or waves.is_wave_spawning(waves.max_wave):
		return false
	# 炮车与大力士临时送来的小鬼也能入镜，但不能重新叫场。换幕时会重置转播台。
	if house.relay.take==&"witness":
		return true
	return (actors.get_natural_wave_count(waves.curr_wave) if house.late else actors.curr_zombie_num)<=2

## 在 [param dt] 个实际秒内检查一次播出权。节目优先。没接住的战况不补播，票选等节目只在轮到的小节开场。
func _schedule(dt: float) -> void:
	if playing in programmes.SHOWS:
		return
	_next_show -= dt
	if not playing.is_empty():
		return
	_idle += dt
	if not field.reunited and _waiting_in_the_wings():
		reporter.open = false
		house.relay.take = &"witness"
		if is_instance_valid(reporter.soloist):
			house.relay.tape.linger(reporter.soloist)
		return
	if house.relay.take==&"witness":
		house.relay.take = &""
		house.relay.tape.reset()
	if field.reunited:
		reporter.cool()
		playing = &"reunion"
		programmes.reunion()
		_commented = true
		return
	if _next_show<=0.0:
		var ticket := programmes.draw() # 选中与真正开演在同一帧。
		if not present(ticket):
			_next_show = 1.0
		return
	# 一轮四个间场，依次是留白、临场反应、留白、串场。镜头忙或曲目没让位就跳过。
	reporter.open = _bills%2==1 and not _commented and _idle>=4.0 and _next_show>=4.8
	# 第三个间场留给互动，告急时只听战况。响应窗口完全错过时不强行补一个笑话。
	var survey := _bills%4==3 and (reporter.vanguard.is_zero_approx() or reporter.vanguard.x>=528.0)
	var reaction := &"" if survey else reporter.consume() # 只取仍有效的现场事件。
	if not reaction.is_empty():
		playing = reaction
		if reaction==&"R36":
			house.relay.tape.rebound(reporter.focus)
		elif reaction==&"R39":
			house.relay.tape.track_landing(reporter.focus)
		else:
			house.relay.tape.pin(reporter.focus,0.11 if reaction in [&"R19",&"R20"] else 0.38)
		chat.respond(reaction,reporter.figure)
		_append_pickup(reaction)
		_commented = true
	elif survey and not cast.at_mic and reporter.ready_to_chat() and house.music.free_to_chat() \
			and (not band.needle.sheet or (band.needle.struck and band.needle.step%4==0)):
		playing = &"chat"
		reporter.cool()
		chat.idle()
		_commented = true

## 从实际受力的 [param point] 传到银幕和包厢。[param force] 同拍取最大值，不在棋盘上叠镜头震动。
func _footfall(point: Vector2, force: float) -> void:
	if not closed and not game._round_end_claimed:
		house.impact = maxf(house.impact,force*.87)
		house.relay.jolt(force*.93)
		house.stalls.buck(point,force)

## [param delta] 与原生倍率同步，[param dt] 与台上表演同步；场地只在原生棋盘准备好后绑定。
func _battle_clock(delta: float, dt: float) -> void:
	if not _floor_live:
		field.setup(game,rig,rng)
		reporter.setup(game,field)
		reporter.thump.connect(_footfall)
		reporter.follow.connect(house.relay.tape.follow)
		game.board.plant_dying.connect(house.stalls.witness)
		_floor_live = true
	field.advance(delta)
	reporter.advance(delta)
	_schedule(dt)
	house.relay.tape.advance(dt,playing.is_empty() and not _commented,house.late)
	programmes.advance(dt)
	if (rig.kind==&"wind" and field.wind_remaining<=0) or (rig.kind==&"fog" and rig.age>=rig.lead):
		rig.clear()
	rig.advance(dt)

## 独占演出允许战斗以指定因素暂停。菜单、角色技能教学和普通结算拿到暂停权时保持当前格。
func _frozen() -> bool:
	if not get_tree().paused:
		return false
	if not _owns_pause:
		return true
	for reason: int in TreePauseManager.curr_pause_factor: # 有额外暂停因素时不抢控制权。
		if TreePauseManager.curr_pause_factor[reason] and reason not in [
				TreePauseManager.E_PauseFactor.GameOver,TreePauseManager.E_PauseFactor.AdventureContinue]:
			return true
	return false

## 总控时间步 [param delta]。节目声画保持实速，额外的战斗倍率不会给未来人声变调。
func _process(delta: float) -> void:
	if game == null or not is_instance_valid(house):
		return
	if _first_frame:
		_first_frame = false
		return
	# 续战询问同帧已经持有暂停，必须在冻结分支前撤掉待执行的落点、字幕和声音。
	if not is_instance_valid(finale) and game._round_end_claimed and not film.active and not playing.is_empty():
		_finish()
		field.reset()
		reporter.reset()
	if film.sealed:
		film.advance(delta) # 和原生回图倒计时同速，眼神不会额外推迟离场。
		return
	var frozen := _frozen() # 与持有的暂停因素对应。
	band.freeze(frozen)
	if frozen:
		return
	var dt := delta/maxf(Engine.time_scale,0.01) # 剧院内的时间按秒计算。
	band.needle.advance(dt)
	house.music.listen(band.needle,band.muted)
	if is_instance_valid(finale):
		finale.expose(delta,dt)
		return
	if _skip and film.active:
		_finish()
	if not closed and not film.active and game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME and not game._round_end_claimed:
		_battle_clock(delta,dt)
	elif not film.active and not playing.is_empty():
		_finish()
	if not playing.is_empty():
		if cues.current != null:
			_advance_take(dt)
		if cues.current == null or cues.time>=speech.duration:
			_end_line(false)
			_next()
		if cues.current != null:
			_playhead()
	elif not closed:
		cast.idle(dt,_next_show)
	if house.music.live!=(band.needle.sheet!=null and not band.muted):
		house.music.listen(band.needle,band.muted)
	band.duck(dt)
	if house.late:
		house.eyes.target = rig.focus if not rig.cells.is_empty() else reporter.vanguard
	house.relay.on_set = film.active
	if not film.active and house.music.interrupt(dt):
		band.fx(&"lidfall",-17.0,1.91)
	var pointer := house.get_local_mouse_position() # 玩家真的在戏里，眼睛先找指针，再找最近的演员。
	house.relay.target = pointer if Rect2(0,0,1600,900).has_point(pointer) and not film.active else reporter.vanguard
	if (playing in [&"R17",&"R18"] or house.relay.take==&"witness") and not reporter.vanguard.is_zero_approx():
		house.relay.target = reporter.vanguard
	if not rig.cells.is_empty():
		house.relay.target = rig.focus
	house.stalls.cursor = Seats.box_at(pointer)
	house.stalls.appeal = _can_clap()
	house.stalls.hint = 0
	if _can_lob():
		var side := house.stalls.cursor # 无悬停的触摸屏会在两边轮流出现提示。
		house.stalls.hint = side if side!=0 else (-1 if posmod(floori(house.clock*0.41),2)==0 else 1)
	film.runner = house.x
	film.advance(dt)
	house.track(film.view)
	house.deck.follow(reporter.crossings if not closed else Vector2i.ZERO,house.clock)
	house.advance(dt)

## 一条干音可能跨多镜。只复位字幕和音节游标，不在每次切镜重启声道。
## [param interrupted] 标记没有走完的段，先移除编号以免结束回调重复触发。
func _end_line(interrupted: bool) -> void:
	var stamp := speech.key # 静默动作不发台词事件。
	if not interrupted:
		if stamp==&"O03_02":
			_lid_promised = true
		elif stamp==&"AW08_02":
			asked_for_replay = true
		elif stamp in [&"O01_02",&"O02_02"]:
			_return_line = stamp
	speech.reset()
	if not stamp.is_empty():
		line_ended.emit(stamp,interrupted)

## 退场时切断排队回调，避免强引用保持上一局台本。
func _exit_tree() -> void:
	cues.clear()
	_end_line(true)
