## 乔的单动作表现控制器：统一身体、特效、原音轨与真实环境受光，不包含自动选招或战斗结算。
extends Node2D
## [param action] 已设置为当前动作后才发送，外部可以只读当前时钟。
signal action_started(action: StringName)
## [param cue] 为只发送一次的阶段事件，供后续正式机制独立订阅。
signal action_cue(cue: StringName)
## [param action] 已完成的动作；发送前本体和控制器已恢复idle。
signal action_finished(action: StringName)
## 资源失败或准备失败独立通知，不伪装成完成。
signal action_failed(action: StringName)
## 固定数量的原画身体节点，动作资源由身体按需驻留。
const Body = preload("res://scripts/character/zombie_boss/joe/joe_body.gd")
## 真实棋盘、植物与当前身体世界锚点。
const Context = preload("res://scripts/character/zombie_boss/joe/joe_context.gd")
## 既有熔炉环境的有界光源租约。
const EnvironmentLink = preload("res://scripts/character/zombie_boss/joe/joe_environment.gd")
## 单招后台资源和主线程分帧准备实体。
const Preparation = preload("res://scripts/character/zombie_boss/joe/joe_action_preparation.gd")
## 原生时间表和一次性镜头事件。
const Timing = preload("res://scripts/character/zombie_boss/joe/joe_action_timing.gd")
## 完整演出时长，包含准备以外的原生起手和收势。
const DURATIONS: Dictionary = Timing.DURATIONS
## 每招唯一的阶段事件表。
const CUES: Dictionary = Timing.CUES
## 已有的单束蓝白落雷，复用其主干、分支和脚下余光。
const ThunderStrike = preload("res://scripts/adventure/research/cactus_thunder_strike.gd")
## 现有一次雷击的音效，在出生脚点通过当前战场的音效池播放。
const ENTRANCE_SOUND: AudioStream = preload("res://resources/audio/sfx/cactus_thunder_strike.wav")
## 入场开始至主闪的秒数，首帧留空给落雷现身。
const ENTRANCE_STRIKE_TIME: float = 0.14
## 主闪后的收势秒数，覆盖落雷原有的地面余光。
const ENTRANCE_TAIL: float = 0.64
## 世界像素身高，按最新要求比同脚点约翰310更小一档，不通过镜头改变视觉比例。
@export var body_height: float = 270.0
## 外部只读当前动作；idle时才接纳新动作。
var action: StringName = &"idle"
## 外部只读的实际动作秒数，动作结束后归零。
var elapsed: float = 0.0
## 唯一常驻身体实例。
var _body: Body
## 本招共享上下文，不持有跨战斗强引用。
var _context: Context = Context.new()
## 当前环境租约，仅清除自己的光源。
var _environment: EnvironmentLink = EnvironmentLink.new()
## 可选战斗适配；只读同一时钟并按事件结算，不替换演出。
var combat: Node
## 当前招的动态特效节点，结束时立即停止并排队释放。
var _fx: Node2D
## 召唤的同一演员驱动；正式演员落地后由Manager继续持有。
var _giants: Node2D
## 唯一当前准备实体，支持提前预取但不驻留其他三招。
var _preparation: Preparation
## 当前已请求或预取的动作，idle表示无资源组。
var _pending: StringName = &"idle"
## 接纳play_action后就绪才启动；单纯prepare_action不播放。
var _start_requested: bool = false
## 当前原音轨的唯一播放器。
var _audio: AudioStreamPlayer
## 借用既有熔炉盘面纹理，退出时归还引用。
var _disk: Texture2D
## 跨动作连续的身体呼吸时钟。
var _clock: float = 0.0
## 下一条待发事件，保证低帧率越过多事件时仍各发一次。
var _cue_index: int = 0
## 动作代号抵御事件回调中停止后立刻重播同名动作的同步重入。
var _generation: int = 0
## 仅闪电入场期间存在的单束放电节点，随演出取消或结束释放。
var _entrance_fx: ThunderStrike
var _death_owned:bool=false
## 常驻资源仅身体待机与一个播放器；特效、巨人和音轨均按动作创建。
func _ready() -> void:
	_body = Body.new()
	_body.name = "JoeBody"
	_body.body_height = body_height
	add_child(_body)
	_audio = AudioStreamPlayer.new()
	if AudioServer.get_bus_index(&"SFX") >= 0:
		_audio.bus = &"SFX"
	add_child(_audio)
	_bind_environment()
	_body.set_lighting([], _disk)
## 单束落雷命中正式出生脚点时显形，复用待机身体和场景光通道。
func play_entrance() -> void:
	if _death_owned or action != &"idle":
		return
	stop()
	action = &"entrance"
	_body.hide()
	_entrance_fx = ThunderStrike.new()
	add_child(_entrance_fx)


## 以 [param delta] 个游戏秒推进闪现，雷声、显形与银蓝反光共用同一主闪。
func _advance_entrance(delta: float) -> void:
	var previous: float = elapsed # 上一帧时刻，用于保证只触发一次雷击。
	elapsed += delta
	if elapsed < ENTRANCE_STRIKE_TIME:
		return
	var foot: Vector2 = _body.global_position # 与待机阴影和棋盘出生脚点共用世界锚点。
	var age: float = elapsed - ENTRANCE_STRIKE_TIME # 主闪以后已过的秒数。
	if previous < ENTRANCE_STRIKE_TIME:
		_entrance_fx.strike(foot, Vector2(0.34, 0.13) * body_height)
		SoundManager.play_world_sfx(ENTRANCE_SOUND, self, foot, -2.0, 1.0, &"joe_entrance", true, 5)
		_body.show()
	_body.modulate.a = lerpf(0.62, 1.0, smoothstep(0.0, 0.09, age))
	_body.sample(0.0, _clock)
	var flash: float = 1.0 - smoothstep(0.025, 0.28, age) # 角色旁的反照先亮后退，让余电保留轮廓。
	var lights: Array[Vector4] = [Vector4(foot.x, foot.y - body_height * 0.40, body_height * 1.12, flash * 1.6)] # 雷击只照亮脚点附近。
	_body.set_lighting(lights, _disk)
	_environment.update(lights, flash * 0.42)
	if age >= ENTRANCE_TAIL:
		stop()


## 在idle提前准备 [param request]；后台读取和分帧创建继续进行，不提前播放。
func prepare_action(request: StringName) -> bool:
	if _death_owned or not is_node_ready() or action != &"idle" or not DURATIONS.has(request): return false
	if _pending == request and is_instance_valid(_preparation): return true
	stop()
	_bind_environment()
	_context.configure(self, body_height)
	_context.refresh(_body.anchors, _body.state)
	_preparation = Preparation.new(); add_child(_preparation)
	_pending = request
	if _preparation.begin(request, _body, combat) != OK:
		stop(); return false
	return true
## 接纳即返回；action_started仅在准备完成后发出，动作时钟不会吞掉起手。
func play_action(request: StringName) -> bool:
	if action == &"entrance" and DURATIONS.has(request):
		stop() # 明确的技能指令可以提前结束纯表现入场。
	if not prepare_action(request): return false
	_context.refresh(_body.anchors, _body.state) # 沿用已准备的目标和壁面轮廓，不能清空后又误判几何缓存仍有效。
	_preparation.refresh_layout(_context.data)
	action = request; elapsed = 0.0; _cue_index = 0
	_start_requested = true
	return true
## 只查询 [param request] 的现成准备结果，绝不阻塞读取。
func is_action_ready(request: StringName) -> bool:
	return _pending == request and is_instance_valid(_preparation) and _preparation.is_prepared()
## 输出当前准备的真实切片开销；不会暴露或延长资源引用。
func get_preparation_metrics() -> Dictionary:
	return _preparation.timings.duplicate(true) if is_instance_valid(_preparation) else {}
## 真实战斗适配器读取同一时钟上下文与目标，不在另一套坐标中重新索敌。
func context_for_action() -> RefCounted:
	return _context
## 就绪后统一启动身体、特效、音轨和事件；更新目标但保持共享字典身份。
func _start_action() -> void:
	_start_requested = false
	_preparation.activated = true
	_body.select(action) # 使用准备时同一份目标与几何，避免清掉真实屏障轮廓。
	_fx = _preparation.fx; _giants = _preparation.giants
	_audio.stream = _preparation.sound
	_fx.show(); _sample(); _audio.play()
	action_started.emit(action)
## [param delta] 仅推进本实例的实际动画时钟，游戏暂停仍沿用原场景树语义。
func _process(delta: float) -> void:
	_clock += delta
	if action == &"entrance":
		_advance_entrance(delta)
		return
	if is_instance_valid(_preparation) and not _preparation.is_prepared():
		_body.sample(0.0, _clock)
		_context.refresh(_body.anchors, _body.state)
		var status: int = _preparation.advance(_body, _context.data) # 主线程每帧一个准备阶段。
		if status == ResourceLoader.THREAD_LOAD_FAILED:
			var failed: StringName = _pending # stop会清除请求，先记录失败来源。
			stop(); action_failed.emit(failed)
		return
	if _start_requested:
		_start_action(); return
	if action == &"idle":
		_body.sample(0.0, _clock)
		return
	var current: StringName = action # 事件订阅者允许主动停止演出，后续不能误完成另一动作。
	var generation: int = _generation # 字符串相同也不代表仍是本次动作。
	elapsed = minf(elapsed + delta, float(DURATIONS[current]))
	_sample()
	var events: Array = Timing.events(current, _context.data.get("summon_points", PackedVector2Array()).size()) # 已排序的一次性事件表。
	while _cue_index < events.size() and elapsed >= float(events[_cue_index][0]):
		var cue: StringName = events[_cue_index][1] # 本帧跨过的事件名。
		_cue_index += 1
		Timing.shake(self, cue)
		action_cue.emit(cue)
		if action != current or _generation != generation:
			return
	if elapsed >= float(DURATIONS[current]):
		stop()
		action_finished.emit(current)
## 同帧依次采样身体、共享锚点、几何和受光；没有第二个技能时钟。
func _sample() -> void:
	_body.sample(elapsed, _clock)
	_context.refresh(_body.anchors, _body.state)
	_context.data.action_time = elapsed
	if is_instance_valid(combat): combat.call("sample", elapsed)
	_fx.call("sample", elapsed)
	var sources: Array[Vector4] = _fx.call("lights") # 各招至多四个世界光源。
	_body.set_lighting(sources, _disk)
	var pressure: float = float(_context.data.strain) # 持续承重与瞬间落雷、坠地使用同一局部场压。
	for source: Vector4 in sources: pressure = maxf(pressure, minf(1.0, source.w * 0.72)) # 爆发真实光强同步驱动周围有机表面反应。
	_environment.update(sources, pressure)
	if is_instance_valid(_giants):
		_giants.sample(elapsed)
		_giants.set_lighting(sources, _disk)
## 重新接入当前实际战场，场外图鉴保持独立展示且不触及上一局环境。
func _bind_environment() -> void:
	_environment.bind(self, _body.lighting_materials())
	_disk = null
	var game: Node = Global.main_game # 正式战场可能尚未进入或已卸载。
	if is_instance_valid(game) and game.is_ancestor_of(self):
		var director: Node = game.get_node_or_null("FurnaceDirector") # 复用既有盘面光场。
		if director != null and director.has_method("john_disk_texture"):
			_disk = director.call("john_disk_texture") as Texture2D
## 停止当招并释放资源引用；取消不会等待后台线程结束。
func _release_action() -> void:
	if is_instance_valid(_entrance_fx):
		_entrance_fx.hide()
		_entrance_fx.queue_free()
		_entrance_fx = null
		if is_instance_valid(_body):
			_body.modulate.a = 1.0
			_body.show()
			_body.set_lighting([], _disk)
	if is_instance_valid(combat): combat.call("stop")
	if is_instance_valid(_preparation): _preparation.stop(); _preparation.queue_free()
	_preparation = null; _fx = null; _giants = null
	_pending = &"idle"; _start_requested = false
	if is_instance_valid(_audio): _audio.stop(); _audio.stream = null
	_context.clear(); _environment.update([], 0.0)
## 外部可主动打断；恢复待机且允许下一次外部请求，不修改真实场景机制。
## 交接后保留同一真实身体，旧调度器的 stop 只能撤回旧动作。
func take_death_body()->void:
	if _death_owned:return
	_death_owned=true;_generation+=1
	_release_action();set_process(false)
func stop() -> void:
	if _death_owned:return
	_generation += 1
	_release_action()
	action = &"idle"
	elapsed = 0.0
	if is_instance_valid(_body):
		_body.select(&"idle")
		_body.sample(0.0, _clock)
		_body.set_lighting([], _disk)
## 离场统一清除光源、音轨、演员和借用纹理，不误清其他角色的租约。
func _exit_tree() -> void:
	_release_action()
	_environment.release()
	_disk = null
## 公开当前原音轨播放器供战场混音借用，不创建播放器或改变动作生命周期。
func get_boss_audio_players() -> Dictionary:
	return {"kind": &"joe", "skill": [_audio], "idle": []}
