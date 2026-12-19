## 苍穹公爵的正式战斗时序，驱动发令技能及独立的二阶段俯冲。纯视觉预览不创建本节点。
extends Node

## [param skill] 标识已经交付的技能，[param spawned] 是本次登记的敌人或弹体数。
signal skill_committed(skill: StringName, spawned: int)
## 在公爵消失后，用开场领机再次掩护援军部署。
signal phase_opening_started
## 开场领机完全离开画幅后，允许玩家第一次看到红色素材。
signal phase_arrival_preparing

## 顺序用于独立抽取四个技能，技能播放机仅接收已有动作名。
const SKILLS: Array[StringName] = [&"assault", &"support", &"crash", &"fire_now"]
## 入场和两个打击计划向前指，支援及即刻开火使用指天动作。
const GESTURE := {
	&"opening": &"command", &"assault": &"command", &"support": &"sky_order",
	&"crash": &"command", &"fire_now": &"sky_order", &"phase_shift": &"command",
}
## 两阶段从上一次出招开始计算的有效战斗秒。
const PHASE_ONE_INTERVAL := 7.0
const PHASE_TWO_INTERVAL := 6.0
## 二阶段每次号令覆盖现有与窗口内入场的友军。
const ALLY_IMMUNITY_SECONDS := 2.5
## 全面进攻四波数量，总计十架。
const ASSAULT_COUNT: Array[int] = [3, 3, 2, 2]
## 二阶段增加的两架分别补进第三、四波。
const ASSAULT_COUNT_PHASE_TWO: Array[int] = [3, 3, 3, 3]
## 全面进攻在号令关键帧后错开的战斗秒数。
const ASSAULT_WAVE_SECONDS := 0.62
## 仲裁者的机尾和暂时的进场位移在脚点右侧占据的预备宽度，单位为世界像素。
const OPENING_HULL_MARGIN := Vector2(275.0, 0.0)
## 正常导弹、俯冲和定点召唤使用各自的真实战斗入口。
const Barrage := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_turret_barrage.gd")
const CrashWave := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_crash_wave.gd")
const AirSpawns := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_air_spawns.gd")
## 逻辑和近景领机共用同一条扫过各列的曲线。
const OpeningPass := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_opening_pass.gd")
## 开场依次等待传送和入场攻击，之后进入周期行动。
enum State {
	ARRIVAL_REQUEST, ARRIVAL, OPENING_REQUEST, OPENING, ACTIVE,
	PHASE_COMMAND, PHASE_DEPARTURE_REQUEST, PHASE_DEPARTURE, PHASE_OPENING,
	PHASE_ARRIVAL_REQUEST, PHASE_ARRIVAL, STOPPED,
}

## 所属真实战场与当前 Boss。
var _game: MainGameManager
## 保留生命、阶段和伤害来源；动作由现有素材播放器提交。
var _duke: ZB000Base
## 播放一次所给动画，返回是否就绪并接纳。
var _play: Callable
## 防止阶段或轮次重开后提交旧动作。
var _round: int
## 当前冒险阶段，普通预览或原版战场为空。
var _phase: StagePhaseDefinition
## 区分开场、常态和不可继续的演出。
var _state := State.STOPPED
## 上一个视觉信号是否已回到待机。
var _idle := false
## 当前已预约的技能名称，空值表示不存在待执行技能。
var _skill: StringName = &""
## 当前技能已在动作中的触发帧交付，避免重复通知执行两次。
var _issued := false
## 本战局推进的时间轴，暂停时冻结。
var _clock := 0.0
## 最近实际开始一次周期动作的时刻；入场后从此等候第一次技能。
var _last_cast := 0.0
## 全面进攻将要发射的波次序号，-1 表示没有等候编队。
var _wave_index := -1
## 全面进攻下一波实际生成的时间。
var _next_wave := 0.0
## 定时单机出动间隔，单位为战斗秒，零为停用。
var _periodic_crash_interval := 0.0
## 二阶段下一架单机的出动时间，无穷表示尚未排定。
var _next_periodic_crash := INF
## 领机当前还未越过的合法开场落位，从右到左。
var _opening_targets: Array[PlantCell] = []
## 入场发令的战斗时刻，按实际经过列位置决定后续仲裁者。
var _opening_started: float
## 炮弹、飞机及已部署的仲裁者计数；整批交付只报一次结果。
var _opening_count: int
## 首次入场与半血时的开场齐射分别报告。
var _opening_report: StringName = &""
## 半血锁在动作边界交接，不打断已经发出的编队。
var _phase_shift_pending := false
## 后续友军只继承从号令关键帧算起的剩余无敌。
var _immune_until := 0.0
## 动作独立抽取，棋盘候选数及粒子不会扰动此随机流。
var _action_rng := RandomNumberGenerator.new()
## 本场召唤位置及齐射目标使用本地随机流。
var _spawn_rng := RandomNumberGenerator.new()


## 令 [param duke] 在 [param game] 以 [param play] 启动技能。
## [param resumed] 的读档实例回到正常轮转，不重复生成整支开场军团。
func start(game: MainGameManager, duke: ZB000Base, play: Callable, resumed: bool) -> void:
	_game = game
	_duke = duke
	_play = play
	_round = game.curr_game_round
	_phase = AdventureSession.get_active_phase(game.game_para)
	_action_rng.randomize()
	_spawn_rng.randomize()
	game.zombie_manager.signal_zombie_created.connect(_protect_new_ally)
	_state = State.ACTIVE if resumed else State.ARRIVAL_REQUEST
	_periodic_crash_interval = duke.skill_float("phase_two_crash_interval", 0.0)
	if _periodic_crash_interval > 0.0:
		duke.signal_boss_phase_changed.connect(_schedule_periodic_crash)
		_schedule_periodic_crash(duke.boss_phase)
	set_process(true)
	if resumed:
		_idle = true
	else:
		_request_arrival()


## 翻回新游戏、失败、死亡和正常退场都取消本体尚未发令的后续批次。
func stop() -> void:
	_state = State.STOPPED
	_skill = &""
	_wave_index = -1
	_next_periodic_crash = INF
	_opening_targets.clear()
	_immune_until = 0.0
	set_process(false)


## 在 [param delta] 推进动作间隔和分批编队，实际时间随战斗暂停和倍速。
func _process(delta: float) -> void:
	if not _active():
		stop()
		return
	_clock += delta
	if _clock >= _next_periodic_crash:
		_next_periodic_crash += _periodic_crash_interval # 保持二阶段起点的节拍，避免逐次累积帧偏差。
		var spawned: int = CrashWave.launch(_game, 1, _duke, _spawn_rng, false) # 单架沿原俯冲轨迹结算。
		skill_committed.emit(&"periodic_crash", spawned)
	if not _opening_targets.is_empty():
		_advance_opening()
	if _wave_index >= 0 and _clock >= _next_wave:
		_send_assault_wave()
	if _state == State.ARRIVAL_REQUEST:
		_request_arrival()
	elif _state == State.OPENING_REQUEST and _idle and _request(&"opening"):
		_state = State.OPENING
	elif _state == State.PHASE_DEPARTURE_REQUEST and _play.call(&"teleport_out"):
		_state = State.PHASE_DEPARTURE
	elif _state == State.PHASE_OPENING and _opening_targets.is_empty() \
			and _clock - _opening_started >= OpeningPass.START_DELAY + OpeningPass.CROSS_SECONDS:
		_state = State.PHASE_ARRIVAL_REQUEST
		phase_arrival_preparing.emit()
	elif _state == State.PHASE_ARRIVAL_REQUEST and _play.call(&"teleport_in"):
		_state = State.PHASE_ARRIVAL
	elif _state == State.ACTIVE and _idle and _skill.is_empty() and _wave_index < 0:
		if _phase_shift_pending:
			if _request(&"phase_shift"):
				_state = State.PHASE_COMMAND
		elif _clock - _last_cast >= _duke.skill_float("phase_two_interval" if _duke.boss_phase>=2 else "interval",interval(_duke.boss_phase)):
			_request(SKILLS[_action_rng.randi_range(0, SKILLS.size() - 1)])


## [param phase] 正式提交红色形态时，从当前战斗秒开始等待第一架。
func _schedule_periodic_crash(phase: int) -> void:
	if phase >= 2:
		_next_periodic_crash = _clock + _periodic_crash_interval


## 在正式遭遇排队半血转场。返回 false 时由公爵按展示或读档规则切换外观。
func queue_phase_shift() -> bool:
	if not _active():
		return false
	_phase_shift_pending = true
	return true


## 返回 [param phase] 的实战动作间隔，供图鉴与行动时钟共用。
static func interval(phase: int) -> float:
	return PHASE_TWO_INTERVAL if phase >= 2 else PHASE_ONE_INTERVAL


## 返回当前已接纳的实战技能。共用同一指势的动作可按技能播放各自的场景演出。
func presentation_skill() -> StringName:
	return _skill


## 首帧优先入场，后续等待播放器装配就绪。
func _request_arrival() -> void:
	if _play.call(&"teleport_in"):
		_state = State.ARRIVAL


## 请求 [param skill] 对应的原动作，只有接纳时登记。
func _request(skill: StringName) -> bool:
	if not _play.call(GESTURE[skill]):
		return false
	_skill = skill
	_issued = false
	return true


## [param action] 进入真实起手时重置周期。素材异步加载时间不代替技能动作。
func on_action_started(action: StringName) -> void:
	_idle = action == &"idle"
	if _state == State.ACTIVE and not _skill.is_empty() and GESTURE[_skill] == action:
		_last_cast = _clock


## 在 [param action] 的实战指势处一次性触发技能。
func on_action_cue(action: StringName) -> void:
	if not _active() or _issued or _skill.is_empty() or GESTURE[_skill] != action:
		return
	_issued = true
	var count := 0 # 包括成功登记的僵尸及真实导弹。
	var strong: bool = _duke.boss_phase >= 2 # 转阶段召唤在红色公爵显形前发生。
	var tier: StringName = _duke.encounter_summon_tier(&"") # 默认保留各飞行兵种的基础配置。
	if strong and _skill in SKILLS:
		_begin_ally_immunity()
	match _skill:
		&"opening":
			_begin_opening(false)
			return
		&"assault":
			_wave_index = 0
			_send_assault_wave()
			return # 四波分别在实际生成时发出信号。
		&"support":
			count += Barrage.launch(_game,_duke.skill_int("missiles",12 if strong else 10),_duke,_spawn_rng,true)
			count += AirSpawns.transports(_game,_duke)
		&"crash":
			count += CrashWave.launch(_game,_duke.skill_int("crashes",16 if strong else 8),_duke,_spawn_rng)
		&"fire_now":
			count += AirSpawns.fire_now(_game, _duke, _spawn_rng, tier, strong)
		&"phase_shift":
			return # 这次发令只做转场起手。
	skill_committed.emit(_skill, count)


## [param phase_reinforcements] 为真时在离场后重演入场，并额外调入各路炮塔。
func _begin_opening(phase_reinforcements: bool) -> void:
	var tier: StringName = _duke.encounter_summon_tier(&"") # 每种援军沿用正式遭遇等阶。
	_opening_started = _clock
	_opening_report = &"phase_reinforcements" if phase_reinforcements else &"opening"
	_opening_targets = AirSpawns.opening_arbiter_cells(_game, _spawn_rng)
	_opening_targets.resize(mini(_opening_targets.size(),_duke.skill_int("opening_arbiters",_opening_targets.size())))
	if phase_reinforcements:
		phase_opening_started.emit()
	_opening_count = AirSpawns.opening_fighters(_game,tier,_duke)
	_opening_count += Barrage.launch(_game,_duke.skill_int("missiles",8),_duke,_spawn_rng)
	if phase_reinforcements:
		_opening_count += AirSpawns.turrets(_game,tier,_duke)
	if _opening_targets.is_empty():
		skill_committed.emit(_opening_report, _opening_count)


## 在近景领机的揭示边缘抵达前预备各列机身，按右到左提交目标格。
func _advance_opening() -> void:
	var viewport: Viewport = _game.get_viewport() # 世界棋盘与近景效果共用此画幅。
	var view_from_world: Transform2D = viewport.get_global_canvas_transform() * viewport.get_canvas_transform() # 包含镜头变化。
	var elapsed: float = _clock - _opening_started # 使用有效战斗时间，暂停时机身和出怪一起停住。
	var staging_x: float = OpeningPass.staging_x(viewport.get_visible_rect(), elapsed) # 留出完整机身在遮挡下入树的距离。
	var complete: bool = elapsed >= OpeningPass.START_DELAY + OpeningPass.CROSS_SECONDS # 极端裁切时仍交付边缘列的合法仲裁者。
	var tier: StringName = _duke.encounter_summon_tier(&"") # 与同一开场批的战斗机等阶一致。
	while not _opening_targets.is_empty():
		var target: PlantCell = _opening_targets.front() # 从最右边仍在等待的落位开始。
		if not is_instance_valid(target) or target.is_queued_for_deletion() \
				or _game.board.cell_by_id(target.cell_id) != target or not target.is_visible_in_tree():
			_opening_targets.pop_front()
			continue
		var right_edge: Vector2 = target.get_global_rect().get_center() + OPENING_HULL_MARGIN # 机尾早于中心脚点经过领机剪影。
		if not complete and staging_x > (view_from_world * right_edge).x:
			return
		_opening_targets.pop_front()
		_opening_count += int(AirSpawns.deploy_opening_arbiter(_game,target,tier,_duke))
	skill_committed.emit(_opening_report, _opening_count)


## [param action] 结束传送后等候开场命令；开场命令结束才进入 7 秒轮转。
func on_action_finished(action: StringName) -> void:
	if action == &"teleport_in":
		if _state == State.ARRIVAL:
			_state = State.OPENING_REQUEST
		elif _state == State.PHASE_ARRIVAL:
			_phase_shift_pending = false
			_state = State.ACTIVE
			_last_cast = _clock
	elif action == &"teleport_out" and _state == State.PHASE_DEPARTURE:
		_state = State.PHASE_OPENING
		_begin_opening(true)
	if not _skill.is_empty() and GESTURE[_skill] == action:
		_skill = &""
		if _state == State.OPENING:
			_state = State.ACTIVE
			_last_cast = _clock
		elif _state == State.PHASE_COMMAND:
			_state = State.PHASE_DEPARTURE_REQUEST


## 派出当前一批编队。下一批即使已收手也在本体存活和场地有效时继续。
func _send_assault_wave() -> void:
	var index: int = _wave_index # 每一波允许出生的列奇偶及数量。
	var tier: StringName = _duke.encounter_summon_tier(&"") # 继承当前遭遇的等阶。
	var strong: bool = _duke.boss_phase >= 2 # 已接受的完整编队使用同一阶段。
	var distribution: Array[int] = ASSAULT_COUNT_PHASE_TWO if strong else ASSAULT_COUNT
	if _duke.encounter_tuning!=null:
		distribution=[]
		var total: int=_duke.skill_int("assault",10)
		for wave: int in mini(4,total):
			distribution.append(total/mini(4,total)+int(wave<total%mini(4,total)))
	var count: int = AirSpawns.fighters(_game,index%2,distribution[index],_spawn_rng,tier,_duke) # 偶、奇、偶、奇。
	_wave_index = index + 1 if index + 1 < distribution.size() else -1
	_next_wave = _clock + ASSAULT_WAVE_SECONDS
	skill_committed.emit(&"assault", count)
	if strong and _wave_index == -1 and _active():
		skill_committed.emit(&"assault_turrets", AirSpawns.turrets(_game,tier,_duke))


## 战斗时钟以本次发令为准，来源与角色自带的无敌时间独立叠加。
func _begin_ally_immunity() -> void:
	_immune_until = _clock + _duke.skill_float("immunity",ALLY_IMMUNITY_SECONDS)
	for ally: Zombie000Base in _game.zombie_manager.all_zombies_1d: # 被魅惑、死亡者由共用增益入口筛除。
		_protect_new_ally(ally)
	for ally: ZB000Base in _game.zombie_manager.get_living_bosses(): # 公爵是赋予无敌的一方。
		if ally != _duke:
			AdventureZombieTimedCombatBuff.grant_immunity(ally,_duke.skill_float("immunity",ALLY_IMMUNITY_SECONDS))


## [param ally] 补领当前军令尚未消耗的无敌秒数。
func _protect_new_ally(ally: Zombie000Base) -> void:
	if _clock < _immune_until and _active():
		AdventureZombieTimedCombatBuff.grant_immunity(ally, _immune_until - _clock)


## 判定本体和场地是否仍能结算真实技能。
func _active() -> bool:
	return _state != State.STOPPED and is_instance_valid(_duke) and not _duke.is_death \
		and not _duke.is_queued_for_deletion() \
		and AdventureZombieTierAbility.battle_context_active(_game, _round, _phase)
