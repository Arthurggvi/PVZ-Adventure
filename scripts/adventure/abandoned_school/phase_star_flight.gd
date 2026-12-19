## 数据晨星：仍有真实 PhysicsServer2D 受击区，去掉逐发场景树。
extends RefCounted

const Payload = preload("res://scripts/bullet/repeater_star_payload.gd")
const Trail = preload("res://scripts/fx/repeater/repeater_trail_record.gd")
const Param = Bullet000NormBase.E_InitParasAttr
var payload: Payload
var identity: int
var area: RID
var position: Vector2
var origin: Vector2
var local_origin: Vector2
var direction: Vector2
var age: float=0.0
var lane: int
var states: int
var distance: float
var active: bool=true
var trail: Trail
var history := PackedVector2Array()
var ticket: int

func configure(data: Payload, serial: int, world: Transform2D, max_distance: float, lease_ticket: int) -> void:
	payload=data
	identity=serial
	position=data.parameters[Param.Position]
	local_origin=position
	origin=world*position
	direction=data.parameters[Param.Direction]
	lane=data.parameters[Param.BulletLane]
	states=data.parameters.get(Param.CanAttackZombieState,1)
	distance=max_distance
	ticket=lease_ticket
	history.append(position)

func depth() -> int:
	return lane*50+45

func rotation() -> float:
	return direction.angle()+TAU*age

func sample() -> void:
	if history.size()>=4:
		history.remove_at(0)
	history.append(position)
