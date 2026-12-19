extends BulletMovementBase
class_name BulletMovementParabola
## 子弹移动组件 抛物线

## 控制抛物线的顶点高度 (调节上下弯曲的程度)
@export var parabola_height: float = -300
## 抛物线运行时敌人移动的最大距离, 敌人从瞄准时移动超过该值, 子弹不会进行修正
@export var max_diff_x: float = 200
## 无活动受击形状时，旧瞄准快照到弹体落点的世界偏移。
@export var enemy_pos_corr_value:Vector2 =  Vector2(0, -20)
## 下降段控制点距落点的高度，原生默认100像素；独立轨迹可按真实距离配置。
@export var end_control_height: float = 100.0

## 敌人移动距离(大于最大距离后,子弹不进行修正)
var curr_diff_x: float = 0

#region 贝塞尔曲线相关参数 原始目标每帧更新 和 被弹开后弹开时更新一次
## 子弹移动的总时间(控制点到起点和终点距离和/速度)
var all_time:float

## 贝塞尔曲线当前时间
var curr_time = 0.0
## 开始时全局位置
var start_global_pos:Vector2
## 贝塞尔曲线的控制点1
var start_control_point: Vector2
## 贝塞尔曲线控制点2
var second_control_point: Vector2
## 当前弹体终点。有效目标移动时更新，目标失效后保留上一次落点。
var end_global_pos:Vector2
#endregion

## 将各世界采样点随战场移动 [param displacement]，保持原飞行计时和弧度。
func translate_world_path(displacement: Vector2) -> void:
	start_global_pos += displacement
	start_control_point += displacement
	second_control_point += displacement
	end_global_pos += displacement

## 由现有真实受击框解析 [param target] 的世界落点。目标必须持有已就绪的受击组件。
func target_landing_point(target: Character000Base) -> Vector2:
	var point: Node2D = DetectComponent.homing_target_point(target) # 优先使用实际受击形状的中心。
	return point.global_position if is_instance_valid(point) else target.hurt_box_component.global_position + enemy_pos_corr_value

## 以 [param landing] 为弹体最终抵达的世界坐标，初始化贝塞尔路径与飞行时间。
func parabola_movement_ready(landing: Vector2) -> void:
	end_global_pos = landing

	curr_diff_x = 0
	curr_time = 0
	start_global_pos = bullet.global_position

	# 第一控制点 计算贝塞尔曲线的控制点，确保曲线的最高点位于中间
	start_control_point = Vector2(
		(start_global_pos.x + end_global_pos.x) / 2,
		# 确保最高点在路径的中间，调节 y 坐标来控制弯曲程度
		min(start_global_pos.y, end_global_pos.y) + parabola_height
	)
	## 第二控制点每帧更新，设置敌人上一次位置时更新
	second_control_point = end_global_pos + Vector2(0, -end_control_height)
	all_time = (start_control_point.distance_to(start_global_pos) + start_control_point.distance_to(end_global_pos)) / bullet.speed


## 在累计横移上限内更新 [param landing] 的世界坐标，并让下降段控制点跟随终点。
func update_landing_point(landing: Vector2) -> bool:
	curr_diff_x += absf(landing.x - end_global_pos.x)
	if curr_diff_x < max_diff_x:
		end_global_pos = landing
		second_control_point = end_global_pos + Vector2(0, -end_control_height)
		return true # 目标行只能与真正接受的落点一同提交。
	return false


## 每物理帧移动一次, 根节点调用
## return [bool]: 是否更新位置成功，若到达最后，更新失败
func physics_process_bullet_move(delta: float) -> bool:
	curr_time += delta
	var t :float= min(curr_time / all_time, 1)
	## 使用缓动函数来调整时间 t (最后时移动变快)
	var eased_t = eased_time(t)

	var destination: Vector2 = end_global_pos if eased_t >= 1.0 else start_global_pos.bezier_interpolate(start_control_point, second_control_point, end_global_pos, eased_t) # 包含最后一步的真实完整路径。
	var projectile: Bullet000NormBase = bullet as Bullet000NormBase # 只接原生普通弹体，不接Boss射线/瞬发技能。
	if projectile != null and projectile.stop_at_projectile_source(bullet.global_position, destination):
		return false
	## 如果到达最终落点时未命中敌人,移动失败，子弹根调用攻击null销毁子弹
	if eased_t >= 1:
		return false

	## 子弹根据贝塞尔曲线的路径更新位置
	bullet.global_position = destination

	return true

## 重置抛物线移动数据 被保护伞弹开时
func reset_parabola_movement_be_umbrella_bounce():
	## 原本的终点和起点的差值
	var ori_diff = end_global_pos - start_global_pos
	## 更新起点，终点、两个控制点
	start_global_pos = bullet.global_position
	end_global_pos = Vector2(end_global_pos.x +  ori_diff.x/2, end_global_pos.y)
	# 计算贝塞尔曲线的控制点，确保曲线的最高点位于中间
	start_control_point = Vector2(
		(start_global_pos.x + end_global_pos.x) / 2,
		# 确保最高点在路径的中间，调节 y 坐标来控制弯曲程度
		min(start_global_pos.y, end_global_pos.y) + parabola_height / 2
	)
	## 被弹开时，第二控制点=终点
	second_control_point = end_global_pos
	curr_time = 0
	all_time = (start_control_point.distance_to(start_global_pos) + start_control_point.distance_to(end_global_pos)) / bullet.speed

## 自定义的缓动函数，分段加速,抛物线移动到最后时加速
func eased_time(t: float) -> float:
	if t > 0.5:
		if (t-0.5) * 1.2 + 0.5 > 0.6:
			if ((t-0.5) * 1.2 + 0.5 - 0.6) * 1.3 + 0.6 > 0.9:
				return (((t-0.5) * 1.2 + 0.5 - 0.6) * 1.3 + 0.6 - 0.9) * 2 + 0.9
			return ((t-0.5) * 1.2 + 0.5 - 0.6) * 1.3 + 0.6
		return (t-0.5) * 1.2 + 0.5
	else:
		return t
