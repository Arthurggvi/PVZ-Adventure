## 普通音乐的离线响度校准。仅持有路径和标量，不加载音频。
extends RefCounted

## 独立校准总线：发送到 BGM，不覆盖玩家滑杆、淡化或演出避让。
const BUS := &"BGM Track"

## 战斗目标 -16 LUFS-I；城镇与花园 -18、选卡 -20 LUFS-I。
## 静态增益不足以保留峰值余量的曲目才启用独立限幅器。
## FFmpeg ebur128 全曲实测；每项注释为校准前 LUFS-I / dBTP。
const GAIN_DB: Dictionary[String, float] = {
	"res://assets/adventure/audio/mus_town.wav": -1.3, # -16.7 LUFS / -0.9 dBTP
	"res://assets/adventure/wonderland/audio/abandoned_school/nightmare.ogg": 1.8, # -17.8 LUFS / -5.7 dBTP
	"res://assets/adventure/wonderland/audio/abandoned_school/normal.ogg": 1.3, # -17.3 LUFS / -5.0 dBTP
	"res://assets/adventure/wonderland/audio/badlands/nightmare.ogg": 2.8, # -18.8 LUFS / -5.9 dBTP
	"res://assets/adventure/wonderland/audio/badlands/normal.ogg": 1.8, # -17.8 LUFS / -5.1 dBTP
	"res://assets/adventure/wonderland/audio/frozen_tundra/nightmare.ogg": 0.4, # -17.3 LUFS / -4.3 dBTP；实战为啃咬和攻击声留 0.9 dB。
	"res://assets/adventure/wonderland/audio/frozen_tundra/normal.ogg": 0.8, # -16.8 LUFS / -4.7 dBTP
	"res://assets/adventure/wonderland/audio/john_furnace/boss.ogg": 0.8, # -16.8 LUFS / -4.5 dBTP
	"res://assets/adventure/wonderland/audio/john_furnace/nightmare.ogg": 1.2, # -17.2 LUFS / -4.3 dBTP
	"res://assets/adventure/wonderland/audio/john_furnace/normal.ogg": 1.4, # -17.4 LUFS / -5.1 dBTP
	"res://assets/audio/BGM/boss.mp3": 0.3, # -16.3 LUFS / -2.0 dBTP
	"res://assets/audio/BGM/choose_card.mp3": 6.4, # -26.4 LUFS / -13.0 dBTP
	"res://assets/audio/BGM/fog.mp3": -0.7, # -15.3 LUFS / 0.3 dBTP
	"res://assets/audio/BGM/front_day.mp3": 6.4, # -22.4 LUFS / -6.9 dBTP
	"res://assets/audio/BGM/front_night.mp3": 1.3, # -17.3 LUFS / -0.7 dBTP
	"res://assets/audio/BGM/mini_game.mp3": 3.3, # -19.3 LUFS / -3.7 dBTP
	"res://assets/audio/BGM/pool.mp3": 2.7, # -18.7 LUFS / -1.6 dBTP
	"res://assets/audio/BGM/puzzle.mp3": 4.0, # -20.0 LUFS / -1.0 dBTP
	"res://assets/audio/BGM/roof.mp3": -1.0, # -15.0 LUFS / 0.2 dBTP
	"res://resources/adventure/audio/edgar_temple_nightmare.mp3": -0.4, # -15.6 LUFS / -4.2 dBTP
	"res://resources/adventure/audio/edgar_temple_normal.mp3": -1.4, # -14.6 LUFS / -3.6 dBTP
	"res://resources/adventure/audio/edgar_temple_terminal.mp3": 0.7, # -16.7 LUFS / -4.5 dBTP
	"res://resources/adventure/audio/fallen_camp_boss.mp3": 0.2, # -16.2 LUFS / -4.7 dBTP
	"res://resources/adventure/audio/fallen_camp_nightmare.mp3": -1.0, # -15.0 LUFS / -4.6 dBTP
	"res://resources/adventure/audio/fallen_camp_normal.mp3": -0.1, # -15.9 LUFS / -4.7 dBTP
	"res://resources/adventure/audio/garden_airship_boss.mp3": -1.2, # -14.8 LUFS / -2.6 dBTP
	"res://resources/adventure/audio/garden_airship_nightmare.mp3": -1.5, # -14.5 LUFS / -2.1 dBTP
	"res://resources/adventure/audio/garden_airship_normal.mp3": -1.7, # -14.3 LUFS / -1.9 dBTP
	"res://resources/adventure/audio/grave_downstream_boss.mp3": -1.0, # -15.0 LUFS / -2.9 dBTP
	"res://resources/adventure/audio/grave_downstream_nightmare.mp3": -1.2, # -14.8 LUFS / -2.9 dBTP
	"res://resources/adventure/audio/grave_downstream_normal.mp3": -0.5, # -15.5 LUFS / -4.0 dBTP
	"res://resources/adventure/audio/mus_delicious_island_daytime_boss.mp3": -4.8, # -11.2 LUFS / 0.2 dBTP
	"res://resources/adventure/audio/mus_delicious_island_daytime_elite.mp3": -3.5, # -12.5 LUFS / 2.4 dBTP
	"res://resources/adventure/audio/mus_delicious_island_daytime_pre.mp3": -4.1, # -11.9 LUFS / 0.9 dBTP
	"res://resources/adventure/audio/mus_delicious_island_night_elite.mp3": -5.1, # -10.9 LUFS / 1.5 dBTP
	"res://resources/adventure/audio/mus_delicious_island_night_pre.mp3": -2.7, # -13.3 LUFS / 0.2 dBTP
	"res://resources/adventure/audio/mus_volcanic_island_night_elite.mp3": -2.7, # -13.3 LUFS / 1.8 dBTP
	"res://resources/adventure/audio/mus_volcanic_island_night_pre.mp3": -1.7, # -14.3 LUFS / 2.3 dBTP
	"res://resources/adventure/audio/midnight_city_boss.ogg": -0.1, # -15.9 LUFS / -3.6 dBTP
	"res://resources/adventure/audio/midnight_city_nightmare.ogg": -0.2, # -15.8 LUFS / -3.1 dBTP
	"res://resources/adventure/audio/midnight_city_normal.ogg": -0.1, # -15.9 LUFS / -3.6 dBTP
	"res://resources/adventure/audio/mushroom_forest_nightmare.ogg": 0.7, # -16.7 LUFS / -2.9 dBTP
	"res://resources/adventure/audio/mushroom_forest_normal.ogg": 0.6, # -16.6 LUFS / -2.3 dBTP
	"res://resources/adventure/audio/psychedelic_current_boss.mp3": -1.0, # -15.0 LUFS / -3.7 dBTP
	"res://resources/adventure/audio/psychedelic_current_nightmare.mp3": -3.1, # -12.9 LUFS / -0.6 dBTP
	"res://resources/adventure/audio/psychedelic_current_normal.mp3": -0.7, # -15.3 LUFS / -3.8 dBTP
	"res://resources/adventure/audio/resting_plain_nightmare.mp3": -0.9, # -15.1 LUFS / -1.9 dBTP
	"res://resources/adventure/audio/resting_plain_normal.mp3": -0.8, # -15.2 LUFS / -4.3 dBTP
	"res://resources/adventure/audio/snow_mountains_boss.mp3": -0.4, # -15.6 LUFS / -4.1 dBTP
	"res://resources/adventure/audio/snow_mountains_nightmare.mp3": -0.7, # -15.3 LUFS / -3.4 dBTP
	"res://resources/adventure/audio/snow_mountains_normal.mp3": -1.4, # -14.6 LUFS / -2.9 dBTP
	"res://resources/adventure/audio/zombie_church_boss.mp3": -0.6, # -15.4 LUFS / -5.7 dBTP
	"res://resources/adventure/audio/zombie_church_nightmare.mp3": 0.1, # -16.1 LUFS / -5.4 dBTP
	"res://resources/adventure/audio/zombie_church_normal.mp3": -1.2, # -14.8 LUFS / -3.3 dBTP
}

## 仅这些曲目在目标增益下超过 -1.5 dBTP；其他曲目不经过动态处理。
const LIMIT_TRACKS: Array[String] = [
	"res://assets/audio/BGM/fog.mp3",
	"res://assets/audio/BGM/front_day.mp3",
	"res://assets/audio/BGM/front_night.mp3",
	"res://assets/audio/BGM/mini_game.mp3",
	"res://assets/audio/BGM/pool.mp3",
	"res://assets/audio/BGM/puzzle.mp3",
	"res://assets/audio/BGM/roof.mp3",
	"res://resources/adventure/audio/mus_delicious_island_daytime_elite.mp3",
	"res://resources/adventure/audio/mus_volcanic_island_night_elite.mp3",
	"res://resources/adventure/audio/mus_volcanic_island_night_pre.mp3",
]

## [param stream] 为即将起播的原始曲目。未知路径以 0 dB、无动态处理播放。
static func apply(stream: AudioStream) -> void:
	var index := AudioServer.get_bus_index(BUS) # 校准通道按名称查询，不影响临时总线索引。
	if index < 0:
		return
	var path := stream.resource_path if stream != null else "" # 无资源路径时保持原音量。
	var gain: float = GAIN_DB.get(path, 0.0) # 离线实测的源增益，独立于玩家滑杆。
	var limiter := AudioServer.get_bus_effect(index, 0) as AudioEffectHardLimiter # 只处理独立音轨，不改变 Master。
	var limited := LIMIT_TRACKS.has(path) and limiter != null # 峰值不足时在限幅前应用增益。
	if limiter != null:
		limiter.pre_gain_db = gain if limited else 0.0
		AudioServer.set_bus_effect_enabled(index, 0, limited)
	AudioServer.set_bus_volume_db(index, 0.0 if limited else gain)
