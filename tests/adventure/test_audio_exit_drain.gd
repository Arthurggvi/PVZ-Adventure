## 音频退出回收：实际三类播放器、重复退出、暂停/倍速和迟到的音效。
extends Node
const Drain=preload("res://scripts/autoload/audio_exit_drain.gd")
var _refs: Array[WeakRef] = []
var _scene_audio: Node

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("audio-exit-drain-test"))
	Global.save_service.stop_autosave()
	# 使用实际导入资源；不对共享原音频做循环或音量修改。
	_scene_audio=Node.new()
	add_child(_scene_audio)
	_play(AudioStreamPlayer.new(),"res://assets/adventure/audio/mus_town.wav")
	_play(AudioStreamPlayer2D.new(),"res://assets/audio/SFX/zombie/chomp.ogg")
	_play(AudioStreamPlayer3D.new(),"res://assets/audio/SFX/bullet/melonimpact.ogg")
	# 退出已发起后仍可能收到排队的短声部。
	get_tree().create_timer(0.025,true,false,true).timeout.connect(_late)
	Engine.time_scale=0.25
	get_tree().paused=true
	# 原宿主在确认退出后退场。尚未提交到 AudioServer 的位置声部由节点析构释放，
	# 已经提交的由服务器混音/主线程回收；不要求未销毁的待播节点凭空丢弃引用。
	_scene_audio.queue_free.call_deferred()
	var receipt: Dictionary=await Drain.drain(get_tree())
	assert(not receipt.timed_out and receipt.pending==0 and receipt.stopped>=4)
	for ref: WeakRef in _refs:
		assert(ref.get_ref()==null,"actual playback still held")
	get_tree().paused=false
	Engine.time_scale=1.0
	print("AUDIO_EXIT_DRAIN_PASS ",JSON.stringify(receipt))
	get_tree().quit(0)

func _late() -> void:
	_play(AudioStreamPlayer.new(),"res://assets/audio/SFX/bullet/splat1.ogg")

func _play(player: Node,path: String) -> void:
	player.process_mode=Node.PROCESS_MODE_ALWAYS
	if player is AudioStreamPlayer:
		add_child(player)
	else:
		_scene_audio.add_child(player)
	player.stream=load(path)
	assert(player.stream!=null)
	player.play()
	assert(player.has_stream_playback())
	_refs.append(weakref(player.get_stream_playback()))
