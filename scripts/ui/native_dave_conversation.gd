## 原版顺序戴夫对话的可复用封装；不重写动画状态机、气泡、语音或逐句循环。
extends Control

## 当前句子已显示；[param index] 为零基索引，供业务层处理赠卡等事件。
signal line_started(index: int)
## 原版离场结束或主动跳过成功后发出，组件随即释放。
signal finished
## 原生最后一句已推进；演出可保留演员继续手持动作。
signal dialogue_completed
var retain_actor_on_completion: bool = false
## 原版逻辑坐标。外层画布可整体缩放，手机只扩展气泡可用的纸面。
const NATIVE_SIZE := Vector2(1066, 600)
## 可选临时屏蔽原BGM播放器，保留音量、静音及曲目；默认不影响其他原版对话。
var suppress_bgm := false
## 本次暂时接管的原播放器，不创建并行音乐系统。
var bgm_player: AudioStreamPlayer
## 进入前的暂停状态，任何退出路径都须原样恢复。
var bgm_was_paused := false
## 原版对话资源，配置后交给CrazyDave.init_dave执行。
var dialogue_resource: CrazyDaveDialogResource
## 业务完成前的可选校验；失败时保留当前原版气泡，允许点击重试。
var completion_guard: Callable
## 各句最短显示秒数，只限制输入，不控制原版动画。
var line_holds: Dictionary
## 原场景实例，AnimationTree始终交给原版脚本管理。
var actor: CrazyDave
## 当前原版句子，-1代表仍在进场。
var line_index := -1
## 已获准完成，阻止重复点击及重复持久化。
var closing := false
## 结束信号只发一次。
var ended := false
## 随组件销毁的单次停顿计时器，不使用跨场景await回调。
var hold_timer: Timer
## 最后由此对话启动的戴夫语音，关闭时只停止同一音轨。
var owned_voice: AudioStream
## 惊叫和离场表现只有有限等待时间，不持有永久业务锁。
const REACTION_HOLD_SECONDS := 1.75
const LEAVE_TIMEOUT_SECONDS := 3.0
const ENTER_TIMEOUT_SECONDS := 4.0
var auto_advance_final := false
var finish_timer: Timer
var enter_timer: Timer

## 入树前配置。[param resource] 为原版资源；[param guard] 决定能否结束；[param holds] 为句索引到秒数。
func configure(resource: CrazyDaveDialogResource, guard: Callable = Callable(), holds: Dictionary = {}) -> void:
	dialogue_resource = resource
	completion_guard = guard
	line_holds = holds.duplicate()

## 原版进场动画完成后自动调用start_dialog；封装层不手动播放或推进动画。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	assert(dialogue_resource != null and not dialogue_resource.dialog_detail_list.is_empty())
	assert(not dialogue_resource.is_long_time_dave, "此封装用于一次性顺序对话，商店继续使用原生常驻接口")
	for detail: CrazyDaveDialogDetailResource in dialogue_resource.dialog_detail_list: # 选项分支仍由原版场景及业务直接管理。
		assert(not detail.is_choosed, "此封装不接管原生选项对话")
	size = NATIVE_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	if suppress_bgm:
		bgm_player = SoundManager.bgm_play
		bgm_was_paused = bgm_player.stream_paused
		bgm_player.stream_paused = true
	hold_timer = Timer.new()
	hold_timer.one_shot = true
	hold_timer.ignore_time_scale = true
	hold_timer.timeout.connect(_on_hold_elapsed)
	add_child(hold_timer)
	finish_timer = Timer.new()
	finish_timer.one_shot = true
	finish_timer.ignore_time_scale = true
	finish_timer.timeout.connect(_emit_finished)
	add_child(finish_timer)
	enter_timer = Timer.new()
	enter_timer.one_shot = true
	enter_timer.ignore_time_scale = true
	enter_timer.timeout.connect(_recover_entry)
	add_child(enter_timer)
	actor = SceneRegistry.CRAZY_DAVE.instantiate() as CrazyDave
	actor.retain_after_dialogue = retain_actor_on_completion
	actor.init_dave(dialogue_resource)
	actor.dialogue_completed.connect(_on_dialogue_completed)
	actor.dialog_line_started.connect(_on_line_started)
	actor.signal_dave_leave_end.connect(_emit_finished)
	add_child(actor)
	actor.animation_tree.active = true
	actor.dave_dialog_mouse_press_panel.advance_guard = _can_advance
	_ignore_bubble_input(actor.get_node("SpeechBubble"))
	if line_index < 0:
		enter_timer.start(ENTER_TIMEOUT_SECONDS)

## [param node] 的气泡控件不另行截断输入，点击气泡也由原版点击面板统一接收。
func _ignore_bubble_input(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children(): # 不处理原版选择框或其他场景节点。
		_ignore_bubble_input(child)

## [param index] 由原版顺序循环通知；只管理输入停顿与业务事件。
func _on_line_started(index: int) -> void:
	enter_timer.stop()
	line_index = index
	if Global.mobile.enabled:
		_size_balloon()
	owned_voice = SoundManager.crazy_dave_player.stream
	hold_timer.stop()
	var seconds: float = float(line_holds.get(index, 0.0))
	if dialogue_resource.dialog_detail_list[index].is_crazy:
		seconds = maxf(seconds, REACTION_HOLD_SECONDS)
	if seconds > 0.0:
		hold_timer.start(seconds)
	line_started.emit(index)

## 入场事件丢失也不能使对白停在首句之前；原生演员保证启动幂等。
func _recover_entry() -> void:
	if line_index < 0 and not closing and is_instance_valid(actor):
		actor.start_dialog()

## 本地时间窗口结束不依赖动画状态机的回调顺序。
func _on_hold_elapsed() -> void:
	# 延迟到 Timer 停止且原生逐句循环已经进入等待状态，再自动提交末句。
	if auto_advance_final and line_index == dialogue_resource.dialog_detail_list.size() - 1 and not closing:
		request_advance.call_deferred()

## 拒绝进场期、停顿期和重复输入；最后一句先提交业务，再让原版执行离场。
func _can_advance() -> bool:
	if closing or line_index < 0 or not hold_timer.is_stopped():
		return false
	if line_index == dialogue_resource.dialog_detail_list.size() - 1:
		if completion_guard.is_valid() and not completion_guard.call():
			return false
		closing = true
		if not retain_actor_on_completion:
			finish_timer.start(LEAVE_TIMEOUT_SECONDS)
	return true

## 仍使用原版最后一句的结束信号，保留演员时只解除对话层自己的输入占用。
func _on_dialogue_completed() -> void:
	if retain_actor_on_completion:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialogue_completed.emit()

## 对外推进入口仍走原生面板，不能绕过停顿与结束校验。
func request_advance() -> void:
	actor.dave_dialog_mouse_press_panel.request_advance()

## 跳过可在进场及停顿中使用；校验失败时原气泡和输入状态不变。
func skip() -> void:
	if closing or (completion_guard.is_valid() and not completion_guard.call()):
		return
	closing = true
	_emit_finished()

## 自然结束等原版离场信号；跳过释放全部子节点和等待中的原版点击循环。
func _emit_finished() -> void:
	if ended:
		return
	ended = true
	enter_timer.stop()
	hold_timer.stop()
	finish_timer.stop()
	finished.emit()
	queue_free()

## 场景关闭即停止本地计时器和所属语音，并恢复原播放器的暂停状态；不修改音量或总线静音。
func _exit_tree() -> void:
	if is_instance_valid(hold_timer):
		hold_timer.stop()
	if owned_voice != null and SoundManager.crazy_dave_player.stream == owned_voice:
		SoundManager.crazy_dave_player.stop()
	if is_instance_valid(bgm_player):
		bgm_player.stream_paused = bgm_was_paused

## 只排版当前原生台词，保留动画、姿态、语音时长和业务停顿。
func _size_balloon() -> void:
	var words := actor.speech_text_label # 本地化已经完成，按实际译文排版。
	var bubble := actor.bubble_2 # 沿用原图和朝向演员的气泡尖角。
	var pad := words.get_parent() as MarginContainer # 纸张留白由原控件承载。
	var face := preload("res://assets/fonts/方正少儿_GBK.ttf") # 菜单和冒险书共用的清晰字形。
	var points: int = Global.mobile.font_size(16, 22, 30) # 台词可用较大的正文字号。
	var natural := face.get_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x # 短台词不必留下整段空白。
	var width := clampf(ceilf(natural) + 16.0, 265.0, minf(17.0 * points, 486.0)) # 保留右侧跳过按钮、道具和舞台动作的位置。
	var measure := face.get_multiline_string_size(words.text, HORIZONTAL_ALIGNMENT_CENTER, width, points) # 显式换行与自动折行共同计算纸面高度。
	var ink_height := maxf(111.0, ceilf(measure.y) + 16.0) # 短句仍保留足够的头部和尾部留白。
	words.add_theme_font_override("font", face)
	words.add_theme_font_size_override("font_size", points)
	words.add_theme_color_override("font_color", Color("382c24"))
	words.custom_minimum_size = Vector2(width, ink_height)
	for side: StringName in [&"margin_left", &"margin_right"]: # 贴近气泡边线的位置不承载文字。
		pad.add_theme_constant_override(side, 22)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 16)
	pad.size = Vector2(width + 44, ink_height + 32)
	bubble.size = Vector2(width + 44, (ink_height + 32) / .86)
