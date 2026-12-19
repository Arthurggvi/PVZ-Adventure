
## 电脑椅的机械行为与角色锚点。所有运动以真实模型枢轴为基准。
extends Node3D
class_name HomeChairRig

## 五组滚轮地面半径，单位米。
const WHEEL_RADIUS := 0.053
## 后仰幅度，弧度。
const MAX_RECLINE := deg_to_rad(25.0)
## 升降行程，单位米。
const LIFT_RANGE := Vector2(-0.025, 0.118)

## 缸体比底座高，内杆沿 Y 轴伸缩。
@onready var _height: Node3D = $Art/Height
## 保持坐垫、扶手与动作锚点共同转动。
@onready var _swivel: Node3D = $Art/Height/Swivel
## 靠背位于坐盘后下方的实际铰链。
@onready var _back: Node3D = $Art/Height/Swivel/BackTilt
## 五组独立万向轮支架。
@onready var _casters: Node3D = $Art/Casters
## 车辆零行程时的导入高度。
@onready var _rest_height: float = _height.position.y
## 实际坐垫上表面锚点，随转动和升降移动。
@onready var seat_anchor: Marker3D = $SeatAnchor
## 落地对位点，相对底座固定。
@onready var approach_anchor: Marker3D = $ApproachAnchor

## 保留编辑器可见的 Marker3D；运行时挂到座盘枢轴下。
func _ready() -> void:
	seat_anchor.reparent(_swivel, false)

## [param swivel] 为座盘转动弧度，[param recline] 为正向后仰弧度，[param lift] 为米制行程。
## 非有限值忽略，超行程限制在椅身安全范围。
func set_pose(swivel: float, recline: float, lift: float) -> void:
	if not is_finite(swivel) or not is_finite(recline) or not is_finite(lift):
		return
	_swivel.rotation.y = wrapf(swivel, -PI, PI)
	_back.rotation.x = -clampf(recline, 0.0, MAX_RECLINE)
	_height.position.y = _rest_height + clampf(lift, LIFT_RANGE.x, LIFT_RANGE.y)

## [param local_delta] 是椅子局部平面 XZ 滑行位移（米）。位置与合法性由房间调用方管理。
func roll_casters(local_delta: Vector2) -> void:
	if not local_delta.is_finite() or local_delta.length_squared() < 0.00000001:
		return
	var heading := atan2(local_delta.x, local_delta.y) # 让轮组机械拖距落在运动后方。
	var spin := local_delta.length() / WHEEL_RADIUS # 弧长换算轮轴转角。
	for fork: Node3D in _casters.get_children(): # 各万向轮使用自己的转向轴及轮轴。
		fork.rotation.y = heading
		var axle: Node3D = fork.get_node(String(fork.name) + "Axle") # 两轮共用该局部 X 轴。
		axle.rotate_x(spin)
