## 战场内的低频复查和图集准备。周期以各实例累积的游戏时间为准。
extends Node
class_name ZombieUpdateScheduler

## 小鬼使用战场既有的单批次场景和树外外观准备，不在巨人入场时同步装配。
const ImpAssets = preload("res://scripts/character/zombie_boss/shared/furnace_boss_support_assets.gd")
## 雪橇队员的本场分帧资源准备，复用此调度器而非另建场景加载服务。
const CrewWarmup = preload("res://scripts/manager/zombie_manager/bobsled_crew_warmup.gd")
## 图集队列和弱纹理预算账本由本调度器独占。
const AtlasWork = preload("res://scripts/manager/zombie_manager/zombie_atlas_work.gd")
## 本场唯一可分帧工作账本；预热模块借用它，不创建全局服务。
const FrameWork = preload("res://scripts/manager/zombie_manager/battle_frame_work_budget.gd")
## 雪橇集中散队的原子工作队列，保留单辆四人同步出生的原始语义。
const CrashBatch = preload("res://scripts/manager/zombie_manager/bobsled_crash_batch.gd")
## 雪橇三名乘客共享姿态仅依赖原AnimationPlayer的轨道一致性，不预加载场景。
const BobsledPose = preload("res://scripts/character/zombie/bobsled_shared_pose.gd")

## 同一周期最多划分的起始相位数。
const PHASE_COUNT := 16
## 构建图集每帧的主线程预算，单位为微秒。
const ATLAS_WORK_USEC := 2000
## 单场额外的共享纹理上限，单位为字节。
const ATLAS_BUDGET_BYTES := 32 * 1024 * 1024
## 每帧最多新增三个同步结算后排队的僵尸，已经开始的一次生成保持原子提交。
const MAX_DEFERRED_SPAWNS := 3
## 分帧生成工作预算，单位为微秒，避免同一帧集中构建大量角色。
const SPAWN_WORK_USEC := 5500

## 一项允许跨帧执行的状态复查。动作引信、伤害和物理判定仍由各自组件驱动。
class Check:
	## 复查所属节点上的方法，不接收参数。
	var callback: Callable
	## 稳定复查间隔，单位为游戏秒。
	var interval: float
	## 下一次应复查的战场时间，单位为游戏秒。
	var deadline: float

## 按回调登记，重复绑定不改变现有周期。
var _checks: Dictionary[Callable, Check] = {}
## 关卡暂停时随节点处理一起暂停的时钟。
var _seconds := 0.0
## 分配给下一项检查的相位。
var _phase := 0
## 每次只推进一张图集；已交付纹理由实际实例持有，账本不延长其寿命。
var _atlas_work := AtlasWork.new(ATLAS_BUDGET_BYTES)
## 战场范围共享；随调度器释放，不携带其它场景任务。
var frame_work := FrameWork.new()
## 只有出现雪橇时才创建的队员资源准备，避免普通关卡加载该角色场景。
var _crew_warmup: RefCounted
## 每局只在首个真实巨人出场后准备一次。等阶后续变化仍由原生工厂按实际值处理。
var _imp_requested := false
## 首个巨人入场的自然处理帧；负值表示不再等待清单。
var _imp_frame := -1
## 首个巨人的子代升阶标识，空值仍走普通外观。
var _imp_tier: StringName
## 两次尝试之间空出两个绘制周期；快进的物理补步不会额外消费额度。
const IMP_INTERVAL: int = 3
## 下一次允许处理派生任务的自然帧。
var _imp_next: int = 0
## 一次性准备任务，完成、失败和退出均立即释放。
var _imp_assets: ImpAssets
## 只在雪橇损毁时才创建的集中散队事务队列。
var _crash_batch: RefCounted
## 战斗事件冻结的数据入队，留在本关的空闲步中逐批发布实际实体。
var _deferred_spawns: Array[Callable] = []
## 本局每个等阶的乘客姿态兼容性，避免同波生成多车时重复验证数千个关键帧。
var _bobsled_pose_compatibility: Dictionary[StringName, bool] = {}
## 与图集、派生单位共享战场预算的下一波外观准备，战场退出时整体撤销。
const WaveAppearance = preload("res://scripts/manager/zombie_manager/zombie_wave_appearance_warmup.gd")
## 只在有自然波次的图形战场按需创建。
var _wave_appearance: WaveAppearance

## [param request] 在后续剩余额度内返回下一批原生出生身份，真实战斗不等待。
func prepare_wave_appearance(request: Callable) -> void:
	if _wave_appearance == null:
		_wave_appearance = WaveAppearance.new()
	_wave_appearance.begin(request)
	_update_processing()


## 撤销旧阶段的待准备请求，保留已经由管理器接纳的外观。
func cancel_wave_appearance() -> void:
	if _wave_appearance != null:
		_wave_appearance.stop()
		_wave_appearance = null
		_update_processing()


## 默认等待首个检查，随后在角色常规更新之后读取本帧的场上状态。
func _ready() -> void:
	process_priority = 20
	_update_processing()

## 注册 [param callback]，以 [param interval] 游戏秒为周期。
## 首次复查分散在半个到一个周期内，需要立即生效的初始化由调用者完成。
func schedule(callback: Callable, interval: float) -> void:
	if interval <= 0.0 or not is_finite(interval) or not callback.is_valid() or _checks.has(callback):
		return
	var check := Check.new() # 同一物种的不同实例也各有自己的检查进度。
	check.callback = callback
	check.interval = interval
	check.deadline = _seconds + interval * (0.5 + 0.5 * float(_phase) / PHASE_COUNT)
	_phase = (_phase + 1) % PHASE_COUNT
	_checks[callback] = check
	_update_processing()

## 注销 [param callback]，允许重复取消，或从一次检查的回调中取消自己。
func cancel(callback: Callable) -> void:
	_checks.erase(callback)
	_update_processing()

## 有低频回调、图集、派生准备或分帧创建时才运行本场调度器。
func _update_processing() -> void:
	set_process(not _checks.is_empty() or _atlas_work.has_work() or _imp_frame >= 0 or _imp_assets != null
		or (_crew_warmup != null and _crew_warmup.has_work())
		or (_wave_appearance != null and _wave_appearance.has_work())
		or (_crash_batch != null and _crash_batch.has_work()) or not _deferred_spawns.is_empty())

## 领取 [param tier] 可能派生的小鬼外观。只登记一次意图，不影响投掷时机、动画或出生资格。
func request_thrown_imp(tier: StringName) -> void:
	if _imp_requested or DisplayServer.get_name() == "headless":
		return
	_imp_requested = true
	_imp_frame = Engine.get_process_frames()
	_imp_tier = tier
	_update_processing()


## [param frame] 是自然处理帧。第一步收集直接依赖，后续工作沿用战场额度与注册表租约。
func _prepare_thrown_imp(frame: int) -> void:
	var manager := get_parent() as ZombieManager # 只允许当前战场持有本次任务。
	if not is_instance_valid(manager) or not manager.is_game_running() or Global.main_game != manager.main_game:
		_stop_thrown_imp()
		return
	if frame < _imp_next:
		return
	if _imp_frame >= 0:
		if frame <= _imp_frame or frame_work.preparation_allowance(&"imp_inputs", FrameWork.PREPARE_USEC, frame) <= 0:
			return
		var started := Time.get_ticks_usec() # 收集依赖和启动批次也要按实计费。
		_imp_frame = -1
		_imp_assets = ImpAssets.new()
		if _imp_assets.begin([CharacterRegistry.ZombieType.Z025Imp], _imp_tier, true) != OK:
			_stop_thrown_imp()
		frame_work.charge(Time.get_ticks_usec() - started, true, frame)
	elif _imp_assets.advance(manager) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_stop_thrown_imp()
	_imp_next = frame + IMP_INTERVAL


## 取消未完成请求或交还树外样本，正式出生继续走原注册表。
func _stop_thrown_imp() -> void:
	_imp_frame = -1
	if _imp_assets != null:
		_imp_assets.stop()
		_imp_assets = null


## 由真实雪橇出生时请求 [param tier] 对应的子队员外观；同等阶只排队一次。
func request_bobsled_crew(tier: StringName) -> void:
	if _crew_warmup == null:
		_crew_warmup = CrewWarmup.new()
		_crew_warmup.configure(get_parent() as ZombieManager)
	_crew_warmup.request(tier)
	_update_processing()

## 使用本战 [param tier] 对应的正式动画库判定是否可共享三名乘客姿态。
## [param players] 按Body、Body2、Body3、Body4排序；同等阶只验证一次，特殊动作不兼容时回退原版。
func can_share_bobsled_pose(tier: StringName, players: Array[AnimationPlayer]) -> bool:
	if not _bobsled_pose_compatibility.has(tier):
		_bobsled_pose_compatibility[tier] = BobsledPose.supports(players)
	return _bobsled_pose_compatibility[tier]

## [param sled] 护甲已破损且完成当前伤害结算的雪橇；每辆四人原子出生不拆分。
func enqueue_bobsled_crash(sled: Zombie014Bobsled) -> void:
	if _crash_batch == null:
		_crash_batch = CrashBatch.new()
	_crash_batch.request(sled)
	_update_processing()

## 返回本调度器的有效游戏秒数；用于扣除排队期间已经消耗的效果时长。
func active_seconds() -> float:
	return _seconds

## [param spawn] 是已冻结参数的单次生成；等本次伤害及波次回调结束后在本战场执行。
func enqueue_battle_spawn(spawn: Callable) -> void:
	_deferred_spawns.append(spawn)
	set_process(true)

## 按先入先出兑现。生成回调可能继续入队，新的工作在下一次预算周期处理。
func _advance_battle_spawns(budget_usec: int) -> void:
	var start: int = Time.get_ticks_usec() # 用真实耗时保护一帧的生成预算。
	var scheduled: int = mini(_deferred_spawns.size(), MAX_DEFERRED_SPAWNS) # 避免新入队回调占据本帧预算。
	for index: int in range(scheduled): # 至少尝试一项，单项不可按节点拆分。
		if index > 0 and Time.get_ticks_usec() - start >= budget_usec:
			return
		var spawn: Callable = _deferred_spawns.pop_front() # 此生成应使用原击杀时冻结的状态。
		if spawn.is_valid():
			spawn.call()

## [param bytes] 战场额外合图预算（字节）；超额时原始分件继续正常绘制。
func set_atlas_budget(bytes: int) -> void:
	_atlas_work.set_budget(clampi(bytes, 0, ATLAS_BUDGET_BYTES))

## 无图形环境不做 GPU 上传。
func can_pack_sprites() -> bool:
	return DisplayServer.get_name() != "headless" and _atlas_work.can_pack()

## 离线图集也必须通过原有预算账本，headless 保持无上传路径。
func can_accept_baked_atlas(cost: int) -> bool:
	return DisplayServer.get_name() != "headless" and _atlas_work.can_accept_baked(cost)

## 已实际载入的图集归入同一弱引用额度，不创建新的缓存。
func accept_baked_atlas(texture: ImageTexture, cost: int) -> bool:
	return _atlas_work.accept_baked(texture,cost)

## [param key] 与 Manager 缓存身份一致；[param atlas] 已绑定原尺寸代理。
func queue_atlas(key: String, atlas: ZombieSpriteAtlas) -> void:
	if not _atlas_work.enqueue(key, atlas):
		return
	_update_processing()

## [param key] 已由 Manager 确认无消费者及后续生产者。
func retire_atlas(key: String) -> void:
	_atlas_work.retire(key)
	_update_processing()

## 阶段交接时，有真实生成、队员、小鬼或自然波次的准备任务在途便保留原外观。
func has_pending_appearance_producers() -> bool:
	return _imp_frame >= 0 or _imp_assets != null or not _deferred_spawns.is_empty() or (_crash_batch != null and _crash_batch.has_work()) \
		or (_crew_warmup != null and _crew_warmup.has_work()) \
		or (_wave_appearance != null and _wave_appearance.has_work())

## 只读诊断，费用不等于驱动实际显存。
func atlas_usage() -> Dictionary:
	return _atlas_work.usage()

## 当前帧的共享账本快照，仅供外部验证。
func frame_work_report() -> Dictionary:
	return frame_work.report(Engine.get_process_frames())

## 继续保持散队、延迟出生、队员预热、图集的原有相对次序。
func _advance_queued_work() -> void:
	var frame: int = Engine.get_process_frames()
	if _crash_batch != null and _crash_batch.has_work():
		var started: int = Time.get_ticks_usec()
		_crash_batch.advance(frame_work.atomic_allowance(CrashBatch.WORK_BUDGET_USEC, frame))
		frame_work.charge(Time.get_ticks_usec() - started, false, frame)
	if not _deferred_spawns.is_empty():
		var started: int = Time.get_ticks_usec()
		_advance_battle_spawns(frame_work.atomic_allowance(SPAWN_WORK_USEC, frame))
		frame_work.charge(Time.get_ticks_usec() - started, false, frame)
	if _crew_warmup != null and _crew_warmup.has_work():
		var limit: int = ATLAS_WORK_USEC if not _atlas_work.has_work() else ATLAS_WORK_USEC / 2
		var granted: int = frame_work.preparation_allowance(&"crew", limit, frame)
		if granted > 0:
			var started: int = Time.get_ticks_usec()
			_crew_warmup.advance(granted)
			frame_work.charge(Time.get_ticks_usec() - started, true, frame)
	if _atlas_work.has_work():
		var granted: int = frame_work.preparation_allowance(&"atlas", ATLAS_WORK_USEC, frame)
		if granted > 0:
			var started: int = Time.get_ticks_usec()
			_atlas_work.advance(started + granted)
			frame_work.charge(Time.get_ticks_usec() - started, true, frame)
	if _imp_frame >= 0 or _imp_assets != null:
		_prepare_thrown_imp(frame)
	if _wave_appearance != null and _wave_appearance.has_work():
		_wave_appearance.advance(get_parent() as ZombieManager, frame_work, frame)

## 推进 [param delta] 游戏秒。掉帧后按当前状态检查一次，跳过已经过期的历史复查。
func _process(delta: float) -> void:
	_seconds += delta
	for check: Check in _checks.values(): # 回调可注册或取消任务，遍历当帧快照。
		if check.deadline > _seconds or _checks.get(check.callback) != check:
			continue
		var target := check.callback.get_object() as Node # 随实际节点生命周期清除失效登记。
		if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion():
			cancel(check.callback)
			continue
		check.deadline += check.interval * (floorf((_seconds - check.deadline) / check.interval) + 1.0)
		if target.can_process():
			check.callback.call()
	_advance_queued_work()
	_update_processing()

## 本场退出时撤销小鬼和雪橇未完成的预热；样本不在树上，必须由任务所有者销毁。
func _exit_tree() -> void:
	cancel_wave_appearance()
	_stop_thrown_imp()
	_atlas_work.dispose()
	if _crew_warmup != null:
		_crew_warmup.dispose()
		_crew_warmup = null
