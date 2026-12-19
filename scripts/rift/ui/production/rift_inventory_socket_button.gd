## 弹槽仅接收同一背包的拖拽意图；不持有或修改构筑。
extends Button
class_name RiftInventorySocketButton

signal dropped(uid: String)
var _scope: int
var _accept: Callable

## [param scope] 背包身份，[param accept] 当前目标是否接受此UID。
func bind_drop(scope: int,accept: Callable) -> void:
	_scope=scope
	_accept=accept

func _can_drop_data(_at_position: Vector2,data: Variant) -> bool:
	return not disabled and data is Dictionary and data.get("scope")==_scope and data.get("rift_ammo") is String and _accept.is_valid() and bool(_accept.call(str(data.rift_ammo)))

func _drop_data(at_position: Vector2,data: Variant) -> void:
	if _can_drop_data(at_position,data):
		dropped.emit(str(data.rift_ammo))
