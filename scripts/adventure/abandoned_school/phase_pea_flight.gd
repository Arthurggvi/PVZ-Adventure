## 集中直射弹的独立战斗身份。仅保存逻辑状态，不持有独立场景节点。
extends RefCounted

const Param = Bullet000NormBase.E_InitParasAttr
## 逐发命中回调可同步读取其余弹；已消费记录在行数组压缩前就从观察快照消失。
var retired: bool = false
var payload: PhaseAttackPayload
var position: Vector2
var start_local: Vector2
var origin: Vector2
var direction: Vector2
var lane: int
var damage: int
var context: PlantAttackContext
## 真实发射携带的冻结来源，与待发租约和任意自定义回调独立。
var source: RepeaterShotContext
var validity: Callable
var states: int
var max_distance: float
var max_distance_squared: float
var finisher: bool
## 迁移前占用原生释放预算的弹体仍计入同一逻辑容量，避免提速改动齐射时序。
var native_budget: bool
var impact: Callable
var entry_start: float
var entry_end: float
var entry_elapsed: float=-1.0
var history := PackedVector2Array()

func configure(data: PhaseAttackPayload, world: Transform2D, base_damage: int, distance: float, lease_guard: Callable) -> void:
	payload = data
	var p: Dictionary = data.parameters
	position = p[Param.Position]
	start_local = position
	origin = world * position
	direction = p.get(Param.Direction, Vector2.RIGHT)
	lane = int(p.get(Param.BulletLane, -1))
	damage = maxi(0, roundi(base_damage * float(p.get(Param.DamageMultiplier, 1.0))))
	context = p.get(Param.AttackContext) as PlantAttackContext
	source = p.get(Param.AttackSource) as RepeaterShotContext
	var guard: Callable = p.get(Param.AttackValidity, Callable())
	# 公共租约由执行批次核对；其他明确只读来源仍保留自身门禁。
	validity = Callable() if guard == lease_guard else guard
	states = int(p.get(Param.CanAttackZombieState, 1))
	max_distance = distance
	max_distance_squared = distance * distance
	finisher = bool(p.get(Param.FinisherHighlight, false))
	impact=p.get(Param.ImpactEffect,Callable())
	if is_finite(data.entry_y):
		entry_start=origin.y
		entry_end=data.entry_y
		entry_elapsed=0.0
	history.append(position)

func active() -> bool:
	if source != null:
		return source.allows_projectile(context) # admit 已将可更改来源的回调交给原生逐弹结算。
	return (context == null or context.is_active()) and (not validity.is_valid() or bool(validity.call()))

## 原生0.3s正弦缓出入行，冻结时不消耗时间。
func next_position(delta: float, speed: float, world: Transform2D) -> Vector2:
	var next: Vector2=position+direction*speed*delta
	if entry_elapsed>=0.0:
		var elapsed: float=minf(BulletLinear000Base.ENTRY_Y_SECONDS,entry_elapsed+delta)
		var point: Vector2=world*next
		point.y=float(Tween.interpolate_value(entry_start,entry_end-entry_start,elapsed,BulletLinear000Base.ENTRY_Y_SECONDS,Tween.TRANS_SINE,Tween.EASE_OUT))
		next=world.affine_inverse()*point
	return next

func commit_position(next: Vector2,delta: float) -> void:
	position=next
	if entry_elapsed>=0.0:
		entry_elapsed+=delta
		if entry_elapsed>=BulletLinear000Base.ENTRY_Y_SECONDS:
			entry_elapsed=-1.0

func sample() -> void:
	if history.size() >= 4:
		history.remove_at(0)
	history.append(position)
