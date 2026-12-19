## 一次逻辑发射的弱身份。ObjectID 含引擎的代数校验，换形只更换当前执行实体。
extends RefCounted

## 出生战场的实际弹体层；跨局或离场后不再提供绘制位置。
var _container_id: int
## 当前原生节点或批处理记录，0 表示已撤销。
var _source_id: int
## 由着色规则登记可接管根色的实体类型，缺省时换形保留新场景自己的材质与颜色。
var modulation_target: Script

## [param container] 和 [param source] 都只记录引擎身份，不延长战场及弹体的生命周期。
func _init(container: Node, source: Object) -> void:
	_container_id = container.get_instance_id()
	_source_id = source.get_instance_id()
	if source is Node:
		source.tree_exiting.connect(_on_source_exit.bind(_source_id), CONNECT_ONE_SHOT)

## 判断 [param container] 是否是签发此身份的战场。
func belongs_to(container: Node) -> bool:
	return _source_id != 0 and container.get_instance_id() == _container_id

## 同一发射换成 [param replacement]。延迟发布前仍允许撤销信号订阅。
func rebind(replacement: Node) -> void:
	if modulation_target != null:
		if replacement is CanvasItem and is_instance_of(replacement, modulation_target):
			var previous := current() as CanvasItem # 接管当下实际根色，后续多次换形使用同一规则。
			if previous != null:
				replacement.modulate = previous.modulate
		else:
			modulation_target = null
	_source_id = replacement.get_instance_id()
	replacement.tree_exiting.connect(_on_source_exit.bind(_source_id), CONNECT_ONE_SHOT)

## [param id] 是退出的物理实体。同次换形留下的旧节点不能退休新身份。
func _on_source_exit(id: int) -> void:
	if _source_id == id:
		retire()

## 静默退场后即使旧记录暂时仍由同步回调持有，也不能再观察它。
func retire() -> void:
	_source_id = 0

## 返回仍存活的执行实体，包含已准备但尚未入树的换形目标。
func current() -> Object:
	if not is_instance_id_valid(_container_id) or not is_instance_id_valid(_source_id):
		return null
	var source: Object = instance_from_id(_source_id) # 未发布的换形目标仍可释放其订阅。
	if source is Node and source.is_inside_tree() and source.get_parent() != instance_from_id(_container_id):
		return null
	return source

## 返回绘制时的实际画布坐标。已撤销、尚未发布或正在离场时返回 Vector2.INF。
func canvas_position() -> Vector2:
	var source: Object = current() # 同步读一次，避免跨回调保留实体。
	if source == null:
		return Vector2.INF
	var container := instance_from_id(_container_id) as Node2D # 挂载层只认自己的本场记录。
	if container == null or not container.is_inside_tree() or container.is_queued_for_deletion():
		return Vector2.INF
	if source is Node2D:
		if source.get_parent() != container or not source.is_inside_tree() or source.is_queued_for_deletion():
			return Vector2.INF
		return source.get_global_transform_with_canvas().origin
	return container.get_global_transform_with_canvas() * Vector2(source.get(&"position"))
