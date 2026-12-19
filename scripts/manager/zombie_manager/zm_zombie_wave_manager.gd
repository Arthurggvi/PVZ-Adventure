extends Node
## 僵尸波次管理器
class_name ZombieWaveManager

#region 波次管理器参数
## 是否有墓碑,即墓碑是否生成僵尸
var is_have_tombston := false
## 一轮游戏最大波次
var max_wave_one_round :int
#endregion

## 波次刷新管理器
@onready var zombie_wave_refresh_manager: ZombieWaveRefreshManager = $ZombieWaveRefreshManager
## 波次创建管理器
@onready var zombie_wave_create_manager: ZombieWaveCreateManager = $ZombieWaveCreateManager
## 所属关卡的僵尸管理器；延迟流程只查询本关卡的战斗阶段。
@onready var zombie_manager: ZombieManager = %ZombieManager
## 每秒进度条更新计时器
@onready var every_wave_progress_timer: Timer = $EveryWaveProgressTimer

## 关卡进度条
@onready var flag_progress_bar: FlagProgressBar = %FlagProgressBar
## 大波时文字提醒
@onready var ui_remind_word: UIRemindWord = %UIRemindWord

## 大波僵尸时墓碑生产的僵尸类型
@export var zombie_type_candidate_tombstone :Array[CharacterRegistry.ZombieType] = [CharacterRegistry.ZombieType.Z001Norm]

## 当前波次类型
enum E_WaveType{
	Norm,		## 普通波
	FlagFront,	## 旗前波
	Flag,		## 旗帜波
	Final,		## 最后一波
}
## 当前波次分类，决定提前刷新条件及大波额外生成内容。
var curr_wave_type:E_WaveType
## 最大波次(多轮游戏时更新最大波次)
var max_wave :int
## 当前波次
var curr_wave := -1
## 各行最后一次启动车辆时已开始的自然波数，键为零起始行号；离开本轮时清空。
var _mower_started_wave_counts: Dictionary[int, int] = {}
## 每波进度条所占大小
var progress_bar_segment_every_wave:float
## 每段根据当前波次时间，每秒多长
var progress_bar_segment_mini_every_sec:float
## 每次停止或切轮递增；等待中的旧波流程不能在下一轮重新进入战斗后恢复。
var _refresh_generation: int = 0
## 冒险波次分帧生成期间，暂不接受同一波次的重复推进或判定清波。
var _spawning_wave := false
## 同一战斗最多显示一个援军旗帜波提示，防止重复请求叠加红字。
var _support_flag_wave_pending: bool = false
## 共同挂起自然波次的来源；默认来源保留既有 Boss 契约。
var _advancement_sources: Dictionary[StringName, bool] = {}
## 开场保护与墓碑出怪的自然等待，和常规刷新一起暂停。
var _natural_wait_timers: Array[Timer] = []
## 通知波次预警后的等待可以重查当前刷新代数。
signal _advancement_unblocked
## 是否至少有一个来源挂起自然波次。
var is_advancement_suspended := false
## 已经到点但须等待解除暂停或遭遇结算的下一波。
var _pending_advancement := false
var _before_wave_signalled: int = -1
var _last_refresh_request: int = -1
signal adventure_battle_started
signal adventure_wave_before(wave_number: int)
signal adventure_wave_started(wave_number: int)

## 用 [param source] 挂起自然波次；默认代表 Boss 遭遇，重复登记同一来源安全。
func suspend_advancement(source: StringName = &"boss") -> void:
	_advancement_sources[source] = true
	if is_advancement_suspended:
		return
	is_advancement_suspended = true
	every_wave_progress_timer.paused = true
	zombie_wave_refresh_manager.suspend_refresh()
	for timer: Timer in _natural_wait_timers: # 保留每个自然等待的剩余时间。
		timer.paused = true

## 仅撤销 [param source]，最后一个来源退出时恢复计时与待推进波次。
func resume_advancement(source: StringName = &"boss") -> void:
	if not _advancement_sources.erase(source) or not _advancement_sources.is_empty():
		return
	is_advancement_suspended = false
	every_wave_progress_timer.paused = false
	zombie_wave_refresh_manager.resume_refresh()
	for timer: Timer in _natural_wait_timers: # 接续开场保护及墓碑出怪等待。
		timer.paused = false
	_advancement_unblocked.emit()
	if _pending_advancement:
		_resume_pending_wave.call_deferred(_refresh_generation)

## [param generation] 必须仍在当前阶段；恢复前若再次暂停，保留待发波次。
func _resume_pending_wave(generation: int) -> void:
	if _pending_advancement and _is_wave_refresh_current(generation) and not is_advancement_suspended:
		_pending_advancement = false
		start_next_wave()

## 波次刷新信号,给zombie_manager,删除魅惑僵尸，更新是否为最后一波
signal signal_wave_refresh(is_end_wave:bool)


func _ready() -> void:
	## 刷新波次信号
	zombie_wave_refresh_manager.signal_refresh.connect(_on_refresh_requested)
	## 新波次自然刷新时间
	zombie_wave_refresh_manager.signal_norm_time.connect(update_progress_bar_segment_mini_every_sec)

## 所有计时回调统一经有身份的请求入口；一个刷新代数只能推进一次。
func _on_refresh_requested(generation: int) -> void:
	if generation == _last_refresh_request or \
			not zombie_wave_refresh_manager.is_current_refresh_request(generation):
		return
	_last_refresh_request = generation
	start_next_wave()

## 初始化波次管理器
func init_zombie_wave_manager(game_para:ResourceLevelData):
	_advancement_sources.clear()
	is_advancement_suspended = false
	_pending_advancement = false
	_before_wave_signalled = -1
	_last_refresh_request = -1
	_mower_started_wave_counts.clear()
	every_wave_progress_timer.paused = false
	is_have_tombston = game_para.is_have_tombston
	max_wave_one_round = game_para.max_wave
	## 如果存在存档
	if game_para.save_game_data_main_game:
		curr_wave = game_para.save_game_data_main_game.curr_wave
		max_wave = game_para.save_game_data_main_game.curr_max_wave
	else:
		curr_wave = -1
		max_wave = game_para.max_wave

	zombie_wave_create_manager.init_zombie_wave_create_manager(game_para)
	var profile: WaveProfile = zombie_wave_create_manager.adventure_wave_profile
	if profile != null:
		flag_progress_bar.init_flag_from_adventure_profile(profile)
	else:
		flag_progress_bar.init_flag_from_wave(max_wave_one_round)
	progress_bar_segment_every_wave = 100.0 / (max_wave_one_round - 1)
	# 冒险事件由 MainGameManager 持有；波次管理器只负责发出波次事件。

## 切换下一轮波次并取消旧轮等待；[param finish_current_round] 表示本轮实际由 Boss 条件结束。
## 仅实际 Boss 提前胜利时跳过未生成波次，先推进到原末波，再扩大下一轮的波次上界。
func start_next_game_zombie_wave_mananger_update(finish_current_round: bool = false):
	stop_wave_refresh()
	if finish_current_round:
		curr_wave = max_wave - 1
	max_wave += max_wave_one_round
	flag_progress_bar.start_next_game_flag_progress_bar_update()
	flag_progress_bar.visible = false
	zombie_wave_create_manager.update_zombie_refresh_types()

## 计算当前进度并更新进度条
func set_progress_bar(curr_flag:int=-1):
	var curr_progress = curr_wave % max_wave_one_round * progress_bar_segment_every_wave
	flag_progress_bar.set_progress(curr_progress, curr_flag, curr_wave % max_wave_one_round + 1, max_wave_one_round)

## 仅冒险阶段的独立波次重初始化；取消全部旧计时与 await 后重置波次编号。
## 新阶段可拥有与普通阶段完全不同的波数及波段配置。
func begin_adventure_phase(profile: WaveProfile) -> void:
	assert(profile != null and profile.wave_count >= 2)
	stop_wave_refresh()
	zombie_wave_create_manager.begin_adventure_phase(profile)
	curr_wave = -1
	max_wave_one_round = profile.wave_count
	max_wave = profile.wave_count
	_last_refresh_request = -1
	_before_wave_signalled = -1
	curr_wave_type = E_WaveType.Norm
	flag_progress_bar.init_flag_from_adventure_profile(profile)
	flag_progress_bar.visible = false
	progress_bar_segment_every_wave = 100.0 / (profile.wave_count - 1)
	progress_bar_segment_mini_every_sec = 0.0

## 返回当前阶段是否启用初代 PC 冒险模式的出怪节奏。
func uses_classic_spawn_timing() -> bool:
	var profile: WaveProfile = zombie_wave_create_manager.adventure_wave_profile # 当前生效的阶段配置。
	return profile != null and profile.use_classic_spawn_timing

## 等待首波保护后开始第一波并启动进度计时；关卡已结束或阶段切换时不启动。
func start_first_wave():
	var refresh_generation: int = _refresh_generation # 首波保护与进度计时都只属于当前阶段。
	var profile: WaveProfile = zombie_wave_create_manager.adventure_wave_profile # 本次开波使用的阶段配置。
	if profile != null and profile.use_classic_spawn_timing and profile.classic_opening_protection:
		await wait_for_natural_spawn(profile.classic_opening_seconds)
	if not _is_wave_refresh_current(refresh_generation):
		return
	if profile != null:
		adventure_battle_started.emit()
	if not _is_wave_refresh_current(refresh_generation):
		return
	start_next_wave()
	# 第一波生成期间若停止或切轮，不再重启旧轮进度计时器。
	if not _is_wave_refresh_current(refresh_generation):
		return
	every_wave_progress_timer.start()
	every_wave_progress_timer.paused = is_advancement_suspended
	flag_progress_bar.visible = true

## 停止自然波次与进度计时并失效旧轮等待；下一轮进入战斗也不会恢复旧波流程。
func stop_wave_refresh() -> void:
	if is_instance_valid(zombie_manager) and is_instance_valid(zombie_manager.periodic_updates):
		zombie_manager.periodic_updates.cancel_wave_appearance()
	_refresh_generation += 1
	_spawning_wave = false
	_mower_started_wave_counts.clear()
	_advancement_sources.clear()
	is_advancement_suspended = false
	_pending_advancement = false
	every_wave_progress_timer.paused = false
	every_wave_progress_timer.stop()
	zombie_wave_refresh_manager.stop_refresh()
	for timer: Timer in _natural_wait_timers.duplicate(): # 唤醒旧协程，由代数检查丢弃出怪动作。
		timer.stop()
		timer.timeout.emit()
	_advancement_unblocked.emit()

## 等待 [param seconds] 个未被挂起的自然波次秒数；取消或旧阶段返回 false。
func wait_for_natural_spawn(seconds: float) -> bool:
	var generation: int = _refresh_generation
	if not _is_wave_refresh_current(generation):
		return false
	var timer := Timer.new() # 正式波次管理器持有的单次自然等待。
	timer.one_shot = true
	add_child(timer)
	_natural_wait_timers.append(timer)
	timer.paused = is_advancement_suspended
	timer.start(maxf(seconds, 0.00001)) # Timer.start(0) 会沿用默认时长，零延迟应在下一有效步完成。
	await timer.timeout
	_natural_wait_timers.erase(timer)
	timer.queue_free()
	return _is_wave_refresh_current(generation)

## 返回 [param refresh_generation] 是否仍属于当前刷新流程，且所属关卡仍处于正式战斗。
func _is_wave_refresh_current(refresh_generation: int) -> bool:
	return refresh_generation == _refresh_generation and zombie_manager.is_game_running()

## 返回 [param wave_number] 对应的一起始波次是否还有计划内的僵尸未生成。
func is_wave_spawning(wave_number: int) -> bool:
	return _spawning_wave and wave_number == curr_wave + 1

## [param generation] 仍属于本轮才继续出怪，暂停或遭遇挂起期间保留本批计划。
func _yield_wave_spawn(generation: int) -> bool:
	await get_tree().process_frame
	while _is_wave_refresh_current(generation) and (get_tree().paused or is_advancement_suspended):
		await get_tree().process_frame
	return _is_wave_refresh_current(generation)

## 在自然出怪战斗中，记录零起始行号 [param lane] 的推车启动时已开始多少自然波。
func record_mower_started(lane: int) -> void:
	if zombie_manager.monster_mode != ConstLevelData.E_MonsterMode.Norm or not zombie_manager.is_game_running():
		return
	if lane < 0 or lane >= zombie_manager.all_zombie_rows.size():
		return
	_mower_started_wave_counts[lane] = curr_wave + 1 # curr_wave 从 0 开始，开波前为 -1。

## 返回零起始波次 [param wave] 的逐行基础权重，常规关卡末波同样适用。[br]
## 各行权重均为 1 时返回空数组，沿用默认选行。
func _mower_spawn_weights(wave: int) -> Array[float]:
	var weights: Array[float] = [] # 有行仍在保护期时才构造整张战场的权重。
	for lane: int in _mower_started_wave_counts: # 记录了推车启动的零起始行号。
		if not zombie_manager.is_lane_open(lane):
			continue
		var wave_delta: int = wave - _mower_started_wave_counts[lane] # 启动后首个尚未选行的波次为 0。
		if wave_delta > 2:
			continue
		if weights.is_empty():
			weights.resize(zombie_manager.all_zombie_rows.size())
			weights.fill(1.0)
		weights[lane] = 0.01 if wave_delta <= 1 else 0.5
	return weights

## 战斗阶段生成下一波并发出刷新信号；大波提示等待后检查战斗阶段及停止版本。
## 一次自然波次：先判断并展示，再确认未暂停，最后才更新波次编号与实例。
## await 期间出现 Boss 时保留待启动波次，不会偷跑生成。
func start_next_wave() -> void:
	if _spawning_wave or not zombie_manager.is_game_running() or curr_wave + 1 >= max_wave:
		return
	if is_advancement_suspended:
		_pending_advancement = true
		return
	var runtime: AdventureBattleRuntime = zombie_manager.main_game.adventure_runtime # 当前阶段的清场遭遇配置。
	if curr_wave >= 0 and is_instance_valid(runtime) and runtime.has_wave_clear_encounter(curr_wave + 1) \
			and (zombie_manager.get_natural_wave_count(curr_wave) > 0 or runtime.has_pending_grave_wave(curr_wave + 1)):
		# 计时到点也必须等目标波清空；遭遇结束后发放这次推进。
		_pending_advancement = true
		return
	var profile: WaveProfile = zombie_wave_create_manager.adventure_wave_profile
	var next_wave_index: int = curr_wave + 1
	if profile != null:
		var next_wave_number: int = next_wave_index + 1
		if next_wave_number != _before_wave_signalled:
			_before_wave_signalled = next_wave_number
			adventure_wave_before.emit(next_wave_number)
			if is_advancement_suspended:
				_pending_advancement = true
				return
	var refresh_generation: int = _refresh_generation
	if not _is_wave_refresh_current(refresh_generation):
		return
	var wave_number: int = next_wave_index + 1
	var is_final: bool = next_wave_index == max_wave - 1
	var is_flag: bool = profile.is_flag_wave(wave_number) if profile != null else next_wave_index % 10 == 9
	var is_flag_front: bool = (profile.is_flag_wave(wave_number + 1) or wave_number + 1 == max_wave) \
		if profile != null else next_wave_index % 10 == 8
	var next_type: E_WaveType = E_WaveType.Norm
	if is_final and (profile != null or is_flag):
		next_type = E_WaveType.Final
	elif is_flag:
		next_type = E_WaveType.Flag
	elif is_flag_front:
		next_type = E_WaveType.FlagFront
	if next_type in [E_WaveType.Final, E_WaveType.Flag]:
		await ui_remind_word.zombie_approach(next_type == E_WaveType.Final, uses_classic_spawn_timing())
		# 提示播完后保留这次已确认的自然波次，解除挂起时直接继续。
		while is_advancement_suspended and _is_wave_refresh_current(refresh_generation):
			await _advancement_unblocked
		if not _is_wave_refresh_current(refresh_generation) or curr_wave + 1 != next_wave_index:
			return
	curr_wave = next_wave_index
	curr_wave_type = next_type
	var is_big_wave: bool = next_type in [E_WaveType.Final, E_WaveType.Flag]
	_spawning_wave = profile != null
	var yield_for_budget: Callable = _yield_wave_spawn.bind(refresh_generation) if _spawning_wave else Callable() # 原版波次走原同步流程。
	var mower_weights: Array[float] = _mower_spawn_weights(curr_wave) # 整波共用快照；分帧中启动的车影响后续波次。
	var spawned: Array[Zombie000Base] = await zombie_wave_create_manager.create_curr_wave_all_zombies(
		curr_wave, is_big_wave, yield_for_budget, mower_weights) # 敌人分批入场，整波结束后才结算波次。
	if refresh_generation != _refresh_generation:
		return
	_spawning_wave = false
	if not _is_wave_refresh_current(refresh_generation):
		return
	var flag_index: int = profile.flag_wave_numbers().find(wave_number) if profile != null and is_big_wave else -1 # 和进度条共用旗帜顺序。
	set_progress_bar(flag_index)
	if profile == null and is_big_wave:
		zombie_wave_create_manager.spawn_special_zombie_in_big_wave(is_final)
		if is_have_tombston:
			call_tombstone_create_zombie()
	if not _is_wave_refresh_current(refresh_generation):
		return
	var wave_all_hp := 0
	for zombie: Zombie000Base in spawned: # 早入场的实例可能已经死亡或被魅惑，不能计入剩余血量。
		if not is_instance_valid(zombie) or zombie.is_death or zombie.is_queued_for_deletion() \
				or zombie_manager.all_zombies_be_hypno.has(zombie):
			continue
		zombie.signal_zombie_hp_loss.connect(zombie_wave_refresh_manager.judge_half_refresh)
		wave_all_hp += zombie.hp_component.get_all_hp()
		# 后续形态只进入波次预算，不污染石壳的百分比伤害和当前血条。
		wave_all_hp += zombie.contained_zombie_wave_health()
		if zombie is Zombie014Bobsled:
			wave_all_hp += zombie.passenger_wave_health()
	var interval_multiplier := 1.0 # 正常倒计时和提前刷新共用本波的间隔倍率。
	if profile != null:
		interval_multiplier = profile.wave_interval_multiplier / AdventureCombatAccess.spawn_rate_for(zombie_manager.game_para)
	zombie_wave_refresh_manager.update_wave_health_data(wave_all_hp, curr_wave_type, curr_wave, interval_multiplier)
	signal_wave_refresh.emit(is_final)
	if profile != null:
		adventure_wave_started.emit(wave_number)

## 将 [param statue] 的当前波名单和掉血监听交接给已正式登记的 [param replacement]。
## 石壳归零后调用；预留的普僵生命已经计入初始预算，不重复增减血量或推进波次。
## 支援单位或不属于当前名单的来源不修改自然波次；调用方随后退役旧石像。
func replace_stone_statue_with_zombie(statue: Zombie000Base, replacement: Zombie000Base) -> void:
	transfer_wave_member(statue, replacement, 0)

## 将 [param statue] 的波次成员身份交给 [param replacement]；[param health_difference] 为旧剩余减去新剩余生命。
## 普通重编译重新计入剩余血量；石壳已预留后续生命，差额传零。原成员必须在调用方确认转换后退役。
func transfer_wave_member(statue: Zombie000Base, replacement: Zombie000Base, health_difference: int = 0) -> void:
	if not is_instance_valid(statue) or not is_instance_valid(replacement) \
			or replacement.is_queued_for_deletion() or not replacement.is_inside_tree() \
			or not zombie_manager.all_zombies_1d.has(replacement):
		return
	var roster: Array[Zombie000Base] = zombie_wave_create_manager.wave_all_zombies # 只修改本波权威名单，不建立平行集合。
	var index: int = roster.find(statue) # 无归属的脚本生成不接管当前波。
	if index < 0:
		return
	roster[index] = replacement
	var receiver: Callable = zombie_wave_refresh_manager.judge_half_refresh # 继承已有监听，避免整波尚未生成完时提前重复连接。
	if statue.signal_zombie_hp_loss.is_connected(receiver):
		statue.signal_zombie_hp_loss.disconnect(receiver)
		if not replacement.signal_zombie_hp_loss.is_connected(receiver):
			replacement.signal_zombie_hp_loss.connect(receiver)
		if health_difference != 0: # 同一已启用波次按真实转换前后血池差更新，不重置波间时钟。
			zombie_wave_refresh_manager.judge_half_refresh(health_difference, statue.curr_wave)


## [param sled] 已损毁的雪橇；[param crew] 继承原波次的下车队员。
## 只交接本波已经纳入血量预算的雪橇，支援和脚本刷出的队伍沿用原归属。
func replace_bobsled_with_crew(sled: Zombie014Bobsled, crew: Array[Zombie000Base]) -> void:
	# roster 是残半刷新读取的本波名单。
	var roster: Array[Zombie000Base] = zombie_wave_create_manager.wave_all_zombies
	if not roster.has(sled):
		return
	roster.erase(sled)
	roster.append_array(crew)
	# member 的后续实际掉血沿用本波的提前刷新结算。
	for member: Zombie000Base in crew:
		member.signal_zombie_hp_loss.connect(zombie_wave_refresh_manager.judge_half_refresh)

## [param source] 发起号令的存活 Boss；[param zombie_types] 本批援军名单；[param tier_id] 整波等阶。
## [param formation] 为真时，名单已包括旗帜僵尸，按顺序给各行轮流分配；否则额外生成旗帜僵尸。
## 复用正式旗帜波的红字和警报，援军由常规出生点进场，不推进自然波次。
func spawn_support_flag_wave(source: ZB000Base, zombie_types: Array[CharacterRegistry.ZombieType],
		tier_id: StringName, formation: bool = false) -> void:
	if _support_flag_wave_pending or not zombie_manager.is_game_running() or source.is_death:
		return
	_support_flag_wave_pending = true
	var generation: int = _refresh_generation # 战斗结束或切轮后取消尚未刷出的援军。
	await ui_remind_word.zombie_approach(false)
	_support_flag_wave_pending = false
	if not _is_wave_refresh_current(generation) or not is_instance_valid(source) \
		or source.is_death or source.is_queued_for_deletion():
		return
	var row_count: int = zombie_manager.all_zombie_rows.size() # 警报结束时战场的实际行数。
	if row_count == 0:
		return
	if not formation:
		zombie_wave_create_manager.spawn_boss_support(source, CharacterRegistry.ZombieType.Z002Flag, tier_id)
	for index: int in zombie_types.size(): # 每组先铺满所有行，再补下一组，保留全场数量限制。
		var lane: int = index % row_count if formation else -1 # 非编队仍使用普通援军的默认选行。
		zombie_wave_create_manager.spawn_boss_support(source, zombie_types[index], tier_id, lane)

## 请求生成墓碑后等待 1 个游戏秒，再从本关卡墓碑生成僵尸；停止、切轮或结束战斗时取消。
func call_tombstone_create_zombie():
	# 墓碑等待也必须属于同一刷新版本，不能跨轮恢复生成。
	var refresh_generation: int = _refresh_generation
	if not _is_wave_refresh_current(refresh_generation):
		return
	EventBus.push_event("create_tombstone", [randi()%3+1])
	await wait_for_natural_spawn(1.0)
	if not _is_wave_refresh_current(refresh_generation):
		return
	# 从所属关卡读取墓碑列表，避免旧协程恢复时访问新关卡的全局引用。
	var plant_cell_manager: PlantCellManager = zombie_manager.main_game.plant_cell_manager
	# 当前需要出怪的墓碑索引，维持原列表顺序。
	for i in range(plant_cell_manager.tombstone_list.size()):
		if not _is_wave_refresh_current(refresh_generation):
			return
		# 当前墓碑从候选池随机选择的僵尸类型。
		var new_zombie_type = zombie_type_candidate_tombstone.pick_random()
		plant_cell_manager.tombstone_list[i].create_new_zombie(new_zombie_type)

## 用 [param time] 游戏秒的倒计时更新每秒旗帜进度。
func update_progress_bar_segment_mini_every_sec(time:float):
	if curr_wave == max_wave - 1:
		progress_bar_segment_mini_every_sec = 0.0
		return
	var profile: WaveProfile = zombie_wave_create_manager.adventure_wave_profile # 当前阶段定义的旗帜波。
	if uses_classic_spawn_timing():
		# 当前波的进度段包含下一波出现前的预警。
		if profile.is_flag_wave(curr_wave + 2) or curr_wave + 2 == max_wave:
			time += UIRemindWord.CLASSIC_FLAG_WARNING_SECONDS
	elif (profile.is_flag_wave(curr_wave + 1) if profile != null else curr_wave % 10 == 9):
		time += 6
	progress_bar_segment_mini_every_sec = progress_bar_segment_every_wave / maxf(time, 0.001)

## 战斗阶段随时间每秒更新进度条；停止前已排队的计时回调不再推进。
func _on_every_wave_progress_timer_timeout() -> void:
	if is_advancement_suspended or not zombie_manager.is_game_running():
		return
	# 每秒进度条增加对应的进度值
	flag_progress_bar.set_progress_add_every_sec(progress_bar_segment_mini_every_sec)
