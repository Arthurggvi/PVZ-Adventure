## 钟楼正式战斗入口。沿用选卡、波次、角色和结算。近景机匣与种植点共享同一时钟。
extends MainGameManager

## 舞台表现和原生棋盘的绑定。
const Machine := preload("res://scripts/adventure/clock_tower/turntable.gd")
## 由续战控制器驱动的闸门演出。
const NightGate := preload("res://scripts/adventure/clock_tower/eternity/vespers.gd")
## 井筒与承载面的实景脚本。
const Tower := preload("res://scripts/adventure/clock_tower/tower.gd")
## 与不日城共用的分帧准备队列和战斗余量，当前演员的生成不等待此批次。
const ResourceBatch := preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 只在战场空闲处接纳可延后的骨架动作。
const Preparation := preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
## 本局要反复使用的钟楼换装纹理。场景与动画由注册表按原有战斗租约保留。
var costumes: Array[Texture2D] = []
## 原生卡槽换装。
const Instruments := preload("res://scripts/adventure/clock_tower/instruments.gd")
## 角色的环境光和脚点透视。
const Reflections := preload("res://scripts/adventure/clock_tower/reflections.gd")
## 机台上的二维角色光照批次。
var actors := Reflections.new()
## 实际场景实例，随本局释放。
@onready var tower: Tower = $CanvasLayerBG/ClockTower
## 局内持有当前的选卡装饰，不修改共享主题资源。
var console := Instruments.new()
## 固定在右侧来敌轨的信号箱。
var annunciator := preload("res://scripts/adventure/clock_tower/annunciator.gd").new()
## 在原生角色上登记机芯和短时历史。
var crew := preload("res://scripts/adventure/clock_tower/workforce/crew.gd").new()
## 负责物理落位与碾压。
var mechanism := Machine.new()
## 分区行动速度控制器。
var zones := preload("res://scripts/adventure/clock_tower/zones.gd").new()
## 七条行进轨道在发生前后交越时接入同一深度缓冲。
var arcade := preload("res://scripts/adventure/clock_tower/arcade.gd").new()
## 滑架、重型机体与首领来临时让种植点参与同一次深度判断。
var riders := preload("res://scripts/adventure/clock_tower/cameos.gd").new()
## 左侧调速轮与托盘落点预告。
var clutch := preload("res://scripts/adventure/clock_tower/clutch.gd").new()
## 正式交战时间，跟随游戏倍速。
var action_time := 0.
## 表盘和音乐按不受战斗快进影响的 60 BPM 时基同步。
var show_time := 0.
## 升程与主轴共用时间，快进不会令机台在错误的楼层接手。
var ascent := 0.
## 音乐相位与时钟装置的公共校准。
var pulse := Tower.Pulse.new()
## 曲目开始时与表盘的最近拍差，以有限速度追赶，避免重播已经响过的声音。
var phase_error := .0
## 用上个渲染帧测得的机械秒率补偿音频设备时差。
var minute_rate := 1.

## 直接运行战场时采用现有的无存档试演流程。航海图入口继续由会话提供玩家自己的卡组。
func set_game_para() -> void:
	if Global.game_para == null and game_para == null:
		var stage := AdventureStageRegistry.resolve(AdventureStageRegistry.CLOCK_TOWER) # 本次预览独立阶段。
		if stage != null:
			var phase := AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NORMAL) # 从普通曲开始。
			game_para = AdventureBattleEnvironmentAdapter.build(stage,phase)
			if game_para != null:
				game_para.look_show_zombie = false
				game_para.can_choosed_card = false
				game_para.max_choosed_card_num = 8
				for species: int in [2,1,6,8,4,9,3,5]: # 仅为直接预览准备原生卡牌。
					game_para.prechosen_cards.append(ResourceCardReference.create(ResourceCardReference.CardType.Plant,species))
				preview_stage = stage
				preview_return_scene = stage.return_scene
	super()

## 等原生候选清单分帧装配完成后再使用实际页数。
func init_manager() -> void:
	await super()
	if is_inside_tree() and not is_queued_for_deletion():
		console.prepare()
		tower.resonator.acoustics()
		if tower.resonator.works_bus!=&"":
			crew.acoustics.gallery = tower.resonator.works_bus
		if DisplayServer.get_name()!="headless":
			_prepare_ensemble()

## 左侧差速轮和中央机台都是有效触区，技能不可遮挡拨盘。
func _mobile_play_area() -> Rect2:
	var field: Rect2 = super() # 以真实镜头投影后的托盘为基准。
	if is_instance_valid(clutch) and clutch.is_inside_tree() and not clutch.bezel.is_empty():
		field = field.merge(clutch.mobile_dial_rect())
	return field

## 只读本场的敌群表。技能掉落的遗钟和终场首领不占开局刷怪槽，提前取到资源也不生成演员。
func _prepare_ensemble() -> void:
	var roster := game_para.zombie_refresh_types.duplicate() # 主场和直接预演都使用当前阶段的物种。
	if CharacterRegistry.ZombieType.Z063Restorer in roster:
		roster.append(CharacterRegistry.ZombieType.Z066StandingClock)
	var paths := PackedStringArray() # 先分拆原型的动画，再接收继承场景；转场已有的资源继续复用。
	for species: int in roster: # 批次会合并共用的基底与动画。
		var info: Dictionary = CharacterRegistry.ZombieInfo.get(species,{}) # 从现有角色注册表取得原生工厂路径。
		var path: String = info.get(CharacterRegistry.ZombieInfoAttribute.ZombieScenes,"") # 部分特例没有独立场景。
		if not path.is_empty() and not ResourceLoader.has_cached(path):
			paths.append_array(ResourceBatch.animation_inputs(path,true))
			paths.append(path)
		if AdventureZombieTierArtCatalog.uses_clock_costume(species):
			paths.append_array(AdventureZombieTierArtCatalog.resource_paths(species,&"base"))
	var lord: Dictionary = CharacterRegistry.ZombieBossInfo[CharacterRegistry.ZombieBossType.ZB011TimeLord] # 仅钟楼会召入此首领。
	paths.append(lord[CharacterRegistry.ZombieBossInfoAttribute.BossScenes])
	var batch := ResourceBatch.new() # 采用战场已有的取消与超时语义，不插入选卡或场景切换屏障。
	if batch.start(paths)!=OK:
		batch.abandon()
		return
	tree_exiting.connect(batch.abandon,CONNECT_ONE_SHOT)
	while true:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion() or Global.main_game!=self:
			break
		var status := batch.poll(Preparation.current(self),&"clock_company") # 场景根最多每帧一个。
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			Global.character_registry.retain_prepared_battle(self,batch.resources)
			for item: Resource in batch.resources: # 分件用完随战斗一起释放。
				if item is Texture2D:
					costumes.append(item)
		break
	if tree_exiting.is_connected(batch.abandon):
		tree_exiting.disconnect(batch.abandon)
	batch.abandon()

## 原生战斗与机芯共享一个时钟。塔内转场不会另开战斗或复制角色。
func _ready() -> void:
	if is_instance_valid(Global.config_service):
		Global.config_service.optional_rendering_changed.connect(tower.set_reduced)
		tower.set_reduced(Global.config_service.optional_rendering_disabled)
	add_child(console)
	console.setup(self)
	annunciator.hang(tower.lift,tower.lift.right_block,get_node("%UIRemindWord") as UIRemindWord)
	tower.add_child(actors)
	get_node("CanvasLayerFG").add_child(clutch)
	add_child(riders)
	riders.setup(tower.lift.pivot)
	add_child(arcade)
	arcade.mount(tower.lift.pivot,bullets)
	if board!=null and board.configured:
		mechanism.bind(board)
		actors.bind(self,tower)
		add_child(crew)
		crew.bind(self,mechanism,zones,actors.entities,tower.lift.pivot)
		crew.sanctuary.connect(_sanctuary,CONNECT_ONE_SHOT)
		crew.advent_frame.connect(_project)
		var gate := NightGate.new() # 由续战控制器持有暂停，镜头只调度现有舞台。
		phase_presentation = gate
		add_child(gate)
		gate.mount(self,tower,riders,mechanism,crew.acoustics)
		gate.entering.connect(arcade.release)
		gate.entering.connect(crew.lower_curtain)
		gate.drive.connect(_project)
		if DisplayServer.get_name()!="headless":
			var score := preload("res://scripts/adventure/clock_tower/eternity/fugue.gd").new() # 随钟楼的正常切场预备；续场不再经历第二次冷启动。
			crew.add_child(score)
			crew.choir = score
			score.assemble(crew)
			preload("res://scripts/adventure/clock_tower/eternity/prelude.gd").new().prepare(self,tower.lens.get_viewport().msaa_3d)
		clutch.setup(tower.lift.motion,mechanism)
	_phase_lighting()
	await super()

## 续战保留上一阶段的机台，音乐调用前的会话阶段是噩梦入场的依据。
func _phase_lighting() -> void:
	if not is_instance_valid(tower) or tower.cathedral!=null or game_para==null:
		return
	var phase := AdventureSession.get_active_phase(game_para) # 首帧与续战共用会话，而不是猜测曲名。
	if phase!=null and phase.kind==StagePhaseDefinition.Kind.NIGHTMARE:
		tower.nightfall(show_time)

## [param delta] 是战斗仿真的物理步长。选卡不改变阵型。移动滑桥时攻防、坐标和角色继续推进。
func _physics_process(delta: float) -> void:
	if main_game_progress!=E_MainGameProgress.MAIN_GAME or not is_instance_valid(tower) or is_queued_for_deletion():
		return
	if tower.cathedral!=null and tower.cathedral.lord<.0:
		var waves := zombie_manager.zombie_wave_manager # 只取噩梦已经公布的波次，续战闸内仍保留完整的蓝轮。
		tower.cathedral.advance_shadow(waves.curr_wave+1,waves.max_wave,show_time)
	var adjustment := clampf(phase_error,-Tower.Pulse.SLEW*delta,Tower.Pulse.SLEW*delta) # 最多用约四秒渐进追齐半拍。
	phase_error -= adjustment
	var motion := tower.lift.motion # 近景和物理帧的解析机构。
	if motion.restoring:
		action_time = motion.coast(delta/maxf(Engine.time_scale,.001))
	else:
		action_time += delta*minute_rate+adjustment
	motion.seek(action_time)
	mechanism.advance(motion)
	var volume := not crew.spiders.is_empty() or is_instance_valid(crew.angel) # 机体和升降托盘会同时遮住同一株植物。
	riders.cross_bridge(motion,mechanism.cells,volume)
	arcade.align(zombie_manager.all_zombie_rows,riders.crossing)
	zones.advance(action_time,motion,actors.entities)
	crew.advance(delta)

## [param delta] 已受引擎倍率影响。推进秒轮与塔的升程。
func _clock(delta: float) -> void:
	var wall := delta/maxf(Engine.time_scale,.001) # 音乐和井壁按实际秒数前进。
	var step := pulse.step(show_time,wall)-show_time # 近邻相位校准。
	minute_rate = step/wall if wall>0. else 1.
	if main_game_progress==E_MainGameProgress.MAIN_GAME:
		ascent = action_time
	show_time += step

## [param delta] 送入独立的秒轮。转接悬链时敌我与弹道继续仿真。
func _process(delta: float) -> void:
	if not is_instance_valid(tower) or get_tree().paused:
		return
	_project(delta)

## 战斗和降临镜头共用这次显影。[param delta] 是画面步长，换镜期间只动远景和已经死亡的机体，不推进压齿和伤害。
func _project(delta: float) -> void:
	_clock(delta)
	if get_tree().paused and delta>.0:
		crew.move_machines(delta/maxf(.001,Engine.time_scale),true)
	tower.sample(show_time,action_time,ascent)
	if is_instance_valid(crew.angel):
		crew.compose.emit()
	if is_instance_valid(crew.foreground):
		crew.foreground.expose(crew.spiders)
	if is_instance_valid(crew.lightwell):
		crew.lightwell.expose(show_time,tower.hall,tower.illumination,tower.cathedral,crew.spiders,tower.lift.motion.spread,tower.lift.surface)
	var lord := crew.angel as ZB011TimeLord # 只接收本次首领已经施加的钟影，不再另算角色左右侧。
	var song := lord.performance if is_instance_valid(lord) else null # 退场、换层与未入场时都应还原角色。
	actors.field = song.field if is_instance_valid(song) and not song.ending else null
	actors.expose(show_time,tower.illumination,tower.economical)
	actors.visible = not tower.economical and not riders.crossing # 图集已有地面影，遮挡期间不重复开合、提交接触影。
	clutch.visible = main_game_progress==E_MainGameProgress.MAIN_GAME and not tower.lift.motion.restoring
	var cover := crew.foreground.cover if is_instance_valid(crew.foreground) else .0 # 首领俯冲到镜头前时遮住下方机台。
	clutch.modulate.a = 1.-cover if not clutch.pointing else 1.

## 打开塔顶后为神座让出一段净空。二维相机看见更大的世界矩形，三维偏轴投影对准同一组四角。
## 牌槽、指针和首领血条仍在原生界面层。传送中的植物、近场扑击和落地阴影使用同一块感光面。
func _sanctuary() -> void:
	# 最后一面旗已经交给血条。退场等桥归位时，原生控件可能重新显示波次，此处只撤掉它的底片。
	if is_instance_valid(level_info) and is_instance_valid(level_info.wave_progress_root):
		level_info.wave_progress_root.modulate.a = .0
	var ratio := .849 # 收回机台的幅度，七行与手套仍留在可点击范围内。
	var gate := Rect2(-Vector2(68.,116.)/ratio,Tower.Deck.VIEW/ratio) # 井口居中，甲板靠下。
	camera_2d.limit_left = floori(gate.position.x)-1
	camera_2d.limit_top = floori(gate.position.y)-1
	camera_2d.limit_right = ceili(gate.end.x)+1
	camera_2d.limit_bottom = ceili(gate.end.y)+1
	camera_2d.zoom *= ratio
	camera_2d.global_position = gate.position
	camera_2d.force_update_scroll()
	tower.frame_deck(gate)
	# 全遮幅内先让离屏图集完成一次绘制。等恢复战斗物理帧才交接，会在新机位空出一帧托盘。
	riders.cross_bridge(tower.lift.motion,mechanism.cells,true)
	arcade.align(zombie_manager.all_zombie_rows,riders.crossing)
	var mask := actors.material as ShaderMaterial # 脚点采样完整画幅，绝不将影子留在旧的板缝里。
	mask.set_shader_parameter("canvas_offset",gate.position)
	mask.set_shader_parameter("canvas_size",gate.size)
	clutch.reframe()
	if Global.mobile.enabled:
		_layout_character_skill_hud()

## 只撤回本场登记的动作倍率，同时保留原生离场顺序。
func _exit_tree() -> void:
	zones.release()
	super()

## [param stream] 仍由战斗选曲与音量总线接管。保持主曲启动前的秒针连续。
func _play_battle_bgm(stream: AudioStream) -> void:
	var gate := phase_presentation as NightGate # 在门闸背面才释放旧曲，前一阶段的延迟刷新不能抢切。
	if is_instance_valid(gate) and gate.age>=.0 and not gate.passed:
		return
	# 从守卫撤销登记到归桥仍是同一首领段。期间让终止式自然淡出，不能从头播放噩梦曲。
	if is_instance_valid(tower) and tower.lift.motion.unbound and zombie_manager.get_living_bosses().is_empty():
		return
	_phase_lighting()
	if is_instance_valid(crew.acoustics) and crew.acoustics.is_inside_tree():
		crew.acoustics.carry(SoundManager.bgm_play,stream)
	super(stream)
	pulse.follow(SoundManager.bgm_play,show_time)
	if action_time<2.:
		phase_error = wrapf(show_time-action_time,-.5,.5)
