## 可选实例弹道适配。复用原生线性/贝塞尔移动组件，不替换弹药场景、命中或伤害脚本。
extends RefCounted
class_name BulletFlightBinding

## 是否使用抛物线，而非弹药场景默认运动。
var lobbed: bool = false
## 实际生效的原生移动组件，仍由弹体节点树管理。
var _motion: BulletMovementBase
## 原战场弱引用，仅用于抛射影子与地形。
var _game: WeakRef
## 冻结的瞄准锚点及目标弱引用。
var _aim: Vector2
var _target: WeakRef
## 额外可选原生追踪目标与驻留时限；非附魔弹默认不启用。
var _tracking: bool = false
var _stationary_left: float = 0.0
## 可选实际单程/折返运动；不与抛射和追踪同时安装。
var _return_flight: BulletReturnFlight
## 追踪真实移动路程，避免在失效目标附近无限驻留。
var _track_distance: float = 0.0
var _track_age: float = 0.0
## 当前已到达真实弧线终点，保留一个物理步供原受击区域完成最终碰撞。
var _at_landing: bool = false
## 原生影子素材的基准缩放与透明度，抛射只做高度投影。
var _shadow_scale: Vector2
var _shadow_alpha: float

## [param bullet] 离树弹体；[param game] 真实战场；[param use_lob] 基座弹道；
## [param parameters] 已冻结的瞄准及发射参数；[param track_target] 为非抛射弹的追踪目标。
## [param stationary_seconds] 为可选驻留时长；[param return_distance] 为直射折返前的世界射程。
static func install(bullet: Bullet000NormBase, game: MainGameManager, use_lob: bool, parameters: Dictionary, track_target: WeakRef = null, stationary_seconds: float = 0.0, return_distance: float=0.0) -> bool:
	if bullet.is_inside_tree():
		return false
	var movement: Node = bullet.get_node_or_null("MovementComponent")
	var original: BulletMovementBase = movement as BulletMovementBase
	# 直射基类自身保证无组件时的原生线性运动；不是按弹种或路径名称猜测能力。
	var native_linear: bool = original is BulletMovementLinear or (movement == null and bullet is BulletLinear000Base)
	if not native_linear and not original is BulletMovementParabola:
		return false
	# 普通直射保留轻量路径；只有改变轨迹的请求才装配下方所需的运动组件。
	if not use_lob and native_linear and track_target == null and stationary_seconds <= 0.0 and return_distance<=0.0:
		return true
	if use_lob and (not parameters.get(Bullet000NormBase.E_InitParasAttr.EnemyGloPos) is Vector2 or not parameters[Bullet000NormBase.E_InitParasAttr.EnemyGloPos].is_finite()):
		return false
	var binding := BulletFlightBinding.new() # 仅抛射或跨弹道实例使用。
	binding.lobbed = use_lob
	binding._game = weakref(game)
	binding._tracking = track_target != null and not use_lob
	binding._stationary_left = stationary_seconds
	if return_distance>0.0 and not use_lob and track_target==null:
		binding._return_flight=BulletReturnFlight.new(return_distance)
	if binding._tracking:
		binding._target = track_target
	if use_lob:
		binding._aim = parameters[Bullet000NormBase.E_InitParasAttr.EnemyGloPos]
		var target: Variant = parameters.get(Bullet000NormBase.E_InitParasAttr.Enemy) # 动画期间目标可能离场。
		if is_instance_valid(target):
			binding._target = weakref(target)
	if binding._tracking:
		var track := BulletMovementTrack.new() # 复用原生追踪贝塞尔组件，不另写制导算法。
		track.target_pos_corr_value = Vector2.ZERO # 真实受击中心，不使用香蒲专用视觉偏移。
		binding._motion = track
	elif (use_lob and original is BulletMovementParabola) or (not use_lob and original is BulletMovementLinear):
		binding._motion = original
	else:
		binding._motion = BulletMovementParabola.new() if use_lob else BulletMovementLinear.new()
	if binding._motion != original:
		binding._motion.name = "BoundFlightMovement"
		bullet.add_child(binding._motion)
		binding._motion.owner = bullet
	# 直射监听坡面（物理层1），抛射越过坡面；其他受击层保持原样。
	var hit_area: Area2D = bullet.get_node("Area2DAttack") as Area2D # 原有真实碰撞区。
	hit_area.set_collision_mask_value(1, not use_lob)
	# 改装后按实际运动判定平射障碍，保留弹药本身的攻击类型和穿透资格。
	bullet.linear_flight = binding._motion is BulletMovementLinear
	bullet.flight_binding = binding
	return true

## [param bullet] 已入树的弹体；运动组件与起点已就绪。
func begin(bullet: Bullet000NormBase) -> void:
	_motion.bullet = bullet
	if _tracking:
		# 原追踪运动在世界坐标中计算方向；直线/投手继续保持各自坐标协议。
		bullet.direction = (bullet.get_parent() as Node2D).global_transform.basis_xform(bullet.direction).normalized()
	if not lobbed:
		return
	var motion: BulletMovementParabola = _motion as BulletMovementParabola # 原生贝塞尔运动。
	var origin: Vector2 = bullet.global_position # 水平射程不被弧线高度消耗。
	var landing: Vector2 = _aim + motion.enemy_pos_corr_value # 无活体时沿用冻结快照与原有偏移。
	var target: Character000Base = _target.get_ref() as Character000Base if _target != null else null # 已离场的目标没有有效受击框。
	if is_instance_valid(target) and not target.is_hypno and bullet._can_attack_character(target):
		landing = motion.target_landing_point(target)
	if absf(landing.x - origin.x) > bullet.max_distance:
		landing.x = origin.x + clampf(landing.x - origin.x, -bullet.max_distance, bullet.max_distance)
		_target = null
		# 不能到达目标的短程弹落向本行真实地面，而非悬空的受击锚点。
		landing.y = _ground_y(bullet, landing.x)
	_configure_lob_arc(origin, landing, motion) # 固定机位内保留可读弧线，不使第一排弹身进入 HUD。
	motion.parabola_movement_ready(landing)
	_shadow_scale = bullet.bullet_shadow.scale
	_shadow_alpha = bullet.bullet_shadow.modulate.a
	bullet.bullet_shadow.visible = bullet.bullet_shadow.texture != null # 抛射孢子也投下原生地面影子。
	if not bullet.is_rotate:
		# 带方向性的外观从第一帧就沿真实弧线切向朝上，不水平离手后突然转向。
		bullet.body.global_rotation = (motion.start_control_point - origin).angle()
	_update_shadow(bullet)

## [param bullet] 当前真实弹体；[param delta] 战斗秒。运动及落空仍走原生入口。
func advance(bullet: Bullet000NormBase, delta: float) -> void:
	if not bullet.is_attack_active():
		bullet.queue_free()
		return
	if _stationary_left > 0.0:
		_stationary_left -= delta # 原生真实碰撞区保持启用，只有运动被驻留规则暂停。
		if _stationary_left <= 0.0:
			bullet._finish_projectile(Bullet000NormBase.ExitCause.RANGE)
		return
	if _tracking:
		_advance_tracking(bullet, delta)
		return
	if _return_flight!=null:
		_return_flight.advance(bullet,_motion,delta)
		return
	if not lobbed:
		var origin: Vector2 = bullet.global_position # 直射弹本物理步的世界起点。
		if not _motion.physics_process_bullet_move(delta):
			return
		if bullet.finish_at_viewport_edge(origin, bullet.global_position):
			return
		if bullet.global_position.distance_to(bullet.start_world_position) > bullet.max_distance:
			bullet._finish_projectile(Bullet000NormBase.ExitCause.RANGE)
		return
	var motion: BulletMovementParabola = _motion as BulletMovementParabola # 本次弧线。
	var target: Character000Base = _target.get_ref() as Character000Base if _target != null else null # 目标失效后保留落点。
	if _at_landing:
		# 上一步已抵达真实终点，原有 Area2D 获得一次完整物理碰撞机会；只在未击中终点时自然落空。
		bullet.attack_once(null)
		if not bullet.is_queued_for_deletion():
			bullet._finish_projectile(Bullet000NormBase.ExitCause.TERRAIN)
		return
	if is_instance_valid(target) and not target.is_hypno and bullet._can_attack_character(target):
		var landing: Vector2 = motion.target_landing_point(target) # 射程与弧线使用同一个受击点。
		if absf(landing.x - bullet.start_world_position.x) <= bullet.max_distance:
			motion.update_landing_point(landing)
	var previous: Vector2 = bullet.global_position # 真实上一物理步，用于表现切向。
	if not motion.physics_process_bullet_move(delta):
		if bullet.is_queued_for_deletion(): return # 屏障命中不能被落点补齐覆盖。
		bullet.global_position = motion.end_global_pos # 原移动组件结束时不再更新坐标，适配器补齐真实终点。
		_at_landing = true
	if bullet.finish_at_viewport_edge(previous, bullet.global_position):
		return
	var travel: Vector2 = bullet.global_position - previous
	if not bullet.is_rotate and travel.length_squared() > 0.001:
		bullet.body.global_rotation = travel.angle() # 尖刺与火豆沿弧线飞行；原生旋转弹继续滚动。
	if absf(bullet.global_position.x - bullet.start_world_position.x) > bullet.max_distance + 0.01:
		bullet._finish_projectile(Bullet000NormBase.ExitCause.RANGE)
		return
	_update_shadow(bullet)

## [param bullet] 当前行；[param x] 世界横坐标。复用原生坡面与行地面基线。
func _ground_y(bullet: Bullet000NormBase, x: float) -> float:
	var game: MainGameManager = _game.get_ref() as MainGameManager # 原战场可能卸载。
	if not is_instance_valid(game) or bullet.lane < 0 or bullet.lane >= game.zombie_manager.all_zombie_rows.size():
		return bullet.global_position.y
	var y: float = game.zombie_manager.all_zombie_rows[bullet.lane].zombie_create_position.global_position.y # 原生地面基线。
	if is_instance_valid(game.main_game_slope):
		y += game.main_game_slope.get_all_slope_y(x)
	return y

## [param bullet] 原生影子随世界高度变化，真实地面不跟随弹体上升。
func _update_shadow(bullet: Bullet000NormBase) -> void:
	var ground: float = _ground_y(bullet, bullet.global_position.x) # 当前弹体下方实际地面。
	var height: float = maxf(0.0, ground - bullet.global_position.y) # 世界像素高度。
	var altitude: float = clampf(height / 260.0, 0.0, 1.0)
	bullet.bullet_shadow.global_position = Vector2(bullet.global_position.x, ground)
	bullet.bullet_shadow.scale = _shadow_scale * lerpf(1.0, 0.55, altitude)
	bullet.bullet_shadow.modulate.a = _shadow_alpha * lerpf(0.9, 0.42, altitude)

## [param displacement] 随真实板块迁移弧线，不消耗射程。
func translate(displacement: Vector2) -> void:
	if lobbed:
		_aim += displacement
		(_motion as BulletMovementParabola).translate_world_path(displacement)

## [param origin] 真实发射世界坐标；[param landing] 弹体抵达的最终世界坐标；
## [param motion] 原生贝塞尔移动组件。控制点按射距配置，共同压缩超过常态机位可读空间的弧高。
func _configure_lob_arc(origin: Vector2, landing: Vector2, motion: BulletMovementParabola) -> void:
	var distance: float = absf(landing.x - origin.x) # 水平射距。
	var rise: float = clampf(distance * 0.55, 42.0, 300.0) # 第一控制点设计抬升。
	var fall: float = clampf(distance * 0.19, 16.0, 100.0) # 第二控制点设计抬升。
	var game: MainGameManager = _game.get_ref() as MainGameManager # 只采样原战场固定机位。
	if is_instance_valid(game) and is_instance_valid(game.camera_2d):
		# 上方 HUD 与最大原生弹身半径的共同逻辑空间，不依赖实际窗口物理分辨率或短时震动。
		var readable_top: float = game.camera_2d.battle_view_top() + 104.0 / maxf(0.001, game.camera_2d.zoom.y)
		var headroom: float = maxf(0.0, minf(origin.y, landing.y) - readable_top) # 使用与飞行相同的落点高度。
		# 三次贝塞尔的两内控制点权重各不超过 4/9；此界可保证整段不越过上缘，无需逐帧裁剪或改写飞行坐标。
		var scale_factor: float = clampf(headroom / ((rise + fall) * (4.0 / 9.0)), 0.0, 1.0)
		rise *= scale_factor
		fall *= scale_factor
	motion.parabola_height = -rise
	motion.end_control_height = fall

## [param bullet] 真实原生弹体，[param delta] 战斗秒；复用原生追踪曲线与真实接触，目标失效不伪造命中。
func _advance_tracking(bullet: Bullet000NormBase, delta: float) -> void:
	var target: Character000Base = _target.get_ref() as Character000Base if _target != null else null
	if not is_instance_valid(target) or target.is_hypno or not bullet._can_attack_character(target,false):
		bullet.queue_free()
		return
	var point: Node2D = DetectComponent.homing_target_point(target) # 每步读取真实受击形状，同步跟随平台和角色自身的位移。
	if not is_instance_valid(point):
		bullet.queue_free()
		return
	var track: BulletMovementTrack = _motion as BulletMovementTrack # 原生追踪曲线推进实际弹体。
	var previous: Vector2 = bullet.global_position # 从实际位移扣除射程。
	track.reset_track_movement(true, false, point.global_position)
	if not track.physics_process_bullet_move(delta): return # 撞墙后保持真实交点，不再推进追踪寿命。
	if bullet.finish_at_viewport_edge(previous, bullet.global_position):
		return
	_track_distance += previous.distance_to(bullet.global_position)
	_track_age += delta
	if _track_distance > bullet.max_distance or _track_age > maxf(2.0, bullet.max_distance / maxf(1.0, bullet.speed) * 3.0):
		bullet._finish_projectile(Bullet000NormBase.ExitCause.RANGE)
