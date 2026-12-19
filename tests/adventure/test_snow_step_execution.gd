## 雪面固定步逐帧等价、主动完成、截止回退、取消与重新接纳的隔离验收。
## 运行时必须使用独立user://，不得使用正式玩家档案。
extends SceneTree
const State = preload("res://scripts/weather/snow/snow_surface_state.gd")
const Clock = preload("res://scripts/weather/snow/snow_surface_step_clock.gd")
var checks: int = 0
var workers: int = 0
var commits: int = 0
var misses: int = 0
func _initialize() -> void:
	call_deferred("_run")
func make_state(high: bool) -> SnowSurfaceState:
	var state := State.new()
	var mask := Image.create(256,128,false,Image.FORMAT_RGBA8)
	for y: int in range(128):
		for x: int in range(256):
			var capacity: float = 0.0 if x < 6 or (x+y)%13==0 else 0.55 + 0.4*float(x)/255.0
			mask.set_pixel(x,y,Color(capacity,float(y)/127.0,0.0,1.0))
	state.read_material_mask(mask)
	state.set_quality(high)
	return state
func same(a: SnowSurfaceState,b: SnowSurfaceState,ca: SnowSurfaceStepClock,cb: SnowSurfaceStepClock,label: String) -> bool:
	checks+=1
	if a.get("_values")!=b.get("_values") or a.get("_pixels")!=b.get("_pixels") or a.remaining_step_cells()!=b.remaining_step_cells() or a.has_pending_step()!=b.has_pending_step() or ca.get("_pending")!=cb.get("_pending"):
		push_error("snow state mismatch "+label)
		quit(1)
		return false
	return true
func _run() -> void:
	assert(OS.get_user_data_dir().contains("snow-step-test"), "Use an isolated snow-step-test user directory")
	Engine.max_fps=60
	for high: bool in [false,true]:
		for speed: float in [1.0,3.0]:
			var a:=make_state(high)
			var b:=make_state(high)
			var ca:=Clock.new()
			var cb:=Clock.new()
			ca.configure(a,false)
			cb.configure(b,true)
			var interval:float=0.1 if high else 0.2
			ca.set_interval(interval)
			cb.set_interval(interval)
			var dt:float=speed/60.0
			var current_worker:RefCounted
			var data: Array = []
			for frame: int in range(150):
				await process_frame
				var seconds:float=dt if frame%47!=46 else dt*3.4
				var snow:float=0.45+0.4*sin(frame*0.035)
				var wind:float=0.5+0.4*cos(frame*0.051)
				if frame%5==0:
					var at:=Vector2(float(frame%97)/97.0,0.48)
					a.apply_heat(at,Vector2(0.034,0.027),0.82)
					b.apply_heat(at,Vector2(0.034,0.027),0.82)
				ca.advance(seconds,snow,wind)
				cb.advance(seconds,snow,wind)
				if not same(a,b,ca,cb,"frame %s %s %s"%[high,speed,frame]):return
				var exec: RefCounted=b.get("_step_execution")
				var w:RefCounted=exec.get("_worker")
				if w!=null and current_worker!=w:workers+=1
				if current_worker!=null and w!=current_worker:commits+=1
				current_worker=w
				if frame==85:
					# Real production quality transition finishes the previous step before resampling.
					ca.set_interval(0.2 if high else 0.1)
					cb.set_interval(0.2 if high else 0.1)
					a.set_quality(not high)
					b.set_quality(not high)
					if not same(a,b,ca,cb,"quality"):return
			if b.get("_step_execution").deadline_missed:misses+=1
			ca.set_interval(interval)
			cb.set_interval(interval)
			if not same(a,b,ca,cb,"end"):return
			a.dispose()
			b.dispose()
	# Deliberately revoke a worker's result while its exact deadline is due.
	var a:=make_state(true)
	var b:=make_state(true)
	a.begin_step(0.1,0.7,0.2,false)
	b.begin_step(0.1,0.7,0.2,true)
	var execution: RefCounted=b.get("_step_execution")
	execution.get("_worker").cancel()
	a.apply_heat(Vector2(0.3,0.4),Vector2(0.05,0.04),0.9)
	b.apply_heat(Vector2(0.3,0.4),Vector2(0.05,0.04),0.9)
	if not a.finish_step(a.eligible_count()) or not b.finish_step(b.eligible_count()) or a.get("_values")!=b.get("_values") or a.get("_pixels")!=b.get("_pixels") or not execution.deadline_missed:
		push_error("deadline fallback mismatch");quit(1);return
	# 主动提前收尾不等于正常截止失约。取消旧结果后必须仍能启动后续任务。
	var forced:=make_state(true)
	var reference:=make_state(true)
	forced.begin_step(0.1,0.6,0.4,true)
	var forced_execution:RefCounted=forced.get("_step_execution")
	forced_execution.get("_worker").cancel()
	reference.advance(0.1,0.6,0.4)
	if not forced.complete_pending_step() or forced_execution.deadline_missed or forced.get("_values")!=reference.get("_values") or forced.get("_pixels")!=reference.get("_pixels"):
		push_error("forced completion mismatch");quit(1);return
	for i:int in range(8):await process_frame
	if not forced.begin_step(0.1,0.8,0.3,true) or forced_execution.get("_worker")==null or forced_execution.get("_retiring")!=null:
		push_error("retired worker did not release admission");quit(1);return
	forced.dispose()
	# Cancel while a job is in flight, ensure no stale publish and allow reaping.
	var canceled:=make_state(true)
	var original:PackedVector2Array=canceled.get("_values").duplicate()
	canceled.begin_step(0.1,0.9,0.8,true)
	canceled.dispose()
	for i:int in range(8):await process_frame
	if canceled.has_pending_step() or canceled.get("_values")!=original:
		push_error("canceled task published");quit(1);return
	print("SNOW_DEADLINE_EQUIVALENCE_PASS checks=",checks," workers=",workers," commits=",commits," missed_runs=",misses)
	quit(0)
