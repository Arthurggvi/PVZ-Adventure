## 废弃学校导演：保留现实信号故障，铲除时由同一时钟驱动双向走片。
extends Node

## 复用战场原有输入坐标映射及一次屏幕复制。
const SignalDisplay := preload("res://scripts/adventure/abandoned_school/signal_display.gd")
## 双向走片仅由本节点推进，不另设时钟。
const EraTransition := preload("res://scripts/adventure/abandoned_school/era_transition.gd")
## 收音机及曲目解码器与本场导演一起回收。
const BattleMusic := preload("res://scripts/adventure/abandoned_school/battle_music.gd")
## 场景依赖在入场时预备，不在铲除时同步加载。
@export var memory_texture: Texture2D
## 完整胶片停留时间（游戏秒），重复铲除刷新。
@export var memory_seconds := 8.0
## 正式学校场景显式启用双相战斗；保留关闭值供隔离诊断。
@export var enable_combat_phases: bool = false
@export var monochrome_seconds: float = 10.0
const PhaseRuntime = preload("res://scripts/adventure/abandoned_school/school_phase_runtime.gd")
const PhasePresentation = preload("res://scripts/adventure/abandoned_school/phase_presentation.gd")
@export var enable_phase_presentation: bool = true
var phase_runtime: PhaseRuntime
## 单次信号事件类型；稳定态仅保留连续噪声。
enum Fault { IDLE, TEAR, TRACKING, GHOST, DROPOUT }
## 本场信号更新间隔（游戏秒），暂停时停止推进。
const STEP := 1.0 / 30.0

## 唯一全屏显示层。
var _display: SignalDisplay
## 本场双向走片及音效。
var _transition: EraTransition
## 保持单一曲目进度的本场音乐渲染器。
var _music: BattleMusic
## 本场随机数，不影响出怪或其他玩法随机序列。
var _rng := RandomNumberGenerator.new()
## 当前环境秒数及待更新的累计时间。
var _clock := 0.0
## 未提交的累计游戏秒。
var _accumulator := 0.0
## 下一次故障开始时刻。
var _next_fault := 1.5
## 当前故障的类型、起点及持续时间。
var _kind: Fault = Fault.IDLE
## 当前事件起始环境秒。
var _started := 0.0
## 当前事件持续秒数。
var _duration := 0.0
## 当前批次尚未出现的类型，随机抽取且不重复。
var _remaining: Array[int] = []
## 两条撕裂各自的中心 Y、半宽和最大水平位移（UV）。
var _tear_a := Vector3.ZERO
## 第二条独立撕裂。
var _tear_b := Vector3.ZERO
## 重影偏移（UV），正负随机。
var _ghost_shift := 0.0
## 当前追踪带的方向。
var _tracking_reverse := false
## 结算期间交还屏幕；仅在续战真正开始后恢复表现。
var _round_suspended: bool = false

## 场景进入时安装显示层及走片导演，订阅已有棋盘死亡通知。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.randomize()
	_display = SignalDisplay.new()
	get_parent().add_child.call_deferred(_display)
	var battle := get_parent() as MainGameManager # 仅本场现有棋盘及背景。
	var art := battle.get_node("CanvasLayerBG/BoardArt") as Sprite2D # 唯一的底图节点。
	_transition = EraTransition.new()
	add_child(_transition)
	_transition.configure(art,memory_texture,_display,memory_seconds)
	_music = BattleMusic.new()
	add_child(_music)
	if enable_combat_phases:
		phase_runtime = PhaseRuntime.new()
		add_child(phase_runtime)
		phase_runtime.configure(battle, monochrome_seconds, memory_seconds)
		battle.battle_phase_policy = phase_runtime
		if enable_phase_presentation and DisplayServer.get_name() != "headless":
			var presentation := PhasePresentation.new()
			presentation.name = &"PhasePresentation"
			add_child(presentation)
			presentation.configure(phase_runtime, phase_runtime.payload_buffer)
		_transition.external_schedule = true
		phase_runtime.transition_requested.connect(_transition.request_phase)
		_transition.phase_commit_requested.connect(phase_runtime.commit)
		_transition.phase_settled.connect(phase_runtime.settle)
		process_physics_priority = -100
		set_process(false)
		set_physics_process(true)
	battle.board.plant_dying.connect(_on_plant_dying)
	EventBus.subscribe("main_game_progress_update", _on_progress_changed)
	_publish.call_deferred()

## 以当前走片进度播放会话选定的 [param stream]。重复请求同一曲目保持原进度。
func play_battle_music(stream: AudioStream) -> void:
	_music.play(stream)

## [param plant] 为真实死亡事件；仅玩家铲除且仍属本场棋盘时触发。
func _on_plant_dying(plant: Plant000Base) -> void:
	var battle := get_parent() as MainGameManager # 当前战场的唯一权威。
	if battle.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME or not battle.board.allows_mutation():
		return
	if not plant._shoveled or not is_instance_valid(plant.plant_cell) or plant.plant_cell.board != battle.board:
		return
	if is_instance_valid(_display) and _display.is_node_ready():
		if is_instance_valid(phase_runtime):
			phase_runtime.request_switch()
		else:
			_transition.request()

## 开始下一个随机故障，各种现象有独立包络。
func _begin_fault() -> void:
	if _remaining.is_empty():
		_remaining.assign([Fault.TEAR, Fault.TRACKING, Fault.GHOST, Fault.DROPOUT])
	var index: int = _rng.randi_range(0, _remaining.size() - 1) # 随机抽取本批尚未播放的类型。
	_kind = _remaining.pop_at(index) as Fault
	_started = _clock
	match _kind:
		Fault.TEAR:
			_duration = _rng.randf_range(0.35, 0.58)
			_tear_a = Vector3(_rng.randf_range(0.06,0.78), _rng.randf_range(0.015,0.048), _rng.randf_range(12.0,22.0)/1066.0)
			_tear_b = Vector3(_rng.randf_range(0.12,0.94), _rng.randf_range(0.005,0.022), -_rng.randf_range(7.0,16.0)/1066.0)
		Fault.TRACKING:
			_duration = _rng.randf_range(0.66,0.95)
			_tracking_reverse = _rng.randf() > 0.5
		Fault.GHOST:
			_duration = _rng.randf_range(0.42,0.70)
			_ghost_shift = _rng.randf_range(9.0,17.0)/1066.0 * (1.0 if _rng.randf() > 0.5 else -1.0)
		Fault.DROPOUT:
			_duration = _rng.randf_range(0.30,0.43)
	_next_fault = _clock + _duration + _rng.randf_range(1.65,3.1)

## [param delta] 为游戏秒；暂停时不更新噪声、事件或时钟。
func _process(delta: float) -> void:
	_advance_display(delta)

## 双相战斗在物理步推进，关闭双相的隔离诊断仍走 process 路径。
func _physics_process(delta: float) -> void:
	if not is_instance_valid(phase_runtime) or not is_instance_valid(_display) or not _display.is_node_ready():
		return
	if _round_suspended:
		if not phase_runtime.is_running():
			return
		_round_suspended = false
		_transition.align_to_phase(phase_runtime.phase == PhaseRuntime.Phase.FILM, true)
		if phase_runtime.phase == PhaseRuntime.Phase.MONOCHROME:
			_publish()
	if phase_runtime.transitioning and not phase_runtime.is_running():
		return # 不让结算或阶段暂停期间出现单独的视觉提交。
	phase_runtime.advance(delta)
	if not _round_suspended:
		_advance_display(delta)

## 在结算暂停前同步撤下遮罩、停止走片并恢复已提交的相位。
func suspend_for_round_end() -> void:
	if _round_suspended or not is_instance_valid(phase_runtime):
		return
	_round_suspended = true
	phase_runtime.cancel_transition()
	_transition.align_to_phase(phase_runtime.phase == PhaseRuntime.Phase.FILM, false)
	_music.radio_mix = _transition.radio_mix()
	_kind = Fault.IDLE
	_next_fault = _clock + 2.0
	_accumulator = 0.0

func _on_progress_changed(progress: MainGameManager.E_MainGameProgress) -> void:
	if progress == MainGameManager.E_MainGameProgress.GAME_OVER:
		suspend_for_round_end()

func _exit_tree() -> void:
	EventBus.unsubscribe("main_game_progress_update", _on_progress_changed)

func _advance_display(delta: float) -> void:
	_accumulator += minf(delta,0.10)
	if _accumulator < STEP:
		return
	var dt: float = _accumulator # 游戏时间步长，所有表现共享。
	_clock += dt
	_accumulator = 0.0
	if is_instance_valid(_display) and _display.is_node_ready():
		var in_transition := _transition.advance(dt, _clock) # 先更新视觉时钟，再给本场音频取样。
		_music.radio_mix = _transition.radio_mix()
		if _round_suspended:
			return
		if in_transition:
			_kind = Fault.IDLE
			_next_fault = _clock + 2.0
			return
	if _kind != Fault.IDLE and _clock >= _started + _duration:
		_kind = Fault.IDLE
	if _kind == Fault.IDLE and _clock >= _next_fault:
		_begin_fault()
	_publish()

## 统一发送本帧的故障参数，不对场景几何或战斗规则做任何修改。
func _publish() -> void:
	if not is_instance_valid(_display) or not _display.is_node_ready():
		return
	var age: float = clampf((_clock - _started)/maxf(_duration,0.001),0.0,1.0) # 归一化事件年龄。
	var pulse: float = sin(PI * age) if _kind != Fault.IDLE else 0.0 # 非闪烁的故障包络。
	var a := Vector3.ZERO # 第一条带送给 shader 与指针映射的相同位移。
	var b := Vector3.ZERO # 第二条带的当前状态。
	var track := -1.0 # 追踪带中心；负值代表未启用。
	var ghost := Vector2.ZERO # 重影偏移与透明度。
	var loss := 0.0 # 短时信号衰减。
	var energy := 0.0 # 噪声增量。
	match _kind:
		Fault.TEAR:
			# 故障快速进入，再分两次回锁，区别于匀速漂移。
			var lock: float = 1.0 if age < 0.53 else 0.43 # 第二段回锁幅度。
			a = Vector3(_tear_a.x,_tear_a.y,_tear_a.z*pulse*lock)
			b = Vector3(_tear_b.x,_tear_b.y,_tear_b.z*pulse)
			energy = pulse*0.34
		Fault.TRACKING:
			track = lerpf(-0.08,1.08,1.0-age if _tracking_reverse else age)
			energy = pulse*0.52
		Fault.GHOST:
			ghost = Vector2(_ghost_shift, pulse*0.42)
			energy = pulse*0.15
		Fault.DROPOUT:
			# 画面短时衰减为灰暗雪花，快速恢复，不插入白闪或长黑屏。
			loss = smoothstep(0.0,0.18,age)*(1.0-smoothstep(0.43,1.0,age))*0.88
			energy = pulse*0.65
	_display.apply_signal(_clock,energy,a,b,track,ghost,loss)
