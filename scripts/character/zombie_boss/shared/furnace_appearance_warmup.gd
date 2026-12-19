## 原生援军外观的有限准备任务；沿用Manager缓存，节点/GPU留主线程，动画CPU编译异步。
extends RefCounted

## 单次CPU任务，不包含资源加载或场景树访问。
const CPU = preload("res://scripts/character/zombie_boss/shared/furnace_appearance_cpu.gd")
## 与原外观准备相同的陆行安全判据。
const Rig = preload("res://scripts/character/zombie/zombie_rig_specialization.gd")
## 原生陆行特化只处理这个播放器。
const ROOT: NodePath = ^"AnimationPlayer"
## 主线程分项、后台CPU和真实等待分别记录，不按均摊值隐藏单帧峰值。
var metrics: Dictionary = {"collect_ms": 0.0, "worker_ms": 0.0, "bind_ms": 0.0, "publish_ms": 0.0, "main_total_ms": 0.0, "max_main_slice_ms": 0.0, "nodes": 0, "cached": false}
## 所属战场的原管理器；仅主线程访问。
var _manager: ZombieManager
## 借用调用方拥有的树外原型，取消时不擅自释放它。
var _sample: Zombie000Base
## 现有外观缓存的完整场景加等阶键。
var _key: String
var _tier_id: StringName
## 本批已预取的等阶替换纹理；原始路径映射不修改共享资源。
var _tier_textures: Dictionary = {}
## 当前原生批次状态和0收集/1扫描/2代理/3属性/4编译/5组库/6绑定/7发布阶段。
var _status: int = ResourceLoader.THREAD_LOAD_IN_PROGRESS
## 当前有限准备阶段，完成前不公布半成品。
var _stage: int = 0
## 整次任务真实墙钟起点。
var _started: int = 0
## 已有缓存只可能补缺失陆行库，不重做图集或覆盖活跃外观。
var _cached: bool = false
## 本任务私有结果，或需要补陆行库的原缓存对象。
var _appearance: AdventureZombieTierArt.PreparedAppearance
## 真实物种和隐藏装备证明得到的候选分支。
var _branches: Array[StringName] = []
## 原节点先序遍历栈和后续主线程属性绑定记录。
var _todo: Array[Node] = []
## 已收集节点的原始次序和相对路径。
var _records: Array[Dictionary] = []
## 玩家路径到只读原库；后台只接独占容器快照。
var _inputs: Dictionary = {}
## 按原_collect_parts顺序冻结的Texture/Animation引用。
var _sequence: Array[Resource] = []
## 动画和精灵的去重纹理；代理创建后立即归还临时收集表。
var _parts: Dictionary = {}
## 与原Atlas.prepare相同的原图到代理映射，发布前绝不入图集队列。
var _map: Dictionary = {}
## 当前唯一后台任务，取消后自行join。
var _worker: CPU
## 分帧节点属性绑定游标。
var _cursor: int = 0
## 已完成CPU编译的库配方，主线程逐片段连接AnimationLibrary。
var _jobs: Array[Dictionary] = []
## 本自然帧继续组装的唯一库配方。
var _recipe: Dictionary = {}
## 当前主线程正在组装的库和片段游标。
var _library: AnimationLibrary
## 当前库中下一个尚未连接的原片段。
var _clip: int = 0
## 陆行结果先留本任务，完成后才原子写入缓存。
var _land: Dictionary = {}
## 只在主线程组装的陆行主库。
var _land_library: AnimationLibrary
## 尚未发布的完整陆行库映射。
var _prepared_land: Dictionary = {}

## [param manager]提供原缓存；[param sample]必须尚未入树，[param tier_id]为实际出生等阶。
func begin(manager: ZombieManager, sample: Zombie000Base, tier_id: StringName = &"", allow_baked: bool = true) -> void:
	_started = Time.get_ticks_usec(); _manager = manager; _sample = sample
	if sample == null or sample.is_inside_tree() or sample.scene_file_path.is_empty(): _status = ResourceLoader.THREAD_LOAD_FAILED; return
	_tier_id = tier_id
	_key = "%s:%s" % [sample.scene_file_path, _tier_id]; _branches = Rig.unused_branches(sample)
	var known: Dictionary = manager.get("_appearances") # 只读原缓存，不建立第二份缓存或修改现有条目。
	_appearance = known.get(_key); _cached = _appearance != null; metrics.cached = _cached
	if _cached:
		if _branches.is_empty() or not _appearance._land_rig_libraries.is_empty(): _status = ResourceLoader.THREAD_LOAD_LOADED; return
		var player: AnimationPlayer = sample.get_node_or_null(ROOT) as AnimationPlayer # 仅补原缓存缺失的陆行库。
		if player == null or not player.has_animation_library(&""): _status = ResourceLoader.THREAD_LOAD_LOADED; return
		_inputs[ROOT] = {&"": _appearance.libraries.get(ROOT, {}).get(&"", player.get_animation_library(&""))}
		_worker = CPU.new(); _worker.begin(_inputs, {}, _branches, false); _stage = 4
	else:
		if allow_baked:
			var baked: AdventureZombieTierArt.PreparedAppearance = manager.prepare_baked_appearance(sample,tier_id,not _branches.is_empty())
			if baked != null:
				_appearance = baked
				metrics["offline_baked"] = true
				_status = ResourceLoader.THREAD_LOAD_LOADED
				return
		_appearance = AdventureZombieTierArt.PreparedAppearance.new(); _todo.append(sample)
		if not _tier_id.is_empty():
			_tier_textures = AdventureZombieTierArtCatalog.textures_for(int(sample.zombie_type), _tier_id)

## [param budget_usec]只限制可分帧主线程工作；无法抢占的原生单项仍如实计入峰值。
func advance(budget_usec: int = 2000) -> int:
	if _status != ResourceLoader.THREAD_LOAD_IN_PROGRESS: return _status
	if not is_instance_valid(_manager) or not is_instance_valid(_sample): _status = ResourceLoader.THREAD_LOAD_FAILED; return _status
	var started: int = Time.get_ticks_usec() # 每次调用的真实主线程占用。
	var deadline: int = started + maxi(250, budget_usec) # 不借等待后台的时间扩充本帧预算。
	var category: String = "collect_ms" if _stage <= 2 else ("publish_ms" if _stage == 7 else "bind_ms") # 后台CPU另外累计。
	match _stage:
		0: _collect(deadline)
		1:
			var result: Dictionary = _take_worker() # 未完成不阻塞，也不消费半份结果。
			if not result.is_empty(): _parts = result.parts; metrics.source = result.metrics; _sequence = []; _stage = 2
		2:
			_prepare_texture_map()
			_parts = {}; _stage = 3
		3: _bind_properties(deadline)
		4:
			var result: Dictionary = _take_worker() # 私有Animation已完成join，才能开始连接库信号。
			if not result.is_empty(): _queue_libraries(result); metrics.compilation = result.metrics; _stage = 5
		5: _assemble(deadline)
		6: _bind_libraries(); _stage = 7
		7: _publish()
	var milliseconds: float = float(Time.get_ticks_usec() - started) / 1000.0 # 不计后台排队和等待为主线程工作。
	metrics[category] += milliseconds; metrics.main_total_ms += milliseconds
	metrics.max_main_slice_ms = maxf(float(metrics.max_main_slice_ms), milliseconds)
	if _status == ResourceLoader.THREAD_LOAD_LOADED: metrics.wall_ms = float(Time.get_ticks_usec() - _started) / 1000.0
	return _status

## [param deadline]是本自然帧预算；遍历顺序与原递归_collect_parts完全相同。
func _collect(deadline: int) -> void:
	while not _todo.is_empty() and Time.get_ticks_usec() < deadline:
		var node: Node = _todo.pop_back() # 所有Node访问只在主线程。
		var path: NodePath = _sample.get_path_to(node) # 与原缓存相同的相对路径。
		_records.append({"node": node, "path": path}); metrics.nodes += 1
		if node is Sprite2D and node.texture != null and node.material == null: _sequence.append(node.texture)
		if node is AnimationPlayer:
			var libraries: Dictionary = {} # 本播放器原库只读引用。
			for name: StringName in node.get_animation_library_list(): libraries[name] = node.get_animation_library(name) # 原播放器库名。
			_inputs[path] = libraries
			for name: StringName in node.get_animation_list(): _sequence.append(node.get_animation(name)) # 原片段读取顺序。
		var children: Array[Node] = node.get_children() # 逆向入栈，下一次仍先访问原第一子节点。
		for index: int in range(children.size() - 1, -1, -1): _todo.append(children[index]) # 原子节点的逆序索引。
	if _todo.is_empty(): _worker = CPU.new(); _worker.begin(_inputs, {}, [], true, _sequence); _stage = 1

## 先解析等阶图，再将替换后的资源加入原有图集；编译线程只接收引用映射。
func _prepare_texture_map() -> void:
	var resolved: Dictionary = {}
	var sources: Dictionary = {}
	for source: Texture2D in _parts:
		var target: Texture2D = AdventureZombieTierArt._texture(source, _tier_textures)
		sources[source] = target
		resolved[target] = true
		_appearance.has_tier_art = _appearance.has_tier_art or target != source
	if is_instance_valid(_manager.periodic_updates) and _manager.periodic_updates.can_pack_sprites():
		var atlas := ZombieSpriteAtlas.new()
		atlas.prepare(resolved)
		if not atlas.textures.is_empty():
			_map = atlas.textures.duplicate()
			_appearance.pending_atlas = atlas
	metrics.atlas_parts = _map.size()
	# 原动画的Texture身份映射到最终等阶图或其图集代理；CPU不读取纹理路径。
	for source: Texture2D in sources:
		var target: Texture2D = sources[source]
		var final: Texture2D = _map.get(target, target)
		if final != source:
			_map[source] = final

## [param deadline]控制节点属性绑定；动画库不在此处复制或修改。
func _bind_properties(deadline: int) -> void:
	while _cursor < _records.size() and Time.get_ticks_usec() < deadline:
		var record: Dictionary = _records[_cursor] # 同一次先序遍历记录。
		var node: Node = record.node # 仍由调用方持有的树外原型。
		if node is Sprite2D:
			var tier_texture: Texture2D = AdventureZombieTierArt._texture(node.texture, _tier_textures)
			_appearance.has_tier_art = _appearance.has_tier_art or tier_texture != node.texture
			var final: Texture2D = AdventureZombieTierArt._texture(tier_texture, _map)
			if final != node.texture:
				node.texture = final
				AdventureZombieTierArt._remember_property(_appearance, record.path, &"texture", final)
		if node.get_script() != null:
			if not _tier_textures.is_empty():
				var changed: bool = AdventureZombieTierArt._apply_body_resources(node, _tier_textures, _sample, _appearance)
				_appearance.has_tier_art = _appearance.has_tier_art or changed
			if not _map.is_empty(): AdventureZombieTierArt._apply_body_resources(node, _map, _sample, _appearance)
		_cursor += 1
	if _cursor == _records.size(): _worker = CPU.new(); _worker.begin(_inputs, _map, _branches, false); _stage = 4

## 只交接已join的完整CPU结果，保留真实后台耗时和显式失败状态。
func _take_worker() -> Dictionary:
	if _worker == null or not _worker.poll(): return {}
	var result: Dictionary = _worker.take_result() # 不复制其中的Animation资源。
	_worker.cancel(); _worker = null
	if result.is_empty(): _status = ResourceLoader.THREAD_LOAD_FAILED; return {}
	metrics.worker_ms += float(result.metrics.worker_ms); return result

## [param result]中所有Animation均已停止后台写入；这里只整理主线程库组装队列。
func _queue_libraries(result: Dictionary) -> void:
	_land = result
	for path: NodePath in result.libraries: # 只存在确实发生换图的库。
		for name: StringName in result.libraries[path]: # 当前播放器需要替换的原库名。
			var clips: Dictionary = result.libraries[path][name] # 完整片段映射，包含继续复用的原片段。
			_jobs.append({"path": path, "name": name, "clips": clips, "names": clips.keys(), "land": false})
	if bool(result.land) and not bool(result.land_reuse):
		_jobs.append({"path": ROOT, "name": &"", "clips": result.land_root, "names": result.land_root.keys(), "land": true})

## [param deadline]限制AnimationLibrary组装；共享Animation的信号连接全部发生在主线程。
func _assemble(deadline: int) -> void:
	while (not _jobs.is_empty() or _library != null) and Time.get_ticks_usec() < deadline:
		if _library == null: _recipe = _jobs.pop_front(); _library = AnimationLibrary.new(); _clip = 0
		var names: Array = _recipe.names # 当前原库的全部片段名称。
		if _clip < names.size():
			var name: StringName = names[_clip] # 不能合并、重采样或省略任意原片段。
			if _library.add_animation(name, _recipe.clips[name]) != OK: _status = ResourceLoader.THREAD_LOAD_FAILED; return
			_clip += 1; continue
		if bool(_recipe.land): _land_library = _library
		else: _appearance.libraries.get_or_add(_recipe.path, {})[_recipe.name] = _library
		_library = null; _recipe = {}
	if _jobs.is_empty() and _library == null: _stage = 6

## 复现原PreparedAppearance陆行库组合；已有缓存的陆行字段延迟到发布时才写。
func _bind_libraries() -> void:
	if bool(_land.get("land", false)):
		_prepared_land = _appearance.libraries.duplicate(true)
		var root_libraries: Dictionary = _prepared_land.get(ROOT, {}).duplicate() # 保留原主播放器其他具名库。
		root_libraries[&""] = _land_library if _land_library != null else root_libraries.get(&"", _inputs[ROOT][&""])
		_prepared_land[ROOT] = root_libraries
	if not _cached:
		_appearance._land_rig_libraries.assign(_prepared_land)
		_appearance.apply_libraries_to(_sample, not _branches.is_empty())

## 只有完成的结果才进入原Manager；其他来源先发布时保留其现有缓存。
func _publish() -> void:
	var known: Dictionary = _manager.get("_appearances") # 同场主线程唯一发布位置。
	if _cached:
		if known.get(_key) != _appearance: _status = ResourceLoader.THREAD_LOAD_FAILED; return
		_appearance._land_rig_libraries.assign(_prepared_land); _status = ResourceLoader.THREAD_LOAD_LOADED
	elif _manager.cache_prepared_appearance(_sample, _tier_id, _appearance): _status = ResourceLoader.THREAD_LOAD_LOADED
	else:
		var winner: AdventureZombieTierArt.PreparedAppearance = known.get(_key) # 只接完整且具备本形态的现有结果。
		_status = ResourceLoader.THREAD_LOAD_LOADED if winner != null and (_branches.is_empty() or not winner._land_rig_libraries.is_empty()) else ResourceLoader.THREAD_LOAD_FAILED
		metrics.publish_race = true

## 取消仅丢弃本任务；已发布的Manager资源和其他角色不受影响，后台自行join。
func stop() -> void:
	if _worker != null: _worker.cancel()
	_worker = null; _manager = null; _sample = null; _appearance = null
	_todo = []; _records = []; _inputs = {}; _sequence = []; _parts = {}; _map = {}; _tier_textures = {}
	_jobs = []; _recipe = {}; _library = null; _land = {}; _land_library = null; _prepared_land = {}
	_status = ResourceLoader.THREAD_LOAD_FAILED
