## 树外援军外观的CPU任务；只读原动画，独占新Animation，不访问节点、纹理像素或GPU。
extends RefCounted

## 与原陆行特化器相同的安全分支与属性规则，不能自行扩大裁剪范围。
const Rig = preload("res://scripts/character/zombie/zombie_rig_specialization.gd")
## 完成并join后才开放结果，避免主线程读到半份动画。
var ready: bool = false
## 唯一工作任务，-1表示已回收。
var _task: int = -1
## 玩家路径到只读原AnimationLibrary；容器独占，资源只读取。
var _inputs: Dictionary = {}
## 原Texture引用到尚未发布的Atlas代理，仅比较引用身份，不读取纹理状态。
var _textures: Dictionary = {}
## 主线程依据真实物种和隐藏装备证明过的候选分支。
var _branches: Array[StringName] = []
## 第一遍只收集动画换图纹理，第二遍才编译私有动画。
var _scan_only: bool = false
## 按原节点先序排列的精灵Texture和Animation，保持图集去重/打包输入顺序不变。
var _sequence: Array[Resource] = []
## 仅主线程撤销交付；不抢占正在进行的原生资源复制。
var _cancelled: bool = false
## 工作线程独占结果容器；join之后才交接给主线程。
var _result: Dictionary = {}
## 有界分项计数，不记录逐帧日志或完整关键帧载荷。
var _stats: Dictionary = {}

## [param inputs]只含只读动画库；[param textures]代理未入图集队列；[param branches]已在主线程验证。
## [param scan_only]选择收集阶段；[param sequence]保留原收集顺序，不加载文件或创建库信号连接。
func begin(inputs: Dictionary, textures: Dictionary, branches: Array[StringName], scan_only: bool, sequence: Array[Resource] = []) -> void:
	_inputs = inputs.duplicate(true); _textures = textures.duplicate(); _branches = branches.duplicate()
	_scan_only = scan_only; _sequence = sequence.duplicate()
	var worker: RefCounted = self # 显式强引用留到join，取消不能销毁正在运行的对象。
	_task = WorkerThreadPool.add_task(func(): worker._run(), false, "Furnace appearance CPU")

## 线程只复制私有Animation；AnimationLibrary及其信号连接由主线程组装。
func _run() -> void:
	var started: int = Time.get_ticks_usec() # 本任务实际CPU区间，不含排队或绑定。
	_stats = {"clips": 0, "tracks": 0, "keys": 0, "texture_keys": 0, "duplicates": 0, "removed_tracks": 0}
	_result = _scan() if _scan_only else _compile()
	_stats.worker_ms = float(Time.get_ticks_usec() - started) / 1000.0
	_result["metrics"] = _stats
	var completion: RefCounted = self # 即使poll先join，延迟交接仍持有强引用，不调用已释放对象。
	var handoff: Callable = func(): completion._complete() # 只在主线程执行完成交接。
	handoff.call_deferred()

## 只收集与原_collect_parts相同的动画texture值，不读取图片或改变源动画。
func _scan() -> Dictionary:
	var parts: Dictionary = {} # Texture身份去重，精灵纹理由主线程另行收集。
	for entry: Resource in _sequence: # 与原_collect_parts的节点和播放器遍历顺序相同。
		if entry is Texture2D: parts[entry] = true; continue
		var animation: Animation = entry as Animation # 已在主线程冻结的原片段引用。
		if animation == null: continue
		_stats.clips += 1
		for track: int in animation.get_track_count(): # 所有轨道统计，只有texture轨收集资源引用。
			_stats.tracks += 1; _stats.keys += animation.track_get_key_count(track)
			if not _texture_track(animation, track): continue
			for key: int in animation.track_get_key_count(track): # null关键帧必须继续保留。
				var value: Variant = animation.track_get_key_value(track, key) # 不访问Texture内部region/atlas状态。
				if value is Texture2D: parts[value] = true; _stats.texture_keys += 1
	return {"parts": parts}

## [param animation]和[param track]沿用原外观替换的轨道筛选条件。
func _texture_track(animation: Animation, track: int) -> bool:
	return animation.track_get_type(track) == Animation.TYPE_VALUE and String(animation.track_get_path(track)).ends_with(":texture")

## 返回库组装配方；只复制实际换图的片段，其他片段继续保留原只读引用。
func _compile() -> Dictionary:
	var recipes: Dictionary = {} # 玩家路径、库名、片段名到最终Animation。
	for path: NodePath in _inputs: # 玩家对象不跨线程，只使用原库引用。
		for name: StringName in _inputs[path]: # 独立的原动画库。
			var original: AnimationLibrary = _inputs[path][name] # 读取共享源，绝不调用它的修改方法。
			var clips: Dictionary = {} # 新库尚未连接任何共享动画信号。
			var changed: bool = false # 无纹理变化时不创建多余的库。
			if _textures.is_empty(): continue
			for clip: StringName in original.get_animation_list(): # 保留所有片段名称。
				var source: Animation = original.get_animation(clip) # 原时间、轨道、关键帧精度均不变。
				var edited: Animation = _patch_animation(source) # 返回源或本任务私有副本。
				clips[clip] = edited; changed = changed or edited != source
			if changed: recipes.get_or_add(path, {})[name] = clips
	var root: NodePath = ^"AnimationPlayer" # 原特化器唯一处理的普僵主库。
	var source_libraries: Dictionary = _inputs.get(root, {}) # 子播放器不得被误作主混合树。
	if _branches.is_empty() or not source_libraries.has(&""):
		return {"libraries": recipes, "land": false}
	var root_clips: Dictionary = recipes.get(root, {}).get(&"", {}) # 优先使用刚完成换图的私有片段。
	if root_clips.is_empty():
		var library: AnimationLibrary = source_libraries[&""] # 没有换图时读取原主库。
		for clip: StringName in library.get_animation_list(): root_clips[clip] = library.get_animation(clip) # 原库全部片段。
	var land: Dictionary = _specialize(root_clips) # 规则与原Rig.compile一致，不改变实际装备或事件轨。
	return {"libraries": recipes, "land": true, "land_root": land.clips, "land_reuse": land.reuse}

## [param source]延迟复制一次；只替换texture值，不量化或重建任何时间/插值数据。
func _patch_animation(source: Animation) -> Animation:
	var edited: Animation = source # 不改源；第一次命中才用原生duplicate(false)复制。
	for track: int in source.get_track_count(): # 保留原轨道顺序及全部非texture属性。
		if not _texture_track(source, track): continue
		for key: int in source.track_get_key_count(track): # 原型映射只按Texture身份比较。
			var value: Variant = source.track_get_key_value(track, key) # 源关键帧引用。
			if not value is Texture2D or not _textures.has(value): continue
			if edited == source: edited = source.duplicate(false) as Animation; _stats.duplicates += 1
			edited.track_set_key_value(track, key, _textures[value])
	return edited

## [param clips]只含不可变源或本任务副本；复制原特化器的整库验证及倒序删除规则。
func _specialize(clips: Dictionary) -> Dictionary:
	var safe: Array[StringName] = _branches.duplicate() # 不存在装备之外的任何分支都不删除。
	for clip: StringName in clips: # 先验证全库，不能逐片段提前认定安全。
		var animation: Animation = clips[clip] # 当前只读片段。
		for track: int in animation.get_track_count(): # 完全保留容器状态、方法、音效和其他类型。
			var path: NodePath = animation.track_get_path(track) # 原始NodePath，不字符串改写。
			if path.is_absolute() or path.get_name_count() < 3 or path.get_name(0) != &"Body" or path.get_name(1) != &"BodyCorrect": continue
			var branch: StringName = path.get_name(2) # 原候选装备分支。
			if safe.has(branch) and (path.get_name_count() == 3 or animation.track_get_type(track) != Animation.TYPE_VALUE): safe.erase(branch)
	if safe.is_empty(): return {"clips": {}, "reuse": true}
	var result: Dictionary = {} # 新陆行片段映射，基库保持原样供其他形态使用。
	for clip: StringName in clips: # 顺序和原库一致。
		var source: Animation = clips[clip] # 已换图或原始只读片段。
		var edited: Animation = source # 无需裁剪时继续复用。
		for track: int in range(source.get_track_count() - 1, -1, -1): # 倒序删除保证其余轨道索引与值不变。
			var path: NodePath = source.track_get_path(track) # 原轨道目标。
			if source.track_get_type(track) != Animation.TYPE_VALUE or path.is_absolute() or path.get_name_count() < 4 or path.get_subname_count() != 1: continue
			if path.get_name(0) != &"Body" or path.get_name(1) != &"BodyCorrect" or not safe.has(path.get_name(2)) or not Rig.TRANSFORMS.has(path.get_subname(0)): continue
			if edited == source: edited = source.duplicate(false) as Animation; _stats.duplicates += 1
			edited.remove_track(track); _stats.removed_tracks += 1
		result[clip] = edited
	return {"clips": result, "reuse": false}

## 主线程只join已完成任务；工作Callable销毁前另保留本对象强引用。
func _complete() -> void:
	if _task < 0: return
	if not WorkerThreadPool.is_task_completed(_task):
		var tree: SceneTree = Engine.get_main_loop() as SceneTree # 只在主线程读取现有树。
		var waiting: RefCounted = self # poll可先完成join，计时回调仍须安全存活到触发。
		if tree != null: tree.create_timer(.01, true, false, true).timeout.connect(func(): waiting._complete(), CONNECT_ONE_SHOT)
		return
	var keep_alive: RefCounted = self # join会归还任务持有的lambda。
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1; _inputs = {}; _textures = {}; _branches = []; _sequence = []; ready = true
	if _cancelled: _result = {}; _stats = {}
	assert(keep_alive == self)

## 已完成时加速主线程交接；未完成时不会阻塞。
func poll() -> bool:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task): _complete()
	return ready

## 只在join后转交资源；取消任务永不交付迟到结果。
func take_result() -> Dictionary:
	if not ready or _cancelled: return {}
	var result: Dictionary = _result # 交接容器，不重新复制Animation。
	_result = {}; return result

## 立即撤销交付；后台仍自行完成并在主线程join，不阻塞退出或取消。
func cancel() -> void:
	_cancelled = true
	if ready: _result = {}; _stats = {}
