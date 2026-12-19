## 同场相位参与者的通用弱引用登记；换行/重挂不等于退场。
extends RefCounted
class_name PhaseParticipantRegistry

## 真正离场才释放参与者附属的暂停状态；同场重挂保持登记。
signal participant_departed(identity: int, node: Node)

var _host: WeakRef
var _entries: Dictionary[int, WeakRef] = {}

func configure(host: Node) -> void:
	_host = weakref(host)

## 新登记返回 true。原生节点的所有权仍由战场持有。
func add(node: Node) -> bool:
	var identity: int = node.get_instance_id()
	if _entries.has(identity):
		return false
	_entries[identity] = weakref(node)
	node.tree_exiting.connect(_departed.bind(identity), CONNECT_ONE_SHOT)
	return true

## 数量用于释放预算；延迟退场只会令预算短暂保守。
func count() -> int:
	return _entries.size()

## 只在相位提交时取快照，避免逐帧扫描战场节点。
func living_nodes() -> Array[Node]:
	var nodes: Array[Node] = []
	for reference: WeakRef in _entries.values():
		var node := reference.get_ref() as Node
		if is_instance_valid(node) and not node.is_queued_for_deletion() and node.is_inside_tree():
			nodes.append(node)
	return nodes

func _departed(identity: int) -> void:
	_recheck.call_deferred(identity)

## 只有仍属于同一真实战场的重挂节点恢复登记。
func _recheck(identity: int) -> void:
	var reference: WeakRef = _entries.get(identity)
	var node := reference.get_ref() as Node if reference != null else null
	var host := _host.get_ref() as Node if _host != null else null
	if is_instance_valid(host) and is_instance_valid(node) and node.is_inside_tree() \
			and not node.is_queued_for_deletion() and host.is_ancestor_of(node):
		if not node.tree_exiting.is_connected(_departed.bind(identity)):
			node.tree_exiting.connect(_departed.bind(identity), CONNECT_ONE_SHOT)
	else:
		_entries.erase(identity)
		participant_departed.emit(identity, node)
