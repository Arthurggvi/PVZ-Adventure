## 位置播放在物理提交前被取消；原生节点仍可能持有待播对象，只有真实所有者退场才应归零。
extends Node

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("audio-pending-owner-test"))
	var a: AudioStreamPlayer2D=AudioStreamPlayer2D.new()
	var b: AudioStreamPlayer3D=AudioStreamPlayer3D.new()
	add_child(a);add_child(b)
	a.stream=load("res://assets/audio/SFX/zombie/chomp.ogg")
	b.stream=load("res://assets/audio/SFX/bullet/melonimpact.ogg")
	a.play();b.play()
	var x: WeakRef=weakref(a.get_stream_playback())
	var y: WeakRef=weakref(b.get_stream_playback())
	a.stop();a.stream=null
	b.stop();b.stream=null
	await get_tree().create_timer(0.15,true,false,true).timeout
	print("AUDIO_PENDING_BEFORE_OWNER_EXIT ",int(x.get_ref()!=null)+int(y.get_ref()!=null))
	a.queue_free();b.queue_free()
	var start: int=Time.get_ticks_msec()
	while (x.get_ref()!=null or y.get_ref()!=null) and Time.get_ticks_msec()-start<500:
		await get_tree().process_frame
	assert(x.get_ref()==null and y.get_ref()==null)
	print("AUDIO_PENDING_OWNER_PASS")
	get_tree().quit(0)
