## 统一场景遮幕与资源加载控制器；启动、世界地图与战斗共用一条管线。
## 不持有用户存档或业务状态，且不在全局创建第二份场景缓存。
extends CanvasLayer
## 场景与功能窗口共用的有限并发请求适配器，不建立另一份全局资源目录。
const ResourceBatch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 目标入口按已知重型组件分段解析；不提前读取任何场景资源。
const EntryPlan = preload("res://scripts/ui/transitions/scene_entry_resource_plan.gd")
## 场景主线程实例化卡顿也写入与资源读取相同的断点协议。
const Checkpoint = preload("res://scripts/ui/transitions/resource_load_checkpoint.gd")
## 场景内轻量绘制层，只保存展示快照，不参与资源与业务状态管理。
const LoadingPresentation = preload("res://scripts/ui/transitions/loading_presentation.gd")
## 目标根节点上的一次性视觉交接数据，与 prepared_resources 独立。
const PRESENTATION_META := &"loading_presentation_state"
## 当前场景揭幕完成，输入锁释放。
signal revealed
## 请求失败且准备恢复源场景；失败响应不得清空业务状态。
signal transition_failed
## 遮幕覆盖时间，单位为真实秒，不跟随游戏倍速。
@export_range(0.05, 1.0, 0.01) var cover_seconds := 0.16
## 新场景揭幕的真实时间，单位秒。
@export_range(0.05, 1.0, 0.01) var reveal_seconds := 0.36
## 场景入树时是否自动遮幕并等待可见首帧。
@export var reveal_on_ready := true
## 延迟展开花园内容的真实秒数，避免短切场闪烁提示。
@export var loading_hint_delay := 0.45

## 遮幕、加载、揭幕期间统一拒绝重复请求与底层输入。
var busy := false
## 揭幕与离场的忙碌含义不同：前者仍拥有当前场景业务，后者必须冻结提交。
var _revealing: bool = false

## 仅用于不发起切场的同步本地事务。原生输入和场景切换仍使用 busy 门禁。
func permits_local_commit() -> bool:
	return not busy or _awaiting_visual_ready or _revealing
## 唯一过渡动画，生命周期从属于本场景。
var _tween: Tween
## 请求时的源场景，仅用于验证旧式动作的真实离场。
var _source_scene: Node
## 入场揭幕前须经过的真实绘制帧数。
var _prepare_frames := 0
## 当前资源目标，非空且 busy 为假时仅预读，不能提交切场。
var _pending_path := ""
## 目标场景被 SceneTree 接受后、目标 _ready 前的一次性交接回调。
var _after_switch: Callable
## 可选的业务许可；过渡器只执行纯校验，不持有任何档案或剧情类型。
var _switch_guard: Callable
var _guard_required := false
## 单调计时起点，单位微秒，仅用于进度提示显隐。
var _requested_at_usec := 0
## 当前资源批次；批次进度按读取、动态依赖两阶段映射到展示层。
var _load_batch: RefCounted
## 遮幕与读取并行，只有两者都完成才能提交切场。
var _covered := false
## 已解析的目标场景，依赖准备期间保持强引用。
var _packed_target: PackedScene
## 本次准备的资源，交接给目标直至视觉就绪；不作为场景终身缓存。
var _prepared_resources: Array[Resource] = []
## 目标脚本的首屏依赖协议每次只执行一次。
var _dependencies_requested := false
## 本次显式清单是否还需要目标场景的默认动态依赖；原有调用默认保留。
var _include_scene_dependencies: bool = true
## 源场景已展开内容时，目标无需重新等待显示延迟。
var _hint_shown := false
## 目标仍在等待首屏与两帧屏障，继续按真实时间处理展示延迟。
var _awaiting_visual_ready := false
## 失败恢复不把进度推进到完成，业务回滚仍交给原有宿主。
var _request_failed := false
## 当前请求独享的展示节点；新请求重建，避免继承上次完成进度。
var _presentation: Control
## 允许少数路线在首帧就绪前保留上一幅画面，仍使用同一个切场、预热与输入锁。
var _route_visual: Control
## 负责输入拦截和统一遮幕的不透明层。
@onready var curtain: ColorRect = $Curtain

## 初始化仅负责表现；Boot 场景可明确禁用入树揭幕。
func _ready() -> void:
	set_process(false)
	_create_presentation()
	if not reveal_on_ready:
		curtain.modulate.a = 0.0
		curtain.hide()
		return
	_requested_at_usec = Time.get_ticks_usec()
	var host: Node = get_parent() # 快照由源场景在目标入树前放到目标根节点。
	if host != null and host.has_meta(PRESENTATION_META):
		var handoff: Dictionary = host.get_meta(PRESENTATION_META) # 只交接展示数据，不保留来源节点。
		var state: Dictionary = handoff.get("presentation", {}) # 跨场景保留已经走到的进度。
		_presentation.restore(state)
		_requested_at_usec = int(handoff.get("requested_at_usec", _requested_at_usec))
		_hint_shown = bool(handoff.get("hint_shown", false))
		_adopt_route(handoff.get("route_bridge") as CanvasLayer)
		host.remove_meta(PRESENTATION_META)
	busy = true
	_awaiting_visual_ready = true
	set_process(true)
	curtain.show()
	curtain.modulate.a = 0.0 if is_instance_valid(_route_visual) else 1.0
	if DisplayServer.get_name() == "headless":
		_prepare_headless.call_deferred()
	else:
		_prepare_frames = 2
		RenderingServer.frame_post_draw.connect(_on_prepared_frame)

## 重建无文案的加载表现，不影响资源请求与输入锁。
func _create_presentation() -> void:
	if is_instance_valid(_presentation):
		curtain.remove_child(_presentation)
		_presentation.queue_free()
	_presentation = LoadingPresentation.new()
	_presentation.name = "LoadingPresentation"
	_presentation.configure()
	_presentation.set_content_visible(false, true)
	curtain.add_child(_presentation)

## [param details] 为显式指定的画面交接。无头及默认路线沿用原生加载表现。
func _configure_route_visual(details: Dictionary) -> void:
	if details.is_empty() or DisplayServer.get_name() == "headless":
		return
	var skin: Script = details.get("script") as Script # 启动场景不预载试炼表现。
	if skin == null:
		return
	_route_visual = skin.new()
	add_child(_route_visual)
	_route_visual.configure(details, get_parent())
	curtain.modulate.a = 0.0
	_hide_native_presentation()

## [param bridge] 仅在旧场景离树与新场景入树之间持有本次画面。
func _adopt_route(bridge: CanvasLayer) -> void:
	if not is_instance_valid(bridge) or bridge.get_child_count() != 1:
		return
	_route_visual = bridge.get_child(0) as Control
	_route_visual.reparent(self, false)
	_route_visual.adopt()
	_hide_native_presentation()

## 保留原生幕布的输入拦截，由交接画面接管可见的等待表现。
func _hide_native_presentation() -> void:
	_presentation.set_content_visible(false, true)
	_presentation.hide()

## 目标可在有真实来源帧时分帧装配，同时沿用原生首帧屏障。
func has_route_visual() -> bool:
	return is_instance_valid(_route_visual)

## 把 [param amount] 分发给原生和当前路线的真实进度图示。
func _show_progress(amount: float) -> void:
	_presentation.set_progress(amount)
	if is_instance_valid(_route_visual):
		_route_visual.set_loading_progress(amount)

## [param state] 为启动首屏的视觉快照；只在已接受请求时接管已存在的不透明首屏。
## 首屏原本就已覆盖，无需再次渐暗；不增加新的等待或修改成功回调。
func adopt_presentation(state: Dictionary) -> void:
	if not busy or _pending_path.is_empty():
		return
	_presentation.restore(state)
	_hint_shown = true
	curtain.show()
	curtain.modulate.a = 1.0
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_covered = true

## 无显示后端仍等待宿主异步构造结束，仅省略真实渲染帧屏障。
func _prepare_headless() -> void:
	var host: Node = get_parent() # 与图形模式共用同一就绪契约。
	while is_instance_valid(host) and host.has_method("is_visual_ready") and not bool(host.call("is_visual_ready")):
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_reveal()

## 父场景可公开 is_visual_ready()，视觉未准备好时不计入两帧揭幕屏障。
func _on_prepared_frame() -> void:
	var host: Node = get_parent() # 异步构造宿主满足自己的视觉就绪协议后才开始计帧。
	if host != null and host.has_method("is_visual_ready") and not bool(host.call("is_visual_ready")):
		return
	_prepare_frames -= 1
	if _prepare_frames <= 0:
		RenderingServer.frame_post_draw.disconnect(_on_prepared_frame)
		_reveal.call_deferred()

## [param action] 是保留给非场景动作的兼容入口；场景跳转必须使用 change_scene()。
## 返回是否接受请求，不以回调返回值推测异步场景结果。
func run(action: Callable) -> bool:
	if busy or not action.is_valid():
		return false
	_discard_preparation()
	busy = true
	_request_failed = false
	_create_presentation()
	_source_scene = get_tree().current_scene
	curtain.show()
	_tween = _fade_to(1.0, cover_seconds)
	_tween.tween_callback(_invoke.bind(action))
	return true

## 空闲时预读 [param scene_path] 及其默认首屏依赖，不遮幕、不锁输入、不实例化。
## 仍须显式调用 [method change_scene] 才能交接。预读失败只释放批次，正式请求可重试。
func prefetch_scene(scene_path: String) -> void:
	if busy or not _pending_path.is_empty() or not scene_path.begins_with("res://") \
			or not ResourceLoader.exists(scene_path, "PackedScene"):
		return
	if not _start_preparation(scene_path, PackedStringArray(), true, {}):
		_discard_preparation()

## [param scene_path] 只允许已存在的 res:// PackedScene；不允许其他文件路径。
## [param after_switch] 仅在目标被 SceneTree 接受后、_ready 前执行一次。
## [param resource_paths] 是本次目标的动态资源清单，读取与遮幕并行。
## [param cover_lead_seconds] 允许来源先播放一小段离场，单位秒，范围 0 到 0.5。
## [param include_scene_dependencies] 默认追加目标的首屏清单；已有完整模式清单时可明确关闭，根场景的静态依赖仍正常加载。
## [param route_visual] 可切换画面交接，并声明需在根场景之前分帧准备的脚本。
## [param before_switch] 是可选的业务通行许可，在申请、资源交接和提交前复核。
## 返回值只表示请求已接受；加载失败发出 transition_failed 并恢复输入。
func change_scene(scene_path: String, after_switch: Callable = Callable(),
		resource_paths: PackedStringArray = PackedStringArray(), cover_lead_seconds: float = 0.0,
		include_scene_dependencies: bool = true, route_visual: Dictionary = {}, before_switch: Callable = Callable()) -> bool:
	if busy or not scene_path.begins_with("res://") or not ResourceLoader.exists(scene_path, "PackedScene"):
		return false
	if not before_switch.is_null() and (not before_switch.is_valid() or before_switch.call() != true):
		return false
	_switch_guard = before_switch
	_guard_required = not before_switch.is_null()
	busy = true
	_source_scene = get_tree().current_scene
	_after_switch = after_switch
	_requested_at_usec = Time.get_ticks_usec()
	_covered = false
	_hint_shown = false
	_request_failed = false
	_awaiting_visual_ready = false
	_create_presentation()
	_configure_route_visual(route_visual)
	curtain.show()
	if is_instance_valid(_route_visual):
		_covered = is_zero_approx(cover_lead_seconds)
		if not _covered:
			_tween = _new_motion()
			_tween.tween_interval(clampf(cover_lead_seconds, 0.0, 0.5))
			_tween.tween_callback(func(): _covered = true)
	else:
		_tween = _fade_to(1.0, cover_seconds, cover_lead_seconds)
		_tween.tween_callback(func(): _covered = true)
	# 只接管与预读完全一致的默认清单，带专属依赖的路线仍按原顺序准备。
	if _pending_path == scene_path and include_scene_dependencies and resource_paths.is_empty() and route_visual.is_empty():
		set_process(true)
	elif not _start_preparation(scene_path, resource_paths, include_scene_dependencies, route_visual):
		_failed.call_deferred()
	return true

## 提交 [param scene_path] 和 [param resource_paths]，返回批次是否成功启动。
## [param include_scene_dependencies] 决定是否追加默认清单，[param route_visual] 可指定前置依赖。
func _start_preparation(scene_path: String, resource_paths: PackedStringArray,
		include_scene_dependencies: bool, route_visual: Dictionary) -> bool:
	_discard_preparation()
	_pending_path = scene_path
	_dependencies_requested = false
	_include_scene_dependencies = include_scene_dependencies
	var paths := PackedStringArray() # 素材和脚本仍由同一批次按原线程策略处理。
	var first: Variant = route_visual.get("prepare_first") # 拆开已知较重的脚本依赖，避免在同一根场景内集中解析。
	if first is PackedStringArray:
		paths.append_array(first)
	paths.append_array(EntryPlan.prepare_first(scene_path))
	paths.append(scene_path)
	paths.append_array(resource_paths)
	_load_batch = ResourceBatch.new()
	if _load_batch.start(paths) != OK:
		return false
	set_process(true)
	return true

## 每帧只查询加载状态；[param _delta] 不用于计时，避免游戏倍速改变展示延迟。
## 禁止在未完成时调用会阻塞的 load_threaded_get。
func _process(_delta: float) -> void:
	if busy and not _hint_shown and (_awaiting_visual_ready or not _pending_path.is_empty()):
		var elapsed: float = float(Time.get_ticks_usec() - _requested_at_usec) / 1000000.0 # 源与目标共用真实起点。
		if elapsed >= loading_hint_delay:
			_hint_shown = true
			if is_instance_valid(_route_visual):
				_route_visual.set_loading_hint(true)
			else:
				_presentation.set_content_visible(true)
	if _load_batch == null or _pending_path.is_empty():
		set_process(_awaiting_visual_ready)
		return
	var status: int = _load_batch.poll() # 整批资源完成不等于场景已经构造。
	if busy:
		_presentation.set_resource_activity(_load_batch.activity())
		var amount: float = _load_batch.progress() # 当前批次读取比例不能直接作为整个旅程的完成比例。
		_show_progress(0.65 + amount * 0.25 if _dependencies_requested else amount * 0.65)
	match status:
		ResourceLoader.THREAD_LOAD_LOADED:
			if not _guard_allows():
				_failed()
				return
			if not _dependencies_requested:
				_packed_target = _load_batch.get_resource(_pending_path) as PackedScene
				_prepared_resources.append_array(_load_batch.resources)
				_dependencies_requested = true
				if _packed_target == null:
					_failed()
					return
				var paths: Variant = _initial_resource_paths(_packed_target) if _include_scene_dependencies else PackedStringArray() # 模式显式清单替代默认首屏清单，无效声明仍在来源离场前拒绝。
				if not paths is PackedStringArray:
					_failed()
					return
				if not paths.is_empty():
					_load_batch = ResourceBatch.new()
					if _load_batch.start(paths) != OK:
						_failed()
					return
			if not busy:
				# 只持有已完成的批次，等待显式切场；阅读多久都不轮询、不自动进入。
				set_process(false)
				return
			_show_progress(0.90)
			if _covered and (not is_instance_valid(_route_visual) or _route_visual.stage_source()):
				_finish_threaded_load()
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_failed()

## 读取 [param packed] 的可选首屏依赖；返回路径数组，无效声明可返回 null 拒绝切场。
## 继承场景向基础场景查找，不实例化节点。
func _initial_resource_paths(packed: PackedScene) -> Variant:
	var state: SceneState = packed.get_state() # PackedScene 已在后台解析完毕。
	if state.get_node_count() == 0:
		return PackedStringArray()
	for index: int in state.get_node_property_count(0): # 根节点显式脚本优先。
		if state.get_node_property_name(0, index) == &"script":
			var script: Script = state.get_node_property_value(0, index) as Script # 不创建场景或业务对象。
			if script != null and script.has_method("get_initial_resource_paths"):
				return script.call("get_initial_resource_paths")
	var base: PackedScene = state.get_node_instance(0) # 继承场景可能在基础根上挂脚本。
	return _initial_resource_paths(base) if base != null else PackedStringArray()

## 失效的已指定回调必须拒绝，不能当作未指定许可继续切场。
func _guard_allows() -> bool:
	return not _guard_required or (_switch_guard.is_valid() and _switch_guard.call() == true)

## 目标资源确认完成后唯一提交切场；交接发生于新场景入树前。
func _finish_threaded_load() -> void:
	if not _guard_allows():
		_failed()
		return
	_show_progress(0.94)
	var resource: PackedScene = _packed_target # 已完成的场景，不在此处等待线程。
	var diagnostic_path: String = _pending_path # 清空切场资格前保存原始目标路径，便于准确定位。
	_prepared_resources.append_array(_load_batch.resources)
	_load_batch = null
	_pending_path = ""
	set_process(false)
	if resource == null or not resource.can_instantiate():
		_failed()
		return
	var tree: SceneTree = get_tree() # 旧场景离树后不再访问其 get_tree。
	var token: int = Checkpoint.begin(diagnostic_path, "场景实例化") # 若主线程停住，下次可定位到该根场景。
	var target: Node = resource.instantiate() # 只创建一次真实目标；主线程执行节点构造。
	Checkpoint.finish(token, "ok" if target != null else "failed")
	if target == null:
		_failed()
		return
	if not _guard_allows():
		target.free()
		_failed()
		return
	var bridge: CanvasLayer # 完整的旧画面需要跨过当前场景为空的提交帧。
	if is_instance_valid(_route_visual):
		bridge = CanvasLayer.new()
		bridge.layer = layer
		tree.root.add_child(bridge)
		_route_visual.reparent(bridge, false)
	target.set_meta(&"prepared_resources", _prepared_resources.duplicate())
	target.set_meta(PRESENTATION_META, {
		"presentation": _presentation.snapshot(),
		"requested_at_usec": _requested_at_usec,
		"hint_shown": _hint_shown,
		"route_bridge": bridge,
	})
	var callback: Callable = _after_switch # 切场会同步触发旧组件 _exit_tree，先冻结交接回调。
	_after_switch = Callable()
	_switch_guard = Callable()
	_guard_required = false
	var status: Error = tree.change_scene_to_node(target) # Godot 4.7：把已构造目标交给 SceneTree。
	if status != OK:
		if bridge != null:
			_route_visual.reparent(self, false)
			bridge.queue_free()
		target.free()
		_failed()
		return
	if bridge != null:
		tree.scene_changed.connect(bridge.queue_free, CONNECT_ONE_SHOT)
	if callback.is_valid():
		callback.call()

## 释放当前准备阶段的所有引用，在途请求仍由共享后端负责回收。
func _discard_preparation() -> void:
	set_process(false)
	if _load_batch != null:
		_load_batch.abandon()
	_load_batch = null
	_pending_path = ""
	_packed_target = null
	_prepared_resources.clear()

## 预读失败没有已受理的切场。正式失败才丢弃回调、通知宿主并重新揭开原画面。
func _failed() -> void:
	_discard_preparation()
	if not busy:
		return
	_after_switch = Callable()
	_switch_guard = Callable()
	_guard_required = false
	_request_failed = true
	transition_failed.emit()
	_reveal()

## 旧式动作仅在实际离场时视为成功；假成功必须回到旧场景。
func _invoke(action: Callable) -> void:
	if not action.is_valid():
		_failed()
		return
	var tree: SceneTree = get_tree()
	var result: Variant = action.call()
	if ((result is bool and result) or (result is int and result == OK)) \
			and tree.current_scene != _source_scene:
		return
	_failed()

## 同一揭幕动作供新场景首次进入及失败恢复复用。
func _reveal() -> void:
	busy = true
	_revealing = true
	_awaiting_visual_ready = false
	set_process(false)
	if not _request_failed:
		_presentation.finish()
		if is_instance_valid(_route_visual):
			_route_visual.set_loading_progress(1.0)
	curtain.show()
	if is_instance_valid(_route_visual):
		_tween = _new_motion()
		var duration: float = _route_visual.begin_reveal(get_parent(), _request_failed) # 目标就绪后提交切镜和局部余势。
		if duration > 0.0:
			var curve: Tween.TransitionType = _route_visual.reveal_transition_type() if _route_visual.has_method("reveal_transition_type") else Tween.TRANS_CUBIC # 几何动作可以沿自己的时间曲线。
			_tween.tween_method(_route_visual.animate, 0.0, 1.0, duration) \
				.set_trans(curve).set_ease(Tween.EASE_IN_OUT)
	else:
		_tween = _fade_to(0.0, reveal_seconds)
	_tween.tween_callback(_finish_reveal)

## [param alpha] 是目标透明度，[param seconds] 是渐变秒数，[param lead_seconds] 是开始前的留白。
## 返回使用真实秒数的本次 Tween；留白不影响资源读取。
func _fade_to(alpha: float, seconds: float, lead_seconds: float = 0.0) -> Tween:
	var tween := _new_motion() # 保持原生渐变的时长、曲线和开场留白。
	tween.tween_property(curtain, "modulate:a", alpha, seconds).set_delay(clampf(lead_seconds, 0.0, 0.5)) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tween

## 遮幕与画面交接共用单个真实时间 Tween，可在暂停的结报上正常收尾。
func _new_motion() -> Tween:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	return create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)

## 隐藏遮幕节点后才解除输入锁并发送可交互信号。
func _finish_reveal() -> void:
	var host: Node = get_parent() # 来源回退和目标入场均只处理自身临时交接。
	if is_instance_valid(host) and host.has_meta(&"prepared_resources"):
		var game_global: Node = get_node_or_null("/root/Global") # 只有正式战斗接续预热的角色资源。
		if game_global != null and game_global.get("main_game") == host:
			var prepared: Array = host.get_meta(&"prepared_resources")
			game_global.character_registry.retain_prepared_battle(host, prepared)
			game_global.bullet_registry.retain_prepared_battle(host, prepared)
			if is_instance_valid(host.get("zombie_manager")):
				host.get("zombie_manager").retain_prepared_bakes(prepared)
		host.remove_meta(&"prepared_resources")
	curtain.hide()
	if is_instance_valid(_route_visual):
		_route_visual.queue_free()
		_route_visual = null
	_revealing = false
	busy = false
	revealed.emit()

## 键鼠与手柄事件在加载期统一消费，防止穿透到旧场景。
func _input(_event: InputEvent) -> void:
	if busy:
		get_viewport().set_input_as_handled()

## 随源场景销毁时取消渲染回调与动画，不在全局驻留。
func _exit_tree() -> void:
	if RenderingServer.frame_post_draw.is_connected(_on_prepared_frame):
		RenderingServer.frame_post_draw.disconnect(_on_prepared_frame)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_discard_preparation()
	_after_switch = Callable()
