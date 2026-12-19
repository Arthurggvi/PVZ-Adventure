## 压轴戏的叫场人。独占镜头按声卡播放头步进，交战期间第一时间交还棋盘时钟和原生输入。
extends Node

## 灯光与台板的公共画具。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 舞台机位。
const Theatre := preload("res://scripts/adventure/carnival/theatre.gd")
## 主相机和字幕。
const Cinema := preload("res://scripts/adventure/carnival/cinema.gd")
## 剧院音响，含唱针和空的人声轨。
const Band := preload("res://scripts/adventure/carnival/orchestra.gd")
## 原画、器械与受击位置同属一个场上角色。
const Player := preload("res://scripts/character/zombie_boss/carnival/ringside.gd")
## 后幕、镜头与包厢共用一套乐拍。
const RedShow := preload("res://scripts/character/zombie_boss/carnival/red_show.gd")
## 过场只借用剧情暂停，菜单与教学保持各自的暂停权。
const LOCK := TreePauseManager.E_PauseFactor.AdventureContinue
## 游戏内一直存在的导播。此节点作为它的子节点销毁。
var desk: Node
## 正式登记的角色，不对场上创建副本。
var lead: ZB000Base
## 动作、足底及道具。
var rig: Player
## 上方实体剧场。
var house: Theatre
## 唯一的镜头。
var film: Cinema
## 与开场相同的混音台。
var band: Band
## 音素、台词、打断和呼吸。
var mic := preload("res://scripts/character/zombie_boss/carnival/talkback.gd").new()
## 实体眼心对准两台摄像机。
var feeds := preload("res://scripts/character/zombie_boss/carnival/lens_pair.gd").new()
## 三段不可操作镜头的分镜。
var book := preload("res://scripts/character/zombie_boss/carnival/feature.gd").new()
## 接棒后的节目时钟。只在本关正式司仪落地后运行。
var acts := preload("res://scripts/character/zombie_boss/carnival/revue.gd").new()
## 跟灯在演员身后，避免抹掉棋盘警示。
var thrower := ColorRect.new()
## 藏在右银幕后面，有可能整场不露面。
var operator := preload("res://scripts/character/zombie_boss/carnival/projectionist.gd").new()
## 只在第二阶段的可操作部分挂上放映幕和摇臂，退场前拆掉。
var red_show: RedShow
## 跟灯的投影数据。
var _wash: ShaderMaterial
## 连续镜头；空值表示战斗。
var reel: StringName
## 电影已过实秒；入场另由唱针精确取样。
var clock := 0.0
## 断电和白灯反击只出现数格。
var dimmer := 0.0
## 跟灯落点为空时追演员。
var follow := Vector2.INF
## 分离落地冲击与灯光总体亮度。
var charge := 0.0
## 本场是否持有剧情暂停。场景中断时也要归还。
var _latched := false
## 终局阶段切回已存在的谢幕编排。
var _ended := false

## [param booth] 负责本关输入与时钟，[param actor] 已由原生管理器完成登记。
func install(booth: Node, actor: ZB000Base) -> void:
	desk = booth
	lead = actor
	rig = lead.act
	house = booth.house
	band = booth.band
	film = booth.film
	film.footnote = true
	mic.patch(booth)
	_wash = Art.gel(thrower,preload("res://scripts/character/zombie_boss/carnival/follow.gdshader"),Rect2(0,-180,1600,1080))
	operator.hide()
	house.add_child(operator)
	house.move_child(operator,house.staff.get_index())
	house.add_child(thrower)
	house.move_child(thrower,house.player.get_index())
	house.player.show()
	rig.hide()
	house.change_set(true)
	house.aperture = 1.0
	house.screen.tune(&"late")
	house.stalls.hint = 0
	house.stalls.appeal = false
	acts.install(self)
	_movie(&"entrance")
	var phase := AdventureSession.get_active_phase(lead.arena.game_para) # 正式压轴只来自深夜第六十波。
	var track: AudioStream = phase.boss_music if phase!=null else null # 先查显式覆盖。
	var profile: BattleMusicProfile = lead.arena.game_para.battle_music_profile # 预热后实际持有的三首曲目。
	if track==null and profile!=null:
		track = profile.resolve(StagePhaseDefinition.Kind.NIGHTMARE,true)
	if track==null or not band.needle.CHARTS.has(track.resource_path):
		track = load("res://assets/adventure/carnival/audio/prima_donna.ogg") as AudioStream
	band.needle.start(track)

## [param title] 选择一个占用镜头的动作。额外暂停原因会经由导播冻结整条演出。
func _movie(title: StringName) -> void:
	acts.stop()
	mic.clear()
	lead.body.reset_hit()
	lead.on_air = true
	lead.signal_status_update.emit()
	reel = title
	clock = 0.0
	desk._skip = false
	desk._owns_pause = true
	if not _latched and not TreePauseManager.is_paused_for(LOCK):
		_latched = true
		TreePauseManager.start_tree_pause(LOCK)
	if not film.active:
		film.enter()
	film.clean_gate()
	film.black = 0.0
	band.needle.hold_tree()
	book.begin(self)

## 台上和棋盘在同一格移交角色，银幕同时交换片源。
func descend() -> void:
	house.player.hide()
	rig.show()
	if not house.relay.follow_floor.is_valid():
		feeds.follow(house.relay,rig.star)

## 只回收本段实际占用的暂停因素。
func _release() -> void:
	if _latched:
		_latched = false
		TreePauseManager.end_tree_pause(LOCK)

## 允许 [param skipped] 跳过整段表演。落点、阶段和开打权限仍与自然走完一致。
func resume(skipped := false) -> void:
	if reel==&"exit":
		_curtain()
		return
	acts.seats.arriving = reel==&"entrance" and not skipped
	if reel==&"entrance" and skipped:
		band.needle.hurry(-56.04)
		mic.clear()
	if reel==&"trip":
		lead.go_red()
		feeds.record = -1.0
		feeds.loop = -1.0
		feeds.blood = true
		book.complete_take()
		red_show = RedShow.new()
		red_show.mount(self)
		if skipped:
			mic.clear()
	desk._skip = false
	desk._owns_pause = false
	reel = &""
	film.leave()
	house.room.orbit = Vector3.ZERO
	house.screen.tune(&"late")
	house.relay.blackout = false
	house.relay.take = &""
	house.impact = 0.0
	house.light = 0.89
	house.dim = 0.0
	house.lamps.cue = &"crime" if lead.furious else &""
	house.expression = 9 if lead.furious else 5
	house.key_color = Color("ff162d") if lead.furious else Color("ffd2ae")
	house.eyes.show()
	follow = Vector2.INF
	charge = 1.0
	dimmer = 0.0
	book.clear()
	descend()
	rig.stand(band.needle.beat)
	acts.start()
	band.pause_for_laughs = 0.0
	band.needle.hand_back()
	lead.on_air = false
	lead.signal_status_update.emit()
	_release()

## 角色死亡确认后才允许启动逃场；优先级高于任何未完成动作。
func sign_off() -> void:
	if _ended:
		return
	descend()
	feeds.record = -1.0
	feeds.loop = -1.0
	feeds.protest = false
	if feeds.torn==1:
		# 喊出导播时打开检修间的工作灯。兔子走到顶棚的压光之前，仍在追光罩之后。
		house.move_child(operator,house.trucks.get_index()-1)
	_strike_set()
	_movie(&"exit")

## 让她逃回上台，衔接既有两套慌张报幕、两套回屏与真实掉落。中途离场不再写入。
func _curtain() -> void:
	var skip: bool = desk._skip # 逃跑段与原有谢幕共同响应一次跳过。
	disband()
	desk.finished.connect(_dismiss,CONNECT_ONE_SHOT)
	desk.close_show(true)
	desk._skip = skip

## 原有谢幕结束后解除暂停，回到正式关卡奖杯入口。
func _dismiss() -> void:
	_release()
	if is_instance_valid(lead):
		lead.leave_house()
	queue_free()

## 失守或退场切回已有谢幕。幕布后的主持人只有一个，棋盘图像此后不再参与。
func disband() -> void:
	if _ended:
		return
	_ended = true
	_strike_set()
	acts.retire()
	film.footnote = false
	mic.clear()
	book.clear()
	if film.active:
		film.leave()
	band.needle.hand_back()
	if house.relay.follow_floor.is_valid():
		feeds.stop()
	if is_instance_valid(rig):
		rig.hide()
	house.player.show()
	house.room.orbit = Vector3.ZERO
	house.lamps.cue = &""
	house.eyes.show()
	house.relay.blackout = false
	for frame: RefCounted in house.relay._fittings: # 幕布切出后是谢幕用的另一组挂屏。
		frame.attached_to_rig(true)
	operator.hide()
	operator.queue_free()
	thrower.hide()
	thrower.queue_free()
	desk.finale = null
	desk.playing = &""

## [param delta] 服从战斗倍速；[param dt] 是实秒。只有本段取得战斗权后才开始计招。
func expose(delta: float, dt: float) -> void:
	if _ended:
		return
	if not is_instance_valid(lead) or lead.is_queued_for_deletion():
		disband()
		_release()
		queue_free()
		return
	if reel.is_empty() and lead.tripped and not lead.is_death:
		# 破防期间过半血，先把整段八秒易伤和强笑说完。不可在猩红场补播已过的争吵，也不吞掉她的第一声「我疼」。
		if acts.seats.left<=0.0 and mic.words.line!=&"B23":
			_movie(&"trip")
	if desk._skip and film.active:
		resume(true)
	elif not reel.is_empty():
		clock += dt
		book.sample(dt)
	elif not lead.is_death:
		_play(delta,dt)
	if _ended:
		return
	mic.advance(dt,rig.star if rig.visible else null)
	feeds.hold_shot = not mic.room() or acts.title==&"quarrel"
	house.relay.on_set = film.active
	if rig.visible:
		house.eyes.target = rig.star.to_global(rig.star.eyes)
		house.relay.target = house.eyes.target
		rig.light = house.music.thump*0.36+house.music.bloom*0.34+house.impact*0.3
	film.advance(dt)
	if red_show!=null:
		red_show.conduct(self,dt)
	house.track(film.view)
	house.deck.follow(Vector2i.ZERO,house.clock)
	house.advance(dt)
	operator.cue(self,dt)
	if red_show!=null:
		red_show.expose(self)
	_project()
	band.duck(dt)

## 死亡、提前失守和跳过剧情都从此处撤场，防止光轴残留到结算。
func _strike_set() -> void:
	if red_show!=null:
		red_show.retire(house)
		red_show = null

## [param delta] 为战斗秒，[param dt] 为舞台秒，主持人的待机跟随唱针。
func _play(delta: float, dt: float) -> void:
	clock += dt
	desk.field.advance(delta)
	acts.advance(delta,dt)

## 上层灯筒中的一盏越过台唇追光。红场只加热布景和银幕，保留亮色的攻击提示。
func _project() -> void:
	var tracking := follow # 分镜可将跟灯故意落在空位。
	if not tracking.is_finite():
		tracking = rig.global_position+rig.foot if rig.visible else house.player.position
	var lights := house.room.projector # 随舞台空间变形的两套灯具。
	_wash.set_shader_parameter(&"shoe",tracking)
	_wash.set_shader_parameter(&"origin",Vector2(lights.z,lights.w))
	_wash.set_shader_parameter(&"dim",dimmer)
	_wash.set_shader_parameter(&"time",house.clock)
	_wash.set_shader_parameter(&"energy",Vector4(charge,house.music.thump*charge,house.impact,float(feeds.blood)))

## 被场景切换抢占时不能把剧情暂停和变更的播放器处理模式带出关卡。
func _exit_tree() -> void:
	_release()
