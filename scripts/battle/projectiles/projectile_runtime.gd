## 单场弹体层。原生节点继续占用原来的战场坐标和物理空间，数据弹由其执行器登记。
class_name ProjectileRuntime
extends Node2D

## 仅当外部确实追踪某一弹体时才分配逻辑身份。
const Handle := preload("res://scripts/battle/projectiles/projectile_handle.gd")
## 由节点或数据记录持有；身份只向执行实体保存弱引用。
const HANDLE_KEY: StringName = &"_battle_projectile_handle"
## 待发布实体只属于一个换形事务；重复提交不得抢占或释放其资源。
const PENDING_PUBLICATION_KEY: StringName = &"_battle_pending_publication"
## 已接入本局的无节点执行器，顺序固定为该战场的注册顺序。
var _data_sources: Array[Callable] = []
## 常规战场有延迟换形时才绑定身份。相位地图使用原有策略的租约。
var _native_lease: PhaseBattleLease

## 将 [param projectile] 发布到实际的 [param container]，保留 ready 和入树订阅的同步顺序。
## [param force_readable_name] 与原生 add_child 的同名选项一致。
static func attach(container: Node, projectile: Node, force_readable_name: bool = false) -> void:
	container.add_child(projectile, force_readable_name)

## [param container] 的实际子节点快照包含特效。演出冻结使用整层语义。
static func layer_members(container: Node) -> Array[Node]:
	return container.get_children()

## 按树序选出 [param container] 内属于 [param kind] 的已发布节点；队列删除的可见性与原生相同。
static func select_native(container: Node, kind: Script) -> Array[Node]:
	var selected: Array[Node] = [] # 保留一次查询时的顺序，允许调用方重入增删。
	for child: Node in container.get_children(): # 只遍历实际战场层，隔离并行预览和旧场。
		if is_instance_of(child, kind):
			selected.append(child)
	return selected

## 在原生 child_entered_tree 的时点订阅 [param callback]，并按需重放 [param container] 的现存子项。
static func watch_entries(container: Node, callback: Callable, replay: bool = true) -> void:
	if not container.child_entered_tree.is_connected(callback):
		container.child_entered_tree.connect(callback)
	if replay:
		for child: Node in layer_members(container): # 新到者仍由同步入树通知。
			if is_instance_valid(child) and child.get_parent() == container:
				callback.call(child)

## [param container] 的原订阅只拆除 [param callback]，其余相对顺序不变。
static func unwatch_entries(container: Node, callback: Callable) -> void:
	if is_instance_valid(container) and container.child_entered_tree.is_connected(callback):
		container.child_entered_tree.disconnect(callback)

## 返回 [param source] 这次发射的逻辑身份；[param container] 固定归属战场，来源不被强持有。
static func track(container: Node, source: Object) -> Handle:
	if source.has_meta(HANDLE_KEY):
		var existing := source.get_meta(HANDLE_KEY) as Handle # 重新挂入另一场战斗需要新身份。
		if existing.belongs_to(container):
			return existing
	var handle := Handle.new(container, source) # 首位外部观察者才产生分配。
	source.set_meta(HANDLE_KEY, handle)
	return handle

## [param replacement] 接管 [param source] 已有的观察身份；未被观察的热路径无需分配。
static func inherit_identity(source: Object, replacement: Node) -> void:
	if source.has_meta(HANDLE_KEY):
		var handle: Handle = source.get_meta(HANDLE_KEY) # 仅当前执行实体有权移交，已被换下的实体不能恢复旧身份。
		if handle.current() != source:
			return
		replacement.set_meta(HANDLE_KEY, handle)
		handle.rebind(replacement)

## [param source] 同步退出命中资格，[param replacement] 延迟在 [param container] 发布。
## [param allowed] 复核专属资格，[param after_attach] 仅在真实 ready 之后恢复与换形有关的飞行状态。
static func replace_deferred(container: Node, source: Node, replacement: Node, allowed: Callable,
		after_attach: Callable = Callable()) -> bool:
	# 替代节点必须由本次事务独占。误传现有场景实体不能被当作待发布资源释放。
	if not is_instance_valid(replacement) or replacement == source or replacement.get_parent() != null or replacement.is_queued_for_deletion() or replacement.has_meta(PENDING_PUBLICATION_KEY):
		return false
	if not is_instance_valid(source) or source.is_queued_for_deletion() or not _publication_open(container, null, -1) or source.get_parent() != container:
		replacement.free()
		return false
	var lease: PhaseBattleLease = container.current_battle_lease() if container is ProjectileRuntime else null # 测试和专属父层沿用来源自身门禁。
	var ticket: int = lease.generation if lease != null else -1 # 同场续轮也必须使旧的待发布记录失效。
	if (container is ProjectileRuntime and container.get_parent() is MainGameManager and lease == null) or not _publication_open(container, lease, ticket):
		replacement.free()
		return false
	replacement.set_meta(PENDING_PUBLICATION_KEY, true)
	inherit_identity(source, replacement)
	source.queue_free()
	_publish_replacement.call_deferred(container.get_instance_id(), replacement.get_instance_id(), allowed, after_attach, lease, ticket)
	return true

## 将 [param container_id] 与 [param replacement_id] 延迟到执行时解析；旧战场可能已经同步释放。
## [param allowed] 可同步关闭战场。复核 [param lease]、[param ticket] 后入树，再调用 [param after_attach]。
static func _publish_replacement(container_id: int, replacement_id: int, allowed: Callable, after_attach: Callable,
		lease: PhaseBattleLease, ticket: int) -> void:
	if not is_instance_id_valid(replacement_id):
		return
	var replacement := instance_from_id(replacement_id) as Node # 调用方可通过观察身份提前撤销待发实体。
	var container := instance_from_id(container_id) as Node if is_instance_id_valid(container_id) else null
	var valid := _publication_open(container, lease, ticket) and allowed.is_valid() and bool(allowed.call())
	if not is_instance_valid(replacement) or replacement.is_queued_for_deletion() or not replacement.has_meta(PENDING_PUBLICATION_KEY):
		return
	replacement.remove_meta(PENDING_PUBLICATION_KEY)
	# 回调若已交付给其他父节点，原事务不得销毁现有场景实体。
	if replacement.get_parent() != null:
		return
	if not valid or not _publication_open(container, lease, ticket):
		replacement.free()
		return
	attach(container, replacement)
	# 入树通知与 ready 都可同步注销实体；只有真正留在原层的已就绪节点才能恢复飞行。
	if not is_instance_valid(replacement) or replacement.is_queued_for_deletion():
		return
	if not _publication_open(container, lease, ticket) or replacement.get_parent() != container or not replacement.is_inside_tree() or not replacement.is_node_ready():
		replacement.queue_free()
		return
	if after_attach.is_valid():
		after_attach.call(replacement)

## 资格回调前后均需保证 [param container]、[param lease] 和 [param ticket] 仍指向原场。
static func _publication_open(container: Variant, lease: PhaseBattleLease, ticket: int) -> bool:
	return is_instance_valid(container) and container.is_inside_tree() and not container.is_queued_for_deletion() and (lease == null or lease.is_active(ticket))

## 使用实际战场的阶段/轮次语义，同步伤害之后的延迟任务不能落入下一场。
func current_battle_lease() -> PhaseBattleLease:
	var game := get_parent() as MainGameManager # 独立预览没有正式战场租约。
	if game == null or game != Global.main_game or not game.is_inside_tree() or game.get_tree().current_scene != game:
		return null
	var lease: PhaseBattleLease # 学校冻结只改变执行许可，不重签身份。
	if is_instance_valid(game.battle_phase_policy):
		lease = game.battle_phase_policy.battle_lease
	else:
		if _native_lease == null:
			_native_lease = PhaseBattleLease.new()
			_native_lease.configure(game)
			return _native_lease
		lease = _native_lease
	lease.synchronize()
	return lease

## 数据后端消费或撤销 [param source] 时使已有观察者立即失效。
static func retire_data(source: RefCounted) -> void:
	if source.has_meta(HANDLE_KEY):
		var handle: Handle = source.get_meta(HANDLE_KEY) # 数据数组可到步末才压缩。
		if handle.current() == source:
			handle.retire()
		source.remove_meta(HANDLE_KEY)

## [param source] 将现存数据弹追加到有界快照；分配和枚举只在外部确实查询时发生。
func register_data_source(source: Callable) -> void:
	if not _data_sources.has(source):
		_data_sources.append(source)

## 离场的 [param source] 及时退出，复用同一战场的下一阶段不会重复暴露旧数据。
func unregister_data_source(source: Callable) -> void:
	_data_sources.erase(source)

## 采集 [param container] 上可绘制的原生普通弹体 及注册数据弹；[param limit] 仅限制显示项数。
## 原生实体保持树序，数据批次按执行器自身的稳定迭代次序追加。
static func visible_handles(container: Node, limit: int) -> Array[Handle]:
	var handles: Array[Handle] = [] # 显示查询不影响模拟接纳。
	if limit <= 0:
		return handles
	for child: Node in container.get_children(): # 达到显示上限时无需枚举后续实体。
		if child is Bullet000Base:
			var handle := track(container, child) # 同帧原形与新形可能暂时同处场景树。
			if handle.current() != child:
				continue
			handles.append(handle)
			if handles.size() == limit:
				return handles
	if container is ProjectileRuntime:
		for source: Callable in container._data_sources: # 回调为同步只读采样。
			if source.is_valid():
				source.call(handles, limit)
			if handles.size() >= limit:
				break
	return handles

## 当 [param container] 的原生子项添加、离开或重排时同步通知 [param callback]。
static func watch_order(container: Node, callback: Callable) -> void:
	if not container.child_order_changed.is_connected(callback):
		container.child_order_changed.connect(callback)

## [param index] 为 [param container] 中实际兄弟索引，包含纯特效；越界时返回 0。
## 相邻物理回调的复用依赖真实树序，读取单项不会分配快照。
static func native_id_at(container: Node, index: int) -> int:
	if index < 0 or index >= container.get_child_count():
		return 0
	return container.get_child(index).get_instance_id()
