## 莫伊的技能声按战斗动作同步。播放器由当前演出持有，普通暂停停表，离场随节点释放。
extends RefCounted

## 五种世界提示音。两个方向的冥镰裂地共用触地声。
enum Cue { IMPACT, FERRY, CONTACT, CLEAVE, RETURN }

## 技能音源按实际事件加载，避免在其他角色或空场中载入。
const DIRECTORY: String = "res://assets/adventure/skills/unemployed_reaper/"
## 文件与听觉层级按 [enum Cue] 排列。
const FILES: Array[String] = [
	"slash_vertical.ogg", "soul_ferry.ogg", "ferry_contact.ogg", "cleave.ogg", "ferry_return.ogg",
]
## 大落刀、回旋与频繁刀口的实际混音增益，单位为分贝。
const GAINS: Array[float] = [-1.8, -2.9, -7.0, -3.2, -2.6]
## 两种落刀的触地瞬态在共用音源开始后的位置，单位为秒。
const IMPACT_LEAD: float = 0.052
## 摆渡原声中第一圈旋绳的掠风峰，对齐镰刀离手。
const FERRY_LEAD: float = 0.060
## 归位声的收风顿点，对齐最后一道残影收回的时刻。
const RETURN_LEAD: float = 0.068

## 在 [param host] 上播放 [param cue]。[param gain_offset] 为附加分贝，[param pitch] 仅用于短刀口的音色变化。
## 专属短音使用清晰反馈路由，仍遵守 SFX 音量。返回随音轨自动释放的播放器。
static func play(host: Node, cue: Cue, gain_offset: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new() # 所有世界提示随所属战斗演出结束。
	audio.process_mode = Node.PROCESS_MODE_PAUSABLE
	audio.bus = SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.UI)
	audio.stream = load(DIRECTORY + FILES[cue]) as AudioStream
	audio.volume_db = GAINS[cue] + gain_offset
	audio.pitch_scale = pitch
	audio.finished.connect(audio.queue_free)
	host.add_child(audio)
	audio.play()
	return audio
