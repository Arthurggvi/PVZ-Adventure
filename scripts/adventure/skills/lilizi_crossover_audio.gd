## 事件私有原声通道，不经过 UNDEFINED 的音效随机映射。
extends Node
const ROOT: String = "res://assets/adventure/ui/player/crossover/"
const CUES: Dictionary = {
	&"tower": ["isaac_tower", "isaac_explode0", "isaac_explode1"],
	&"harming": ["mc_throw", "mc_shatter", "mc_hurt"],
	&"tnt": ["mc_tnt_fuse","mc_explode0","mc_explode1"],
	&"blaster": ["ut_charge", "ut_gigatalk", "ut_beam", "ut_hit"],
	&"ejected": ["among_eject", "among_text"],
	&"pow": ["mario_pow"],
	&"pokeball": ["poke_ball"],
	&"pentagram": ["vs_pentagram"],
}
var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _cursor: int = 0

func _init(kind: StringName) -> void:
	for key: String in CUES.get(kind, []):
		var path: String = ROOT + key + ".ogg"
		if ResourceLoader.exists(path): _streams[key] = load(path)

func complete(kind: StringName) -> bool:
	var keys: Array = CUES.get(kind, [])
	return not keys.is_empty() and _streams.size() == keys.size()

func cue(key: String, db: float = -5.0, pitch: float = 1.0) -> void:
	var stream: AudioStream = _streams.get(key) as AudioStream
	if stream == null: return
	var player: AudioStreamPlayer
	for voice: AudioStreamPlayer in _voices:
		if not voice.playing:
			player = voice
			break
	if player == null:
		if _voices.size() < 8:
			player = AudioStreamPlayer.new()
			player.bus = &"SFX"
			add_child(player)
			_voices.append(player)
		else:
			player = _voices[_cursor % _voices.size()]
			player.stop()
			_cursor += 1
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = db
	player.play()
