extends Node2D
class_name IronNode

## 是否已经被吸走
var is_be_magnet := false
## 铁器被吸走掉落需要隐藏的节点,铁器防具需要隐藏掉落铁器
@export var all_disappear_nodes:Array[Node2D]

## 铁器本身拥有唯一领取权；在任何卸甲或视觉回调之前占用。
func try_claim() -> bool:
	if is_be_magnet or is_queued_for_deletion() or not is_inside_tree():
		return false
	if owner is Character000Base and not owner.phase_allows_hit():
		return false
	is_be_magnet = true
	preprocessing_be_magnet()
	return true

## 被吸走预处理
func preprocessing_be_magnet():
	for node in all_disappear_nodes:
		node.visible = false
