## 汇总真实水体接触；换行重挂的短暂碰撞注销不等同于实际出水。
extends Area2D
class_name WaterContactArea

signal water_contact_changed(touching: bool)
var touching_water: bool = false
var _contacts: Dictionary[int, WeakRef] = {}
var _exit_check_pending: bool = false
## 同一物理探测器迁移期间保留已发布接触状态，最新代次独占重建权。
var _relocation_revision: int = 0
var _relocating: bool = false

func _ready() -> void:
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)

func _on_area_entered(area: Area2D) -> void:
	if not area is WaterBodyArea:
		return
	var id: int = area.get_instance_id()
	if _contacts.has(id):
		return
	_contacts[id] = weakref(area)
	var on_removed: Callable = _remove_contact.bind(id)
	if not area.tree_exiting.is_connected(on_removed):
		area.tree_exiting.connect(on_removed, CONNECT_ONE_SHOT)
	if not _relocating:
		_publish_contact()

func _on_area_exited(area: Area2D) -> void:
	if not area is WaterBodyArea:
		return
	var id: int = area.get_instance_id()
	var on_removed: Callable = _remove_contact.bind(id)
	if area.tree_exiting.is_connected(on_removed):
		area.tree_exiting.disconnect(on_removed)
	_remove_contact(id)

func _remove_contact(id: int) -> void:
	if _contacts.erase(id) and not _exit_check_pending and not _relocating:
		_exit_check_pending = true
		_confirm_exit.call_deferred()

func _confirm_exit() -> void:
	_exit_check_pending = false
	if not _relocating:
		_publish_contact()

## 发布聚合变化；同一状态不重复触发入水或出水。
func _publish_contact() -> void:
	for id: int in _contacts.keys():
		if not is_instance_valid(_contacts[id].get_ref()):
			_contacts.erase(id)
	var next: bool = not _contacts.is_empty()
	if touching_water != next:
		touching_water = next
		if is_inside_tree():
			water_contact_changed.emit(next)

## 重挂父节点之前冻结水体发布，而非冻结实际物理碰撞。
func begin_relocation() -> void:
	_relocation_revision += 1
	_relocating = true

## 重挂完成后等碰撞服务器重新注册并刷新重叠，再一次性提交真实接触集合。
func end_relocation() -> void:
	if not _relocating or not is_inside_tree():
		return
	_reconcile_relocation.call_deferred(_relocation_revision)

func _reconcile_relocation(revision: int) -> void:
	if not is_inside_tree() or revision != _relocation_revision:
		return
	await get_tree().physics_frame
	if not is_inside_tree() or revision != _relocation_revision:
		return
	await get_tree().physics_frame
	if not is_inside_tree() or revision != _relocation_revision:
		return
	var actual: Dictionary[int, Area2D] = {}
	for area: Area2D in get_overlapping_areas():
		if area is WaterBodyArea:
			actual[area.get_instance_id()] = area
	for id: int in _contacts.keys():
		if not actual.has(id):
			var old: Variant = _contacts[id].get_ref()
			if is_instance_valid(old):
				_on_area_exited(old)
			else:
				_contacts.erase(id)
	for area: Area2D in actual.values():
		_on_area_entered(area)
	_relocating = false
	_publish_contact()
