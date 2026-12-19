## 可选真实往返弹道；复用原生直线运动与碰撞路由，不替换弹药或复制伤害。
extends RefCounted
class_name BulletReturnFlight

## 单程射程（世界像素）及当前已走距离。
var _distance: float
var _traveled: float=0.0
## 折返只发生一次。
var _returning: bool=false

## [param distance] 本次冻结单程距离。
func _init(distance: float) -> void:
	_distance=maxf(1.0,distance)

## [param bullet] 实际弹体，[param motion] 原生运动，[param delta] 游戏秒。
func advance(bullet: Bullet000NormBase,motion: BulletMovementBase,delta: float) -> void:
	var rate: float=maxf(1.0,bullet.speed) # 使用真实弹药速度，不凭空增加命中次数。
	var step: float=minf(delta,maxf(0.0,_distance-_traveled)/rate)
	var before: Vector2=bullet.global_position
	if not motion.physics_process_bullet_move(step):
		return
	_traveled+=before.distance_to(bullet.global_position)
	if _traveled+0.01<_distance:
		return
	if _returning:
		bullet._finish_projectile(Bullet000NormBase.ExitCause.RANGE)
		return
	_returning=true
	_traveled=0.0
	bullet.direction=-bullet.direction
	bullet.begin_contact_leg() # 每程可命中同一个实际承伤者一次。
	if not bullet.is_rotate:
		bullet.body.rotation=bullet.direction.angle()
