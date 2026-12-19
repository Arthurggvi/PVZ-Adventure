## 角色世界短音由实际动作触发，随演出暂停并在所属节点离开时释放。
extends RefCounted

## 专属单声道提示音的惰性加载路径。
const DIRECTORY: String = "res://assets/adventure/audio/skills/"

## 在 [param host] 上以 [param gain] 分贝和 [param pitch] 倍音高播放 [param clip]。
## 音轨自然播放完成后回收；返回空值表示资源不可播放。
static func play(host: Node, clip: String, gain: float = -4.0, pitch: float = 1.0) -> AudioStreamPlayer:
	var stream: AudioStream = load(DIRECTORY + clip + ".ogg") as AudioStream # 同一声源沿用引擎的资源缓存。
	if stream == null:
		return null
	var audio := AudioStreamPlayer.new() # 每个有限的提示事件只有一个短音播放器。
	audio.process_mode = Node.PROCESS_MODE_PAUSABLE
	audio.bus = SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.UI)
	audio.stream = stream
	audio.volume_db = gain
	audio.pitch_scale = pitch
	audio.finished.connect(audio.queue_free, CONNECT_ONE_SHOT)
	host.add_child(audio)
	audio.play()
	return audio
