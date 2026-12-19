extends Plant000Base
class_name Plant005PotatoMine

## 土豆雷的警示灯和墨镜共用战斗与预览的外观实现。
const PotatoArt = preload("res://scripts/adventure/plant_art/adventure_potato_mine_promotion_art.gd")

## 出土后才启用的踩雷检测组件。
@onready var detect_component: DetectComponent = $DetectComponent
## 负责同一行爆炸伤害与表现的组件。
@onready var bomb_component: BombComponentNorm = $BombComponent
## 从种下到开始出土的变速计时器。
@onready var prepare_timer: SpeedTimer = $PrepareTimer

## 开始出土前的埋伏时间，单位为正常倍率下的秒。
@export var prepare_time := 15.0

@export_group("动画状态")
## 埋伏计时已结束，动画树可以开始播放出土动画。
@export var is_prepare_end := false
## 冒险出战快照赋予的出土与重复埋伏能力，原版保持默认关闭。
var battle_instant_arm: bool = false
var battle_rearm: bool = false
var _is_armed: bool = false
## 在物理相位边界到达的原生准备完成事件，保留到下一次生产许可。
var _prepare_pending: bool = false
var _rise_pending: bool = false
signal signal_potato_armed

## 按冻结出战快照绑定警示灯配色和二转墨镜，原动画负责显示阶段。
func _ready() -> void:
	super()
	if plant_spawn_profile == null:
		return
	var rank: int = plant_spawn_profile.promotion_tier() # 只读取已完成转职的次数。
	if rank > 0:
		PotatoArt.apply_to_body($Body/BodyCorrect, rank)
		bomb_component.bomb_effect.promotion_visual_rank = rank


## 返回真实踩雷资格；地下矿工只啃食尚未成熟的土豆雷。
func is_armed_for_digger() -> bool:
	return _is_armed


## 初始化正常出战角色
func ready_norm() -> void:
	super()
	## 土豆雷默认禁用攻击射线检测组件
	detect_component.disable_component(ComponentNormBase.E_IsEnableFactor.Prepare)
	## 默认禁用眨眼组件
	blink_component.disable_component(ComponentNormBase.E_IsEnableFactor.Prepare)

	# 已有速度因素先同步；在零速下种植也能保留完整准备任务。
	update_prepare_speed(GlobalUtils.get_dic_product(influence_speed_factors))
	if is_zombie_mode:
		_on_prepare_timer_timeout()
	elif battle_instant_arm:
		is_prepare_end = true
		prepare_timer.stop()
		# 直接跳至原版已出土状态，立即启用踩雷判定，不等待15秒或出土动画。
		var playback: AnimationNodeStateMachinePlayback = anim_component.animation_tree.get(
			"parameters/AnimationNodeStateMachine/playback") as AnimationNodeStateMachinePlayback
		if playback != null:
			playback.start(&"PotatoMine_armed")
		_rise_end()
	else:
		prepare_timer.start_scaled(prepare_time)

## 出战实例在踩雷判定成功时引爆，并把速度变化同步给埋伏计时器。
func ready_norm_signal_connect() -> void:
	super()
	bomb_component.contact_triggered = true
	detect_component.configure_phase_contact(DetectComponent.PhaseContactMode.TRIGGER)
	detect_component.signal_phase_contact.connect(_detonate)
	detect_component.signal_can_attack.connect(_detonate)
	signal_update_speed.connect(update_prepare_speed)

## 踩雷成功后引爆并移除土豆雷；被吃掉、碾压或铲除走普通死亡流程。
func _detonate() -> void:
	if is_death or is_queued_for_deletion() or not detect_component.is_enabling \
			or not bomb_component.is_enabling or bomb_component.is_bomb:
		return
	if not _is_armed or not bomb_component.bomb_once():
		return
	if battle_rearm:
		_rearm_mine()
	else:
		character_death()

## 出土动画结束后才允许出战实例踩雷；展示实例只恢复眨眼。
func _rise_end() -> void:
	if is_death or is_queued_for_deletion():
		return
	if not phase_allows_attack():
		_rise_pending = true
		return
	_rise_pending = false
	if character_init_type == E_CharacterInitType.IsNorm:
		detect_component.enable_component(ComponentNormBase.E_IsEnableFactor.Prepare)
		if not _is_armed:
			_is_armed = true
			signal_potato_armed.emit()
	blink_component.enable_component(ComponentNormBase.E_IsEnableFactor.Prepare)

## 重新进入原版埋伏状态；保留植物实体、生命和既有出土动画资源。
func _rearm_mine() -> void:
	_is_armed = false
	is_prepare_end = false
	bomb_component.is_bomb = false
	detect_component.disable_component(ComponentNormBase.E_IsEnableFactor.Prepare)
	blink_component.disable_component(ComponentNormBase.E_IsEnableFactor.Prepare)
	var playback: AnimationNodeStateMachinePlayback = anim_component.animation_tree.get(
		"parameters/AnimationNodeStateMachine/playback") as AnimationNodeStateMachinePlayback
	if playback != null:
		playback.start(&"PotatoMine_light")	# 原版潜伏外观，计时后沿原版出土轨道复苏。
	prepare_timer.start_scaled(prepare_time)

## 埋伏结束后启动出土动画，并播放泥土和出土音效.
func _on_prepare_timer_timeout() -> void:
	if is_prepare_end or is_death or is_queued_for_deletion():
		return
	if not phase_allows_attack():
		_prepare_pending = true
		return
	_prepare_pending = false
	is_prepare_end = true
	# 复用出土表现，随植物一起定位到草坪或屋顶格子。
	var dirt_effect: DirtRiseEffect = SceneRegistry.DIRT_RISE_EFFECT.instantiate()
	add_child(dirt_effect)
	dirt_effect.start_dirt()

## 准备属于攻击生产，已出土的物理触雷资格属于独立接触执行。
func refresh_phase_behavior() -> void:
	super()
	prepare_timer.phase_paused = not phase_allows_attack()
	if phase_allows_attack():
		if _prepare_pending:
			_on_prepare_timer_timeout()
		if _rise_pending:
			_rise_end()

func phase_holds_animation() -> bool:
	return not _is_armed and not phase_allows_attack()

## [param new_prepare_time] 新的埋伏时长，单位为正常倍率下的秒；从头开始计时。
func set_prepare_time(new_prepare_time: float) -> void:
	prepare_time = new_prepare_time
	prepare_timer.start_scaled(prepare_time)

## [param speed_factor] 埋伏计时倍率；0 暂停进度，恢复时继续计时。
func update_prepare_speed(speed_factor: float) -> void:
	prepare_timer.set_speed_scale(speed_factor)
