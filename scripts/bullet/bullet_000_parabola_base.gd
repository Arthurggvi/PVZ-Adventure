extends Bullet000NormBase
class_name Bullet000ParabolaBase

@onready var movement_component: BulletMovementParabola = $MovementComponent

## 抛物线(贝塞尔曲线)子弹需要根据敌人位置每帧更新(_ready之前,即init 赋值)
var target_enemy: Character000Base
## 敌人位置(init赋值),若子弹创建时，敌人已经死亡，使用该位置作为终点位置
var target_enemy_glo_pos_init: Vector2
## 是否被弹开
var is_bounce:=false

#region 影子相关
## 当前场景是否有斜坡,有斜坡的场景每帧检测斜面位置
var is_have_slope:=false
## 影子全局位置y,
## 该值默认为当前行僵尸出现位置y
## 有斜面时更新该值,更新影子对应位置
var global_pos_y_shadow:float
#endregion

## 投掷与抛物线弹药不消费原生火炬资格；已冻结的洛基载荷仍可正常命中。
func can_receive_native_torchwood() -> bool:
	return false

## [param displacement] 同时用于弹体、现有弧线、落点快照和地面影子。
func translate_with_board(displacement: Vector2) -> void:
	super(displacement)
	if flight_binding != null:
		return # 适配器已迁移生效的运动组件。
	movement_component.translate_world_path(displacement)
	target_enemy_glo_pos_init += displacement
	global_pos_y_shadow += displacement.y

func _ready() -> void:
	super()
	if flight_binding != null:
		return # 适配器已初始化弹道与影子。

	var landing: Vector2 = target_enemy_glo_pos_init + movement_component.enemy_pos_corr_value # 失去目标或定点抛射时沿用原落点偏移。
	if _tracks_live_target():
		landing = movement_component.target_landing_point(target_enemy)
		_sync_target_lane()
	movement_component.parabola_movement_ready(landing)

	## 是否有斜坡
	is_have_slope = is_instance_valid(Global.main_game.main_game_slope)
	global_pos_y_shadow = Global.main_game.zombie_manager.all_zombie_rows[lane].zombie_create_position.global_position.y

	update_shadow_global_pos()


## 抛物线初始化子弹属性
## [Enemy: Character000Base]: 敌人
## [EnemyGloPos:Vector2]:敌人位置,发射单位赋值,若发射时敌人死亡,使用该位置
func init_bullet(bullet_paras:Dictionary[E_InitParasAttr,Variant]):
	super(bullet_paras)
	if flight_binding != null:
		return # 直射弹药不需要虚构抛射目标。

	## 抛物线子弹初始化
	target_enemy = bullet_paras.get(E_InitParasAttr.Enemy, null)
	## 敌人当前帧的位置，这个必须要的， 如果敌人消失，无法确定其位置，使用该位置确定贝塞尔曲线
	target_enemy_glo_pos_init = bullet_paras[E_InitParasAttr.EnemyGloPos]


func _physics_process(delta: float) -> void:
	if flight_binding != null:
		flight_binding.advance(self, delta)
		return
	## 只跟随仍在画面内的目标，出屏后沿用最后的落点。
	if not is_bounce and _tracks_live_target():
		# 横向追踪上限和逻辑行作为一次落点事务提交，避免追到新行却拒绝碰撞。
		if movement_component.update_landing_point(movement_component.target_landing_point(target_enemy)):
			_sync_target_lane()

	## 移动子弹，若移动失败，说明到最终点，攻击null销毁子弹
	if not movement_component.physics_process_bullet_move(delta):
		if is_queued_for_deletion(): return # 撞墙已完成原生退场，不再触发落点伤害。
		## 没有被弹开，有攻击特效
		if not is_bounce:
			attack_once(null)
		else:
			queue_free()

	update_shadow_global_pos()

	## 移动超过最大距离后销毁，部分子弹有限制
	if global_position.distance_to(start_world_position) > max_distance:
		queue_free()

## 活目标必须满足实际阵营、状态及受击资格；行由本次追踪事务确定。
func _tracks_live_target() -> bool:
	return is_instance_valid(target_enemy) and _can_attack_character(target_enemy,false) \
		and target_enemy.hurt_box_component.is_in_battle_view()

## 接受新落点时同步行与影子，Boss无固定行时保持出手的实际攻击行。
func _sync_target_lane() -> void:
	if not is_instance_valid(target_enemy) or target_enemy.lane<0 or target_enemy.lane==lane:
		return
	var game: MainGameManager=Global.main_game # 原战场当前开放行。
	if not is_instance_valid(game) or not game.zombie_manager.is_lane_open(target_enemy.lane):
		return
	lane=target_enemy.lane
	global_pos_y_shadow=game.zombie_manager.all_zombie_rows[lane].zombie_create_position.global_position.y
	z_index=lane*50+45

## 控制影子位置
func update_shadow_global_pos():
	if is_have_slope:
		update_global_pos_y_shadow_on_have_slope()

	bullet_shadow.global_position.y = global_pos_y_shadow

## 场景有斜坡时更新默认影子y值
func update_global_pos_y_shadow_on_have_slope():
	## 获取相对斜坡的位置
	var slope_y = Global.main_game.main_game_slope.get_all_slope_y(global_position.x)
	global_pos_y_shadow = Global.main_game.zombie_manager.all_zombie_rows[lane].zombie_create_position.global_position.y + slope_y


## [param plant] 是实际命中实体；保留普通层优先级并覆盖不占位伴生植物。
func get_first_be_hit_plant_in_cell(plant: Plant000Base) -> Plant000Base:
	return BulletLinear000Base.first_plant_in_cell(plant, false)

## 被保护伞弹开,更新移动贝塞尔曲线
func be_umbrella_bounce():
	if not is_bounce:
		z_index = 4000
		is_bounce = true
		## 被弹开之后,删除子弹碰撞器
		area_2d_attack.queue_free()

		movement_component.reset_parabola_movement_be_umbrella_bounce()
