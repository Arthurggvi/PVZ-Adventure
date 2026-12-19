## 实机窗口录制的游戏音频与双向握手；只录Master，不读取麦克风，不改游戏时钟或自动退出。
extends Node

## 当前一次性同步目录，不与正式存档共用。
var _directory: String = ""
## 本次Godot进程与单次会话身份，旧握手文件不得被复用。
var _nonce: String = ""
## 仅本节点拥有的Master录音效果，移除时按身份查找。
var _record: AudioEffectRecord
## 独立墙钟上限，防止入口异常后无限积累PCM。
var _limit: Timer
## 当前会话是否还允许积累事件。
var _active: bool = false
## 有界事件只在内存中追加，动作结束后一次落盘。
var _marks: Array[Dictionary] = []
## 超过事件上限的数量如实报告。
var _overflow: int = 0
## 首次录音命令及混音边界的观测值。
var _start: Dictionary = {}
## 对外只读最终结果，失败不会伪装为成功。
var result: Dictionary = {}

## [param directory]必须为新的绝对目录；[param label]标记技能或场次。
## [param timeout]仅等外部编码器握手，[param max_seconds]限制真实墙钟录音长度；成功才允许入口请求动作。
func begin(directory: String, label: String, timeout: float = 30.0, max_seconds: float = 120.0) -> bool:
	if _active or not directory.is_absolute_path() or not is_inside_tree(): return false
	_directory = directory; _nonce = "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_recursive_absolute(_directory) != OK: return _fail("Cannot create capture directory")
	for name: String in ["ready.json", "capture_started.json", "capture_stopped.json", "stop_request.json", "audio_start.json", "audio_done.json", "audio_error.json", "game_mix.wav"]: # 不覆盖前次证据。
		if FileAccess.file_exists(_directory.path_join(name)):
			_directory = "" # 拒绝旧目录时也不能写入错误文件覆盖原有证据。
			return _fail("Capture directory is not fresh: " + name)
	var bus: int = AudioServer.get_bus_index(&"Master") # 唯一游戏输出总线，绝不建立输入流。
	if bus < 0 or AudioServer.is_bus_bypassing_effects(bus) or AudioServer.is_bus_mute(bus): return _fail("Master bus missing, bypassed or muted")
	if AudioServer.get_driver_name() == "Dummy": return _fail("Real game audio driver unavailable")
	_record = AudioEffectRecord.new(); _record.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(bus, _record)
	var before: Dictionary = _stamp() # 启动命令前的两个真实时钟。
	var next_mix: float = AudioServer.get_time_to_next_mix() # 首次混音边界只是估计，必须保留不确定度。
	var period: float = AudioServer.get_time_since_last_mix() + next_mix # 当前音频块时长估计，非固定帧率推算。
	_record.set_recording_active(true)
	_start = {"before": before, "after": _stamp(), "next_mix_seconds": next_mix, "mix_period_estimate_seconds": period,
		"first_mix_estimate_unix": float(before.unix_sec) + maxf(0.0, next_mix), "alignment": "wallclock_plus_next_mix_estimate",
		"driver": AudioServer.get_driver_name(), "mix_rate": AudioServer.get_mix_rate(), "output_latency": AudioServer.get_output_latency(), "master_volume_db": AudioServer.get_bus_volume_db(bus)}
	_active = true; mark(&"audio_recording_started", StringName(label))
	_limit = Timer.new(); _limit.one_shot = true; _limit.ignore_time_scale = true; _limit.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_limit); _limit.timeout.connect(_on_limit); _limit.start(clampf(max_seconds, 1.0, 300.0))
	if _write("audio_start.json", _start) != OK: return _fail("Cannot write audio start timestamp")
	if _write("ready.json", {"protocol": 1, "label": label, "stamp": _stamp(), "executable": OS.get_executable_path(),
		"window_size": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y], "audio_started": true}) != OK:
		return _fail("Cannot publish capture ready")
	print("FURNACE_CAPTURE_READY pid=", OS.get_process_id(), " nonce=", _nonce)
	var acknowledgement: Dictionary = await _wait_for("capture_started.json", timeout) # 只在片头待机轮询。
	if acknowledgement.is_empty() or not bool(acknowledgement.get("ok", false)): return _fail("Window encoder did not acknowledge start")
	mark(&"video_capture_started", StringName(label))
	return _active

## 在原生事件处调用；[param name]/[param action]/[param elapsed]只记录，不控制动作或做文件I/O。
func mark(name: StringName, action: StringName = &"", elapsed: float = 0.0) -> void:
	if not _active: return
	if _marks.size() >= 256: _overflow += 1; return
	_marks.append({"name": String(name), "action": String(action), "elapsed": elapsed, "stamp": _stamp()})

## 完整动作和尾声结束后调用；[param timeout]内保持窗口，收到停止确认才保存WAV并归还音频效果。
## 返回false时由入口保留窗口并报告，不能继续关闭场景；本节点不自动退出主树。
func finish(timeout: float = 20.0) -> bool:
	if not _active or _record == null: return false
	mark(&"capture_complete")
	var before: Dictionary = _stamp() # 关闭录音请求的实际时刻。
	_record.set_recording_active(false)
	var ended: Dictionary = {"before": before, "after": _stamp()} # 不把编码器退出耗时算进游戏音轨。
	_limit.stop()
	if _write("stop_request.json", {"stamp": _stamp(), "audio_end": ended}) != OK: return _fail("Cannot request video stop")
	var acknowledgement: Dictionary = await _wait_for("capture_stopped.json", timeout) # 片尾唯一的握手等待。
	var wav: AudioStreamWAV = _record.get_recording() # 实际Master采样，不替换成参考音频。
	var saved: Error = wav.save_to_wav(_directory.path_join("game_mix.wav")) if wav != null else ERR_INVALID_DATA # 编码器停止之后才写音频文件。
	result = {"ok": not acknowledgement.is_empty() and bool(acknowledgement.get("ok", false)) and saved == OK,
		"audio_start": _start, "audio_end": ended, "marks": _marks, "marks_overflow": _overflow,
		"wav": "game_mix.wav", "save_error": saved, "duration_seconds": wav.get_length() if wav != null else 0.0,
		"mix_rate": wav.mix_rate if wav != null else 0, "stereo": wav.stereo if wav != null else false,
		"pcm_bytes": wav.data.size() if wav != null else 0, "video_stop": acknowledgement}
	_cleanup()
	if _write("audio_done.json", result) != OK: return _fail("Cannot publish recorded audio result")
	print("FURNACE_CAPTURE_AUDIO_DONE ok=", result.ok, " seconds=", result.duration_seconds)
	return bool(result.ok)

## 返回Godot真实墙钟和过程/绘制帧号；不设置Engine时间或固定步长。
func _stamp() -> Dictionary:
	return {"unix_sec": Time.get_unix_time_from_system(), "ticks_usec": Time.get_ticks_usec(),
		"process_frame": Engine.get_process_frames(), "draw_frame": Engine.get_frames_drawn()}

## 仅片头/片尾等待[param name]；[param timeout]以单调墙钟计，旧PID或会话应答直接拒绝。
func _wait_for(name: String, timeout: float) -> Dictionary:
	var deadline: int = Time.get_ticks_msec() + int(maxf(1.0, timeout) * 1000.0) # 不依赖动画时钟或time_scale。
	while _active and Time.get_ticks_msec() < deadline:
		var path: String = _directory.path_join(name) # 外部通过临时文件原子替换交付。
		if FileAccess.file_exists(path):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) # 不执行任何外部文本。
			if data is Dictionary and str(data.get("nonce", "")) == _nonce and int(data.get("pid", -1)) == OS.get_process_id(): return data
			return {}
		await get_tree().create_timer(0.05, true, false, true).timeout
	return {}

## 把[param data]一次性写入[param name]；身份由本实例补齐，不接受外部路径。
func _write(name: String, data: Dictionary) -> Error:
	var payload: Dictionary = data.duplicate(true) # 不改变内存事件或调用者字典。
	payload.pid = OS.get_process_id(); payload.nonce = _nonce
	var path: String = _directory.path_join(name) # 固定协议文件名。
	var temporary: String = path + ".tmp" # 对方只看到完整JSON。
	var stream: FileAccess = FileAccess.open(temporary, FileAccess.WRITE) # 仅同步目录内的本次产物。
	if stream == null: return FileAccess.get_open_error()
	stream.store_string(JSON.stringify(payload, "\t")); stream.close()
	return DirAccess.rename_absolute(temporary, path)

## [param message]写明失败并解除自身效果，不关闭游戏或掩盖录制失败。
func _fail(message: String) -> bool:
	result = {"ok": false, "error": message, "stamp": _stamp()}
	_cleanup()
	if not _directory.is_empty(): _write("audio_error.json", result)
	push_error("FURNACE_CAPTURE_AUDIO_FAILED " + message)
	return false

## 墙钟超限只停止录音；场景仍由原入口管理。
func _on_limit() -> void:
	_fail("Audio capture exceeded its wall-clock limit")

## 只移除本实例插入的效果，保留原Master所有音量、效果及总线路由。
func _cleanup() -> void:
	_active = false
	if is_instance_valid(_limit): _limit.stop(); _limit.queue_free()
	_limit = null
	if _record != null:
		_record.set_recording_active(false)
		var bus: int = AudioServer.get_bus_index(&"Master") # 总线可能被外部重新排序，按名称重新找。
		if bus >= 0:
			for index: int in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1): # 仅删除同一Resource身份。
				if AudioServer.get_bus_effect(bus, index) == _record: AudioServer.remove_bus_effect(bus, index)
	_record = null

## 异常离树也不把录音效果留在全局Master上。
func _exit_tree() -> void:
	_cleanup()
