## 苍穹公爵蓝、红两阶段共用的精灵播放器。图集换页只影响表现，动作时钟连续推进。
extends Sprite2D

## [param action] 起手帧已就绪并开始播放，可据此同步战斗表现。
signal action_started(action: StringName)
## [param action] 跨过发令、人物消隐或显形时点时发送一次。
signal action_cue(action: StringName)
## [param action] 播完单次时间轴后发送。待机循环不发送。
signal action_finished(action: StringName)
## 退场图集第一次提交完全透明帧，交接战场闪光与音乐。
signal teleport_hidden

## 时间轴和帧几何的资源类型，不引用页纹理。
const Clip = preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_clip.gd")
## 播放期间的图集页读取和释放。
const PageCache = preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_page_cache.gd")
## 唯一循环姿态，命令动作与传送入场结束后归还待机。
const IDLE := &"idle"
## 向前平指的动作，发令标记也是临终定格帧。
const COMMAND := &"command"
## 传送离场放完后保持透明，等待上层显式恢复。
const TELEPORT_OUT := &"teleport_out"
## 从透明尾帧逆向播放原离场素材，一次显形后归还待机。
const TELEPORT_IN := &"teleport_in"
## 两个方向共用同一个几何与时序资源。
const TELEPORT_CLIP = preload("res://resources/adventure/animations/sky_duke/teleport_out.tres")
## 反向动作沿用原图集文件名。
const ART_ACTION := {TELEPORT_IN: TELEPORT_OUT}
## 动作仅读取这四份轻量资源中的时间轴与裁边。
const CLIPS := {
	IDLE: preload("res://resources/adventure/animations/sky_duke/idle.tres"),
	COMMAND: preload("res://resources/adventure/animations/sky_duke/command.tres"),
	&"sky_order": preload("res://resources/adventure/animations/sky_duke/sky_order.tres"),
	TELEPORT_OUT: TELEPORT_CLIP,
	TELEPORT_IN: TELEPORT_CLIP,
}
## 背景加载按实际使用的颜色、动作和页号构造页路径。
const EntryAssets := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_entry_assets.gd")
const PAGE_PATH := EntryAssets.PAGE_PATH
## 浮点累计允许的秒数误差，避免恰好落在关键帧时多等一个渲染帧。
const TIME_EPSILON := 0.00000001

## 本实例的页缓存。同一帧只请求当前动作和一个待切入的窗口。
var _pages := PageCache.new()
## 画布仍在引用的上一页。更新精灵属性到重绘之间，旧绘制命令需要这份强引用。
var _submitted_page: Texture2D
## 正在播放的动作，尚未入场或已离场时为空。
var _action: StringName = &""
## 等候前两页就绪的动作。首次入树自动启动待机。
var _queued_action: StringName = IDLE
## 战斗提交的目标颜色，供当前时间轴和后续动作读取。
var _phase_art := "blue"
## 正在绘制的颜色，目标颜色准备好后才切换。
var _drawn_art := "blue"
## 本轮动作已经推进的有效秒数，待机循环将其取模到周期内。
var _elapsed := 0.0
## 本体行动倍率。全局暂停和倍速由 Godot 帧时间处理。
var _rate := 1.0
## 临终发令停在标记所在的平指原画，等末轮传送显式接管。
var _hold_defeat_command := false


## 接纳 [param action] 时返回 true。入场也可从活动待机或已排队的待机切入，供图鉴复播。
## Consume the transition lease without requesting or synchronously loading any texture.
func adopt_prepared_entrance(pages: Dictionary[String, Texture2D]) -> void:
	_pages.adopt_prepared_entrance(pages)


func request_action(action: StringName) -> bool:
	if not CLIPS.has(action):
		return false
	if action == TELEPORT_IN:
		if _queued_action != IDLE and (_queued_action != &"" or _action not in [&"", IDLE]):
			return false
	elif _queued_action != &"" or _action != (&"" if action == IDLE else IDLE):
		return false
	_queued_action = action
	set_process(true)
	return true


## 本体判定击败时排队离场；预取期间保留现有图像，放弃旧动作的未发标记。
## 正在播放离场时沿用当前进度，重复调用不会重播。
func queue_defeat_departure() -> void:
	_hold_defeat_command = false
	if _action != TELEPORT_OUT:
		_action = &""
		_queued_action = TELEPORT_OUT
	set_process(true)


## 从死亡帧改接最后一次发令，画面定格在向前平指的触发帧。
func queue_defeat_command() -> void:
	_hold_defeat_command = true
	_action = &""
	_queued_action = COMMAND
	set_process(true)


## 为 [param phase] 指定资源颜色，保留当前时间轴与离场状态。
func set_phase(phase: int) -> void:
	_phase_art = "red" if phase >= 2 else "blue"


## 将当前动作速率更新为 [param rate]，0 表示暂停本体的动画时钟。
func set_action_rate(rate: float) -> void:
	_rate = maxf(rate, 0.0)


## 返回当前演出已播放的动作秒数，供场景将传送余波和原画定势对齐。
func action_elapsed() -> float:
	return _elapsed


## 冻结现有画面并放弃尚未播放的图集页，供击败淡出或资源故障时使用。
func stop_playback() -> void:
	set_process(false)
	_queued_action = &""
	_hold_defeat_command = false
	_pages.clear()


## [param delta] 为受全局倍速影响的帧间秒数。资源换页不重置时钟或补发旧事件。
func _process(delta: float) -> void:
	var clip: Clip = CLIPS.get(_action) # 空动作只预取下一段。
	var arriving: bool = _action == TELEPORT_IN and _elapsed + TIME_EPSILON < clip.cue_at(true) # 蓝白前奏之后才认定已显形。
	var holding: bool = _hold_defeat_command and _action == COMMAND # 临终帧上仍要正常发出一次发令信号。
	var next_time: float = _elapsed + delta * _rate # 先算目标帧，给跳帧后的正确页最高优先级。
	var frame_index := 0 # 未开播时，只需要即将切入动作的头两页。
	var wanted: Array[String] = [] # 当前页与后续一页，其后最多追加一个切换窗口。
	var next_action: StringName = _queued_action # 已排队动作优先于命令收势时的待机预取。
	if clip != null:
		next_time = _limit_time(next_time, clip.duration())
		if holding:
			next_time = minf(next_time, clip.cue_seconds)
		frame_index = clip.frame_at(next_time, _action == TELEPORT_IN)
		if not arriving or _phase_art == _drawn_art:
			wanted = _page_window(_drawn_art, _action, clip, frame_index)
		if next_action == &"" and _action != IDLE and _action != TELEPORT_OUT and not arriving \
				and clip.duration() - next_time <= float(Clip.FRAMES_PER_PAGE) / Clip.FPS:
			next_action = IDLE
	var incoming: Array[String] = [] # 新颜色同帧窗口，或新动作起手的头两页。
	if next_action != &"":
		var next_clip: Clip = CLIPS[next_action] # 正向待机和反向入场从图集两端分别起手。
		incoming = _page_window(_phase_art, next_action, next_clip, next_clip.frame_at(0.0, next_action == TELEPORT_IN))
	elif clip != null and _phase_art != _drawn_art:
		incoming = _page_window(_phase_art, _action, clip, frame_index)
	wanted.append_array(incoming)
	_pages.update(wanted)
	if _queued_action != &"":
		if _pages.is_ready(incoming):
			_begin_action(_queued_action)
			return
		if _pages.has_failed(incoming):
			_queued_action = &""
			if _action != IDLE:
				stop_playback()
				return
	if clip == null:
		return
	if next_action == &"" and _pages.is_ready(incoming):
		_drawn_art = _phase_art
	var drawn := false # 显形需本帧实际取得目标画面，不能沿用缺页时保留的前兆帧。
	if arriving and _drawn_art != _phase_art:
		texture = null
	else:
		drawn = _draw_frame(clip, frame_index)
	if arriving and not drawn and next_time + TIME_EPSILON >= clip.cue_at(true):
		return
	_advance_time(clip, next_time)
	if holding and drawn and _action == COMMAND and next_time >= clip.cue_seconds:
		# 精灵保留正在显示的页，其它缓存释放；传送入队时再恢复播放。
		_pages.clear()
		set_process(false)


## 将 [param next_time] 限制到以 [param duration] 为周期或终点的动作秒数。
func _limit_time(next_time: float, duration: float) -> float:
	if next_time < duration - TIME_EPSILON:
		return next_time
	return fposmod(maxf(duration, next_time), duration) if _action == IDLE else duration


## 使用已就绪的窗口启动 [param action]，方向决定起手的素材帧。
func _begin_action(action: StringName) -> void:
	if action != TELEPORT_IN:
		_pages.release_prepared_entrance() # Also drops pages skipped by a large playback step.
	_action = action
	_queued_action = &""
	_elapsed = 0.0
	_drawn_art = _phase_art
	var clip: Clip = CLIPS[action] # 两个传送方向共享同一个素材。
	_draw_frame(clip, clip.frame_at(0.0, action == TELEPORT_IN))
	action_started.emit(action)


## 提交 [param clip] 在 [param next_time] 的动作秒数并处理跨越的时间点。
func _advance_time(clip: Clip, next_time: float) -> void:
	var previous: float = _elapsed # 跨越检测允许单帧跳过事件帧，且同一动作只触发一次。
	_elapsed = next_time
	var action: StringName = _action # 标记观察者可能在回调中立即切到击败离场。
	var cue: float = clip.cue_at(action == TELEPORT_IN) # 反播时这条标记代表人物显形。
	if previous + TIME_EPSILON < cue and _elapsed + TIME_EPSILON >= cue:
		action_cue.emit(action)
	if _action != action or not is_processing() or is_queued_for_deletion() \
			or previous >= clip.duration() or _elapsed < clip.duration():
		return
	if action == TELEPORT_OUT:
		texture = null
		_action = &""
		_pages.clear()
		set_process(false)
	else:
		_queued_action = IDLE
	action_finished.emit(action)


## 返回 [param art]、[param action] 的 [param clip] 在 [param frame_index] 所需的两页路径。
func _page_window(art: String, action: StringName, clip: Clip, frame_index: int) -> Array[String]:
	var result: Array[String] = [] # 按当前页、实际播放方向下一页的顺序请求。
	var pair: Vector2i = clip.page_window(frame_index, action == TELEPORT_IN, action == IDLE) # -1 对应无纹理项。
	var asset: StringName = ART_ACTION.get(action, action) # 入场沿用离场文件。
	if pair.x >= 0:
		result.append(PAGE_PATH % [art, asset, pair.x])
	if pair.y >= 0:
		result.append(PAGE_PATH % [art, asset, pair.y])
	return result


## 为 [param clip] 绘制 [param frame_index]，提交有效内容时返回 true。
## 临时缺页保留上一帧，透明尾帧明确清空。
func _draw_frame(clip: Clip, frame_index: int) -> bool:
	if frame_index >= clip.visible_frame_count:
		var was_visible: bool = texture != null # 只在实际从有内容跨到完全透明时发送。
		texture = null
		if was_visible and _action == TELEPORT_OUT:
			teleport_hidden.emit()
		return false
	var path: String = PAGE_PATH % [_drawn_art, ART_ACTION.get(_action, _action), clip.page_at(frame_index)] # 共用原锚点和图集。
	var page: Texture2D = _pages.texture(path) # 仅从已完成的页读取，不在这里同步导入。
	if page == null:
		return false
	if texture != page:
		texture = page
	offset = clip.draw_offset
	region_rect = clip.region_at(frame_index)
	return true


## 重绘已经替换上一批画布命令，此时才交还旧页。额外至多保留一张仍在显示的图集。
func _draw() -> void:
	if _submitted_page != texture:
		_submitted_page = texture


## 随所属场景卸载待取页及画布提交页，迟到的加载结果不会挂回已离树的精灵。
func _exit_tree() -> void:
	_pages.clear()
	_submitted_page = null
