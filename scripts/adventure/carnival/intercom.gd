## 嘉年华独占的后台电话。只在本场原生暂停菜单真正拿到暂停权后开麦。
## 舞台的唱针、正在说的话、危险倒数、战斗随机数全留在原格。放下听筒就立即交还。
extends Node2D

## 仅借用已有的道具拟音库。剧院冻结时这些声音走菜单自己的音效总线输入。
const Pit := preload("res://scripts/adventure/carnival/orchestra.gd")
## 按钮停留意图，和实际按下后由暂停菜单处理的行为分离。
const BUTTONS := {&"out": ^"Actions/ExitButton",&"again": ^"Actions/RestartButton",&"back": ^"Return"}
## 第一句说完后，鼠标或焦点仍停在同一按钮上才接话。单位为实秒。
const DWELL := 0.72
## 原生战斗宿主。控制权和保存仍由它交接。
var _game: MainGameManager
## 本场唯一的导播，借用它的干音字典、台词通知和本局记忆。
var _desk: Node
## 本局原生菜单，不替换任何按钮或连接。
var _panel: BattlePauseMenu
## 原生暂停牌原本的绘制顺序。接听时整块连同台词举过后来挂入的桌面技能栏。
var _panel_depth := 0
## 只有曝光镜头和字卡的半版电话海报。
var _plate := preload("res://scripts/adventure/carnival/parlour.gd").new()
## 另一部提词器。绝不借走战斗中的音节游标。
var _prompt := preload("res://scripts/adventure/carnival/prompter.gd").new()
## 留给 CV 的独立声道，未配置时始终为空。
var _voice := AudioStreamPlayer.new()
## 一次只响一件道具，主菜单点击仍由原工程出声。
var _prop := AudioStreamPlayer.new()
## 这局第几次主动打开菜单。
var _count := 0
## 上次挂机结束的舞台时刻。只有实际战斗恢复才会往前走。
var _last := -100.0
## 本局最后一次实际说过的暂停词。
var _previous: StringName
## 这一次是否独占本场暂停。
var _live := false
## 本次打开以后的实秒。只在菜单显示时推进。
var _time := 0.0
## 对准按钮以后已经停留的实秒。
var _wait := 0.0
## 还没过停留门槛的按钮，空名不触发反应。
var _candidate: StringName
## 刚才实际得到回话的按钮，和鼠标位置解耦。
var _address: StringName
## 本次暂停已经回过话的按钮。划过、抖动或键盘来回切换都不会反复播。
var _heard: Dictionary[StringName,bool] = {}
## 当前是否压住出口或重开键。松手的实际导航由原生菜单决定。
var _down := false
## 已经启动真实切场后定住最后一格，直到离树或恢复操作。
var _farewell := false
## 当前台词及段号，读完仍可拿最后一页作静止构图。
var _line: StringName
## 段号从零开始，和完整配音的分切表相同。
var _part := 0
## 从本段开头算的台词播放头。
var _clock := 0.0
## 从本段开头算的实秒，声卡未就绪时让画面能自行停住。
var _real := 0.0

## 旁听 [param battle] 的暂停权和原生菜单。[param desk] 提供本关实况，开场或系统暂停不会拨号。
func install(battle: MainGameManager, desk: Node) -> void:
	_game = battle
	_desk = desk
	_panel = battle.get_node(^"%BattlePauseMenu") as BattlePauseMenu
	name = &"BackstagePhone"
	show_behind_parent = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	set_process(false)
	_panel.add_child(self)
	add_child(_plate)
	_plate.hang(_panel)
	_voice.name = &"TelephoneCV"
	_prop.name = &"TelephoneFoley"
	for channel: AudioStreamPlayer in [_voice,_prop]: # 只走音效滑杆，不单独改总线音量。
		channel.bus = &"SFX"
		add_child(channel)
	for id: StringName in BUTTONS: # 键盘、鼠标与触屏按同一对按钮认人。
		var button := _panel.get_node(BUTTONS[id]) as BaseButton # 原生控件保留原本的所有动作。
		button.mouse_entered.connect(_aim.bind(id))
		button.mouse_exited.connect(_leave.bind(id))
		button.focus_entered.connect(_aim.bind(id))
		button.focus_exited.connect(_leave.bind(id))
		if id!=&"back":
			button.button_down.connect(_press.bind(id))
			button.button_up.connect(_release)
			button.pressed.connect(_send_off.bind(id))
	_panel.visibility_changed.connect(_sync)
	TreePauseManager.pause_factors_changed.connect(_sync)
	_game.get_node(^"SceneTransition").transition_failed.connect(_returned)

## 只接受菜单独占的暂停。若点击菜单的延时恰好跨过进屋判负，收回这一份迟到的菜单暂停，防止锁死谢幕。
func _sync() -> void:
	if not is_inside_tree() or not is_instance_valid(_desk) or not is_instance_valid(_desk.house) or get_tree().current_scene!=_game:
		return
	if _game.main_game_progress==MainGameManager.E_MainGameProgress.GAME_OVER and _panel.visible \
			and TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.Menu):
		_panel.hide()
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.Menu)
		return
	var talking: bool = _panel.is_visible_in_tree() and TreePauseManager.is_menu_pause_only() \
			and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME \
			and not _game._round_end_claimed and not _desk.closed and not _desk.film.active # 教学、换幕与其他暂停只冻结。
	if talking==_live:
		return
	_live = talking
	visible = talking
	set_process(talking)
	if not talking:
		_last = _desk.house.clock
		_hang_up()
		return
	_panel_depth = _panel.z_index
	_panel.z_index = maxi(1,_panel_depth) # 只抬本场电话，不挪走技能按钮或改变快捷键。
	_count += 1
	_time = 0.0
	_wait = 0.0
	_candidate = &""
	_address = &""
	_down = false
	_farewell = false
	_heard.clear()
	_previous = _choice()
	_say(_previous)

## 返回符合刚刚战况的开场白。普通过场和主动连续点按各走一套，绝不消费战斗的随机序列。
func _choice() -> StringName:
	if _count==1:
		return &"PA01"
	if _desk.house.clock-_last<1.32 and _previous!=&"PA04":
		return &"PA04"
	if is_instance_valid(_desk.finale) and _previous!=&"PA05":
		return &"PA05"
	var at: Vector2 = _desk.reporter.vanguard # 只用导播亲眼见过的活演员。
	if not at.is_zero_approx() and at.x<446.0 and _previous!=&"PA03":
		return &"PA03"
	return &"PA06" if _previous==&"PA02" or (_count%2==1 and _previous!=&"PA06") else &"PA02"

## 只有停在 [param id] 上才判定意图。单纯弹出菜单时，鼠标刚好在按钮上不会打断第一句。
func _aim(id: StringName) -> void:
	if not _live or _time<0.12 or _down or _farewell or _heard.has(id):
		return
	if not _address.is_empty() and id!=&"back":
		return
	if id==&"back" and _address!=&"out":
		return
	_candidate = id
	_wait = 0.0
	set_process(true)

## 离开 [param id] 只取消还没开始的回话。说出来的后半句仍然听得见。
func _leave(id: StringName) -> void:
	if _candidate==id:
		_candidate = &""

## 手指直接落在 [param id] 时立即给第一格。既不吞输入，也不延长停留时间。
func _press(id: StringName) -> void:
	if not _live or _farewell:
		return
	if _address!=id:
		_reply(id)
	_down = true
	_draw_call()
	set_process(true)

## 按下后拖出，保留刚才那句话，不把拖出算成离场。
func _release() -> void:
	if _down and _live and not _farewell:
		_down = false
		_draw_call()

## [param id] 已由真实按钮处理。用统一过渡的遮幕时间合上笑脸，不给退出再加一层确认。
func _send_off(id: StringName) -> void:
	if not _live or not _game.get_node(^"SceneTransition").busy:
		return
	if _address!=id:
		_reply(id)
	_down = true
	_farewell = true
	_voice.stop()
	_finish(true)
	_sound(&"hangup",-6.8,1.36)
	_draw_call()
	set_process(false)

## 只有过渡失败才恢复原先的暂停面板。玩家仍可重试或继续。
func _returned() -> void:
	if _live and _farewell:
		_farewell = false
		_down = false
		_finish(true)
		_draw_call()
		set_process(true)

## 由 [param id] 区分离开、重开与折返。只有真在出口停过，才会理会折返。
func _reply(id: StringName) -> void:
	_candidate = &""
	_heard[id] = true
	_address = id
	if id==&"again":
		_say(&"EX04")
	elif id==&"back":
		_say(&"EX06" if _line==&"EX01" else &"EX05")
	elif is_instance_valid(_desk.finale):
		_say(&"EX03")
	else:
		_say(&"EX01" if _count%2==1 else &"EX02")

## [param key] 是一件实物拟音，[param db] 与 [param pitch] 为相对增益和速率。无 CV 时也不发人声。
func _sound(key: StringName, db: float, pitch: float) -> void:
	_prop.stream = Pit.LIBRARY[key]
	_prop.volume_db = db
	_prop.pitch_scale = pitch
	_prop.play()

## [param code] 切进另一句时成对结束旧段。对白按钮没有队列，离开菜单也不会补播。
func _say(code: StringName) -> void:
	_finish(true)
	_voice.stop()
	_line = code
	_part = 0
	_start()
	set_process(true)
	_draw_call()
	if code==&"PA04":
		_sound(&"buckle",-11.4,1.47)
	elif code in [&"EX01",&"EX02",&"EX03",&"EX04"]:
		_sound(&"latch",-10.2,1.39)
	elif _count==1 and code==&"PA01":
		_sound(&"pickup",-11.7,1.36)

## 由主导播的实录取表。整句与逐段文件均可用，切到整句第二段不重启音频。
func _start() -> void:
	_real = 0.0
	_clock = 0.0
	_prompt.start(_line,_part,_desk.takes,_desk.syllable_starts,0.0,_desk.segment_starts)
	_plate.compose(_prompt.key,_prompt.text)
	if _prompt.offset==0:
		_voice.stop()
		_voice.stream = _prompt.recording
		if _prompt.recording!=null:
			_voice.play()
	_desk.line_started.emit(_prompt.key,_prompt.text,_prompt.duration)
	if _part>0:
		if _line==&"PA06":
			_sound(&"shutter",-10.2,1.34)
		elif _line==&"EX01":
			_sound(&"perforate",-8.4,1.41)

## 只认完整说出的梗。[param cut] 在中途返回、重开、选择其他按钮或实际退出时为真。
func _finish(cut: bool) -> void:
	var key := _prompt.key # 先归还光标，再通知外部录音监听。
	if key.is_empty():
		return
	_prompt.reset()
	if is_instance_valid(_desk):
		if not cut and key==&"PA01_02":
			_desk.supper = true
		_desk.line_ended.emit(key,cut)

## 停在同一表情上也要有独立的闭口帧。落锤时没有声画倒退。
func _draw_call() -> void:
	_plate.expose(_line,_part,_prompt.sample(_clock),_time,_real,_down)

## 只在暂停期间按 [param delta] 推进独立的实时时钟，静置不补话，确认没有按钮意图后停止逐帧工作。
func _process(delta: float) -> void:
	if not _live or _farewell:
		return
	var dt := delta/maxf(0.01,Engine.time_scale) # 菜单和正常对白等速。
	_time += dt
	_real += dt
	if _candidate!=&"" and _prompt.key.is_empty():
		_wait += dt
		if _wait>=DWELL:
			_reply(_candidate)
			return
	if _prompt.key.is_empty():
		if _down:
			return
		if _candidate.is_empty():
			set_process(false)
		return
	if _prompt.recording!=null and _voice.playing and _real<_prompt.duration+0.4:
		var sound := _voice.get_playback_position()+AudioServer.get_time_since_last_mix() # 听到的那个字才允许动嘴。
		_clock = maxf(_clock,sound-AudioServer.get_output_latency()-_prompt.offset)
	else:
		_clock = maxf(_clock+dt,_real)
	if _clock>=_prompt.duration:
		_finish(false)
		if _part+1<_prompt.Book.LINES[_line].size():
			_part += 1
			_start()
		else:
			_voice.stop()
	_draw_call()

## 立刻终止电话，保证下一帧舞台唱针恢复时不会有一句后台对白串进来。
func _hang_up() -> void:
	if is_instance_valid(_panel):
		_panel.z_index = _panel_depth
	_finish(true)
	_voice.stop()
	_prop.stop()
	_voice.stream = null
	_prop.stream = null
	_candidate = &""

## 切换地图时可能没有菜单隐藏事件，仍要结清最后一条录音通知。
func _exit_tree() -> void:
	if _live:
		_hang_up()
