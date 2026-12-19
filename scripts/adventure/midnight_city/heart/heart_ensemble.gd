## 不日城专属音乐采样及拟音。谱面从当前《辉煌》播放位置插值，不把音乐时钟用于技能判定。
extends Node

## 原版心搏、灯泡以及本次演出的八条独立声源。
const PARTS:=[preload("res://assets/adventure/midnight_city/cinema/heart_pulse.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/heart_spark.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_take.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_crown.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_farewell.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_glass.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_vapor.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_brass.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_reverse.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_relay.ogg")]
## 四条预烘焙包络只随遭遇加载。
const MUSIC:=preload("res://assets/adventure/midnight_city/cinema/marquee_score.tres")
## 播放器按曲目复用，声部独立，心跳不会切断铜罩的尾响。
var voices:Array[AudioStreamPlayer]=[]
## 玩家原有的播放器音量，离场或中断时还原。
var base_db:=0.
## 借用音乐音量的标志，避免覆盖下一次切歌。
var holding:=false
## 低、中、高频与瞬态，均在零到一之间。
var meter:=Vector4.ZERO
## 上一帧实际收到的音乐时间，处理环回时不让时间倒退一帧。
var last:=-1.
## 断流或无声时使用的本地演出时间。
var elapsed:=0.


## 音效只进入游戏原有的 SFX 混音总线。
func _ready() -> void:
	for track:AudioStream in PARTS: # 限定最大声部数量。
		var voice:=AudioStreamPlayer.new() # 各自的音高不影响整首音乐。
		voice.bus=&"SFX"
		voice.stream=track
		add_child(voice)
		voices.append(voice)


## 播放 [param index] 号声部，[param db] 为相对音量，[param pitch] 保留戏剧化的音高变化。
func cue(index:int,db:float,pitch:=1.) -> void:
	var voice:=voices[index] # 同种触发去重由技能导演控制。
	voice.volume_db=db
	voice.pitch_scale=pitch
	voice.play()


## 按 [param step] 个真实秒推进。[param duck] 只作用于演出中借用的播放器，不写用户设置。
func sample(step:float,duck:float) -> void:
	elapsed+=step
	var player:=SoundManager.bgm_play # 不另起音乐，不重复播放。
	var position:=elapsed # 未发声时的安全替代。
	if is_instance_valid(player) and player.playing and player.stream!=null:
		if player.stream.resource_path.ends_with("/midnight_city_boss.ogg"):
			position=player.get_playback_position()+AudioServer.get_time_since_last_mix()-AudioServer.get_output_latency()
			position=maxf(position,0.)
			if position<last and last-position<.13:
				position=last
			last=position
		if duck<-.01:
			if not holding:
				holding=true
				base_db=player.volume_db
			player.volume_db=base_db+duck
		elif holding:
			restore()
	meter=MUSIC.sample(position)


## 切场、退出或中断镜头都必须归还原音量。
func restore() -> void:
	if holding and is_instance_valid(SoundManager.bgm_play):
		SoundManager.bgm_play.volume_db=base_db
	holding=false


## 节点先于导演销毁时也执行归还。
func _exit_tree() -> void:
	restore()
