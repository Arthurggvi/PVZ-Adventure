extends Bullet000NormBase
class_name BulletLinear000Base
## 直线移动子弹基类

## 线性移动组件
@onready var movement_component: BulletMovementLinear = get_node_or_null(^"MovementComponent") as BulletMovementLinear
## 只有被原版卡火炬暂缓的弹体才需要再次检查重叠，普通弹体没有逐帧扫场开销。
var _torchwood_hit_pending: bool = false
const UmbrellaFlight = preload("res://scripts/adventure/research/umbrella_reflection.gd")
## 三线路径换行使用同一条时间曲线；过火只换弹体，不截断正在进行的入行动画。
const ENTRY_Y_SECONDS: float = 0.3
var _entry_y_tween: Tween
var _entry_y_start: float = 0.0
var _entry_y_target: float = 0.0
var _entry_y_elapsed: float = 0.0

## 对僵尸敌人造成伤害,直线类子弹重写
func _attack_zombie(zombie:Zombie000Base):
	## 从后面攻击僵尸的子弹，正常伤害类型子弹攻击类型修改为真实
	if allow_rear_armor_bypass and direction.x < 0 and bullet_mode ==BulletRegistry.AttackMode.Norm:
		## 攻击敌人
		_hit_zombie(zombie, BulletRegistry.AttackMode.Real)
	else:
		## 攻击敌人
		_hit_zombie(zombie, bullet_mode)


## [param point] 为外部引力中心的世界坐标；[param turn_radians] 为本次允许转向弧度。
## 只改变可自由飞行的实体直线弹，后续地形、过火和碰撞仍由原运动事务完成。
func apply_field_attraction(point: Vector2, turn_radians: float) -> bool:
	if is_queued_for_deletion() or phase_suspended or flight_binding!=null or umbrella_homing or not is_physical_projectile() or not is_attack_active() or speed<=0.0 or turn_radians<=0.0:
		return false
	var layer := get_parent() as Node2D # 原方向使用弹层局部坐标。
	if layer==null or direction.is_zero_approx():
		return false
	var desired: Vector2 = layer.global_transform.affine_inverse().basis_xform(point-global_position).normalized()
	if desired.is_zero_approx():
		return false
	direction=direction.normalized().rotated(clampf(direction.angle_to(desired),-turn_radians,turn_radians))
	if absf(direction.y)>0.01:
		is_activate_lane=false # 真实弯曲后允许跨行受击，不维持过时的原行限定。
		if is_instance_valid(_entry_y_tween):
			_entry_y_tween.kill()
	return true


func _physics_process(delta: float) -> void:
	# 同场景切换冒险阶段后，旧来源弹体在恢复物理处理时立即回收。
	# queue_free 直到渲染帧末才释放；快进期间已退役的弹体不得继续物理更新。
	if is_queued_for_deletion() or not is_attack_active():
		set_physics_process(false)
		queue_free()
		return
	if _torchwood_hit_pending:
		_retry_torchwood_contact()
		if is_queued_for_deletion():
			return
	if umbrella_homing:
		UmbrellaFlight.steer(self)
	if flight_binding != null and not umbrella_reflected:
		flight_binding.advance(self, delta)
		return
	var previous: Vector2 = global_position if range_viewport_inset > 0.0 else Vector2.ZERO # 只有可选视口裁剪需要旧世界坐标。
	# 标准豌豆不再构造无状态移动子树；旧弹型仍调用自己的原生组件。
	var moved: bool = movement_component.physics_process_bullet_move(delta) if movement_component != null else BulletMovementLinear.advance(self, delta)
	if not moved:
		return
	var current: Vector2 = global_position
	if range_viewport_inset > 0.0 and finish_at_viewport_edge(previous, current):
		return

	## 移动超过最大距离后销毁，部分子弹有限制
	if max_distance < 0.0 or current.distance_squared_to(start_world_position) > max_distance * max_distance:
		_finish_projectile(ExitCause.RANGE)

## 改变y位置(三线调用)
func change_y(target_y:float):
	restore_y_transition(Vector3(global_position.y, target_y, 0.0))

## 过火换形时冻结仍未完成的原生支路。负时间表示没有入行轨迹。
func capture_y_transition() -> Vector3:
	if not is_instance_valid(_entry_y_tween) or not _entry_y_tween.is_running():
		return Vector3(0.0, 0.0, -1.0)
	return Vector3(_entry_y_start, _entry_y_target, _entry_y_elapsed)

## [param state] 保存初始高度、终点高度和原始曲线已消耗的游戏时间。
func restore_y_transition(state: Vector3) -> void:
	if state.z < 0.0 or state.z >= ENTRY_Y_SECONDS:
		return
	if is_instance_valid(_entry_y_tween):
		_entry_y_tween.kill()
	_entry_y_start = state.x
	_entry_y_target = state.y
	_entry_y_elapsed = state.z
	_entry_y_tween = create_tween()
	_entry_y_tween.tween_method(_advance_y_transition, state.z, ENTRY_Y_SECONDS, ENTRY_Y_SECONDS - state.z) \
		.set_trans(Tween.TRANS_LINEAR)

## 同一正弦缓出曲线在原时间点继续，而不是换弹时重启动画。
func _advance_y_transition(elapsed: float) -> void:
	_entry_y_elapsed = elapsed
	global_position.y = float(Tween.interpolate_value(_entry_y_start, _entry_y_target - _entry_y_start,
		elapsed, ENTRY_Y_SECONDS, Tween.TRANS_SINE, Tween.EASE_OUT))

## 处理 [param area] 的碰撞；从地面上方撞入斜面时播放本弹体的撞地效果。
func _on_area_2d_attack_area_entered(area: Area2D) -> void:
	if phase_suspended:
		return
	if flight_binding != null:
		super(area) # 抛射适配不触发直射坡面逻辑。
		return
	if handle_linear_terrain_contact(area):
		return
	# 没有转换者时直接走唯一原生命中入口，避免为每次命中重复进行角色资格及受击框验证。
	if _can_delay_for_torchwood() and area.owner is Character000Base:
		if _can_attack_character(area.owner as Character000Base) and _torchwood_delays_collision():
			_torchwood_hit_pending = true
			return
	# 梯子等非角色受击实体也必须进入父类原生碰撞路由。
	super(area)

## 原版只在前进豌豆/寒冰豌豆的有效碰撞时寻找同路火炬。
func _can_delay_for_torchwood() -> bool:
	return is_can_up and flight_binding == null and direction.x > 0.0 \
		and not is_queued_for_deletion() and get_tree().has_group(Plant023TorchWood.BATTLE_GROUP)

func _torchwood_delays_collision() -> bool:
	if not _can_delay_for_torchwood():
		return false
	return TorchFlightContact.delays_native_collision(self) # 同一宽相，不为卡火炬另扫全场。

## 火炬被铲除或已错过时，重判当前真实重叠，避免一次 area_entered 被吞掉后永久漏击。
func _retry_torchwood_contact() -> void:
	if _torchwood_delays_collision():
		return
	_torchwood_hit_pending = false
	var best: Area2D
	for area: Area2D in area_2d_attack.get_overlapping_areas():
		var enemy: Character000Base = area.owner as Character000Base
		if _can_attack_character(enemy) and (best == null or area.global_position.x < best.global_position.x):
			best = area
	if is_instance_valid(best):
		super._on_area_2d_attack_area_entered(best)

## [param plant] 是实际命中实体；保留普通层优先级并覆盖不占位伴生植物。
func get_first_be_hit_plant_in_cell(plant: Plant000Base) -> Plant000Base:
	return first_plant_in_cell(plant)

## 从 [param plant] 所在格解析敌方投射物能命中的保护层。[param shell_first] 保留直线和抛射各自的顺序。
static func first_plant_in_cell(plant: Plant000Base, shell_first: bool = true) -> Plant000Base:
	if not is_instance_valid(plant) or not is_instance_valid(plant.plant_cell):
		return null
	var cell: PlantCell = plant.plant_cell # 从当前命中格子解析保护层。
	var shell := CharacterRegistry.PlacePlantInCell.Shell # 直线投射先遇到壳层。
	var normal := CharacterRegistry.PlacePlantInCell.Norm # 抛射优先直击本体。
	for slot: CharacterRegistry.PlacePlantInCell in ([shell, normal] if shell_first else [normal, shell]): # 保持原先覆盖顺序。
		var candidate: Variant = cell.plant_in_cell.get(slot) # 前一回调可能已经移除了该层。
		if is_instance_valid(candidate) and not candidate.is_death and not candidate.is_queued_for_deletion() \
				and not candidate.battle_hidden_from_zombies:
			return candidate as Plant000Base
	var companion: Plant000Base = cell.first_companion_plant(
		func(entry: Plant000Base) -> bool: return not entry.battle_hidden_from_zombies) # 可索敌伴生仍可被直击。
	if companion != null:
		return companion
	var support: Variant = cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Down) # 最后才命中承托物。
	if is_instance_valid(support) and not support.is_death and not support.is_queued_for_deletion() \
			and not support.battle_hidden_from_zombies:
		return support as Plant000Base
	return null
