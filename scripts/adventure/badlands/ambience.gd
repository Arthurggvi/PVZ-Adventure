## Local environment audio; respects SFX settings and pause, no shared-bus changes.
extends Node

const ROOT := "res://assets/adventure/wonderland/battle/badlands/"
var _wind: AudioStreamPlayer
var _grit: AudioStreamPlayer
var _detail: AudioStreamPlayer2D
var _rng := RandomNumberGenerator.new()
var _next_detail := 12.0
var _details: Array[AudioStream] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.seed = 7148
	_wind = _make_loop("wind_loop.ogg")
	_grit = _make_loop("grit_loop.ogg")
	for name_value: String in ["fence_rattle.wav", "dry_twig.wav", "distant_crow.wav"]:
		var stream := _read_stream(name_value)
		if stream != null:
			_details.append(stream)
	_detail = AudioStreamPlayer2D.new()
	_detail.bus = &"SFX"
	_detail.volume_db = -22.0
	_detail.max_distance = 2000.0
	_detail.attenuation = 0.5
	add_child(_detail)

func _read_stream(file_name: String) -> AudioStream:
	var path := ROOT + file_name
	if not ResourceLoader.exists(path, "AudioStream"):
		return null
	return load(path) as AudioStream

func _make_loop(file_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &"SFX"
	player.volume_db = -65.0
	var stream := _read_stream(file_name) as AudioStreamOggVorbis
	if stream != null:
		stream = stream.duplicate() as AudioStreamOggVorbis
		stream.loop = true
		stream.loop_offset = 0.0
	player.stream = stream
	add_child(player)
	if stream != null:
		player.play()
	return player

func advance(dt: float, wind: float, gust: float) -> void:
	_wind.volume_db = lerpf(-17.0, -5.0, wind)
	_grit.volume_db = lerpf(-35.0, -9.0, gust)
	_next_detail -= dt
	if _next_detail > 0.0 or _details.is_empty():
		return
	# Small foley events follow stronger air movement, not the combat clock.
	if wind < 0.32:
		_next_detail = 3.0
		return
	if not _detail.playing:
		_detail.stream = _details[_rng.randi_range(0, _details.size() - 1)]
		_detail.position = Vector2(_rng.randf_range(-30.0, 1240.0), 185.0)
		_detail.pitch_scale = _rng.randf_range(0.94, 1.06)
		_detail.volume_db = lerpf(-24.0, -16.0, gust)
		_detail.play()
	_next_detail = _rng.randf_range(13.0, 28.0)
