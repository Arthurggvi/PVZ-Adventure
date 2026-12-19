## 单场声音映射租约。既有 SFX 路由继续管理空间、优先级和对象池；不修改原音频。
extends Node

const VOICES: Array[StringName] = [&"Rarrgh", &"Dancer", &"bungee_scream", &"gargantudeath", &"gargantuar_thump", &"BigChomp", &"Throw", &"boing", &"Frozen", &"jack_suprise", &"Puff", &"limbs_pop"]
const FEEDBACK: Array[StringName] = [&"points", &"plant1", &"plant2", &"siren", &"coin"]
const MUSIC: Array[String] = ["res://assets/adventure/audio/mus_town.wav", "res://assets/adventure/wonderland/audio/john_furnace/boss.ogg"]
var _context: CharacterSkillContext
var _rng: RandomNumberGenerator
var _streams: Array[AudioStream] = []
var _active: bool = true
var _clock: float = 0.0
var _next: float = 1.2
var _base_stream: AudioStream
var _applied_stream: AudioStream
var _base_position: float = 0.0
var _base_pitch: float = 1.0
var _applied_pitch: float = 1.0
var _swap_left: float = 0.0
var _music_owned: bool = false

func _init(context: CharacterSkillContext, rng: RandomNumberGenerator) -> void:
	_context = context
	_rng = rng

func _ready() -> void:
	for key: StringName in VOICES:
		var stream: AudioStream = SoundManager._select_stream(SoundManager.SFXCharacterMap.get(key))
		if stream != null:
			_streams.append(stream)
	for key: StringName in FEEDBACK:
		var stream: AudioStream = SoundManager._select_stream(SoundManager.SFXOtherMap.get(key))
		if stream != null:
			_streams.append(stream)
	SoundManager.set_battle_audio_corruption(self)

## [param original] 原声与 [param pitch] 原播放倍率；只替换当前战场声音，保留真实事件和音量限制。
func remap(original: AudioStream, pitch: float) -> Dictionary:
	if not _active or not _context.is_active() or _streams.is_empty():
		return {"stream": original, "pitch": pitch}
	var stream: AudioStream = _streams[_rng.randi_range(0, _streams.size() - 1)] if _rng.randf() < 0.72 else original
	return {"stream": stream, "pitch": clampf(pitch * _rng.randf_range(0.55, 1.85), 0.35, 2.5)}

func _process(delta: float) -> void:
	if not _active or not _context.is_active():
		return
	if SoundManager.owns_rift_music() or SoundManager._current_battle_has_cut_music():
		_restore_music()
		return
	var player: AudioStreamPlayer = SoundManager.bgm_play
	if _music_owned and player.stream != _applied_stream: # 原生 Boss 换曲优先，不抢占其所有权。
		_restore_music()
	if _swap_left > 0.0:
		_swap_left -= delta
		if _swap_left <= 0.0:
			_restore_music()
	_clock += delta
	if _clock >= _next:
		_clock = 0.0
		_next = _rng.randf_range(2.2, 5.5)
		_glitch_music()

func _glitch_music() -> void:
	var player: AudioStreamPlayer = SoundManager.bgm_play
	if not player.playing or player.stream == null:
		return
	if not _music_owned:
		_base_stream = player.stream
		_base_position = player.get_playback_position()
		_base_pitch = player.pitch_scale
		_applied_stream = player.stream
		_music_owned = true
	if _rng.randf() < 0.33:
		var track: AudioStream = load(MUSIC[_rng.randi_range(0, MUSIC.size() - 1)]) as AudioStream
		if track != null:
			player.stream = track
			_applied_stream = track
			player.play(minf(track.get_length() * 0.2, 8.0))
	elif _rng.randf() < 0.5:
		player.seek(maxf(0.0, player.get_playback_position() - _rng.randf_range(0.3, 1.3)))
	_applied_pitch = _rng.randf_range(0.55, 1.65)
	player.pitch_scale = _applied_pitch
	_swap_left = _rng.randf_range(1.5, 4.0)

func _restore_music() -> void:
	if not _music_owned:
		return
	var player: AudioStreamPlayer = SoundManager.bgm_play
	if is_instance_valid(player):
		if is_equal_approx(player.pitch_scale, _applied_pitch):
			player.pitch_scale = _base_pitch
		if player.stream == _applied_stream and _base_stream != _applied_stream:
			var playing: bool = player.playing
			player.stream = _base_stream
			if playing and is_instance_valid(_context.game) and get_tree().current_scene == _context.game and not SoundManager._current_battle_has_cut_music():
				player.play(_base_position)
	_music_owned = false
	_swap_left = 0.0
	_base_stream = null
	_applied_stream = null

func shutdown() -> void:
	if not _active:
		return
	_active = false
	SoundManager.clear_battle_audio_corruption(self)
	_restore_music()
	_streams.clear()
	set_process(false)

func _exit_tree() -> void:
	shutdown()
