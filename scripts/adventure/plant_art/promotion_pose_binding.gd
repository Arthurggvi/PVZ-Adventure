## 转职姿态所有权。绘制精灵不保存行为脚本；真实动画或角色宿主持有唯一驱动。
extends RefCounted

## 标记专用表现驱动；纯视觉快照不复制此节点。
const DRIVER_META: StringName = &"promotion_pose_driver"

## 仅事件驱动的适配器；信号接收对象的生命与宿主一致，无逐帧轮询。
class EventDriver:
	extends Node

	## 当前实例的同步公式；只引用同一个原生外观实例。
	var _refresh: Callable
	## 已登记的原生信号。重绑时先撤下旧连接。
	var _sources: Array[Signal] = []

	## [param refresh] 为姿态公式，[param sources] 为零参数的原生事件。
	func configure(refresh: Callable, sources: Array[Signal]) -> void:
		for source: Signal in _sources: # 只撤销本驱动拥有的连接。
			if source.get_object() != null and source.is_connected(_sync):
				source.disconnect(_sync)
		_refresh = refresh
		_sources = sources.duplicate()
		for source: Signal in _sources: # 连接由驱动节点生命期管理。
			if not source.is_connected(_sync):
				source.connect(_sync)

	## 原生事件发生时同步本实例。
	func _sync() -> void:
		_refresh.call()


## [param host] 持有 [param key] 对应驱动。静态预览没有动态宿主。
static func find(host: Node, key: StringName) -> Node:
	return host.get_node_or_null(NodePath(key)) if host != null else null


## 仅由调用方在完成引用绑定后安装 [param driver]。
static func attach(host: Node, key: StringName, driver: Node) -> void:
	assert(host != null and find(host, key) == null and driver.get_parent() == null)
	driver.name = key
	driver.set_meta(DRIVER_META, true)
	host.add_child(driver)


## 清除 [param host] 的 [param key]；删除接收者自动注销其所有信号。
static func remove(host: Node, key: StringName) -> void:
	var driver: Node = find(host, key) # 仅访问该适配器的固定身份。
	if driver != null:
		host.remove_child(driver)
		driver.free()


## [param source] 的原生事件只绑定一次到 [param refresh]。
static func connect_once(source: Signal, refresh: Callable) -> void:
	if not source.is_connected(refresh):
		source.connect(refresh)


## 静态外观直接求值；动态外观使用唯一事件驱动，重复换阶不叠加连接。
static func bind(host: Node, key: StringName, refresh: Callable, sources: Array[Signal]) -> void:
	if host != null:
		var driver := find(host, key) as EventDriver # 只有真实动态外观会创建驱动。
		if driver == null:
			driver = EventDriver.new()
			driver.configure(refresh, sources)
			attach(host, key, driver)
		else:
			driver.configure(refresh, sources)
	refresh.call()


## 原生 [param face] 的变换驱动其同级 [param layer]。静态卡面只计算一次。
## [param fit] 保留相对挂点和原始变形，动态使用引擎原生变换通知，无新增轮询。
static func follow_transform(face: Sprite2D, layer: Sprite2D, key: StringName, fit: Transform2D, animate: bool) -> void:
	layer.transform = face.transform * fit
	if not animate:
		remove(face, key)
		return
	var follower := find(face, key) as RemoteTransform2D # 同一挂点只拥有一个变换驱动。
	if follower == null:
		follower = RemoteTransform2D.new()
		follower.transform = fit
		attach(face, key, follower)
		follower.remote_path = follower.get_path_to(layer)
	else:
		follower.transform = fit
