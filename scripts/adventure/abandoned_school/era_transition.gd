## 学校双向走片：由既有环境时钟驱动，仅替换背景与整屏表现。
extends Node

## 本场已有的屏幕渲染门面。
const SignalDisplay := preload("res://scripts/adventure/abandoned_school/signal_display.gd")

## 独立的两段稳定态和两段过渡，不干预战斗阶段。
enum State { REALITY, ENTERING, MEMORY, RETURNING }
## 现实进入胶片的时间（游戏秒）。
const ENTER_SECONDS := 0.65
## 胶片回到现实的时间（游戏秒）。
const RETURN_SECONDS := 0.68
## 断讯、片门、放映机尾音，场景私有资源，不加入启动全局缓存。
const STATIC := preload("res://assets/adventure/wonderland/battle/abandoned_school/signal_static.ogg")
## 机械片门卡扣。
const GATE := preload("res://assets/adventure/wonderland/battle/abandoned_school/film_gate.ogg")
## 片轮转动尾声。
const REEL := preload("res://assets/adventure/wonderland/battle/abandoned_school/film_reel.ogg")
## 外部相位策略接管稳定时长，旧学校保持原停留规则。
var external_schedule: bool = false
signal phase_commit_requested(into_memory: bool)
signal phase_settled

## 只接受明确方向的稳定态请求，不刷新或排队。
func request_phase(into_memory: bool) -> void:
	if (into_memory and state == State.REALITY) or (not into_memory and state == State.MEMORY):
		_start(into_memory)

## 当前表现态，仅供本场导演读取。
var state: State = State.REALITY
## 已经完成的底图替换次数，用于本地验收。
var swap_count := 0
## 同一战场的背景节点。
var _board_art: Sprite2D
## 两张等尺寸、入场预备的 GPU 压缩纹理。
var _ruins: Texture2D
## 昔日彩色底图。
var _memory: Texture2D
## 原来的唯一全屏信号层。
var _display: SignalDisplay
## 统一 SFX 音量设置下的场景音源。
var _audio: AudioStreamPlayer
## 完整记忆停留游戏秒数。
var _memory_seconds := 8.0
## 稳定记忆剩余游戏秒数。
var _remaining := 0.0
## 当前过渡的累计游戏秒数。
var _elapsed := 0.0
## 此次过渡是否已经替换过底图。
var _swapped := false
## 返回期间的新铲除请求，待本次走片结束再接入。
var _queued_enter := false

## [param art] 为正式背景，[param memory] 为已加载白日图，[param display] 为既有全屏层，[param hold] 为停留秒数。
func configure(art: Sprite2D, memory: Texture2D, display: SignalDisplay, hold: float) -> void:
	_board_art = art
	_ruins = art.texture
	_memory = memory
	_display = display
	_memory_seconds = maxf(0.1,hold)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_audio = AudioStreamPlayer.new()
	_audio.bus = &"SFX"
	_audio.volume_db = -12.0
	add_child(_audio)

## 一次真实铲除只发出一次请求；已在胶片内则刷新停留。
func request() -> void:
	match state:
		State.REALITY:
			_start(true)
		State.ENTERING, State.MEMORY:
			_remaining = _memory_seconds
		State.RETURNING:
			_queued_enter = true

## 回到已经提交的战斗相位；结算时不保留临时遮罩或音效。
func align_to_phase(in_memory: bool, show_signal: bool) -> void:
	state = State.MEMORY if in_memory else State.REALITY
	_board_art.texture = _memory if in_memory else _ruins
	_elapsed = 0.0
	_swapped = false
	_queued_enter = false
	_remaining = _memory_seconds
	_audio.stop()
	if is_instance_valid(_display) and _display.is_node_ready():
		_display.set_signal_active(show_signal and not in_memory)
		_display.apply_signal(0.0, 0.0, Vector3.ZERO, Vector3.ZERO, -1.0, Vector2.ZERO, 0.0, 1.0 if in_memory else 0.0)


## [param into_memory] 为真时开始进入，否则开始返回。
func _start(into_memory: bool) -> void:
	state = State.ENTERING if into_memory else State.RETURNING
	_elapsed = 0.0
	_swapped = false
	_display.set_signal_active(true)
	_play(STATIC if into_memory else GATE,1.0 if into_memory else 0.83)

## 通过一个本场音源播放 [param stream]，音量服从 SFX 总线，[param pitch] 为播放速率。
func _play(stream: AudioStream, pitch: float) -> void:
	_audio.stream = stream
	_audio.pitch_scale = pitch
	_audio.play()

## 由环境导演传入 [param dt] 步长和 [param clock] 统一时钟；返回真时本帧由过渡或记忆接管。
func advance(dt: float, clock: float) -> bool:
	if state == State.REALITY:
		return false
	if state == State.MEMORY:
		if external_schedule:
			return true
		_remaining -= dt
		if _remaining > 0.0:
			return true
		_start(false)
		return true
	var entering: bool = state == State.ENTERING # 两个方向各自的时间轴。
	var duration: float = ENTER_SECONDS if entering else RETURN_SECONDS # 过渡完整时长。
	var commit: float = 0.18 if entering else 0.28 # 只有完全断讯时可替换底图。
	var old: float = _elapsed # 避免跨帧重复触发音效。
	_elapsed = minf(_elapsed+dt,duration)
	if not _swapped and _elapsed >= commit:
		# 即使低帧率跳过峰值，也强制保留完整断讯的提交帧，不暴露旧图切新图。
		_elapsed = commit
		_board_art.texture = _memory if entering else _ruins
		_swapped = true
		swap_count += 1
		if external_schedule:
			phase_commit_requested.emit(entering)
			# 提交时攻击回调可能同步认领胜利，禁止重新覆盖结算画面。
			if state != (State.ENTERING if entering else State.RETURNING):
				return true
	var gate_cue: float = 0.24 if entering else 0.18 # 片门或断讯的交接声。
	var tail_cue: float = 0.43 if entering else 0.40 # 进入片轮尾音或返回时的回锁轻响。
	if old < gate_cue and _elapsed >= gate_cue:
		_play(GATE if entering else STATIC,1.0)
	if old < tail_cue and _elapsed >= tail_cue:
		_play(REEL if entering else GATE,1.0 if entering else 0.75)
	_present(entering,clock)
	if _elapsed >= duration:
		if entering:
			state = State.MEMORY
			_remaining = _memory_seconds
			_display.set_signal_active(false)
		else:
			state = State.REALITY
			if _queued_enter:
				_queued_enter = false
				_start(true)
		if external_schedule:
			phase_settled.emit()
	return true

## 稳定黑白为全湿声，稳定胶片为原曲。预留音频缓冲时间，从遮蔽前沿开始淡化。
func radio_mix() -> float:
	match state:
		State.ENTERING: return 1.0 - smoothstep(0.04, 0.40, _elapsed)
		State.MEMORY: return 0.0
		State.RETURNING: return smoothstep(0.06, 0.44, _elapsed)
	return 1.0

## [param entering] 为方向，[param clock] 仅用于噪声相位。画面遮蔽、色彩与声音服从同一个时钟。
func _present(entering: bool, clock: float) -> void:
	var t: float = _elapsed # 当前走片阶段的游戏秒数。
	var color: float # 原始 RGB 恢复比例。
	var loss: float # 雪花信号遮蔽，1 时完全看不到场景。
	var noise: float # 电子故障的增量。
	var gate := Vector3(-2.0,0.0,0.0) # 帧间黑带中心、半宽和遮蔽强度。
	var exposure: float # 胶片曝光恢复倍率。
	var grain: float # 机械胶片细粒，不使用额外纹理。
	var tear := Vector3.ZERO # 撕裂条带的显示及输入共用参数。
	var tracking := -1.0 # 返回现实的追踪回锁线。
	if entering:
		loss = smoothstep(0.00,0.12,t)*(1.0-smoothstep(0.24,0.38,t))
		color = smoothstep(0.24,0.49,t)
		noise = smoothstep(0.0,0.08,t)*(1.0-smoothstep(0.23,0.40,t))*0.86
		var pass_progress: float = clampf((t-0.24)/0.19,0.0,1.0) # 帧间隔从画面上边走到底边。
		if t >= 0.24 and t <= 0.43:
			gate = Vector3(lerpf(-0.16,1.16,pass_progress),0.105,1.0)
		exposure = lerpf(0.72,1.0,smoothstep(0.32,0.65,t))
		grain = smoothstep(0.24,0.32,t)*(1.0-smoothstep(0.43,0.65,t))*0.07
		tear = Vector3(0.27,0.065,sin(PI*clampf(t/0.18,0.0,1.0))*0.024)
	else:
		# 先停片熄暗，再让模拟电视雪花接管；背景在完全遮蔽期间换回。
		var pass_progress: float = clampf(t/0.19,0.0,1.0) # 帧间黑带反向上移。
		if t <= 0.19:
			gate = Vector3(lerpf(1.16,-0.16,pass_progress),0.13,1.0)
		loss = smoothstep(0.14,0.23,t)*(1.0-smoothstep(0.34,0.54,t))
		color = 1.0-smoothstep(0.10,0.24,t)
		exposure = 1.0-0.33*smoothstep(0.0,0.15,t)*(1.0-smoothstep(0.22,0.50,t))
		grain = (1.0-smoothstep(0.10,0.24,t))*0.06
		noise = smoothstep(0.13,0.23,t)*(1.0-smoothstep(0.45,0.68,t))*0.92
		if t >= 0.34 and t <= 0.66:
			tracking = lerpf(-0.10,1.10,clampf((t-0.34)/0.32,0.0,1.0))
			tear = Vector3(0.53,0.045,sin(PI*clampf((t-0.34)/0.32,0.0,1.0))*-0.022)
	_display.apply_signal(clock,noise,tear,Vector3.ZERO,tracking,Vector2.ZERO,loss,color,gate,exposure,grain)
