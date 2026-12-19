extends Node2D
class_name WhiteDukeVisual
## Visual adapter: the 21 native Jackson Sprite2D nodes and six original .tres animations
## live in white_duke_visual.tscn. No parallel skeleton or keyframe authoring.
const Appearance = preload("res://scripts/character/zombie_boss/white_duke/white_duke_appearance.gd")
const AppearanceBinding = preload("res://scripts/character/zombie_boss/white_duke/white_duke_appearance_binding.gd")
## 本角色独占场景的固定外观依赖；不在全局注册表提前加载。
@export var appearance: Appearance
var _appearance_binding := AppearanceBinding.new()
## 仅本次入场的原动画与独占副本。外部未准备、配置已替换时仍由角色自行复制。
var _prepared_clips: Dictionary[Animation, Animation] = {}
## 原版 [code]point[/code] 动画中手指首次举到最高处的关键帧时间，单位为秒。
const SUMMON_POSE_PEAK := 0.666667
## 二阶段召唤抬手时播放的反向吸气，长度决定提前触发的时间。
const PHASE_TWO_SUMMON_INHALE := preload("res://resources/audio/sfx/white_duke_summon_inhale.wav")
## 二阶段召唤音效，按顺序轮换，每次只播放一个和弦。
const PHASE_TWO_SUMMON_SOUNDS: Array[AudioStream] = [
	preload("res://resources/audio/sfx/white_duke_summon_01.wav"),
	preload("res://resources/audio/sfx/white_duke_summon_02.wav"),
]
## 每日试炼的局部冷焰与湿地反光，和原生聚光灯共用身体动画。
const TRIAL_PRESENCE_SHADER: Shader = preload("res://shaders/white_duke_trial_presence.gdshader")
@onready var player: AnimationPlayer = $AnimationPlayer
@onready var _parts: Node2D = $Body/BodyCorrect
@onready var _phase_fx: WhiteFlameSpotlightEffect = $Phase2FX
@onready var _teleport: BossTeleportEffect = $TeleportFX
var _phase_two := false
## 本实例下次召唤要播放的和弦索引。
var _next_summon_sound := 0
## 仅为试炼版创建的实例级材质。
var _trial_presence: ShaderMaterial
## 随战斗推进的流光时间，单位秒。
var _trial_presence_time: float = 0.0
## 从冷蓝到淡紫的阶段变化权重。
var _trial_presence_phase: float = 0.0

func _ready() -> void:
	_appearance_binding.configure(_parts, appearance)
	_prepare_animations()
	player.animation_finished.connect(_on_action_finished)
	set_phase2(false)
	play_idle()
	set_process(false)

## 给实战中的试炼白爵士加上脚下的水光和绕过衣摆的冷焰。
func enable_trial_presence() -> void:
	_trial_presence = ShaderMaterial.new()
	_trial_presence.shader = TRIAL_PRESENCE_SHADER
	var reflection := ColorRect.new() # 画布下部为脚下湿地，冷焰从这里升向肩后。
	reflection.position = Vector2(-148.0, -166.0)
	reflection.size = Vector2(308.0, 218.0)
	reflection.z_index = -4
	reflection.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reflection.material = _trial_presence
	$Body.add_child(reflection)
	set_process(true)

## 用 [param delta] 个有效秒数推进冷焰，传送时随身体一起显隐。
func _process(delta: float) -> void:
	_trial_presence_time += delta
	_trial_presence_phase = move_toward(_trial_presence_phase, 1.0 if _phase_two else 0.0, delta * 1.8)
	_trial_presence.set_shader_parameter(&"elapsed", _trial_presence_time)
	_trial_presence.set_shader_parameter(&"phase", _trial_presence_phase)

## 从战场接收可独占的 [param clips]，不修改原版资源。只允许在入树前交付。
func accept_prepared_clips(clips: Dictionary[Animation, Animation]) -> void:
	if not is_inside_tree():
		_prepared_clips = clips


## 每个动画名都使用独立的可写副本，不能让手势换图或召唤回调影响另一位角色。
func _prepare_animations() -> void:
	var library := AnimationLibrary.new() # 同一动画库保留全部原始轨道顺序。
	for clip_name: StringName in player.get_animation_list(): # 模型实际引用的动作。
		var original: Animation = player.get_animation(clip_name) # 原纹理身份不依赖深复制后的资源路径。
		var clip: Animation = _prepared_clips.get(original) # 按资源身份匹配，不按同名动作猜测。
		if clip == null:
			clip = original.duplicate(true)
		else:
			_prepared_clips.erase(original)
		for i in range(clip.get_track_count()): # 只停用原角色的方法回调，保留画面关键帧。
			if clip.track_get_type(i) == Animation.TYPE_METHOD:
				clip.track_set_enabled(i, false)
		_appearance_binding.register_animation(original, clip)
		if clip_name == &"point":
			# 在白爵士的动画副本上安排吸气，并沿用原版抬手关键帧触发聚光灯。
			var cue_track := clip.add_track(Animation.TYPE_METHOD) # 召唤音效和聚光灯共用的回调轨。
			clip.track_set_path(cue_track, ^".")
			clip.track_insert_key(cue_track, SUMMON_POSE_PEAK - PHASE_TWO_SUMMON_INHALE.get_length(), {
				"method": &"_play_summon_inhale",
				"args": [],
			})
			clip.track_insert_key(cue_track, SUMMON_POSE_PEAK, {
				"method": &"_play_summon_spotlight",
				"args": [],
			})
		library.add_animation(clip_name, clip)
	_prepared_clips.clear()
	player.remove_animation_library(&"")
	player.add_animation_library(&"", library)
	player.get_animation(&"moonwalk").loop_mode = Animation.LOOP_LINEAR
	player.get_animation(&"walk").loop_mode = Animation.LOOP_LINEAR
	library.add_animation(&"teleport_in", BossTeleportAnimationFactory.build(true))
	library.add_animation(&"teleport_out", BossTeleportAnimationFactory.build(false))

## 保持既有阶段切换事务；纹理与手势均从已装配的固定外观清单取得。
func set_phase2(enabled: bool) -> void:
	_phase_two = enabled
	_appearance_binding.apply_parts(enabled)
	_phase_fx.set_active(enabled)
	_appearance_binding.apply_hands(enabled)

func play_idle() -> void:
	# Actual Jackson show-state looping animation (no native "idle" clip exists).
	player.play(&"moonwalk")

func get_idle_duration() -> float:
	return player.get_animation(&"moonwalk").length / player.speed_scale

## 播放召唤动作；抬手到最高处时由动画轨触发聚光灯。
func play_summon() -> void:
	player.play(&"point")

## 二阶段抬手时播放反向吸气，按当前动画速度调整时长，让尾端贴合主和弦。
func _play_summon_inhale() -> void:
	if _phase_two and player.speed_scale > 0.0:
		SoundManager.play_sfx_with_pool(PHASE_TWO_SUMMON_INHALE, 0.0, player.speed_scale, false)

## 在抬手最高帧播放召唤聚光灯，二阶段同时触发变色、泛光、全屏心跳和召唤音效。
func _play_summon_spotlight() -> void:
	_phase_fx.summon_spotlight(_phase_two)
	if _phase_two:
		# 每次心跳都要有对应的声音，跳过音效池的重复播放过滤。
		SoundManager.play_sfx_with_pool(PHASE_TWO_SUMMON_SOUNDS[_next_summon_sound], 0.0, 1.0, false)
		_next_summon_sound = (_next_summon_sound + 1) % PHASE_TWO_SUMMON_SOUNDS.size()

func play_teleport_in() -> void:
	_set_boss_shadow_visible(false)
	_phase_fx.suspend_for_teleport()
	$Body.visible = true
	$Body.modulate.a = 0.0
	_phase_fx.visible = _phase_two
	_phase_fx.modulate.a = 0.0
	_teleport.begin(true)
	player.play(&"teleport_in")

func play_teleport_out() -> void:
	_phase_fx.suspend_for_teleport()
	$Body.visible = true
	$Body.modulate.a = 1.0
	_phase_fx.modulate.a = 1.0
	_teleport.begin(false)
	player.play(&"teleport_out")

func _on_action_finished(action: StringName) -> void:
	match action:
		&"point":
			play_idle()
		&"teleport_in":
			_teleport.finish()
			$Body.modulate.a = 1.0
			_phase_fx.modulate.a = 1.0
			_set_boss_shadow_visible(true)
			play_idle()
		&"teleport_out":
			_teleport.finish()
			$Body.visible = false
			_phase_fx.visible = false
			_set_boss_shadow_visible(false)

func _set_boss_shadow_visible(enabled: bool) -> void:
	var boss: Node = get_parent().get_parent()
	var shadow: CanvasItem = boss.get_node_or_null("Shadow") as CanvasItem
	if shadow != null:
		shadow.visible = enabled
