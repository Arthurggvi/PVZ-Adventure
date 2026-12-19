## 推进界面独占短拟音；节点退出即释放，不改变模式 BGM。
extends Node
class_name RiftRouteSound

## 三个有限声部允许翻牌尾音与落桌短音轻微重叠。
var _voices: Array[AudioStreamPlayer] = []
## 当前页面使用的小型音效资源，离页后随节点释放。
var _sounds: Dictionary = {}
## 顺序复用声部，禁止无限创建播放器。
var _cursor: int = 0

## 创建本页需要的播放器与短音频。
func _ready() -> void:
	for index: int in range(3): # 最多同时三个短声部。
		var player := AudioStreamPlayer.new() # 当前页面拥有播放器生命周期。
		player.bus = &"SFX"
		add_child(player)
		_voices.append(player)
	for key: String in ["hover","flip","slam","materialize"]: # 不加载房间或战斗音效。
		_sounds[key] = load(RiftRouteConfig.ART+"route_"+key+".ogg")

## [param key] 短音效名，[param volume_db] 本次增益，[param pitch] 本次音高倍率。
## 不存在或离树时安静返回，复用声部时重新应用默认音量和音高。
func cue(key: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not is_inside_tree() or not _sounds.has(key) or _voices.is_empty(): return
	var player: AudioStreamPlayer = _voices[_cursor % _voices.size()] # 固定池内复用。
	_cursor += 1
	player.stream = _sounds[key] as AudioStream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()
