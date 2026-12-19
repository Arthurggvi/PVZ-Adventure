## 园丁手中的搪瓷壶与入盆的水滴。所有位置均以正在摆姿的角色骨架为参照。
extends Node3D

## 玩家与园丁共用搪瓷壶、瓶口和水滴网格。
const Props = preload("res://scripts/home/planting/home_crop_action_props.gd")
## 右手握住壶体侧环的上后段，以实际环心、半径和倾倒轴确定握点。
const GRIP := Vector3(-.195, .074, 0.0)
## 左掌托着搪瓷壶的底部外沿。
const BASE := Vector3(.014, -.073, -.046)
## 首滴离开喷头的持有时间，单位秒。
const FIRST_DROP := .34
## 收回手腕前最后一颗水滴的出生时刻，单位秒。
const LAST_DROP := 1.46
## 水束从离开喷头到入土的时间，单位秒。
const FLIGHT := .29
## 错开出发的水滴数，同一时刻只画正在下落的部分。
const COUNT := 20

## 已装配的搪瓷壶根节点。
var _can: Node3D
## 主水流依次发射的颗粒。
var _drops: Array[MeshInstance3D] = []
## 记录水滴离开当帧的真实喷口，收壶时在途的水仍独立落下。
var _birth_places := PackedVector3Array()


## 只在园丁真正碰到花盆后创建本次使用的道具。
func _ready() -> void:
	_can = Props.watering_can(self)
	_birth_places.resize(COUNT)
	_birth_places.fill(Vector3.INF)
	for index: int in COUNT: # 每个发射时刻独立取得壶口位置。
		var drop := Props.water_drop(self, StringName("Drop%d" % index)) # 共用材质和水珠几何。
		drop.hide()
		_drops.append(drop)


## 将真实壶体放在 [param pose]。从持有时间 [param phase] 的喷头落到 [param soil]，返回喷口位置。
func sample(pose: Transform3D, soil: Vector3, phase: float) -> Vector3:
	_can.transform = pose
	var tip := pose * Props.POUR_TIP # 直接取壶的莲蓬头表面。
	for index: int in COUNT: # 每颗水滴只在自己的飞行段显示。
		var birth := lerpf(FIRST_DROP, LAST_DROP, float(index) / (COUNT - 1)) # 首尾对齐持壶时序。
		var age := (phase - birth) / FLIGHT # 归一化飞行时间。
		var drop := _drops[index] # 复用本次动作中预先分配的颗粒。
		drop.visible = age >= 0.0 and age < 1.0
		if not drop.visible:
			continue
		var lane := float(index % 3 - 1) # 喷孔三股在盆中各错开少许。
		if not _birth_places[index].is_finite():
			_birth_places[index] = tip + pose.basis.z * (.013 * lane)
		var start := _birth_places[index] # 出手以后水不再跟着壶转动。
		var end := soil + Vector3(.015 * lane, .008, .009 * sin(float(index))) # 土面内的实际落点。
		var arc := Vector3(end.x - start.x, .048, end.z - start.z) # 前倾出水后受重力下坠。
		arc.x *= .28
		arc.z *= .28
		drop.position = start.lerp(end, age) + arc * (4.0 * age * (1.0 - age))
		var tangent := end - start + arc * (4.0 - 8.0 * age) # 拉长水滴切向以承接相邻喷孔。
		drop.basis = Basis(Quaternion(Vector3.UP, tangent.normalized())).scaled_local(Vector3(.014, .054 + .016 * age, .014))
	return tip
