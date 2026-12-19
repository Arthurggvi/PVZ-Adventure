## 熔炉专属混音：连续环境、掠射风压、爆闪冲击与局部接触。
## 独占临时总线，服从 SFX 滑杆；音乐衰减使用本局独占效果，离场精确撤销。
extends Node

## 本场压缩音色目录，随场景释放而不进入全局音效热缓存。
const ROOT := "res://assets/adventure/wonderland/battle/john_furnace/audio/"
## 极端环境事件最多暂降 1.5 dB，持续音乐不因技能再次压低。
const MUSIC_SURGE_DB := -1.5
## 固定的局部定位播放器容量。
const CONTACT_CAP := 3

## 当前战场的生命周期。
var _game: MainGameManager
## 本场环境总线的唯一名称。
var _bus: StringName
## 唯一的熔炉 BGM 增益效果，不与 Boss 混音重复压低。
var _music_gain: AudioEffectAmplify
## 熔炉专属主总线峰值保护；离场仅移除自己持有的实例。
var _master_limiter: AudioEffectHardLimiter
## 当前平滑后的环境音乐避让量，单位 dB；常态响度由全局音轨校准负责。
var _music_gain_db := 0.0
## 稳态炉膛循环。
var _bed: AudioStreamPlayer
## 掠射风压循环。
var _shear: AudioStreamPlayer
## 独立的爆闪瞬态播放器。
var _impact: AudioStreamPlayer
## 有界局部声音播放器。
var _local: Array[AudioStreamPlayer2D] = []
## 0 金属、1 蒸汽、2 轮下擦响的音源。
var _contact: Array[AudioStreamOggVorbis] = []
## 各类接触声上次播放后的剩余冷却秒数。
var _cooldown := PackedFloat32Array([0.0,0.0,0.0])
## 是否处在可操作的战斗中。
var _active := false
## 混音更新累计秒数，20 Hz 即足够平滑。
var _pending := 0.0
## 已平滑的线性环境音量。
var _bed_gain := 0.0
## 已平滑的线性风压音量。
var _shear_gain := 0.0

## 返回本场自己的环境总线名，供Boss混音追加可撤回避让；不暴露或改写用户音量。
func bus_name() -> StringName:
	return _bus

## [param game] 当前战场；建立本局临时混音管线。
func configure(game: MainGameManager) -> void:
	_game = game
	_bus = StringName("FurnaceSFX_%s" % get_instance_id())
	AudioServer.add_bus()
	var index := AudioServer.bus_count-1 # 只使用新建的总线。
	AudioServer.set_bus_name(index,_bus)
	AudioServer.set_bus_send(index,&"SFX")
	# 局部声音叠加不侵占全局 BGM、SFX 或 Master 的效果链。
	var limiter := AudioEffectHardLimiter.new() # 环境分组保留峰值余量。
	limiter.ceiling_db = -3.0
	AudioServer.add_bus_effect(index,limiter)
	_music_gain = AudioEffectAmplify.new()
	_music_gain.volume_db = 0.0
	var music_index := AudioServer.get_bus_index(&"BGM") # 不修改总线滑杆。
	AudioServer.add_bus_effect(music_index,_music_gain)
	_master_limiter = AudioEffectHardLimiter.new() # 高音量时混合峰值也不能削波。
	_master_limiter.ceiling_db = -1.0
	_master_limiter.release = 0.1
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Master"),_master_limiter)
	_bed = _player("chamber",true)
	_shear = _player("shear",true)
	_impact = _player("backfire",false)
	for name in ["steel","steam","scrape"]: # 原始 Ogg 数据各只加载一次。
		_contact.append(_load_stream(name,false))
	for i in range(CONTACT_CAP): # 本局固定并发，无运行时播放器扩容。
		var player := AudioStreamPlayer2D.new() # 摄像机实际左右空间。
		player.bus = _bus
		player.max_distance = 1600.0
		player.attenuation = .65
		player.panning_strength = .8
		add_child(player)
		_local.append(player)

## [param key] 文件名，[param loop] 是否连续循环；避免写入其它场景共享的资源。
func _load_stream(key: String, loop: bool) -> AudioStreamOggVorbis:
	var stream := ResourceLoader.load(ROOT+key+".ogg","",ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamOggVorbis # 场景私有。
	if stream != null:
		stream.loop = loop
	return stream

## [param key] 文件名，[param loop] 循环属性。返回本场专属播放器。
func _player(key: String, loop: bool) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new() # 立体声环境与冲击。
	player.bus = _bus
	player.stream = _load_stream(key,loop)
	player.volume_db = -80.0
	add_child(player)
	return player

## 同一个环境事件驱动视觉与混音；[param q] 为爆闪前后秒数。
## [param delta] 战斗秒，[param strength] 事件力度，[param flash] 峰值，[param after] 残光，
## [param failure] 设施失控比例，[param speed] 物质速度增益。
func advance(delta: float, q: float, strength: float, flash: float, after: float, failure: float, speed: float) -> void:
	if not is_instance_valid(_game):
		return
	_active = _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME
	# 终场已淡完的炉膛不再重新起底噪或爆闪，换轮、换阶段时战场的断乐状态自行失效。
	if _active and _game.has_method(&"is_battle_music_cut"):
		_active = not bool(_game.call(&"is_battle_music_cut"))
	for i in range(_cooldown.size()): # 冷却使用同一战斗时钟。
		_cooldown[i] = maxf(0.0,_cooldown[i]-delta)
	_pending += delta
	if _pending < .05:
		return
	var dt := _pending # 按实际更新间隔平滑。
	_pending = 0.0
	var pressure := clampf(exp(-.5*pow((q+.15)/.88,2.0))*strength*.8+maxf(0.0,speed-1.0)*.13,0.0,1.0) # 同步加速的风压。
	var peak := clampf(flash,0.0,1.0) # 爆闪瞬态防止底噪堆叠。
	var bed_target := db_to_linear(-4.0+1.5*failure-3.0*peak) if _active else 0.0 # 常态足以与音乐竞争。
	var shear_target := db_to_linear(lerpf(-27.0,-8.0,pressure)-2.0*peak) if _active else 0.0 # 临近时迅速增强。
	var blend := 1.0-exp(-dt*10.0) # 无硬切音量。
	_bed_gain = lerpf(_bed_gain,bed_target,blend)
	_shear_gain = lerpf(_shear_gain,shear_target,blend)
	_apply_loop(_bed,_bed_gain)
	_apply_loop(_shear,_shear_gain)
	var sfx_idx := AudioServer.get_bus_index(&"SFX") # 尊重玩家关闭音效的意图。
	var weight := 0.0 if AudioServer.is_bus_mute(sfx_idx) else smoothstep(.025,.30,db_to_linear(AudioServer.get_bus_volume_db(sfx_idx)))
	var target := MUSIC_SURGE_DB*maxf(pressure,clampf(after*.5,0.0,1.0))*weight if _active else 0.0 # 只降低熔炉场景音乐。
	_music_gain_db = lerpf(_music_gain_db,target,1.0-exp(-dt*(9.0 if target<_music_gain_db else 3.5)))
	_music_gain.volume_db = _music_gain_db

## [param player] 循环声部，[param gain] 线性增益；无声时停止解码。
func _apply_loop(player: AudioStreamPlayer, gain: float) -> void:
	if gain < .001:
		if player.playing:
			player.stop()
		return
	player.volume_db = linear_to_db(gain)
	if not player.playing:
		player.play()

## 爆闪真实发生时播放独立的多频段冲击，[param strength] 为事件力度。
func on_flash(strength: float) -> void:
	if not _active or _impact.stream == null:
		return
	_impact.volume_db = -3.5+clampf(strength-1.0,0.0,.7)*2.0
	_impact.play()

## [param kind] 原生接触类别，[param point] 世界触点。局部声响不抢占主回火。
func on_contact(kind: int, point: Vector2) -> void:
	if not _active or kind < 0 or kind > 2 or _cooldown[kind]>0.0 or not point.is_finite():
		return
	var stream := _contact[kind] # 场景私有音源。
	if stream == null:
		return
	for player in _local: # 不允许密集车轮事件扩容。
		if player.playing:
			continue
		player.global_position = point
		player.stream = stream
		player.volume_db = [0.0,1.0,-5.0][kind]
		player.pitch_scale = 1.0
		player.play()
		_cooldown[kind] = [.22,.55,.65][kind]
		return

## 阶段重新开始时只回收局部瞬态，连续炉膛声保持无缝。
func reset() -> void:
	if is_instance_valid(_impact):
		_impact.stop()
	for player in _local:
		player.stop()
	_cooldown.fill(0.0)

## 退出时只撤销本场自己的总线和增益，绝不覆盖其它场景或玩家的音量。
func _exit_tree() -> void:
	var music_index := AudioServer.get_bus_index(&"BGM") # BGM 总线布局可能在外部改变。
	if music_index>=0 and _music_gain!=null:
		for i in range(AudioServer.get_bus_effect_count(music_index)-1,-1,-1): # 按资源身份删除。
			if AudioServer.get_bus_effect(music_index,i)==_music_gain:
				AudioServer.remove_bus_effect(music_index,i)
				break
	var master_index := AudioServer.get_bus_index(&"Master") # 只移除本场景的峰值保护。
	if master_index >= 0 and _master_limiter != null:
		for i in range(AudioServer.get_bus_effect_count(master_index)-1,-1,-1):
			if AudioServer.get_bus_effect(master_index,i) == _master_limiter:
				AudioServer.remove_bus_effect(master_index,i)
				break
	var index := AudioServer.get_bus_index(_bus) # 唯一临时总线。
	if index>=0:
		AudioServer.remove_bus(index)
