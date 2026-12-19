## 单次棋盘手势的明确所有权。触屏轻触锁定按下格，真正拖动后才跟随触点。
extends RefCounted

var active: bool=false
var origin: Vector2=Vector2.ZERO
var start_cell: PlantCell
var dragged: bool=false
var picked: bool=false
var touch: bool=false
var threshold: float=0.0

func begin(cell: PlantCell,physical: Vector2,mobile: bool,new_pick: bool,drag_distance: float) -> void:
	active=true
	origin=physical
	start_cell=cell
	dragged=false
	picked=new_pick
	touch=mobile
	threshold=drag_distance

## 一旦超出阈值即成为拖放；不能因最后回到原点重新变成点击。
func aim(cell: PlantCell,physical: Vector2) -> PlantCell:
	if not active: return cell
	dragged=dragged or origin.distance_squared_to(physical)>=threshold*threshold
	if touch and not dragged:
		return start_cell if is_instance_valid(start_cell) else null
	return cell

func clear() -> void:
	active=false
	start_cell=null
	dragged=false
	picked=false
