## Isolated regression for the duke's immutable wake samples and native canvas rendering.
extends Node

const Smoke := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_dive_smoke.gd")
const DivePlane := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_crash_plane.gd")
const Rain := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_dive_rain.gd")
const Wave := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_crash_wave.gd")
const Reference := preload("res://tests/adventure/sky_duke_smoke_reference.gd")

var _samples := 0


func _ready() -> void:
	_run.call_deferred()


func _trajectory(t: float) -> Transform2D:
	_samples += 1
	return Transform2D(t * 0.7, Vector2(0.5, 0.5), 0.0, Vector2(120.0 + t * 55.0, 65.0 + t * 32.0))


func _test_history() -> void:
	var history := Smoke.History.new()
	_samples = 0
	for index: int in 16:
		var pose: Transform2D = history.sample(_trajectory, index, 0.054)
		assert(pose.origin.is_equal_approx(Vector2(120.0 + index * 0.054 * 55.0, 65.0 + index * 0.054 * 32.0)))
	assert(_samples == 16)
	for index: int in range(4, 16):
		history.sample(_trajectory, index, 0.054)
	assert(_samples == 16)
	history.discard_before(4)
	history.sample(_trajectory, 16, 0.054)
	assert(_samples == 17)
	assert(history.sample(_trajectory, 100, 0.054).origin.is_equal_approx(Vector2(417.0, 237.8)))
	assert(_samples == 18)
	history.sample(_trajectory, 2, 0.087)
	assert(_samples == 19)
	history.sample(_trajectory, 2, 0.087)
	assert(_samples == 19)
	history.sample(_trajectory, 0, 0.087)
	assert(_samples == 20)


func _make_view() -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(320, 240)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	return view


func _run() -> void:
	_test_history()
	assert(Wave.FINALE_BATCHES * Wave.FINALE_BATCH_SIZE == 120 and Wave.MAX_PLANES == 16)
	# Exercise real plane and rain scripts so preload regressions cannot pass unnoticed.
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var plane := DivePlane.new()
	plane.configure(Vector2(100, 100), -100.0, 1000.0, 0, rng)
	var rain := Rain.new()
	rain.configure(Rect2(0, 0, 1066, 600), 42, true, false)
	assert(rain.far.size() == 24 and rain.near.size() == 4)
	var first := _make_view()
	var second := _make_view()
	await _test_finale_replay(first, second, false)
	await _test_finale_replay(first, second, true)
	print("SKY_DUKE_SMOKE_REGRESSION_PASS")
	get_tree().quit()


## Replays all 120 real trajectory records, including the future and expired slots.
func _replay(pen: Node2D, optimized: bool, planes: Array[DivePlane], histories: Array[Smoke.History],
		seconds: float, reduced: bool, times: Array[int]) -> void:
	var started: int = Time.get_ticks_usec()
	for index: int in planes.size():
		var plane: DivePlane = planes[index]
		var age: float = seconds - float(plane.get("_delay"))
		var stop: float = float(plane.get("_duration"))
		var strength: float = float(plane.get("_smoke_strength"))
		var trajectory := Callable(plane, "_pose_at")
		if not optimized:
			Reference.draw_wake(pen, Transform2D.IDENTITY, trajectory, age, stop, DivePlane.Art.EXHAUST,
				Vector2(35, -5), strength, reduced)
		else:
			Smoke.draw_wake(pen, Transform2D.IDENTITY, histories[index], trajectory, age, stop,
				DivePlane.Art.EXHAUST, Vector2(35, -5), strength, reduced)
	pen.draw_set_transform_matrix(Transform2D.IDENTITY)
	times.append(Time.get_ticks_usec() - started)


func _test_finale_replay(first: SubViewport, second: SubViewport, reduced: bool) -> void:
	first.size = Vector2i(1066, 600)
	second.size = first.size
	var reference := Node2D.new()
	var optimized := Node2D.new()
	first.add_child(reference)
	second.add_child(optimized)
	var rng := RandomNumberGenerator.new()
	rng.seed = 73911
	var planes: Array[DivePlane] = []
	var histories: Array[Smoke.History] = []
	for wave: int in Wave.FINALE_BATCHES:
		for index: int in Wave.FINALE_BATCH_SIZE:
			var plane := DivePlane.new()
			var point := Vector2((index + rng.randf()) * 106.6, rng.randf_range(60.0, 550.0))
			var arrival: float = Wave.FINALE_FIRST_ARRIVAL + wave * Wave.FINALE_BATCH_GAP + index * Wave.FINALE_PLANE_GAP
			plane.configure(point, 0.0, 1066.0, index, rng, arrival)
			planes.append(plane)
			histories.append(Smoke.History.new())
	var clock: Array[float] = [0.0]
	var old_times: Array[int] = []
	var new_times: Array[int] = []
	reference.draw.connect(func(): _replay(reference, false, planes, histories, clock[0], reduced, old_times))
	optimized.draw.connect(func(): _replay(optimized, true, planes, histories, clock[0], reduced, new_times))
	for frame: int in 190:
		clock[0] = frame * 0.05
		reference.queue_redraw()
		optimized.queue_redraw()
		await get_tree().process_frame
		if DisplayServer.get_name() != "headless" and frame in [20, 60, 120, 170]:
			await RenderingServer.frame_post_draw
			var a: PackedByteArray = first.get_texture().get_image().get_data()
			var b: PackedByteArray = second.get_texture().get_image().get_data()
			var total := 0
			for index: int in a.size():
				total += absi(int(a[index]) - int(b[index]))
			var mean: float = float(total) / a.size()
			print("SKY_DUKE_FINALE_PIXEL_MAE=", mean, " reduced=", reduced, " frame=", frame)
			assert(mean < 0.75, "Finale trail differs from reference")
	old_times.sort()
	new_times.sort()
	print("SKY_DUKE_FINALE_CPU_US reduced=", reduced, " old_p50=", old_times[old_times.size() / 2],
		" new_p50=", new_times[new_times.size() / 2], " old_p95=", old_times[int(old_times.size() * 0.95)],
		" new_p95=", new_times[int(new_times.size() * 0.95)])
	reference.queue_free()
	optimized.queue_free()
	await get_tree().process_frame
