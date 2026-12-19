extends Zombie009Jackson
class_name Zombie010Dancer

## 被召唤的伴舞从地下升起所需的战斗秒数。
const SUMMON_RISE_SECONDS := 1.5

## 是否为被召唤的伴舞僵尸
var is_call := false
## 是否被魅惑舞王召唤
var is_call_be_hypno:bool = false
## A replacement summon occupies no fixed slot in the original dance group.
var is_independent_reinforcement := false
## 入树前保存舞团传入的当前节拍与原始随机倍率，随本体就绪一次性消费。
var _summon_speed: Vector2

func init_independent_reinforcement() -> void:
	is_independent_reinforcement = true

## 初始化伴舞赋值，被召唤的伴舞，舞王管理器调用
func init_dancer_be_call(curr_dancer_id, curr_animation_origin_speed, animation_curr_speed, jackson_init_random_speed, curr_jackson_manager, is_hypnotized):
	is_call = true
	self.dancer_id = curr_dancer_id
	self.jackson_manager = curr_jackson_manager
	## 如果舞王被魅惑
	is_call_be_hypno = is_hypnotized
	animation_origin_speed = curr_animation_origin_speed
	_summon_speed = Vector2(animation_curr_speed, jackson_init_random_speed)

## 重写舞王初始方法，ready调用
func _init_dance():
	if not is_call:
		jackson_manager = SceneRegistry.JACKSON_MANAGER.instantiate()
		add_child(jackson_manager)
		dancer_id = 0
		jackson_manager.curr_master_id = dancer_id
		jackson_manager.zombie_dancers[dancer_id] = self
		state_machine.jackson_manager = jackson_manager
		if is_independent_reinforcement:
			state_machine.init_state(JacksonStateMachine.E_JacksonStatus.Enter)
			await zombie_appear_from_ground()
			if is_inside_tree() and not is_death:
				jackson_manager.start_anim()
				state_machine.change_jackson_anim_status(
						state_machine.curr_jackson_status, state_machine.judge_curr_status())
		else:
			state_machine.init_state(JacksonStateMachine.E_JacksonStatus.Norm)

	else:
		state_machine.jackson_manager = jackson_manager
		## 初始化状态为入场状态,伴舞入场状态不攻击
		state_machine.init_state(JacksonStateMachine.E_JacksonStatus.Enter)
		await zombie_appear_from_ground()
		if not is_inside_tree() or is_death:
			return
		state_machine.change_jackson_anim_status(
				JacksonStateMachine.E_JacksonStatus.Enter, state_machine.judge_curr_status())


## 召唤伴舞初始化时重置动画播放速度, 舞王管理器调用
func init_anim_speed_dance(curr_animation_origin_speed, curr_speed, jackson_init_random_speed):
	## 获取动画初始速度
	self.animation_origin_speed = curr_animation_origin_speed
	update_speed_factor(jackson_init_random_speed, E_Influence_Speed_Factor.InitRandomSpeed)
	anim_component.set_animation_origin_speed(animation_origin_speed)
	anim_component.owner_update_speed(jackson_init_random_speed)
	anim_component.update_anim_speed_scale(curr_speed)

## 随机初始化角色速度,继承重写
func init_random_speed():
	if is_call:
		if not influence_speed_factors.has(E_Influence_Speed_Factor.InitRandomSpeed):
			init_anim_speed_dance(animation_origin_speed, _summon_speed.x, _summon_speed.y)
		return
	super()

## 伴舞僵尸在入场状态下从地下出现。
func zombie_appear_from_ground():
	await zombie_up_from_ground(SUMMON_RISE_SECONDS)

## 初始化展示角色
func _init_show_jackon():
	while true:
		animation_player.play("armraise")
		await animation_player.animation_finished
		body.scale.x = -body.scale.x

## 伴舞被魅惑额外操作
func jackson_be_hypno():
	## 如果是被魅惑舞王召唤、无需处理
	if is_call_be_hypno:
		return

	dancer_manager_change()

	jackson_manager = SceneRegistry.JACKSON_MANAGER.instantiate()
	state_machine.jackson_manager = jackson_manager
	add_child(jackson_manager)
	# The new solo formation owns slot zero, regardless of the former slot.
	dancer_id = 0
	jackson_manager.curr_master_id = dancer_id
	jackson_manager.zombie_dancers[dancer_id] = self

	jackson_manager.start_anim()
	jackson_manager.init_anim_speed(animation_origin_speed, influence_speed_factors[E_Influence_Speed_Factor.InitRandomSpeed])
	jackson_manager.is_hypnotized = true
	sync_dance_movement()
	#print("舞王或伴舞被魅惑")
