## 初代矿工：地下掘进、丢镐困惑、出土、眩晕及双向地面行走由唯一阶段驱动。
extends Zombie000Base
class_name Zombie018Digger

## 花园飞艇的甲板会跨行移动，正常出土需查询当时的甲板位置。
const AIRSHIP_BOARD_ID: StringName = &"wonderland.garden_airship"
## 磁力菇取走镐后原地困惑的动作秒数。
const LOST_PICKAXE_SECONDS: float = 1.0
## 正常出土后的原版眩晕时长，单位为动作秒。
const DIZZY_SECONDS: float = 5.0
## 地下、丢镐、后排出土、眩晕、前向出土、落地、双向步行、死亡；数值是动画树表达式的稳定契约。
enum Phase { Digging = 0, LostPickaxe = 1, RisingRear = 2, Dizzy = 3, RisingFront = 4, LandingFront = 5, WalkingRear = 6, WalkingFront = 7, Dead = 8 }
## 当前唯一权威行为阶段；动画树仅读取，不负责选择方向。
var phase: Phase = Phase.Digging
## 当前阶段剩余动作秒，仅困惑和眩晕阶段使用。
var _phase_left: float = 0.0
## The terminal animation can hand off to the common fade only once.
var _death_fade_started: bool = false
## 高阶能力只取消正常出土后的眩晕；沉默可撤销该配置。
var instant_rear_walk: bool = false
## 固定地图正常出土的世界 X 坐标。
@export var digger_target_pos_x: float = 88.0
## 铁镐被吸走后的问号。
@onready var zombie_questionmark: Sprite2D = %ZombieQuestionmark
## 地下掘进的泥土粒子。
@onready var gpu_particles_dirt: GPUParticles2D = $GPUParticlesDirt
## 矿工是否具有向房屋行进并触发小推车的资格。
var is_can_trigger_mower: bool:
	get:
		return not is_hypno and phase in [Phase.LostPickaxe, Phase.RisingFront, Phase.LandingFront, Phase.WalkingFront]
## 地下失去铁镐时通知已经重叠的小推车。
signal signal_can_trigger_mower

## 初始化正常出战，地下只允许特殊检测器选取土豆雷。
func ready_norm() -> void:
	super()
	gpu_particles_dirt.emitting = true
	attack_component.detect_component.need_judge = true

## 死亡时停止矿工自身阶段推进，不触发正常出土。
func ready_norm_signal_connect() -> void:
	super()
	hp_component.signal_hp_component_death.connect(_on_miner_death)
	anim_component.signal_animation_finished.connect(_on_miner_animation_finished)

## 地下速度词条只在真实掘进期间生效。
func is_mining() -> bool:
	return phase == Phase.Digging

## 地下和未完成出土阶段免疫原生寒冷；眩晕与步行阶段正常受控。
func can_receive_cold() -> bool:
	return phase in [Phase.Dizzy, Phase.WalkingRear, Phase.WalkingFront] and super()

## 地下及出土期间不接受黄油。
func can_receive_butter() -> bool:
	return phase in [Phase.Dizzy, Phase.WalkingRear, Phase.WalkingFront]

## [param delta] 是游戏秒；只有持镐掘进才能进入正常出土分支。
func _process(delta: float) -> void:
	if is_show or is_death or is_queued_for_deletion():
		return
	match phase:
		Phase.Digging:
			_check_rear_surface()
		Phase.LostPickaxe, Phase.Dizzy:
			if phase == Phase.Dizzy and instant_rear_walk:
				_begin_walk(true)
				return
			if move_component.curr_speed_product <= 0.0 or is_action_suspended():
				return
			_phase_left = maxf(0.0, _phase_left - delta * action_rate())
			if _phase_left <= 0.0:
				if phase == Phase.LostPickaxe:
					_begin_surface(false)
				else:
					_begin_walk(true)

## 固定地图保留原出土点；移动甲板使用当前安全草皮，避免在悬空间隙出土。
func _check_rear_surface() -> void:
	var game: MainGameManager = Global.main_game # 预览和战斗可能同时存在。
	if is_instance_valid(game) and game.board != null and game.board.board_id == AIRSHIP_BOARD_ID \
			and game.is_ancestor_of(self):
		var target_x: float = _airship_surface_x(game) # 当前有效甲板最左格。
		if not is_finite(target_x) or global_position.x > target_x:
			return
		global_position.x = target_x
	elif global_position.x >= digger_target_pos_x:
		return
	_begin_surface(true)

## 返回 [param game] 当前进攻行最左侧安全草皮中心；无候选返回正无穷。
func _airship_surface_x(game: MainGameManager) -> float:
	var home_x: float = -INF # 房屋检测关闭时不限制候选。
	if is_instance_valid(game.background_manager) and is_instance_valid(game.background_manager.home):
		home_x = game.background_manager.home.get_defeat_front_x()
	var target_x: float = INF # 按实时世界坐标选取。
	for cell: PlantCell in game.board.row_cells(lane): # 仅当前行。
		if not is_instance_valid(cell) or cell.is_queued_for_deletion() or not cell.is_visible_in_tree():
			continue
		var bounds: Rect2 = cell.get_global_rect() # 实际草皮范围。
		var center_x: float = bounds.get_center().x # 格内出土为碰撞留空间。
		if bounds.position.x >= home_x and bounds.has_point(Vector2(center_x, global_position.y)):
			target_x = minf(target_x, center_x)
	return target_x

## [param rear] 为正常后排出土，否则为磁力菇强制出土。补间结束时复核阶段，拒绝死亡后的恢复。
func _begin_surface(rear: bool) -> void:
	if phase != (Phase.Digging if rear else Phase.LostPickaxe):
		return
	phase = Phase.RisingRear if rear else Phase.RisingFront
	var rising_phase: Phase = phase # 本次动作的生命周期令牌。
	gpu_particles_dirt.emitting = false
	zombie_questionmark.hide()
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.DownGround)
	move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsCharacter)
	move_component.update_move_mode(MoveComponent.E_MoveMode.Ground)
	update_direction_x_root(-1 if rear or is_hypno else 1)
	if is_death or phase != rising_phase:
		return
	await zombie_up_from_ground()
	if is_death or is_queued_for_deletion() or not is_inside_tree() or phase != rising_phase:
		return
	curr_be_attack_status = E_BeAttackStatusZombie.IsNorm
	if rear:
		if instant_rear_walk:
			_begin_walk(true)
		else:
			phase = Phase.Dizzy
			_phase_left = DIZZY_SECONDS
	else:
		phase = Phase.LandingFront

## Only the active phase consumes the matching non-looping animation completion.
func _on_miner_animation_finished(clip: StringName) -> void:
	if is_queued_for_deletion():
		return
	if clip == &"Zombie_digger_landing" and phase == Phase.LandingFront and not is_death:
		_begin_walk(false)
	elif clip == &"Zombie_digger_death" and phase == Phase.Dead and is_death and not _death_fade_started:
		_death_fade_started = true
		_fade_and_remove()

## [param rear] 为后排反攻。仅真实出土阶段可以恢复普通移动及啃食。
func _begin_walk(rear: bool) -> void:
	phase = Phase.WalkingRear if rear else Phase.WalkingFront
	set_process(false)
	_phase_left = 0.0
	curr_be_attack_status = E_BeAttackStatusZombie.IsNorm
	update_direction_x_root(-1 if rear or is_hypno else 1)
	move_component.update_move_mode(MoveComponent.E_MoveMode.Ground)
	move_component.update_previous_ground_global_x()
	move_component.update_move_factor(false, MoveComponent.E_MoveFactor.IsCharacter)
	attack_component.enable_component(ComponentNormBase.E_IsEnableFactor.DownGround)

## 仅地下掘进中的丢镐能开启强制出土；地面取镐不改变原生方向。
func loss_iron_item() -> void:
	if iron_type == IronType.Null:
		return
	super()
	if phase != Phase.Digging or is_death:
		return
	phase = Phase.LostPickaxe
	_phase_left = LOST_PICKAXE_SECONDS
	gpu_particles_dirt.emitting = false
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.DownGround)
	move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsCharacter)
	charred_component.anim_lib_name = "ALL_ANIMS2"
	zombie_questionmark.show()
	if is_can_trigger_mower:
		signal_can_trigger_mower.emit()

## 自定义魅惑在地下发生时同样结束掘进；友军保持向右，不触发小推车。
func _on_hypnotized() -> void:
	super()
	if is_hypno and phase == Phase.Digging:
		loss_iron_item()

## 任何死亡都取消矿工动作；不为地下爆杀额外播放一次出土。
func _on_miner_death() -> void:
	phase = Phase.Dead
	set_process(false)
	_phase_left = 0.0
	gpu_particles_dirt.emitting = false
	zombie_questionmark.hide()
	body.cancel_ground_rise()
