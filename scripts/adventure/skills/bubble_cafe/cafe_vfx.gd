## 玻璃海茶室的战场美术入口，只在穿着咖啡厅制服的泡泡本人施放时加载。
extends RefCounted

## 共用带金鱼的茶具图集，供浪冠上的金鱼跃出。
const SERVICE := preload("res://assets/adventure/environment_fx/bubble_cafe/service.webp")
## 上方是单向卷起的茶浪，下方为落物溅起的茶冠。
const TEA := preload("res://assets/adventure/environment_fx/bubble_cafe/tea.webp")
## 沿明灯的浪冠运动叠加翻卷的奶沫和跃出水面的金鱼。
const CREST := preload("res://shaders/adventure/bubble_cafe/crest.gdshader")
## 在真实种植格内摊开的茶渍和拉花。
const WAKE := preload("res://shaders/adventure/bubble_cafe/wake.gdshader")
## 碰撞后的奶泡折射环，使用原震颤前沿。
const RIPPLE := preload("res://shaders/adventure/bubble_cafe/ripple.gdshader")
## 茶匙继承原灯条节点，仅重绘外观。
const SPOON := preload("res://scenes/adventure/skills/bubble_cafe_spoon.tscn")
## 受击或引信结束时的茶花。
const Bloom := preload("res://scripts/adventure/skills/bubble_cafe/bloom.gd")
## 使用原生巨锚落地信号的茶壶。
const Pot := preload("res://scripts/adventure/skills/bubble_cafe/teapot.gd")
## 真实落点对应的碰瓷清音。
const CLINK := preload("res://assets/adventure/environment_fx/bubble_cafe/clink.wav")
## 相邻行的音高组成五声音阶。
const PITCH := [0.75, 0.842, 1.0, 1.124, 1.262]

## 在 [param wave] 入树前配置茶浪。地形、相位、击退与寿命由原节点给出。
static func dress_wave(wave: MingLanternWave) -> void:
	if CREST.get_default_texture_parameter(&"service") == null:
		CREST.set_default_texture_parameter(&"service", SERVICE)
	wave.crest_texture = TEA
	wave.crest_shader = CREST
	wave.wake_shader = WAKE
	wave.wake_tint = Color("ffad54")

## 返回仅含视觉表现的茶花，真实范围由调用方按本场格距注入。
static func burst() -> MingLanternUnderwaterBlast:
	return Bloom.new()

## 返回未入树的瓷壶，沿用原生锚尖的接触时刻。
static func teapot() -> MingLanternAnchor:
	return Pot.new()

## 由 [param host] 持有音源，[param lane] 决定音高。最多三声交叠，防止密集命中时削波。
static func play_chime(host: Node, lane: int) -> void:
	var count := 0 # 当前施放尚未播完的瓷器声。
	for child: Node in host.get_children(): # 多条浪共享一个并发预算。
		if child is AudioStreamPlayer and child.stream == CLINK and child.playing:
			count += 1
	if count >= 3:
		return
	var sound := AudioStreamPlayer.new() # 随本次施放释放，不跨战局。
	sound.bus = &"SFX"
	sound.stream = CLINK
	sound.volume_db = -5.0 - 3.0 * count
	sound.pitch_scale = PITCH[lane % PITCH.size()]
	sound.finished.connect(sound.queue_free)
	host.add_child(sound)
	sound.play()
