## 奇境对白的镜头与动作。仅接收既有播放器发出的句信号，随同一对话节点释放。
extends Control

## 航线剧情身份、传送机预制体和镜头特效按需加载。
const Steps = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
const Onboarding = preload("res://scripts/adventure/quests/quest_onboarding_service.gd")
const FX = preload("res://scripts/adventure/tutorial/wonderland_story_effects.gd")
const LENS = preload("res://shaders/adventure/wonderland_story_lens.gdshader")
const PROP := "res://scenes/adventure/story/teleporter_prop.tscn"
## 同一原版骨架在镜头内的站位和裁切比例。
const REST := Vector2(91, 48)
const POSE_SCALE := Vector2(0.68, 0.68)
## 气泡只调整锚点，原样使用已有尺寸、字体和贴图。
const BUBBLE_HOME := Vector2(276, 38)
## 以上半身为拉入轴，避免整幅立绘围绕屏幕边旋转。
const PULL_PIVOT := Vector2(125, 330)

## 动作所在段落和触发场景，用于选择机器触地位置。
var step: String
var _scene_path: String
## 与既有戴夫对话画布使用同一变换的局部特效层。
var _deck: Control
var _effects: Node2D
var _lens: ShaderMaterial
## 仅控制装饰骨架、原气泡锚点与原生手部道具。
var _body: Node2D
var _bubble: Control
var _machine: Node2D
## 齿轮反馈和电机底层同走 SFX 总线。
var _sound: AudioStreamPlayer
var _motor: AudioStreamPlayer
## 当前表演姿态的局部补间。
var _motion: Tween
## 持续秒数、镜头倾斜目标、当前倾斜强度及传送震动。
var _clock := 0.0
var _roll_amount := 0.0
var _roll_target := 0.0
var _impact := 0.0

## 在现有对白下方放置地图镜头，并按需创建局部道具声效。
func _ready() -> void:
	_scene_path = get_tree().current_scene.scene_file_path
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var copy := BackBufferCopy.new() # 在卷动前读取已经完成绘制的地图，不读取下一层的戴夫。
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	var glass := ColorRect.new() # 输入继续由现有对话面板处理。
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens = ShaderMaterial.new()
	_lens.shader = LENS
	glass.material = _lens
	add_child(glass)
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_deck = Control.new()
	_deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_deck)
	_effects = FX.new()
	_effects.z_index = 2
	_deck.add_child(_effects)
	_sound = _audio_player()
	_motor = _audio_player()

## [param dialogue] 返回原版支持的最短显示秒数，不负责切换句子。
func line_holds(dialogue: CrazyDaveDialogResource) -> Dictionary:
	var result := {} # 长句留出更多阅读时间。
	for index: int in dialogue.dialog_detail_list.size(): # 句数和顺序直接读取原生资源。
		var length: int = dialogue.dialog_detail_list[index].text.length() # 字数对最早可点击时间的修正。
		result[index] = 0.28 + length * 0.031
	match step:
		Steps.EDGAR_ESCAPE:
			result[3] = 0.98
		Steps.WONDERLAND_ARRIVAL:
			result.merge({3: 0.42, 4: 0.38, 5: 0.64, 6: 0.90, 7: 0.72}, true)
		Steps.TELEPORTER_ACCIDENT:
			result.merge({7: 0.98, 8: 0.88, 9: 1.66}, true)
	return result

## [param actor] 是原版播放器已创建的唯一戴夫。AnimationTree 继续驱动口型、帽子和手。
func attach(actor: CrazyDave) -> void:
	_body = actor.get_node("Body")
	_body.position = REST
	_body.scale = POSE_SCALE
	_bubble = actor.get_node("SpeechBubble")
	_bubble.position = BUBBLE_HOME
	_bubble.z_index = 4
	if step == Steps.TELEPORTER_ACCIDENT:
		_machine = actor.all_hand_items[0]
		_machine.scale = Vector2(0.92, 0.92)

## [param origin] 和 [param factor] 沿用现有对白的安全区与等比缩放。
func fit(origin: Vector2, factor: float) -> void:
	_deck.position = origin
	_deck.scale = Vector2.ONE * factor

## [param index] 是已有播放器刚显示的零基句索引。
func play_beat(index: int) -> void:
	match step:
		Steps.EDGAR_ESCAPE:
			if index == 3:
				_reveal_machine()
		Steps.WONDERLAND_ARRIVAL:
			if index in [3, 4, 5, 6]:
				SoundManager.crazy_dave_player.stop() # 留出晕船停顿，呕吐拍使用已有水声和吞咽声。
			_arrival_beat(index)
		Steps.TELEPORTER_ACCIDENT:
			_accident_beat(index)

## 机器带着侧翻惯性落地，机脚以尘粒和接触阴影贴合地表。
func _reveal_machine() -> void:
	_machine = (load(PROP) as PackedScene).instantiate()
	var floor_point := Vector2(403, 443) # 返图时将机器放在营地右侧平地。
	if _scene_path == RiftModeAccess.TOWN:
		floor_point = Vector2(437, 427)
	elif _scene_path == Onboarding.WONDERLAND_SCENE:
		floor_point = Vector2(816, 404)
	_machine.position = floor_point + Vector2(13, -112)
	_machine.rotation = -0.31
	_machine.scale = Vector2(0.99, 0.99)
	_effects.ground = floor_point
	_machine.z_index = 1
	_deck.add_child(_machine)
	var bounce := create_tween() # 重力下落、机脚弹起、落稳。
	bounce.tween_property(_machine, "position", floor_point, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	bounce.tween_callback(func() -> void:
		_effects.dust_age = 0.0
		_play(_sound, "res://assets/rift/ui/sfx/socket.ogg", -5, 0.77))
	bounce.tween_property(_machine, "position:y", floor_point.y - 27, 0.13).set_ease(Tween.EASE_OUT)
	bounce.parallel().tween_property(_machine, "rotation", 0.10, 0.13)
	bounce.tween_property(_machine, "position:y", floor_point.y, 0.24).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	bounce.parallel().tween_property(_machine, "rotation", -0.052, 0.24)
	bounce.tween_callback(func() -> void: _machine.energize(0.08))

## [param index] 的船晃、停顿和冲出都依赖原生台词边界，标点间保留最短停顿。
func _arrival_beat(index: int) -> void:
	match index:
		1:
			_roll_target = 1.0
		2:
			_roll_target = 0.64
		5:
			_motion = create_tween()
			_motion.tween_property(_body, "scale", Vector2(0.77, 0.57), 0.17)
			_motion.parallel().tween_property(_body, "position", REST + Vector2(9, 47), 0.17)
			_motion.tween_callback(func() -> void:
				_play(_sound, "res://assets/rift/ui/sfx/launch_air.ogg", -8, 1.31))
			_motion.tween_property(_body, "position", Vector2(-510, 142), 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			_motion.parallel().tween_property(_body, "rotation", -0.50, 0.28)
			_motion.parallel().tween_property(_body, "scale", Vector2(0.61, 0.72), 0.28)
			_motion.tween_callback(_body.hide)
		6:
			_roll_target = 0.25
			_bubble.position = Vector2(17, 110)
			_effects.wake_age = 0.0
			_play(_sound, "res://assets/audio/sounds/zombiesplash.ogg", -7, 0.88)
			_play(_motor, "res://assets/audio/sounds/gulp.ogg", -3, 0.61)
		7:
			_roll_target = 0.0
			_bubble.position = BUBBLE_HOME
			_body.show()
			_motion = create_tween()
			_motion.tween_property(_body, "position", REST + Vector2(24, -15), 0.29).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			_motion.parallel().tween_property(_body, "rotation", 0.13, 0.29).set_ease(Tween.EASE_OUT)
			_motion.tween_property(_body, "position", REST, 0.33).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_motion.parallel().tween_property(_body, "rotation", 0.0, 0.33)
			_motion.parallel().tween_property(_body, "scale", POSE_SCALE, 0.33)

## [param index] 对应机箱按键、蓄能和启动。最后一句仍由戴夫的原版气泡播报。
func _accident_beat(index: int) -> void:
	match index:
		2: _switch_machine(0.21, -1, 0.87)
		3: _switch_machine(0.37, 0, 1.02)
		5: _switch_machine(0.45, 2, 1.30)
		6: _switch_machine(0.68, 1, 0.91)
		7:
			_effects.charge = 0.53
			_play(_motor, "res://assets/rift/ui/sfx/launch_tension.ogg", -8, 0.75)
		8:
			_effects.charge = 0.92
			_machine.energize(1.0)
		9:
			# 尖叫用原版无手持的应激姿势，电机脱离手部后随骨架吸入。
			_machine.reparent(_body, true)
			_machine.show()
			_effects.fire_age = 0.0
			_play(_motor, "res://assets/audio/sounds/portal.ogg", -3, 0.87)
			_play(_sound, "res://assets/rift/ui/sfx/launch_tear.ogg", -5, 0.91)
			_motion = create_tween()
			_motion.tween_method(_pull_pose, 0.0, 1.0, 0.74)
			_motion.tween_callback(_body.hide)

## [param progress] 从反冲过渡到环向收束，保留手持姿势和原版口型。
func _pull_pose(progress: float) -> void:
	var arc: float = sin(PI * progress) # 入门前的拉扯弧高。
	var pull: float = ease(progress, 1.8) # 前半拍反冲，后半拍加速入门。
	var pivot: Vector2 = (REST + PULL_PIVOT * POSE_SCALE).lerp(FX.PORTAL, pull) + Vector2(-19, -53) * arc
	_body.rotation = 0.8 * pull - 0.23 * arc
	_body.scale = POSE_SCALE.lerp(Vector2(0.025, 0.16), pull)
	_body.position = pivot - (PULL_PIVOT * _body.scale).rotated(_body.rotation)

## [param power] 为新电量，[param button] 是实际亮起的按钮，[param pitch] 使不同开关可听辨。
func _switch_machine(power: float, button: int, pitch: float) -> void:
	_machine.energize(power, button)
	_play(_sound, "res://assets/rift/ui/sfx/tap.ogg", -5, pitch)
	if is_instance_valid(_motion):
		_motion.kill()
	_motion = create_tween()
	_motion.tween_property(_machine, "rotation", -0.085, 0.074)
	_motion.tween_property(_machine, "rotation", 0.0, 0.22).set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT)

## [param delta] 统一限制为单帧最多 50 ms，避免切场卡顿直接跨过关键帧。
func _process(delta: float) -> void:
	var tick: float = minf(delta, 0.05) # 演出和局部镜头使用同一个连续时钟。
	_clock += tick
	_roll_amount = move_toward(_roll_amount, _roll_target, tick * 1.8)
	_effects.seconds = _clock
	if _effects.dust_age >= 0.0:
		_effects.dust_age += tick
	if _effects.wake_age >= 0.0:
		_effects.wake_age += tick
	if _effects.fire_age >= 0.0:
		_effects.fire_age += tick
		_impact = sin(_effects.fire_age * PI * 1.12) * (1.0 - smoothstep(0.52, 0.89, _effects.fire_age))
	_effects.queue_redraw()
	_lens.set_shader_parameter(&"clock_seconds", _clock)
	_lens.set_shader_parameter(&"board_roll", _roll_amount)
	_lens.set_shader_parameter(&"portal_impulse", _impact)

## 返回一个只属于当前演出的 SFX 播放器。
func _audio_player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new() # 跟随场景释放，尊重玩家音量设置。
	player.bus = &"SFX"
	add_child(player)
	return player

## [param player] 播放 [param path] 的既有音效；[param db] 和 [param pitch] 用于混音和动作重音。
func _play(player: AudioStreamPlayer, path: String, db: float, pitch: float) -> void:
	player.stream = load(path) as AudioStream
	player.volume_db = db
	player.pitch_scale = pitch
	player.play()
