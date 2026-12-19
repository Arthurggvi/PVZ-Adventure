## 就近卸弹目标；无需打开完整库存，保持弹药唯一归属规则。
extends RiftBattleAction
class_name RiftBattleUnload
## 当前HUD拖放域。
var drag_scope: int=0
## 弹药卸下请求。
signal unload_intent(base: String,index: int,ammo: String)
## [param _at] 本地落点，[param value] 拖放快照。
func _can_drop_data(_at: Vector2,value: Variant) -> bool:
	return value is Dictionary and int(value.get("rift_scope",-1))==drag_scope and str(value.get("kind","")) in ["slot","ammo"] and not str(value.get("owner","")).is_empty()
## [param _at] 本地落点，[param value] 合法归属；空弹药表示卸下。
func _drop_data(_at: Vector2,value: Variant) -> void:
	unload_intent.emit(str(value.owner),int(value.slot),"")
