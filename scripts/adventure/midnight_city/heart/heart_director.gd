## 都市之心的舞台时间轴。正式遭遇的生成、扣血、胜负和奖励仍归原生 Boss 工厂。
extends Node

## 四幕只在各自的边界切换，退场在终局停波后也能继续播放。
enum Scene { OPEN, PLAY, ASCEND, EXIT }
## 甲板的共享投影。
const Deck := preload("../city_deck_geometry.gd")
## 战斗计时及五个独立动作。
const Score := preload("heart_score.gd")
## 多灯渲染器。
const Stage := preload("heart_stage.gd")
## 复用原生白爵士的舞台投影与揭面造型。
const Rig := preload("heart_pose.gd")
## 摄影机只由真正登场的首领持有。
const Lens := preload("heart_camera.gd")
## 心跳与灯具拟音仅在进入战场后创建。
const Music := preload("heart_ensemble.gd")
## 原生援军任务共用场景租约、外观缓存与每帧的准备时间额度。
const SupportAssets := preload("res://scripts/character/zombie_boss/shared/furnace_boss_support_assets.gd")
## 本次实际遭遇的树外准备任务。完成即释放中间数据，未完成不推迟出兵。
var _support: SupportAssets
## 原生演员。
var boss: ZB003WhiteDuke
## 角色与场地共用的战场。
var game: MainGameManager
## 只在不日城设置调色、联播和机灯。
var city: Node
## 雨中角色绑定。
var pose: Rig
## 伤害、增益与倒数均依赖此实例。
var score := Score.new()
## 所有落地光圈排在真实前景之前。
var stage: Stage
## 直播、人物反打和过场借用的独立镜头。
var camera: Lens
## 借用当前场景中的战斗暂停和 HUD。
var house := preload("house_pause.gd").new()
## 采用独立的实例音源，退场时随节点回收。
var band: Music
## 当前幕。
var scene := Scene.OPEN
## 进入当前幕后的秒数。
var age := 0.
## 主时钟，不跳时。
var clock := 0.
## 演员的原始承伤系数，二阶段不重复乘算。
var original_damage := 1.
## 二阶段落地后接管本场易伤，谢幕或中途离场时只撤销一次。
var _vulnerability_active := false
## 管理头像、控制和退场期间的剪影着色。
var silhouettes: Dictionary = {}
## 暂存子弹、爆破、阳光与普通僵尸层的显示状态，结束后恢复。
var ambient: Dictionary = {}
## 记录每盏灯在断电第一帧的位置与颜色。
var last_lights: Array[Dictionary] = []
## 进入战斗时的血量可能是存档恢复的二阶段。
var resumed := false
## 切换到下一次主动作前的预备标记。
var winding := false
## 最近一次主动作的颜色。
var color := Color.WHITE
## 最近一次主动作的绝对时间。
var last_cast := -10.
## 一次移动只换一行，转阶段时撤销未完成的动作。
var moved := false
## 同一拍触发十次金灯仍只播放一次开关声。
var last_spark := -1.
## 便于跨过某个演出节点的低帧场景精确触发一次。
var cue := 0
## 最近一次主动作，决定哪一种手势在延伸。
var action:=-1
## 甩灯、照到鲜花和点亮新闻的共用包络。
var accent:=0.
## 换行途中触发半血时，保留上一帧在甲板的纵向位置，随白幕收回。
var rise_origin:=0.
## 现场机位与舞台使用的未缩放音乐秒数。
var air_clock:=0.
## 避免死亡镜头结束后重复发出奖杯。
var finished:=false
## 原场景中贴地影的透明度，随上升与谢幕衰减。
var base_shadow:=1.


## 提供开场、追光、转阶段及谢幕用的实际着色器。仅交给已进入本关的战场逐帧准备，
## 不创建材质、视口或演员，也不绑定任何屏幕或相机。
static func stage_shaders() -> Array[Shader]:
	return [
		preload("contact.gdshader"), preload("downpour.gdshader"), preload("carriage.gdshader"),
		preload("iris.gdshader"), preload("edge_of_light.gdshader"), preload("proscenium.gdshader"),
		preload("curtain.gdshader"), preload("limelight.gdshader"), preload("footlights.gdshader"),
		preload("sky_lights.gdshader"), preload("city_rescan.gdshader"), preload("rain_fabric.gdshader"),
		preload("surface_break.gdshader"),
	]


## [param actor] 在加入场景前即使用独立显示名，避免先闪出墓地版抬头。
func prepare(actor: ZB003WhiteDuke) -> void:
	boss=actor
	name="HeartOfTheCity"
	boss.boss_display_name="白爵士 · 都市之心"
	boss.phase_two_display_name=boss.boss_display_name
	boss.play_phase_roar_on_threshold=false
	# 原版白爵士使用严格小于半血。都市之心锁血到精确半血，必须在等号触发。
	boss.phase_two_threshold_inclusive=true
	set_process(false)
	set_process_input(false)


## [param actor]、[param battle] 已由生成工厂注册。开幕和读档都从真实血量开始。
func begin(actor: ZB003WhiteDuke,battle: MainGameManager) -> void:
	if is_instance_valid(game):
		return
	boss=actor
	game=battle
	pose=Rig.new()
	stage=Stage.new()
	camera=Lens.new()
	band=Music.new()
	city=game.get_node_or_null(^"CanvasLayerBG/MidnightCityEnvironment")
	original_damage=boss.hp_component.incoming_damage_factor
	base_shadow=boss.shadow.modulate.a
	if boss.boss_phase<2:
		boss.hp_component.combat_minimum_hp=ceili(boss.hp_component.max_hp*boss.phase_two_threshold_ratio)
	score.setup(boss,game)
	if DisplayServer.get_name() != "headless":
		get_tree().process_frame.connect(_prepare_support, CONNECT_ONE_SHOT)
	game.bombs.child_entered_tree.connect(_street_fx)
	for cloud:Node in game.bombs.get_children(): # 切进直播前的余烟也要继续运动。
		_street_fx(cloud)
	score.cast.connect(_cast)
	score.impact.connect(_impact)
	pose.setup(boss.visual)
	add_child(stage)
	stage.top_level=true
	stage.global_position=Vector2.ZERO
	stage.z_index=380
	stage.visibility_layer=2
	stage.setup(city)
	stage.reduced=Global.config_service.optional_rendering_disabled
	add_child(band)
	camera.setup(self,pose)
	camera.reduced=stage.reduced
	boss.body.set_damage_immunity_tint(false)
	if resumed or boss.boss_phase>=2:
		_second()
	else:
		boss._set_invulnerable(true)
		house.take(self,city,game)
		band.cue(2,-6.5)
		_strike(Color.WHITE)
	set_process(true)
	set_process_input(true)


## 出场下一帧才启动援军准备。只用实际召唤的等阶和物种，不选行、不占出怪名额。
func _prepare_support() -> void:
	if not is_inside_tree() or scene == Scene.EXIT or not is_instance_valid(boss):
		return
	_support = SupportAssets.new()
	if _support.begin(score.summon_pool, boss.encounter_summon_tier(&"tier4")) != OK:
		_release_support()


## 任务中断或完成时，归还批次和树外原型。已经提交的外观仍由本局管理器统一持有。
func _release_support() -> void:
	if _support != null:
		_support.stop()
		_support = null


## 镜头已经接管战斗时，不让画面后方的卡槽和暂停快捷键接受指令。
func _input(_event:InputEvent) -> void:
	if house.active and not house.suspended():
		get_viewport().set_input_as_handled()


## [param hue] 传回白爵士原本的聚光及心跳系统，不启动墓地版的召唤或释放录音。
func _strike(hue:Color) -> void:
	var fx:=boss.visual.get_node("Phase2FX") as WhiteFlameSpotlightEffect # 继承原灯的瞬态包络。
	fx.summon_spotlight(not stage.reduced,hue)
	band.cue(0,-6. if not pose.bare else -4.5,1.09 if pose.bare else .96)
	accent=1.


## [param kind] 的手势落在正式释放帧，主灯与演员同时定色。
func _cast(kind:int) -> void:
	action=kind
	stage.conduct(kind)
	color=Stage.COLORS[kind]
	last_cast=clock
	winding=false
	moved=false
	_strike(color)
	if kind==Score.Act.ALONE:
		band.cue(1,-11.5,.78)
	else:
		band.cue(5+kind,-11.)


## [param kind] 的起爆或出兵发生在 [param point]，同帧共用一个音效瞬态。
func _impact(kind:int,point:Vector2) -> void:
	stage.impact(kind,point)
	if clock-last_spark>.115:
		last_spark=clock
		if kind==Score.Act.ALONE:
			band.cue(5,-4.6)
			accent=.91
		else:
			band.cue(1,-14.,.72 if kind==Score.Act.ABYSS else 1.18)


## [param animated] 为假时只恢复半血后的装束和易伤，不重播转场。
func change_phase(animated:bool) -> void:
	# 血条在阶段通知时读取一次新肖像；过场期间面板隐藏，落地时才显示。
	boss.boss_portrait_texture=Rig.RAIN_FACE
	if not is_instance_valid(game):
		resumed=true
		return
	if pose.bare or scene==Scene.EXIT or scene==Scene.ASCEND:
		return
	if not animated:
		_second()
		return
	boss._set_invulnerable(true)
	boss.body.set_boss_phase_pulse(false)
	rise_origin=boss.global_position.y
	boss.boss_target_lane=-1
	boss.set_boss_depth(boss.lane)
	scene=Scene.ASCEND
	age=0.
	cue=0
	action=-1
	house.take(self,city,game)
	var cast:Array=[] # 只曝光战场上仍有生命的演员，倒地零件不跟着白幕定格。
	cast.append_array(score._plants())
	cast.append_array(score._enemies())
	camera.expose_cast(cast)
	_strike(Color.WHITE)
	band.cue(3,-5.)


## 瞬间退去衣帽，不改动仇恨、血条数值和受击盒。
func _unmask() -> void:
	if not pose.bare:
		pose.unmask()
		boss.signal_status_update.emit()


## 落地和二阶段读档共用全场易伤，首领与普通僵尸分开登记，各结算一次。
func _second() -> void:
	_unmask()
	_vulnerability_active = true
	game.zombie_manager.set_encounter_zombie_damage_factor(Score.PHASE_TWO_DAMAGE_FACTOR, true)
	boss.hp_component.incoming_damage_factor=original_damage*Score.PHASE_TWO_DAMAGE_FACTOR
	boss.hp_component.combat_minimum_hp=0
	boss.body.set_boss_phase_pulse(false)
	boss.body.set_forced_lift(0.)
	boss.visual.modulate=Color.WHITE
	boss._set_invulnerable(false)
	score.second_phase()
	color=Color.WHITE
	last_cast=-10.
	scene=Scene.PLAY
	age=0.
	winding=false
	moved=false
	_restore()
	house.release()


## 结束本次揭面效果，防止中断演出后仍存活的僵尸或下一批援军继承易伤。
func _clear_vulnerability() -> void:
	if not _vulnerability_active:
		return
	_vulnerability_active = false
	if is_instance_valid(game) and is_instance_valid(game.zombie_manager):
		game.zombie_manager.set_encounter_zombie_damage_factor(1.0)
	if is_instance_valid(boss) and is_instance_valid(boss.hp_component):
		boss.hp_component.incoming_damage_factor = original_damage


## 死亡判定由原生角色完成。这里只留下灯的位置，先回收仍在生效的技能。
func depart() -> void:
	_clear_vulnerability()
	if not is_instance_valid(game):
		boss.request_trophy()
		boss.queue_free()
		return
	if scene==Scene.EXIT:
		return
	_release_support()
	scene=Scene.EXIT
	age=0.
	cue=0
	_restore()
	boss.body.set_forced_lift(0.)
	boss.visual.modulate=Color.WHITE
	for lamp:Score.Cue in score.lamps: # 留下真实的位置；已铲除的锁定不会重新生效。
		last_lights.append({"p":lamp.point,"h":Stage.COLORS[lamp.kind],"id":lamp.index})
	for i:int in range(last_lights.size(),7): # 空场时由远处的首演灯架送别。
		last_lights.append({"p":Deck.foot(i%Deck.ROWS,(i*3+1)%10),"h":Color("d4e9ff"),"id":-1-i})
	score.clear()
	house.take(self,city,game)
	_strike(Color.WHITE)
	band.cue(4,-7.)


## 只在全城直播期间改用雨夜版本的伴舞爆点。[param cloud] 仍走原生表现预算和回收。
func _street_fx(cloud:Node) -> void:
	if cloud is BombEffectBase and cloud.scene_file_path.ends_with("/jackbox_explosion_fx.tscn"):
		cloud.modulate.a=.0
		# 正式爆炸在入树后才写世界坐标，等当帧伤害和表现预算都落定。
		_street_splash.call_deferred(weakref(cloud))


## [param source] 是已结算特效的弱引用。按原生视觉偏移回推脚点，不再触发一次伤害。
func _street_splash(source:WeakRef) -> void:
	var cloud:=source.get_ref() as Node2D # 同帧可能被原生视觉预算回收。
	if is_instance_valid(cloud) and cloud.is_inside_tree() and not cloud.is_queued_for_deletion() and is_instance_valid(stage):
		stage.impact(Stage.SUPPORT,cloud.global_position+Vector2(0.,28.))


## 让战场变为逆光剪影。[param weight] 为遮光比例，白爵士始终由独立追光照亮。
func _silhouette(weight:float) -> void:
	if weight<.005:
		_restore()
		return
	var chorus:=game.zombie_manager.zombies_root # 与首领分开的普通僵尸层，包含仍在收尾的消散动画。
	if ambient.is_empty():
		for plane:CanvasItem in [game.bullets,game.bombs,game.suns,chorus]: # 演出期间只借用显示状态。
			if is_instance_valid(plane):
				ambient[plane]=plane.modulate
		var actors:Array=[] # 暂停时的原生姿势只需要取一次。
		actors.append_array(score._plants())
		if scene!=Scene.EXIT:
			actors.append_array(score._enemies())
		for actor:Node2D in actors: # 只保存仍在战斗的角色。
			silhouettes[actor]=actor.modulate
	for plane:CanvasItem in ambient: # 不直接隐藏节点，原作暂停与交互规则保持有效。
		if not is_instance_valid(plane):
			continue
		var shade:Color=ambient[plane] # 变身后从原有的不透明度平滑恢复。
		if plane==chorus:
			if scene==Scene.EXIT:
				# 逐排灯架熄灭时，让最后那束白光只落在接驳车上。
				plane.modulate=shade.lerp(shade*Color(.19,.24,.33,.82),smoothstep(.034,.41,weight))
		else:
			plane.modulate=Color(shade,shade.a*(1.-smoothstep(.01,.18,weight)))
	for actor:Variant in silhouettes: # 角色内部保留冻结和受击的独立材质。
		if is_instance_valid(actor):
			var tint:Color=silhouettes[actor] # 暗部不改变轮廓透明度。
			actor.modulate=tint.lerp(Color(.013,.016,.035,tint.a),weight)


## 演出结束和关卡提前离开都复原剪影状态。
func _restore() -> void:
	for actor: Variant in silhouettes: # 若在转场中被铲除则不再写回。
		if is_instance_valid(actor):
			actor.modulate=silhouettes[actor]
	silhouettes.clear()
	for plane: Variant in ambient: # 包括提前结束和重新进入的路径。
		if is_instance_valid(plane):
			plane.modulate=ambient[plane]
	ambient.clear()


## [param strength] 是聚光灯强度，[param focus] 是机灯锁定爵士的比例。
## [param red] 与 [param white] 控制楼群的警报和逆光，[param point] 为机灯追踪的真实世界坐标。
func _light(strength:float,focus:float,red:float,white:float,point:Vector2) -> void:
	if not is_instance_valid(city):
		return
	city.set(&"heart_light",Vector4(red,white,strength,focus))
	city.set(&"heart_focus",point)
	stage.storm=red
	camera.broadcast(city.get("_broadcast").get_frame_texture())
	var live:=pose.presence*(1.-smoothstep(.0,.86,age) if scene==Scene.EXIT else 1.) # 一旦撤掉舞台信号，全息幕上只剩雨雾。
	var note:=Vector4(color.r,color.g,color.b,maxf(accent,1.-smoothstep(.14,1.92,clock-last_cast))) # 技能主色沿街道分配。
	var iris:=pose.gaze_point() # 直接追踪眼部，不将普通动作硬裁成截面。
	city.get("_relay").play_ensemble(pose.studio.get_texture(),iris,pose.bare,live,band.meter,note,air_clock)


## 真实演出时间和战斗时间在 [param dt] 分离。剧情镜头期间植物、增援、灼烧和弹道都不偷跑。
func _process(dt:float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(boss) or boss.is_queued_for_deletion() or finished:
		return
	if scene!=Scene.EXIT and not game.zombie_manager.is_game_running():
		return
	if house.active and house.suspended():
		return
	if _support != null and _support.advance(game.zombie_manager) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_release_support()
	var real:=minf(.12,dt/maxf(.01,Engine.time_scale)) # 舞台时间不随倍速吞帧。
	dt=real if house.active else minf(dt,.12)
	clock+=dt
	air_clock+=real
	age+=dt
	stage.reduced=Global.config_service.optional_rendering_disabled
	camera.reduced=stage.reduced
	var duck:=0. # 白闪后听见的第一声是水滴。
	if scene==Scene.ASCEND:
		duck=-24.*smoothstep(3.98,4.34,age)*(1.-smoothstep(5.51,6.19,age))
	elif scene==Scene.EXIT:
		duck=-29.*smoothstep(.04,.86,age)*(1.-smoothstep(4.25,5.61,age))
	band.sample(real,duck)
	accent=move_toward(accent,0.,dt*2.57)
	var kick:=minf(1.,band.meter.w*.51+band.meter.x*.32+.53*accent) # 宽的低频响应加窄峰。
	stage.rig_level=1.
	if scene==Scene.OPEN:
		stage.rig_level=smoothstep(.01,1.24,age)
	elif scene==Scene.EXIT:
		stage.rig_level=1.-smoothstep(4.14,5.56,age)
	stage.height=.0
	stage.begin_frame(dt,band.meter,kick,scene==Scene.PLAY)
	match scene:
		Scene.OPEN: _opening(dt,kick)
		Scene.PLAY: _fight(dt,kick)
		Scene.ASCEND: _ascend(dt,kick)
		Scene.EXIT: _exit_show(dt,kick)
	stage.finish_frame()
	var contact:=pose.presence # 消失、凌空时脚底不能残留黑色圆斑。
	if scene==Scene.ASCEND:
		contact*=1.-smoothstep(.27,1.44,age)*(1.-smoothstep(5.71,6.36,age))
	elif scene==Scene.EXIT:
		contact*=1.-smoothstep(3.11,3.71,age)
	boss.shadow.modulate.a=contact*base_shadow
	if not finished:
		var shot:int=[camera.Shot.DEBUT,camera.Shot.BOARD,camera.Shot.CROWN,camera.Shot.EXIT][scene] # 枚举到机位。
		var focus:=pose.deck_point(pose.gaze_point()) # 从锁定点向脸部推焦。
		camera.direct(shot,age,air_clock,focus,kick)


## 第一拍接管转播，低音 [param kick] 点亮探照灯；推近时真人仍在原生甲板上。
## [param dt] 为当前镜头实际经过的秒数，响应变速与外部暂停。
func _opening(dt:float,kick:float) -> void:
	var point:=boss.global_position # 车尾接驳甲板。
	pose.perform(clock,dt,pose.Mode.ARRIVAL,age,-1,0.,Color("ffd8a3"),kick)
	var k:=smoothstep(.36,2.35,age) # 灯从车头依次合拢。
	_light(1.,smoothstep(.32,1.69,age),0.,-.67*(1.-smoothstep(1.41,2.56,age)),point)
	for i:int in 7: # 钨丝从左右依次复明。
		var start:=Deck.foot(i%4,(i*3)%10) # 先扫过玩家的布阵。
		var power:=(.56+kick*.49)*smoothstep(.11+i*.18,.39+i*.18,age)*(1.-smoothstep(2.21,3.29,age)) # 快门只开启一次。
		stage.beam(Vector2(83.+214.*i,-152.),start.lerp(point,k),54.,power*smoothstep(.31,.97,age),Color("fff0d8"),0.,0.,0.,-1,-1-i)
	if age>=2.36 and cue<1:
		cue=1
		_strike(Color("ffdda1"))
	if age>=4.63 and cue<2:
		cue=2
		_strike(Color.WHITE)
	var power:=smoothstep(5.51,6.13,age) # 从人像反切回甲板上的同一盏灯。
	stage.beam(Vector2(1031.,-93.),point,72.,(.71+.38*kick)*power,Color("fff0d8"))
	if age>=7.08:
		boss._set_invulnerable(false)
		scene=Scene.PLAY
		age=0.
		house.release()


## 只在这一幕推进技能计时。[param dt] 为战斗秒，[param kick] 不参与随机选择或伤害。
func _fight(dt:float,kick:float) -> void:
	if score.until_cast<.84 and not winding:
		winding=true
	score.advance(dt)
	if scene!=Scene.PLAY:
		return
	var since:=clock-last_cast # 主技能后的位移窗口。
	var previous:=boss.global_position # 由前后脚点决定迈步角度。
	if since>1.65 and since<3.9 and not moved and last_cast>0.:
		moved=true
		boss.boss_target_lane=game.zombie_manager.choose_boss_lane(boss)
	if boss.boss_target_lane>=0:
		boss.advance_boss_lane_change(game.zombie_manager,145.*dt)
	var point:=boss.global_position # 锁定聚光灯对齐身体，不跟随单独旋转的关节。
	var pose_age:=-score.until_cast if winding else since # 指挥预备从负拍进入。
	var kind:int=score.sequence.front() if winding else action # 首轮没有上一拍。
	var warmth:=color.lerp(Color("fff6e0") if not pose.bare else Color("bfedff"),smoothstep(.44,2.49,since)) # 演出后回到白灯。
	pose.perform(clock,dt,pose.Mode.LIVE,pose_age,kind,point.y-previous.y,warmth,kick)
	_light(1.,.18+.79*(1.-smoothstep(.4,1.85,since)),float(pose.bare),0.,point)
	var key:=Vector2(1143.+sin(clock*.59)*268.,-131.) # 向演员追焦的主灯与衣领受光共用方向。
	pose.ink.set_shader_parameter(&"key_axis",(key-point).normalized())
	stage.beam(key,point,62.,.58+kick*.29,warmth)
	stage.origin=pose.deck_point(pose.fingertip)
	stage.show_score(score,point,0.)
	_news_camera(point,since)


## 战场灯和楼顶新闻摄影是两个观察者。施法头一拍跟到 [param point]，
## 按 [param elapsed] 切到光斑、最危险的倒数、入场口；转播依然从实际战场取景。
func _news_camera(point:Vector2,elapsed:float) -> void:
	if not is_instance_valid(city) or stage.reduced or elapsed>5.27:
		return
	var news:Node=city.get("_director") # 同一台相机还响应玩家刚才种下的植物。
	if elapsed<.84:
		news.light_camera(point-Vector2(57.,85.),427.)
		return
	var cover:=Rect2() # 主动作足迹包络，不从二阶段的多盏陪衬灯抢焦。
	var first:=Vector2.ZERO # 追随第一个还在生效的锁定。
	var count:=0 # 铲除或熄灯后，原机位接回。
	for lamp:Score.Cue in score.lamps: # 跟随的是当前锁定位置，不预测目标路径。
		if lamp.single or lamp.kind!=action or lamp.energy<.1:
			continue
		if count==0:
			first=lamp.point
			cover=Rect2(first,Vector2.ZERO)
		else:
			cover=cover.expand(lamp.point)
		count+=1
	if count==0:
		return
	var center:=cover.get_center()-Vector2(0.,45.) # 主体在落点上方。
	var extent:=clampf(maxf(cover.size.x+198.,(cover.size.y+142.)*1.78),418.,713.) # 宽幅用来交代关系。
	if action==Score.Act.ALONE and elapsed>3.44:
		center=first-Vector2(7.,51.)
		extent=385.
	if action==Score.Act.FIRE:
		center=center.lerp(first-Vector2(0.,39.),.49)
	news.light_camera(center,extent)


## 用 [param kick] 收紧所有光束，再把战场交给红幕。战斗中的实际身高不变。
## [param dt] 为当前镜头实际经过的秒数，响应变速与外部暂停。
func _ascend(dt:float,kick:float) -> void:
	var rise:=smoothstep(.0,2.62,age)*(1.-smoothstep(5.47,6.32,age)) # 保留头顶负形。
	var white:=smoothstep(.09,1.58,age)*(1.-smoothstep(1.85,2.77,age)) # 楼体首先变成光箱。
	var flare:=smoothstep(3.89,4.18,age)*(1.-smoothstep(4.33,4.79,age)) # 只打一声白闪。
	var lock:=smoothstep(.03,1.94,age) # 现存的技能灯同时离开原位。
	# 保留原有碰撞行；演员借白幕转移重心，避免移动途中半血直接跳回出发行。
	boss.global_position.y=lerpf(rise_origin,boss._row_y(boss.lane),smoothstep(1.28,2.81,age))
	var lift:=minf(182.,maxf(71.,boss.global_position.y-333.))*rise # 前后排都能看见升空。
	var point:=boss.global_position-Vector2(0.,lift) # 不改动原生碰撞。
	boss.body.set_forced_lift(lift)
	_silhouette(.24*smoothstep(1.51,2.16,age)*(1.-smoothstep(6.02,6.88,age)))
	stage.height=lift*.024
	if age>=Rig.CHANGEOVER and cue<1:
		cue=1
		_unmask()
		_strike(Color("bbfaff"))
	if age>=6.18 and cue<2:
		cue=2
		_strike(Color("f1fbff"))
		stage.impact(Score.Act.ABYSS,boss.global_position)
	pose.perform(clock,dt,pose.Mode.CROWN,age,-1,0.,Color("b4edff"),kick)
	_light(1.,1.,smoothstep(4.2,5.87,age),white,point)
	if age<2.2:
		stage.show_score(score,point,lock)
	for i:int in 8: # 白光压向一条垂线。
		var head:=Vector2(lerpf(95.+176.*i,point.x,smoothstep(1.78,4.08,age)),-128.) # 高架吊臂。
		stage.beam(head,point,53.+18.*rise,(.26+.44*flare)*(1.-smoothstep(1.65,2.24,age)),Color.WHITE,0.,0.,0.,-1,-1-i)
	if age>=5.74:
		stage.beam(Vector2(1130.,-135.),point,66.,.54+exp(-absf(age-6.2)*6.)*.74,Color("bee8ff"))
	if age>=7.26:
		_second()


## [param kick] 在逐盏断电后退到背景。手势、光幕及战斗结算分属三个不同的时刻。
## [param dt] 为当前镜头实际经过的秒数，响应变速与外部暂停。
func _exit_show(dt:float,kick:float) -> void:
	var point:=boss.global_position # 退场在实际中弹那条车道完成。
	var last:=1.-smoothstep(3.99,4.16,age) # 演员先走，追光在空处留一瞬。
	var flash:=1.-smoothstep(.03,.29,age) # 一次短促的过载，之后逐路断电。
	var low:=smoothstep(.09,1.11,age)*(1.-smoothstep(4.06,5.56,age)) # 车道保持雨夜原色，保留两侧的行车灯。
	pose.perform(clock,dt,pose.Mode.FAREWELL,age,-1,0.,Color("c7f1ff"),kick*.14)
	_silhouette(low*.57)
	_light(1.-smoothstep(.34,1.76,age),1.,float(pose.bare)*(1.-smoothstep(2.78,5.21,age)),-.49*low,point)
	for i:int in last_lights.size(): # 沿用刚才的灯头与脚点，亮度随各路接触器依次落下。
		var off:=.12+.99*float(i)/last_lights.size() # 余辉比断电声音略晚消失。
		var power:=1.-smoothstep(off,off+.114,age) # 每盏灯只闪一次。
		var lamp:Dictionary=last_lights[i] # 最后一轮实际在场的灯。
		var tint:Color=lamp.h # 逐渐冷却。
		stage.beam(Vector2(115.+(i%7)*201.,-143.),lamp.p,58.,power*(.65+flash*1.46),tint.lerp(Color.WHITE,.55+.45*flash),0.,0.,0.,-1,lamp.id)
	var gap:=smoothstep(3.02,3.71,age) # 雨水穿过他刚才所占的位置。
	stage.beam(Vector2(point.x+55.,-85.),point,56.-gap*16.,last*(.83+gap*.32),Color("e1f4ff"),0.,0.,0.,-1,stage.shutters.LAST_LIGHT)
	if age>=5.62:
		finished=true
		_restore()
		band.restore()
		house.release()
		camera.release()
		camera.hide()
		boss.request_trophy()
		boss.queue_free()


## 中途退出、回到菜单或提前重开也不得残留 HUD 隐藏、音乐衰减或战斗暂停。
func _exit_tree() -> void:
	_clear_vulnerability()
	_release_support()
	score.clear()
	_restore()
	house.release()
	if is_instance_valid(band):
		band.restore()
	if is_instance_valid(city):
		city.set(&"heart_light",Vector4(0.,0.,1.,0.))
		city.set(&"heart_focus",Vector2.ZERO)
