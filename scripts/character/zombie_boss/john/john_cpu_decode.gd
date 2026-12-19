## 单次动作的纯CPU解压工作；不读取文件、不碰场景树或GPU，完成后主线程回收任务。
extends RefCounted

## 结果只在完成join之后交付主线程，取消的结果直接释放。
var ready: bool = false
## 工作线程内实际纯解压用时，不含排队和资源读取。
var decode_ms: float = 0.0
## 本组实际解压的CPU字节数，不是显存。
var decoded_bytes: int = 0
## 唯一后台任务标识，-1表示已回收。
var _task: int = -1
## 不可变输入快照，解码期间不由主线程改写。
var _inputs: Dictionary = {}
## 线程内独占写入，主线程join后才访问。
var _result: Dictionary = {}
## 只撤销结果交付，不假称可以抢占正在运行的原生解压。
var _cancelled: bool = false

## [param resources] 已由ResourceLoadBatch完成加载；本类不创建第二套资源加载器。
func begin(resources: Dictionary) -> void:
	_inputs = resources.duplicate()
	var worker: RefCounted = self # 显式lambda捕获强引用，取消后仍存活到主线程join。
	_task = WorkerThreadPool.add_task(func(): worker._decode(), false, "John current-action CPU decode")

## 只操作本任务的字节与轻量资源头，绝不在后台创建纹理或访问节点。
func _decode() -> void:
	var started: int = Time.get_ticks_usec() # 只统计本线程的实际工作区间。
	var resources: Dictionary = _inputs.duplicate() # 仅复制资源引用，不复制图像。
	var decoded: Dictionary = {} # 原路径到解压字节的单动作映射。
	var shapes: Dictionary = {} # R8轮廓字节，交主线程逐张创建GPU纹理。
	for path: String in _inputs: # 已加载且不会再被本线程修改的资源。
		if not path.begins_with("res://assets/adventure/zombies/john/") or not path.ends_with(".res") or path.ends_with("_schedule.res"): continue
		var source: Resource = _inputs[path] # 只读源资源。
		var count: int = 0 # 目标解压字节数。
		var compression: int = FileAccess.COMPRESSION_DEFLATE # 旧网格与轮廓沿用原格式。
		if path.ends_with("_shape.res"):
			count = source.get("dimensions").x * source.get("dimensions").y
		else:
			var metadata: Resource = source.get_script().new() as Resource # 不携带压缩载荷的轻量同类型头。
			if path.ends_with("_pose.res"):
				for key: String in ["metadata", "modes", "anchors"]: metadata.set(key, source.get(key))
				count = int(metadata.get("metadata")["raw_size"])
				compression = int(metadata.get("metadata").get("compression", FileAccess.COMPRESSION_DEFLATE))
			else:
				for key: String in ["frame_count", "fps", "columns", "rows", "base_vertices", "raw_size"]: metadata.set(key, source.get(key))
				count = int(metadata.get("raw_size"))
			resources[path] = metadata
		var packed: PackedByteArray = source.get("compressed") # 不触及已加载资源的属性内容。
		var bytes: PackedByteArray = packed.decompress(count, compression) # 原精度、原压缩模式，一次解压。
		if bytes.size() != count:
			_result = {"failed": true}; _complete.call_deferred(); return
		decoded_bytes += bytes.size()
		if path.ends_with("_shape.res"): shapes[path] = bytes
		else: decoded[path] = bytes
	_result = {"resources": resources, "decoded": decoded, "shapes": shapes}
	decode_ms = float(Time.get_ticks_usec() - started) / 1000.0
	_complete.call_deferred()

## 主线程只join已完成任务；取消也走此路径，避免WorkerThreadPool任务句柄泄漏。
func _complete() -> void:
	if _task < 0: return
	if not WorkerThreadPool.is_task_completed(_task):
		var tree: SceneTree = Engine.get_main_loop() as SceneTree # 仅在主线程访问现有树。
		if tree != null: tree.create_timer(0.01, true, false, true).timeout.connect(_complete, CONNECT_ONE_SHOT)
		return
	var keep_alive: RefCounted = self # join释放任务Callable时仍保证本方法的对象有效。
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1; _inputs.clear(); ready = true
	if _cancelled: _result.clear()
	assert(keep_alive == self)

## 只在ready后调用，转交所有权并清除本任务的额外结果引用。
func take_result() -> Dictionary:
	if not ready or _cancelled: return {}
	var result: Dictionary = _result # 共享容器交接，不复制大动作数据。
	_result = {}
	return result

## 立即撤销交付资格；后台自行完成并在主线程回收，不阻塞战斗或切关。
func cancel() -> void:
	_cancelled = true
	if ready: _result.clear()
