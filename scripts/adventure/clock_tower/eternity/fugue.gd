## 时间领主的总谱。攻击与刷怪只随原生战斗秒推进，井壁与音乐继续取舞台的真实演出时间。
extends Node2D

## 本场景的双景深、机台和照明。
const Tower := preload("res://scripts/adventure/clock_tower/tower.gd")
## 全场活物登记簿、回溯和音响。
const Crew := preload("res://scripts/adventure/clock_tower/workforce/crew.gd")
## 原生僵尸注册表枚举。
const Kind := CharacterRegistry.ZombieType
## 时间枯竭的数值载体与附着于原生零件的白影。
const Spent := preload("res://scripts/adventure/clock_tower/eternity/depletion.gd")
## 六翼飞行谱。
const Bird := preload("res://scripts/adventure/clock_tower/eternity/flight.gd")
## 时间分区。
const Cut := preload("res://scripts/adventure/clock_tower/eternity/refraction.gd")
## 上拱断裂和碰撞。
const Arch := preload("res://scripts/adventure/clock_tower/eternity/spandrel.gd")
## 受击机芯、圣光与甲板光效。
const Halo := preload("res://scripts/adventure/clock_tower/eternity/monstrance.gd")
## 第一轮依次展示夺时、扫掠、塌方、跟踪；随后打乱顺序。
const FIRST := [Bird.Song.CHIME,Bird.Song.FLIGHT,Bird.Song.ZENITH,Bird.Song.GLARE]
## 小怪在首领技能之外独立增援。
const ADDS := [Kind.Z061Mainspring,Kind.Z059ClockBucket,Kind.Z062Pocketwatch,Kind.Z064Regulator,Kind.Z060ClockDoor,Kind.Z063Restorer]
## 本体承担所有原生碰撞和生命结算。
var eye: ZB000Base
## 托盘和全场计时服务。
var crew: Crew
## 甲板和井壁的统一入口。
var tower: Tower
## 飞行姿态和六道俯冲航线。
var bird: Bird
## 分时区。
var field: Cut
## 坍塌处放出的残骸。
var vault: Arch
## 二阶段坍塌后从平台后方穿过的光阑，安放在竖井真实的纵深内。
const Diaphragm := preload("res://scripts/adventure/clock_tower/eternity/diaphragm.gd")
## 天井中的角膜镜像只在受力、解锁的短时间可见。
var shutter: Diaphragm
## 钟舌触壁的落点与一秒、两秒的发声处一致。
const Bourdon := preload("res://scripts/adventure/clock_tower/eternity/bourdon.gd")
## 两端独立制动的摆钟。
var bells: Array[Bourdon] = []
## 登场独占镜头的战斗暂停权，和玩家菜单及结算的暂停互相独立。
const PROCESSION := TreePauseManager.E_PauseFactor.ClockAdvent
## 只借用演出与声音。切场、跳过、击杀都按进入时的处理模式归还。
var borrowed: Dictionary[Node,int] = {}
## 近景投影。
var halo: Halo
## 倒行时取同一场的机芯底片。低特效或演出撤收时立即释放。
const Negative := preload("res://scripts/adventure/clock_tower/eternity/negative.gd")
## 本次回拨用的光学记录。
var negative: Negative
## 由月食的真实投影照亮天井中的云海。
const Incense := preload("res://scripts/adventure/clock_tower/eternity/incense.gd")
## 领主到场后局部启用的厚云视口。
var storm: Incense
## 本场承重、折光与余震。只在本体正式登台后连接相机。
var response := preload("res://scripts/adventure/clock_tower/eternity/resonance.gd").new()
## 上次短促破裂声的舞台秒，约束持续高伤弹幕。
var cracked := -2.
## 七枚眼印共用舞台秒限流，二倍速仍能听到完整的铜片余响。
var tapped := -2.
## 仅累计实际扣除的生命值，长时间无伤时衰减。
var strain := .0
## 独立镜头和原有战斗相机共享一具身体。首领落位前不会受到透明画面后方的伤害。
const Opening := preload("res://scripts/adventure/clock_tower/eternity/advent.gd")
## 降临结束即释放的同轴镜头。
var overture: Opening
## 长廊遮满取景器后才打开两侧的升降门，跳过开场时在同一物理帧执行。
var expanded := false
## 首领入场后的累计战斗秒。
var total := .0
## 上一次真正呈现的秒数。渲染帧与判定帧无须一一匹配。
var exposed := .0
## 末次收翼的物理钟，主场冻结时不再前进。
var end_time := .0
## 两拍闭合，一拍退行，一拍让日光越过台面，最后给残响留出不到一秒。
const CODA := 4.872
## 失速后的秒数，负数表示尚未失速。
var abyss := -1.
## 本乐句经过的时间。
var time := .0
## 本乐句不可中断的长度。
var span := Opening.SPAN
## 上一物理帧的时刻，用于帧间完整扫掠。
var prior := -.001
## 当前演奏和候选乐句。
var movement := Bird.Song.DAWN
## 尚未使用的主动技能。
var sequence := FIRST.duplicate()
## 上一个主动技能，首尾避免连续重复。
var previous := Bird.Song.DAWN
## 两次增援之间的计时，和主动攻击完全独立。
var reinforcement := Opening.SPAN+.613
## 本次援军袋，确保各变种都可入场。
var workers := ADDS.duplicate()
## 全局回拨的衰减。
var recoil := .0
## 每株枯竭绑定植物实例，移植时不把层数留给下一株。
var ghosts: Dictionary[int,Spent] = {}
## 叠种时同一托盘只能有一枚可见时标。白影、层数和基速仍按植株各自计算。
var dials: Dictionary[PlantCell,Spent] = {}
## 同一掠/同一束看过的实体，跨帧持续接触只结算一次。
var visits: Array[Dictionary] = []
## 两道不追踪的光束起终点，第三道每帧跟随鼠标。
var ribbons := PackedVector4Array()
## 光束的上一帧位置。
var last := PackedVector2Array()
## 死亡后马上停止计伤，演出仍持续。
var ending := false
## 追光途中停表时，最后的光斑只会淡去，既不再移动也不再追踪。
var afterglow := .0
## 两界交接时真实承板上的表镜碎片。
var prisms := preload("res://scripts/adventure/clock_tower/eternity/prisms.gd").new()
## 终曲第一帧继承上一帧的聚光与镜头位移，随后和圣光一起释放。
var terminal_load := Vector3.ZERO
## 仅在一次性碎裂时播放尾音。
var silent := false

## 跟随 [param company] 的机台装配一次。没有首领、波次、音响或碰撞的副作用。
func assemble(company: Crew) -> void:
	set_process(false)
	set_physics_process(false)
	z_index = 853
	crew = company
	crew.platform.add_child(prisms)
	tower = crew.battle.get("tower") as Tower
	storm = Incense.new(tower)
	storm.buffer.render_target_update_mode = SubViewport.UPDATE_ONCE
	bird = Bird.new(crew.platform)
	overture = Opening.new()
	add_child(overture)
	bird.conduct(.0,movement,.0,.0,Vector2(689.,428.),abyss,.0)
	overture.prepare(bird,tower,storm.buffer.get_texture(),storm.vapour)

## [param lord] 接管已在当前关装台的钟楼。无需切换场景或重新建造棋盘。
func begin(lord: ZB000Base) -> void:
	eye = lord
	tower.nightfall(_show_time())
	tower.cathedral.lord = _show_time()
	tower.lift.motion.seize()
	storm.buffer.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	crew.open_view()
	negative = Negative.new(tower,crew.foreground)
	tower.lift.surface.set_shader_parameter("pinions",crew.foreground.texture)
	bird.sun.bind(tower.far_camera,tower.cathedral.rose,tower.cathedral.eye)
	field = Cut.new(crew,tower.lift.surface)
	vault = Arch.new(crew)
	vault.struck.connect(_stone)
	for i: int in range(2): # 画外的摆臂固定在甲板后梁。
		bells.append(Bourdon.new(crew.platform,i))
	halo = Halo.new()
	add_child(halo)
	halo.hang(crew.platform,tower,eye,crew.battle.bullets,bird.witnesses)
	field.listen(tower.output,halo.glass,bells[0].mouth,bells[1].mouth)
	halo.seals.tapped.connect(_toll)
	eye.hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	overture.raise_curtain()
	bird.conduct(.0,movement,.0,.0,Vector2(689.,428.),abyss,.0)
	halo.expose(bird,.0,.0)
	crew.compose.connect(_compose)
	_hold()
	crew.acoustics.response.mount(crew.acoustics.gallery)
	crew.sound.emit(&"eclipse",Vector2(711.,184.))

## 越过时门时冻结棋盘和残存单位。音乐与快门依旧走真实秒，不改变引擎的全局倍率。
func _hold() -> void:
	for node: Node in [self,crew.acoustics,SoundManager.bgm_play]: # 表演时钟、廊内混响和原曲。
		if is_instance_valid(node):
			borrowed[node] = node.process_mode
			node.process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)
	set_physics_process(true)
	TreePauseManager.start_tree_pause(PROCESSION)

## 其它暂停（例如角色教学）必须保留对战斗的所有权。
func _conducting() -> bool:
	if not live_camera():
		return false
	for cause: Variant in TreePauseManager.curr_pause_factor: # 结算或其它界面接手时不抢跑。
		if cause!=PROCESSION and TreePauseManager.curr_pause_factor[cause]:
			return false
	return true

## 仅当摄影机持有全屏并且角色已经登记时返回真。
func live_camera() -> bool:
	return TreePauseManager.is_paused_for(PROCESSION) and not borrowed.is_empty() and is_instance_valid(eye) and not ending

## [param delta] 只在长廊内送入开眼曲。之后总谱由领主的战斗时钟独自推进。
func _physics_process(delta: float) -> void:
	if _conducting():
		advance(delta)

## [param delta] 驱动独占镜头的连续曝光，主战场此时不能再取一次样。
func _process(delta: float) -> void:
	if _conducting():
		crew.advent_frame.emit(delta)

## 还原借用的声音节点。其它弹窗拥有的暂停不由这里解除。
func _unhold() -> void:
	if borrowed.is_empty():
		return
	set_process(false)
	set_physics_process(false)
	if is_instance_valid(TreePauseManager) and TreePauseManager.is_paused_for(PROCESSION):
		TreePauseManager.end_tree_pause(PROCESSION)
	for node: Variant in borrowed: # 离树顺序不固定，外部音轨可能先已释放。
		if is_instance_valid(node):
			node.process_mode = borrowed[node]
	borrowed.clear()

## 入口回退或强制切场同样必须归还此战斗的独占摄影机。
func _exit_tree() -> void:
	response.release()
	_unhold()

## 离开钟廊时恢复初始相机、节拍器和原生碰撞，保留伤亡与关卡进程。
func _seated() -> void:
	_unhold()
	if not is_instance_valid(overture):
		return
	overture.lower()
	overture.queue_free()
	overture = null
	if is_instance_valid(eye) and not eye.is_death and is_instance_valid(eye.hurt_box_component):
		eye.hurt_box_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)

## 读取舞台秒，避免多倍速时音乐和失重镜头被二次加速。
func _show_time() -> float:
	return float(crew.battle.get("show_time"))

## [param animated] 只控制转场；读档从失速后的井筒直接开始。
func collapse(animated: bool) -> void:
	if abyss>=.0 or ending:
		return
	abyss = .0 if animated else 3.1
	tower.cathedral.failure = maxf(.0,_show_time()-abyss)
	tower.lift.motion.plunge = true
	reinforcement = minf(reinforcement,2.714)
	if animated:
		_strike(&"plunge",Vector2(701.,492.),Vector2(.108,-1.))

## [param cue] 决定声场和承重曲线，[param point] 与 [param axis] 是实际发力点与方向。
## [param weight] 只影响表现，传递给远井时保留钟槌左右差和首、末两次掠翼的力差。
func _strike(cue: StringName,point: Vector2,axis: Vector2,weight: float = 1.) -> void:
	var now := _show_time() # 声音、镜头、井壁与体积光共用一次冲击。
	crew.sound.emit(cue,point)
	response.excite(cue,point,axis,now,weight)
	if cue in [&"bell_a",&"bell_b"]:
		tower.cathedral.chimes[0 if cue==&"bell_a" else 1] = now
	if cue in [&"plunge",&"rewind"]:
		return # 索断与回拨已经由远井自带的曲线负责。
	tower.cathedral.strike_at = now
	tower.cathedral.impact = weight*(.344 if cue==&"pier" else .46 if cue==&"wake" else .859)

## [param point] 是分度中的活动格，命中前无法确定梁上哪里先受力。
func _stone(point: Vector2) -> void:
	_strike(&"pier",point,Vector2((point.x-707.)*.0009,1.))

## [param row] 指定被弹体碰到的眼印，[param point] 是原生接触点。大伤害响过后暂时让开破裂声。
func _toll(row: int,point: Vector2) -> void:
	if ending:
		return
	var now := _show_time() # 没有重新安排任何一次接触，不补播已经错开的眼印。
	if now-tapped>=.651 and now-cracked>=.363:
		tapped = now
		crew.acoustics.seal(row,point)

## [param damage] 只记原生有效伤害，连续弹幕不会逐颗震屏或切换音效。
func hit(damage: int) -> void:
	if bird.ricochet<.226:
		bird.ricochet = .851
	strain += damage
	if strain>=1180. and _show_time()-cracked>=.783 and not ending:
		strain = .0
		cracked = _show_time()
		crew.sound.emit(&"fracture",bird.iris)

## NIAGAKCAB 由本体确认 [param count] 次灰烬牌的实际伤害。补抽相同历史帧不能重复复活。
func reverse(count: int) -> void:
	if ending or count<=0:
		return
	var at := _show_time() # 同一时刻发出的逆写投影共享回拨主轴，怀表自己的三格倒带不借用主轴。
	negative.struck = crew.memory.now
	if not tower.economical:
		crew.glass.escapement = negative.phase.bind(at)
	crew.memory.worldwide(crew.battle,eye,crew.actors)
	crew.glass.escapement = Callable()
	crew._reconcile()
	tower.cathedral.turn_back(at)
	# 真身掠过台面时，七印的实体表盘接管回拨。不追逐高速瞳孔或把光心丢在镜头外。
	var center := Bird.Deck.project(bird.caustic) # 角膜和折射的共同焦点。
	halo.escapement = Halo.CENTER if bird.diving or bird.away>.89 or not tower.aperture.has_point(center) else center
	negative.snuff(crew.battle.bombs,at,halo.escapement)
	_strike(&"rewind",halo.escapement,halo.escapement-Vector2(613.,608.))
	var plants: Array[Plant000Base] = [] # 只有密集阵列才要分三拍排开沙漏。扣速在这一帧全部完成。
	for id: int in crew.actors.keys(): # 已死亡的和过去不存在的植物不再增加层数。
		var p := instance_from_id(id) as Plant000Base # 保留现存植物的实例。
		if crew.memory.living(p):
			plants.append(p)
	for p: Plant000Base in plants: # 倒拨的三次咬齿各负责一段景深，少量植株就地显示。
		_spend(p,count,halo.escapement if plants.size()>=7 else Vector2.INF)
	if abyss>=.0:
		# 失速后回拨也加快下一队援军，回拨本身仍只回三秒、每次只加一层。
		reinforcement = minf(reinforcement,1.)

## [param p] 的个人时钟失去 [param count] 个刻度，超过十层不再加深。
## [param origin] 是全场倒拨的光心，默认的无穷值表示常规命中，无需等逆行波前。
func _spend(p: Plant000Base,count: int,origin := Vector2.INF) -> void:
	var id := p.get_instance_id() # 迁移、叠种、铲除均按实体区分。
	if not ghosts.has(id) or not is_instance_valid(ghosts[id]):
		var ghost := Spent.new() # 第一层才创建白影。
		ghost.mount(p)
		ghost.struck.connect(crew.acoustics.ring)
		ghosts[id] = ghost
		ghost.tree_exiting.connect(_forget.bind(id),CONNECT_ONE_SHOT)
	var restored := int(crew.memory.fatigue.get(id,0)) # 回拨先恢复旧时钟。新添的层数从这里算起。
	var layers := mini(10,restored+count) # 同一物理帧的每一次有效回拨各加一层。
	crew.memory.fatigue[id] = layers
	var pull := Vector2.ZERO # 只在本次命中时截取一次本体姿势，不影响之后的瞄准和计时。
	if not tower.economical and is_instance_valid(p.plant_cell):
		var point := Crew.foot(p.plant_cell)-Vector2(.0,36.) # 从植物胸前剥离，在俯冲离场后仍朝上收束。
		pull = (Bird.Deck.project(bird.caustic)-point).normalized().lerp(Vector2.UP,.398).normalized()
	var delay := Spent.arrival(p.global_position-origin) if origin.is_finite() else -.001 # 只延后沙漏显影，时间流速立刻生效。
	ghosts[id].reveal(layers,pull,layers-restored,delay,crew.battle.suns)

## 同一格优先显露本拍新刻的时标，其次取枯竭最深的一株。移植后下一帧即随新宿主重排。
func _place_dials() -> void:
	dials.clear()
	for id: int in ghosts: # 每株仍保留自身的印记，叠种解开时不借用其他植株的层数。
		var printout := ghosts[id] # 原生骨架进入回收时可能还未发出离树信号。
		if not is_instance_valid(printout) or printout.is_queued_for_deletion() or not crew.memory.living(printout.host):
			continue
		var cell := printout.host.plant_cell # 离土时沿用自身骨架，落座后恢复一盘一枚。
		if not is_instance_valid(cell):
			printout.place(true)
			continue
		var other := dials.get(cell) as Spent # 刚到来的新层优先，同拍出现时按实际层数选择。
		if other!=null and other.prominence()>=printout.prominence():
			printout.place(false)
			continue
		if other!=null:
			other.place(false)
		printout.place(true)
		dials[cell] = printout

## 删除已离场植物 [param id] 的索引。
func _forget(id: int) -> void:
	ghosts.erase(id)
	if is_instance_valid(crew):
		crew.memory.fatigue.erase(id)

## 使用 [param delta] 推进当前乐句；跨过的音头、攻击段和切换点都会被采样。
func advance(delta: float) -> void:
	if ending:
		return
	if is_instance_valid(overture) and overture.skipped:
		var tail := maxf(.0,span-time) # 提前进入首句，不对演出跳过的秒数补打伤害或补投小怪。
		total += tail
		time += tail
		reinforcement -= tail
		tower.cathedral.skipped += tail
		crew.acoustics.skip_aisle()
		_seated()
	if movement==Bird.Song.DAWN:
		delta /= maxf(1.,Engine.time_scale)
	total += delta
	if total>=.659 and not expanded:
		expanded = true
		# 拱廊盖满画面后、七条行轨借入三维空间前收走上一波的死亡残像，避免钟面透出时重现。
		crew.lower_curtain()
		crew.sanctuary.emit()
		response.bind(tower,crew.battle.camera_2d)
		halo.reframe(tower.aperture)
		crew.foreground.reframe(tower.aperture)
		bird.sun.bounds = tower.aperture
	if abyss>=.0:
		abyss += delta
	strain = maxf(.0,strain-438.*delta)
	field.advance(delta)
	reinforcement -= delta
	if reinforcement<=.0:
		_reinforce()
	var pointer := BattleEnvironmentLens.mouse_position(self) # 和手套、铲子、选卡共用的镜头逆变换。
	prior = time
	time += delta
	_play(pointer)
	if time>=span:
		time -= span
		prior = -.001
		_transition()
		_play(pointer)
	if is_instance_valid(overture) and time>=Opening.CUT:
		_seated()

## 补齐物理刻到显示帧之间的时长。这里只取样连续姿态，永不提前越过下一次命中或切换招式。
func _compose() -> void:
	if not is_instance_valid(eye) or is_queued_for_deletion():
		return
	var phase := Engine.get_physics_interpolation_fraction()*Engine.time_scale/float(Engine.physics_ticks_per_second) # 本次呈现距最近一刻的时间。
	if ending:
		crew.acoustics.temper(total,abyss,end_time)
		_depart(end_time+phase/maxf(.001,Engine.time_scale))
		return
	if not crew.battle.zombie_manager.is_game_running():
		response.clear()
		crew.acoustics.response.drift(.0,.0)
		return
	if movement==Bird.Song.DAWN:
		phase /= maxf(1.,Engine.time_scale)
	phase = clampf(phase,.0,maxf(span-time,.0))
	var moment := total+phase # 只供显示取用。
	var delta := clampf(moment-exposed,.0,.1) # 跳过钟廊时不积累被略过的角动量。
	exposed = moment
	var pose := time+phase # 一次招式内的局部时间。
	if is_instance_valid(overture):
		pose = minf(pose,Opening.CUT-.00001)
		overture.aim(pose,storm.source)
	var fall := _show_time()-tower.cathedral.failure if tower.cathedral.failure>=.0 else -1. # 降速与断索回响均取井壁经历的舞台秒。
	crew.acoustics.temper(moment,fall,-1.)
	var pointer := BattleEnvironmentLens.mouse_position(self) # 视线可以跟随渲染帧，命中仍取逻辑帧。
	var turn := _show_time()-tower.cathedral.turning # 时针先逆行，再扣回原齿，给快门留出收拢的时间。
	recoil = smoothstep(.0,.146,turn)*(1.-smoothstep(.634,1.124,turn))
	bird.oculus = tower.cathedral.window
	bird.borrowed = tower.cathedral.borrowed
	bird.conduct(moment,movement,pose,delta,pointer,fall,recoil)
	var well := tower.cathedral.window # 传动相位即掠过镜头的井筒横梁位置。
	var slip := maxf(.0,fall-1.57) # 解锁后才开始落井。
	crew.acoustics.response.drift(1.-exp(-slip/1.132),pow(.5+.5*cos(well.x),6.))
	var focus := (Halo.CENTER if bird.diving else bird.iris).lerp(halo.escapement,recoil) # 飞越时以印座接管焦点。
	response.expose(_show_time(),bird.tension,focus,tower.economical)
	_chimes(pose)
	if movement==Bird.Song.FLIGHT:
		halo.draft(bird,pose,moment)
	if shutter!=null:
		shutter.expose(pose if movement==Bird.Song.ZENITH and not tower.economical else .0)
	_place_dials()
	_foreground()
	storm.light(moment,bird.charge,bird.away)
	prisms.expose(moment,tower.lift.motion,tower.economical)
	halo.splitting = field.engrave(phase,tower.economical)
	halo.expose(bird,moment,recoil)
	# 登场时战斗时钟冻结，遮幕也会清空此前的底片。展开画幅或提前跳过后再为回溯取景。
	if expanded or not is_instance_valid(overture):
		negative.expose(_show_time(),crew.memory.now,halo.escapement)

## 过桥时才提交前景覆盖，末次被击败也要保持连续。
func _foreground() -> void:
	var travel := bird.proximity # 交叠的强度由前后景深决定。
	var drift := bird.shutter # 柔化高速掠过的最外侧羽梢。
	crew.foreground.plunge = Vector4(drift.x,drift.y,travel,bird.charge)
	if bird.diving and travel>.0:
		crew.acoustics.cross(bird.iris)

## [param pose] 来自动作内时间；即使钟响时领主阵亡，也让已经释放的钟臂自然回程。
func _chimes(pose: float) -> void:
	if movement!=Bird.Song.CHIME:
		return
	for i: int in range(bells.size()): # 主钟与次钟的落锤相隔一拍。
		if ending and time<.086+i:
			continue
		var age := pose-1.-i # 负数为正在拉近，正数为撞击后的回收。
		if ending and time<1.+i:
			age = time-1.-i-1.64*(pose-time)*(pose-time) # 尚未触壁的摆锤直接向上收走。
		bells[i].ring(age,bird.winter)

## [param target] 是当前鼠标位置；击发和播放只使用当前战局的时间。
func _play(target: Vector2) -> void:
	match movement:
		Bird.Song.DAWN:
			if _crossed(1.):
				# 第一拍已收起棋盘，窗瓣避开接管全场和调整视口大小的首帧。
				vault.prepare_window()
			if _crossed(3.11):
				crew.sound.emit(&"lock",Vector2(711.,184.))
			if _crossed(3.973):
				crew.sound.emit(&"numen",Vector2(711.,216.))
			if _crossed(Bird.LOAD):
				_strike(&"moor",bird.home,Vector2(-.217,1.),.365)
		Bird.Song.CHIME:
			if _crossed(.0):
				crew.sound.emit(&"summons",bird.home)
			for i: int in range(2): # 每声留下独立的十二秒钟影。
				if _crossed(.347+i):
					crew.sound.emit(&"bridle",bells[i].mouth)
				if _crossed(1.+i):
					field.chime(i,abyss>=.0)
					if not tower.economical:
						var cut := field.normals[i] # 以本次的真实分界取相交的表镜。
						prisms.part(Vector2(cut.x,cut.y),field.pivot,bells[i].mouth,total)
					_strike(&"bell_a" if i==0 else &"bell_b",bells[i].mouth,Vector2(1.-i*2.,.521))
		Bird.Song.FLIGHT:
			_fly()
		Bird.Song.ZENITH:
			_launch(Bird.VAULT_RETURN)
			if _crossed(Arch.SHEAR):
				_strike(&"break",Vector2(721.,151.),Vector2(-.176,1.))
			if shutter!=null and shutter.root.visible and not tower.economical:
				var gate := tower.aperture.position+tower.aperture.size*shutter.center # 井轴在承台坐标中的投影。
				if _crossed(Diaphragm.CLICK-.286):
					crew.sound.emit(&"ratchet",gate)
				if _crossed(Diaphragm.CLICK):
					_strike(&"shutter",gate,Vector2(.089,1.))
			vault.advance(time,bird.winter)
		Bird.Song.GLARE:
			if _crossed(.0):
				crew.sound.emit(&"gather",bird.home)
			if _crossed(.991):
				_strike(&"rays",bird.iris,Vector2(.153,1.))
			if time>=.991:
				crew.acoustics.sustain(time)
			_light(target)

## [param beat] 即使正好处在帧边界，也只敲响一次。
func _crossed(beat: float) -> bool:
	return prior<beat and time>=beat

## 结束主动技能，留出可种植的完整拍；失重后收紧间隙。
func _transition() -> void:
	visits.clear()
	halo.beams.fill(Vector4.ZERO)
	if movement==Bird.Song.ZENITH:
		vault.clear()
	elif movement==Bird.Song.CHIME:
		for bell: Bourdon in bells: # 高倍速时末帧也一定收回两副摆臂。
			bell.root.hide()
	if movement in FIRST:
		previous = movement
		movement = Bird.Song.REST
		span = (2. if abyss>=.0 else 4.)+ceilf(span)-span
		return
	if sequence.is_empty():
		sequence = FIRST.duplicate()
		sequence.shuffle()
		if sequence.front()==previous:
			sequence.append(sequence.pop_front())
	movement = sequence.pop_front()
	match movement:
		Bird.Song.CHIME:
			span = 3.5
		Bird.Song.FLIGHT:
			bird.chart(abyss>=.0)
			span = Bird.DEPART+bird.period*6.+1.74
			for i: int in range(6): # 每一掠允许一次独立命中。
				visits.append({})
		Bird.Song.ZENITH:
			vault.break_vault(abyss>=.0)
			if abyss>=.0 and not tower.economical and shutter==null:
				shutter = Diaphragm.new(tower.cathedral,bird.master,tower.output,tower.lift.surface)
			span = 6.5
		Bird.Song.GLARE:
			span = 6.
			_align()
			_summon(Kind.Z065Loom,0)
			_summon(Kind.Z065Loom,6)

## [param homeward] 是实际返航时刻，俯冲与撞碎穹顶走同一段蓄势、离座、止降。
func _launch(homeward: float) -> void:
	if _crossed(.0):
		crew.sound.emit(&"coil",bird.home)
	if _crossed(Bird.TAKEOFF):
		_strike(&"ascend",bird.home,Vector2(.196,1.))
	if _crossed(homeward+Bird.BRAKE):
		_strike(&"moor",bird.home,Vector2(-.416,1.))

## 一秒内的翼面匀速段仍很快。把两次投影之间的整条胶囊纳入碰撞，避免穿透植物。
func _fly() -> void:
	_launch(Bird.DEPART+6.*bird.period)
	for i: int in range(6): # 每一次的进入和离开时刻按起飞拍固定。
		var start := Bird.DEPART+bird.period*i # 进入画面。
		var a := clampf((prior-start)/bird.period,.0,1.) # 上一帧眼心的相位。
		var b := clampf((time-start)/bird.period,.0,1.) # 此帧眼心的相位。
		if a>=b:
			continue
		var wind := maxf(.023,.5-.311*Engine.time_scale/bird.period) # 风压峰比录音起音迟约三成秒。
		if a<wind and b>=wind:
			crew.sound.emit(&"wing",bird.path(i,b))
		if a<.474 and b>=.474:
			_strike(&"wake",bird.crosses[i],bird.axes[i],.766+i*.136)
		_sweep(i,bird.path(i,a),bird.path(i,b),85. if abyss>=.0 else 59.,false)

## 选取两条对穿的随机路径，其中一条纵向入射，确保两条都真正扫过场地。
func _align() -> void:
	for i: int in range(3): # 每束光独立记账。
		visits.append({})
	ribbons.clear()
	last.clear()
	var x := randf_range(369.,993.) # 纵向光路径。
	var y := randf_range(334.,597.) # 横向光路径。
	ribbons.append(Vector4(x,193.,1346.-x,731.) if randf()<.5 else Vector4(x,731.,1346.-x,193.))
	ribbons.append(Vector4(1156.,y,213.,922.-y) if randf()<.5 else Vector4(213.,y,1156.,922.-y))

## 三束光在 1 至 5 秒间持续工作；第三束严格追随 [param target]，不会在场外强制吸到植物上。
func _light(target: Vector2) -> void:
	var u := clampf((time-1.)*.25,.0,1.) # 四秒跟踪。
	if prior>=5.:
		var closing := .426*(1.-smoothstep(5.,5.172,time)) # 停在最后的落点收束，余光不会延长扫击。
		for i: int in range(3): # 跟踪光也不再追逐指针。
			halo.beams[i].w = closing
		return
	if time<1.:
		halo.beams.fill(Vector4.ZERO)
		return
	var strength := .426+.598*smoothstep(.0,.047,u)*(1.-smoothstep(.927,1.,u)) # 点亮与熄灭时平滑收束。
	for i: int in range(3): # 两枚游动的大盘和跟随鼠标的小盘。
		var at := target.clamp(Vector2(-133.,-132.),Vector2(1555.,932.)) # 在视窗外停留不会触发跨屏扫射。
		if i<2:
			var rail := ribbons[i] # 沿棱镜折出的两条斜线。
			at = Vector2(rail.x,rail.y).lerp(Vector2(rail.z,rail.w),u)
			at[i] += 113.*sin(PI*u*2.)*(1. if i==0 else -1.)
		var radius := (53. if i<2 else 43.)*(1.269 if abyss>=.0 else 1.) # 失重时孔径扩大。
		if last.size()<=i:
			last.append(at)
		_sweep(i,last[i],at,radius,true)
		last[i] = at
		halo.beams[i] = Vector4(at.x,at.y,radius,strength)

## 在 [param a] 至 [param b] 的实际行程上按 [param radius] 判定第 [param i] 次攻击。
## [param projected] 为真时使用光斑的透视椭圆，俯冲则使用植物的胸口高度。
func _sweep(i: int,a: Vector2,b: Vector2,radius: float,projected: bool) -> void:
	var metric := Vector2(1.,1.237 if projected else 1.) # 同步镜面着色器使用的纵向压缩。
	var seen := visits[i] # 持续接触只记一次。
	for id: int in crew.actors: # 不影响僵尸的个人动作时钟。
		if seen.has(id):
			continue
		var p := instance_from_id(id) as Plant000Base # 休眠与移植仍沿用真实植株。
		if not crew.memory.living(p) or not is_instance_valid(p.plant_cell):
			continue
		var point := (Crew.foot(p.plant_cell)-Vector2(.0,.0 if projected else 32.))*metric # 退到台上的投影。
		var near := b*metric if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(point,a*metric,b*metric) # 亚帧命中。
		if near.distance_squared_to(point)>radius*radius:
			continue
		seen[id] = true
		_spend(p,1)

## 普通增援按袋轮换，失速后会在另一行再出现一个发条。
func _reinforce() -> void:
	if workers.is_empty():
		workers = ADDS.duplicate()
		workers.shuffle()
	var lane := randi_range(0,6) # 上下两端留给大蜘蛛的同时仍可被小怪经过。
	_summon(workers.pop_front(),lane)
	if abyss>=.0 and randf()<.462:
		_summon(Kind.Z061Mainspring,(lane+3)%7)
	reinforcement += 2.625 if abyss>=.0 else 3.757

## 让 [param species] 走原生技能入场通道，从 [param lane] 出现，不提前推进波次。
func _summon(species: CharacterRegistry.ZombieType,lane: int) -> void:
	var manager := crew.battle.zombie_manager # 会复用本局的场上容量与下发规则。
	var tier := eye.encounter_summon_tier(&"") # 由正式首领遭遇配置指定。
	if eye.admits_skill_summon(manager,species,tier):
		manager.create_skill_zombie(species,lane,1263.+randf_range(1.,58.),tier,null,Callable(),eye.summon_spawn_parameters())

## 停止伤害和调速，释放尚未撞击的悬石。画面留给数秒后的奖杯。
func finish() -> void:
	if ending:
		return
	ending = true
	terminal_load = bird.tension
	tower.cathedral.absolution = _show_time()
	response.coast(tower.cathedral.absolution)
	tower.lift.motion.disengage()
	tower.resonator.still()
	_cancel()
	crew.sound.emit(&"silence",bird.home)

## 结算 [param elapsed] 秒的退场，击杀后世界不再受回拨或跟踪影响。
func requiem(elapsed: float) -> void:
	end_time = elapsed
	if not silent and elapsed>=1.975:
		silent = true
		_strike(&"finale",bird.iris,Vector2(-.067,.992))

## [param elapsed] 为当前帧距终局的时长。以连续姿态呈现最后一次闭眼。
func _depart(elapsed: float) -> void:
	storm.light(total+elapsed,bird.charge,bird.away,smoothstep(3.281,CODA,elapsed))
	var axis := tower.aperture.position+tower.aperture.size*storm.source # 获得塔底光心在交互相机中的真实位置。
	bird.oculus = tower.cathedral.window
	bird.dissolve(total+elapsed,elapsed,axis)
	prisms.expose(total+elapsed,tower.lift.motion,tower.economical)
	var stillness := smoothstep(1.073,1.886,elapsed)*(1.-smoothstep(1.966,2.127,elapsed)) # 末声前的停摆。
	var fading := 1.-smoothstep(.0,.271,elapsed) # 由持光到退场，焦距不回跳。
	var focus := bird.iris.lerp(halo.escapement,recoil*fading) # 回溯中止时，从上一处汇聚点退回瞳心。
	response.expose(_show_time(),terminal_load*fading+Vector3(stillness,.0,.0),focus,tower.economical)
	if movement==Bird.Song.CHIME:
		_chimes(time+elapsed)
	elif movement==Bird.Song.FLIGHT:
		halo.draft(bird,time+elapsed,total+elapsed,elapsed)
	elif movement==Bird.Song.ZENITH:
		vault.withdraw(time,elapsed,bird.winter,axis)
		if shutter!=null:
			# 断拱后靠惯性通过井筒。击败前若还没有撞碎穹顶，机件随拱肋一起退回。
			var coast := vault.coast_time(elapsed) # 与失去支撑的拱肋共同减去倍速增加的惯性。
			var passage := time+coast if time>=Arch.SHEAR else time-1.9*coast*coast # 与拱心石同向。
			shutter.expose(passage if not tower.economical else .0,time)
	elif afterglow>.0:
		for i: int in range(halo.beams.size()): # 三束光在停表时刻的位置变暗。
			halo.beams[i].w = afterglow*fading
	_foreground()
	halo.expose(bird,total+elapsed,.0,.276*exp(-6.133*absf(elapsed-1.975)),elapsed)

## 所有退出途径均回收速度源和近景照明。
func _cancel() -> void:
	if is_instance_valid(crew) and is_instance_valid(crew.foreground):
		crew.foreground.plunge = Vector4.ZERO
	_seated()
	field.release()
	if negative!=null:
		negative.clear()
	if is_instance_valid(prisms):
		prisms.cancel()
	if is_instance_valid(halo):
		halo.splitting = false
		if ending and movement==Bird.Song.GLARE:
			afterglow = halo.beams[0].w
		else:
			halo.beams.fill(Vector4.ZERO)
	bird.shadow = Vector4.ZERO
	if ending and movement==Bird.Song.ZENITH:
		vault.suspend()
	else:
		vault.clear()
	for ghost: Spent in ghosts.values(): # 场景退出时部分植物已先行析构。
		if is_instance_valid(ghost) and not ghost.is_queued_for_deletion():
			ghost.clear()
	ghosts.clear()
	dials.clear()
	if is_instance_valid(crew):
		crew.memory.fatigue.clear()

## 跟随原生首领注销，非正常退出也不遗留立体几何。
func dispose() -> void:
	response.release()
	if not ending:
		_cancel()
	if is_instance_valid(halo):
		halo.remove()
	storm.clear()
	if is_instance_valid(prisms):
		prisms.queue_free()
	for bell: Bourdon in bells: # 摆臂挂在甲板后梁，与战斗 HUD 的释放顺序无关。
		if is_instance_valid(bell.root):
			bell.root.queue_free()
	bells.clear()
	if is_instance_valid(vault.root):
		vault.root.queue_free()
	if shutter!=null and is_instance_valid(shutter.root):
		shutter.dim()
		shutter.root.queue_free()
	if is_instance_valid(bird.root):
		bird.root.queue_free()
