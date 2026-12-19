extends SceneTree

const Checkpoint = preload("res://scripts/ui/transitions/resource_load_checkpoint.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r3a-checkpoint"))
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0]
	match mode:
		"bench":
			assert(not Checkpoint.has_report())
			var samples: Array[float] = []
			var start: int = Time.get_ticks_usec()
			for i: int in 240:
				var a: int = Time.get_ticks_usec()
				var token: int = Checkpoint.begin("res://scenes/main/MainGame01Front.tscn", "sync")
				Checkpoint.finish(token)
				samples.append(float(Time.get_ticks_usec() - a) / 1000.0)
			var elapsed: float = float(Time.get_ticks_usec() - start) / 1000.0
			samples.sort()
			print("CHECKPOINT_BENCH ", JSON.stringify({"total_ms":elapsed,"p50_ms":samples[119],"p95_ms":samples[227],"p99_ms":samples[237],"max_ms":samples[-1]}))
		"crash":
			var a: int = Checkpoint.begin("res://a.tscn", "outer")
			var b: int = Checkpoint.begin("res://b.tscn", "done")
			Checkpoint.finish(b)
			var c: int = Checkpoint.begin("res://c.tscn", "inner")
			assert(a != c)
			print("CHECKPOINT_KILL_READY")
			# Parent terminates the process at a completed pre-operation write.
			await create_timer(90.0).timeout
			quit(2)
			return
		"recover":
			assert(Checkpoint.has_interruption() and Checkpoint.has_report())
			assert(Checkpoint.report_text().contains("res://c.tscn"))
			assert(not Checkpoint.report_text().contains("res://b.tscn"))
			Checkpoint.acknowledge()
			assert(not Checkpoint.has_interruption() and Checkpoint.has_report())
			print("CHECKPOINT_RECOVERY_PASS")
		"ack":
			assert(not Checkpoint.has_interruption() and Checkpoint.has_report())
			assert(Checkpoint.report_text().contains("res://c.tscn"))
			print("CHECKPOINT_ACK_PASS")
		"legacy":
			# A later seq survives wall-clock rollback, even when old JSON order is reversed.
			var file: FileAccess = FileAccess.open("user://load_checkpoint.json", FileAccess.WRITE)
			file.store_string(JSON.stringify({"schema":1,"active":{"9":{"seq":9,"path":"res://latest.tscn","start_time":"2026-12-01T10:00:00","stage":"legacy"},"2":{"seq":2,"path":"res://earlier.tscn","start_time":"2026-12-01T11:00:00","stage":"legacy"}}}))
			file.close()
			assert(Checkpoint.has_interruption() and Checkpoint.report_text().contains("res://latest.tscn"))
			assert(not FileAccess.file_exists("user://load_checkpoint.json"))
			print("CHECKPOINT_LEGACY_PASS")
		"malformed":
			var file: FileAccess = FileAccess.open("user://load_checkpoint.json", FileAccess.WRITE)
			file.store_string('{"active":{"x":{"seq":[],"path":"C:/private/a","start_time":"x"}}}')
			file.close()
			file = FileAccess.open("user://load_diagnostic.json", FileAccess.WRITE)
			file.store_string('{"report":{"path":"res://x","start_time":"x","status":[],"elapsed_msec":{}}}')
			file.close()
			file = FileAccess.open("user://load_checkpoint_0.json", FileAccess.WRITE)
			file.store_string("{truncated")
			file.close()
			assert(not Checkpoint.has_report())
			assert(Checkpoint.begin("res://valid.tscn", "new") > 0)
			Checkpoint.finish(1)
			assert(not Checkpoint.has_report())
			print("CHECKPOINT_MALFORMED_PASS")
		"edges":
			assert(not Checkpoint.has_report())
			var a: int = Checkpoint.begin("res://a.tscn", "outer")
			var b: int = Checkpoint.begin("C:/private/player.json", "inner")
			Checkpoint.finish(a)
			Checkpoint.finish(a, "failed")
			Checkpoint.finish(b, "timeout")
			assert(Checkpoint.has_interruption())
			assert(not Checkpoint.report_text().contains("private"))
			assert(Checkpoint.report_text().contains("非项目资源路径"))
			Checkpoint.acknowledge()
			assert(not Checkpoint.has_interruption())
			var c: int = Checkpoint.begin("res://done.tscn", "cancel")
			Checkpoint.finish(c, "cancelled")
			assert(not Checkpoint.has_interruption())
			Checkpoint.note_failure("res://missing.tscn", "validation", "failed")
			assert(Checkpoint.has_interruption() and Checkpoint.report_text().contains("res://missing.tscn"))
			print("CHECKPOINT_EDGES_PASS")
		_:
			assert(false, mode)
	print("CHECKPOINT_PASS ",mode)
	quit(0)
