## 使用真实引擎请求检验额度、复用、取消及交付身份；无头分流另行验证。
extends Node

const Batch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
const Native = preload("res://scripts/ui/transitions/resource_load_native_pool.gd")
const Policy = preload("res://scripts/ui/transitions/resource_load_policy.gd")
const Checkpoint = preload("res://scripts/ui/transitions/resource_load_checkpoint.gd")
const PATHS := ["res://assets/image/background/background1.jpg",
	"res://assets/image/background/background2.jpg",
	"res://assets/image/background/background3.jpg",
	"res://assets/image/background/background4.jpg",
	"res://assets/image/background/background5.jpg",
	"res://assets/image/background/background6boss.jpg",
	"res://assets/image/background/pool_base.jpg",
	"res://assets/image/background/pool.jpg"]

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r3b-native-test"))
	Global.save_service.stop_autosave()
	assert(Policy.allows_native() == (DisplayServer.get_name() != "headless"))
	assert(not Policy.allows_native(true))
	assert(not Policy.is_native_asset("res://test.tscn"))
	await _overlap()
	await _cache()
	await _forced_owner()
	print("R3B_NATIVE_CONTRACT_PASS")
	get_tree().quit(0)

## 多个观察者和强制分帧根共用实际原生票据，不重复领取。
func _overlap() -> void:
	var discarded := Batch.new()
	var a := Batch.new()
	var b := Batch.new()
	var c := Batch.new()
	var forced := Batch.new(true)
	var input: Array[PackedStringArray] = [
		PackedStringArray([PATHS[0],PATHS[2],PATHS[3]]),
		PackedStringArray([PATHS[4],PATHS[5]]),
		PackedStringArray([PATHS[6],PATHS[7],PATHS[1]]),
		PackedStringArray([PATHS[0]])]
	assert(discarded.start(PackedStringArray([PATHS[0],PATHS[1]])) == OK)
	assert(a.start(input[0]) == OK and b.start(input[1]) == OK)
	assert(c.start(input[2]) == OK and forced.start(input[3]) == OK)
	var peak: int = Native.in_flight()
	assert(peak <= Native.MAX_IN_FLIGHT)
	if Policy.allows_native():
		assert(peak == Native.MAX_IN_FLIGHT)
		var ticket = Native.existing(PATHS[0])
		assert(ticket != null or a.get_resource(PATHS[0]) != null)
	discarded.abandon()
	assert(discarded.resources.is_empty())
	var batches: Array = [a,b,c,forced]
	var deadline: int = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		var complete := true
		for batch in batches:
			var state: int = batch.poll()
			assert(state in [ResourceLoader.THREAD_LOAD_LOADED, ResourceLoader.THREAD_LOAD_IN_PROGRESS])
			complete = complete and state == ResourceLoader.THREAD_LOAD_LOADED
			peak = maxi(peak, Native.in_flight())
			assert(Native.in_flight() <= Native.MAX_IN_FLIGHT)
		if complete:
			break
		await get_tree().process_frame
	for index: int in batches.size():
		assert(not batches[index].is_running() and batches[index].resources.size() == input[index].size())
		for j: int in input[index].size():
			var texture: Texture2D = batches[index].resources[j]
			assert(texture.resource_path == input[index][j] and texture.get_width() > 0)
	assert(a.get_resource(PATHS[0]) == forced.get_resource(PATHS[0]))
	assert(discarded.get_resource(PATHS[0]) == null)
	assert(Native.in_flight() == 0 and Checkpoint._active.is_empty())
	assert(peak == 4 if Policy.allows_native() else peak == 0)
	print("R3B_OVERLAP_PASS peak=",peak," native=",Policy.allows_native())

## 同帧第二批次只接纳缓存；无需再次执行加载或写入断点。
func _cache() -> void:
	var path: String = "res://assets/image/background/pool_base_night.jpg"
	assert(not ResourceLoader.has_cached(path))
	var a := Batch.new(true)
	var b := Batch.new(true)
	assert(a.start(PackedStringArray([path])) == OK and b.start(PackedStringArray([path])) == OK)
	await get_tree().process_frame
	var serial: int = Checkpoint._serial
	assert(a.poll() == ResourceLoader.THREAD_LOAD_LOADED)
	assert(b.poll() == ResourceLoader.THREAD_LOAD_LOADED)
	assert(a.get_resource(path) == b.get_resource(path))
	assert(Checkpoint._serial == serial + 1)
	print("R3B_CACHE_PASS")

## 分帧批次可接管原生票据。发起者退场不能撤销实际仍等待的消费者。
func _forced_owner() -> void:
	if not Policy.allows_native():
		assert(Native.acquire(PATHS[0], RefCounted.new()).error == ERR_UNAVAILABLE)
		return
	var path: String = "res://assets/image/background/pool_night.jpg"
	var origin := Batch.new()
	var forced := Batch.new(true)
	assert(origin.start(PackedStringArray([path])) == OK)
	assert(forced.start(PackedStringArray([path])) == OK)
	var request = origin._thread._pending.get(path)
	if request != null:
		var state: int = forced.poll()
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			assert(forced._frame._waiting_request == request and request.observers == 2)
			origin.abandon()
			assert(request.observers == 1 and Checkpoint._active.has(request.checkpoint_id))
		else:
			assert(state == ResourceLoader.THREAD_LOAD_LOADED)
			origin.abandon()
	else:
		origin.abandon()
	var deadline: int = Time.get_ticks_msec() + 10000
	while forced.is_running() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		var state: int = forced.poll()
		assert(state in [ResourceLoader.THREAD_LOAD_LOADED, ResourceLoader.THREAD_LOAD_IN_PROGRESS])
	assert(not forced.is_running() and forced.get_resource(path) != null)
	assert(Native.in_flight() == 0 and Checkpoint._active.is_empty())
	print("R3B_FORCED_OWNER_PASS")
