## 仅在已经确认退出后运行。Godot 音频服务器异步退休播放实例，不能 stop 后立即 quit。
extends RefCounted

## 兼顾已不再暴露于播放器的淡出声部；实际仍可观测的声部用弱引用确认。
const QUIET_MSEC: int = 100
## 音频驱动停滞时也允许退出，不无限等待或强制释放引擎对象。
const DEADLINE_MSEC: int = 750

## [param tree] 保持真实引擎帧推进，独立于暂停、倍速和系统墙钟。
static func drain(tree: SceneTree) -> Dictionary:
	var playback_refs: Dictionary[int, WeakRef] = {}
	var started: int = Time.get_ticks_msec()
	var last_stop: int = started
	var stopped: int = _stop_playbacks(tree.root, playback_refs)
	while true:
		await tree.process_frame
		var count: int = _stop_playbacks(tree.root, playback_refs)
		var now: int = Time.get_ticks_msec()
		if count > 0:
			stopped += count
			last_stop = now
		var pending: int = _pending(playback_refs)
		if pending == 0 and now - last_stop >= QUIET_MSEC:
			return {"stopped":stopped,"observed":playback_refs.size(),"pending":0,"elapsed_ms":now-started,"timed_out":false}
		if now - started >= DEADLINE_MSEC:
			push_warning("退出音频回收超时，仍有 %d 个可观测播放对象；继续退出。" % pending)
			return {"stopped":stopped,"observed":playback_refs.size(),"pending":pending,"elapsed_ms":now-started,"timed_out":true}
	return {}

## 不把 AudioStreamPlayback 强引用跨帧带入等待；捕获实际播放身份后停止并解除流。
## 同时覆盖全局池、场景位置音效及退出期间才提交的短声部。
static func _stop_playbacks(root: Node, refs: Dictionary[int, WeakRef]) -> int:
	var count: int = 0
	for type: String in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		for player: Node in root.find_children("*",type,true,false):
			if player.is_queued_for_deletion() or not player.has_stream_playback():
				continue
			var playback: AudioStreamPlayback = player.get_stream_playback()
			if playback != null:
				refs[playback.get_instance_id()] = weakref(playback)
			player.stop()
			player.stream = null
			count += 1
	return count

static func _pending(refs: Dictionary[int, WeakRef]) -> int:
	var count: int = 0
	for ref: WeakRef in refs.values():
		count += int(ref.get_ref()!=null)
	return count
