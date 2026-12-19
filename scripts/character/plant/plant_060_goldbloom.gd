## 一次性阳光蓓蕾：原版绽放的三个 use_action 事件是唯一产出入口。
extends Plant000Base

## 原版音频：第1帧起手，17/26/36帧花朵爆开。
const Producer = preload("res://scripts/character/components/goldbloom_sun_component.gd")
const START_SOUND: AudioStream = preload("res://assets/adventure/plants/goldbloom/audio/start.tres")
const FIRE_SOUND: AudioStream = preload("res://assets/adventure/plants/goldbloom/audio/fire.tres")
## 原版动作72帧、30 FPS。事件表交错保存声效与实际产光，严格按源顺序消费。
const EVENT_FRAMES: Array[int] = [1, 17, 20, 26, 29, 36, 38]
const EVENT_PULSES: Array[int] = [-2, -1, 0, -1, 1, -1, 2]
const SOURCE_FPS: float = 30.0
const DURATION: float = 72.0 / SOURCE_FPS
const START_DELAY: float = 0.05
## 由三个 use_action 帧的真实花心换算的局部坐标。
const ORIGINS: Array[Vector2] = [Vector2(-20,-124), Vector2(33,-127), Vector2(-6,-149)]
## 三份原生大阳光错开落点，确保触屏和鼠标均可分别拾取。
const LANDINGS: Array[Vector2] = [Vector2(-65,-15), Vector2(65,-15), Vector2(0,28)]

## 源动作和单次生产组件；展示态不消费事件。
@onready var _visual: Node2D = $Body/BodyCorrect/GoldBloomVisual
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
@onready var _producer: Producer = $CreateSunComponent
## 唯一源时钟，从种下后的短准备时间开始；读档恢复已消费进度。
var _clock: float = -START_DELAY
## 下一未消费源事件索引；单调递增，不在换轮或换格时重新初始化。
var _cursor: int = 0
var _playing_bloom: bool = false
var _finished: bool = false

## 展示实例保持待机；一次性植物不写复生账本，避免已兑现花期重复发放。
func _ready() -> void:
	if character_init_type == E_CharacterInitType.IsNorm:
		death_recording_enabled = false
	super()
	_animation.play(&"idle")
	var battle: bool = character_init_type == E_CharacterInitType.IsNorm and not is_zombie_mode
	set_physics_process(battle)
	if battle:
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

## [param delta] 是有效战斗秒。生产速度及角色冻结影响源动作，不创建延迟脱离母株的定时任务。
func _physics_process(delta: float) -> void:
	if _finished or is_death or is_queued_for_deletion() or is_sleeping or is_cold_frozen() or is_activity_blocked() or get_tree().paused or not phase_allows_attack():
		return
	var game: MainGameManager = Global.main_game # 必须仍在实际出战棋盘。
	if not is_instance_valid(game) or game.is_queued_for_deletion() or not game.is_ancestor_of(self) or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		return
	if not is_instance_valid(plant_cell) or plant_cell.board != game.board or not _producer.is_enabling or not _producer._can_spawn_sun(false):
		return
	var step: float = delta * production_speed_product(speed_factor_product()) / CharacterSkillRuntime.solar_interval_scale_for(self) # 同一生产倍率只使用一次。
	if not is_finite(step) or step <= 0.0:
		return
	_clock = minf(DURATION, _clock + step)
	if _clock < 0.0:
		_animation.advance(step)
		return
	if not _playing_bloom:
		_playing_bloom = true
		_animation.play(&"attack")
	_animation.speed_scale = 1.0
	_animation.seek(_clock, true)
	while _cursor < EVENT_FRAMES.size() and _clock >= float(EVENT_FRAMES[_cursor]) / SOURCE_FPS:
		var event: int = EVENT_PULSES[_cursor] # 非负值为真实产光，负值为原版音效。
		_cursor += 1 # 在外部回调前消费，防止信号同步重入。
		if event == -2:
			SoundManager.play_world_sfx(START_SOUND, self, global_position, -6.0, 1.0, &"goldbloom_start")
		elif event == -1:
			SoundManager.play_world_sfx(FIRE_SOUND, self, global_position, -13.0, 1.0, &"goldbloom_fire")
		else:
			var origin: Vector2 = _visual.to_global(ORIGINS[event])
			var landing: Vector2 = global_position + LANDINGS[event]
			if not _producer.emit_bloom_pulse(event, origin, landing):
				_cursor -= 1 # 同步门禁拒绝则保持尚未兑现的事件，不伪造产出。
				return
		if is_death or is_queued_for_deletion() or game != Global.main_game:
			return
	if _clock >= DURATION and _cursor == EVENT_FRAMES.size():
		_finished = true
		set_physics_process(false)
		# 自然消耗不触发战斗死亡/尸体收益，使用原生退出通知释放占格。
		is_can_death_language = false
		character_death_disappear()

## 保存花期进度，正常保存/加载不会重新消费已经兑现的花朵。
func gat_save_game_data_plant() -> Dictionary:
	var state: Dictionary = super()
	state["goldbloom_clock"] = _clock
	state["goldbloom_cursor"] = _cursor
	return state

## [param state] 的花期索引必须在源时间轴范围内，并与已发生事件相容。
func accepts_save_state(state: Dictionary) -> bool:
	if not super(state):
		return false
	var time: Variant = state.get("goldbloom_clock", -START_DELAY)
	var cursor: Variant = state.get("goldbloom_cursor", 0)
	if not (time is float or time is int) or not is_finite(float(time)) or float(time) < -START_DELAY or float(time) > DURATION or not cursor is int or int(cursor) < 0 or int(cursor) > EVENT_FRAMES.size():
		return false
	return int(cursor) == 0 or float(time) + 0.00001 >= float(EVENT_FRAMES[int(cursor)-1]) / SOURCE_FPS

## [param state] 已通过离树验证；恢复单调游标，不重新播放旧声音或产生旧阳光。
func load_game_data_plant(state: Dictionary) -> void:
	super(state)
	_clock = float(state.get("goldbloom_clock", -START_DELAY))
	_cursor = int(state.get("goldbloom_cursor", 0))
	var pulses: int = 0 # 已消费实际花朵计数从同一持久游标导出。
	for i: int in range(_cursor):
		if EVENT_PULSES[i] >= 0:
			pulses += 1
	_producer.next_pulse = pulses
	if _clock >= 0.0:
		_playing_bloom = true
		_animation.play(&"attack")
		_animation.seek(_clock, true)

## 停战时保留源动作，不让外部动画倍率推进尚未兑现的事件。
func phase_holds_animation() -> bool:
	return not phase_allows_attack()
