extends Zombie000Base
class_name Zombie012Snorkle


## Authored cumulative entry travel. The animation owns the curve, MoveComponent owns displacement.
var _swim_entry_travel: float = 0.0
var swim_entry_travel: float:
	get:
		return _swim_entry_travel
	set(value):
		if not is_node_ready() or not _owns_live_swim_pose() or not is_swimming \
				or curr_be_attack_status != E_BeAttackStatusZombie.IsJumpInPool:
			return
		var step: float = maxf(0.0, value - _swim_entry_travel)
		_swim_entry_travel = maxf(_swim_entry_travel, value)
		if step > 0.0:
			move_component.apply_native_transition_stride(step)

## 移动锁只属于实际水中姿态过渡；攻击许可刷新不拥有此锁。
func ready_norm_signal_connect() -> void:
	super()
	$AnimationTree.animation_started.connect(_on_swim_animation_started)

## 入水后以 14 帧每秒播放潜水僵尸专属死亡，使用自己的水线和白浪。
func character_death() -> void:
	super()
	if curr_be_attack_status == E_BeAttackStatusZombie.IsDraggedUnder:
		return
	if not is_swimming:
		await get_tree().create_timer(2.0, false).timeout
		queue_free()
	elif curr_be_attack_status == E_BeAttackStatusZombie.IsJumpInPool:
		queue_free() # 初代的入水阶段没有死亡动作。
	else:
		swim_box_component.play_water_death(&"Zombie_snorkle_death", 14.0)

## 死亡和水草抓取拥有终态；迟到的动画事件不得恢复移动或受击资格。
func _owns_live_swim_pose() -> bool:
	return not is_death and not is_queued_for_deletion() \
		and curr_be_attack_status != E_BeAttackStatusZombie.IsDraggedUnder \
		and is_instance_valid(swim_box_component) and not swim_box_component.swim_pose_locked

## 只在实际过渡边界改变本物种的移动原因，保留攻击、硬控及其他原因。
func _set_swim_gap(blocked: bool) -> void:
	var factor := MoveComponent.E_MoveFactor.IsAnimGap
	if move_component.move_factors.get(factor,false) != blocked:
		move_component.update_move_factor(blocked,factor)

## 水体接触变化是入水/出水的唯一入口；重复接触不重置姿态。
func change_is_swimming(value: bool) -> void:
	if not _owns_live_swim_pose() or is_swimming == value:
		return
	is_swimming = value
	if value:
		_swim_entry_travel = 0.0
		curr_be_attack_status = E_BeAttackStatusZombie.IsJumpInPool
		_set_swim_gap(true)
	else:
		curr_be_attack_status = E_BeAttackStatusZombie.IsNorm
		shadow.show()
		# Water contact owns pose, never the probe world position.
		# Keep the current locomotion until the real walk track takes over; never stall at the bank.
		_set_swim_gap(false)

## 开始真实动画后才获取过渡锁；再次收到 attack_end 不会重新锁住正常潜泳。
func _on_swim_animation_started(anim_name: StringName) -> void:
	if not _owns_live_swim_pose():
		return
	if not is_swimming:
		if anim_name == &"Zombie_snorkle_walk":
			_enter_land_stride()
		return
	match anim_name:
		&"Zombie_snorkle_jumpinpool", &"Zombie_snorkle_uptoeat", &"Zombie_snorkle_uptoeat2":
			_set_swim_gap(true)
		&"Zombie_snorkle_swim":
			_enter_underwater()

## Resume ground motion only when the land animation owns the stride marker.
## A pose change must not be interpreted as root motion across the shoreline.
func _enter_land_stride() -> void:
	move_component.update_move_mode(MoveComponent.E_MoveMode.Ground)
	move_component.update_previous_ground_global_x()
	_set_swim_gap(false)
	move_component._walking_start()

## The native walk clip's start track also owns subsequent walk-cycle baselines.
func walk_stride_started() -> void:
	if _owns_live_swim_pose() and not is_swimming:
		_enter_land_stride()

## 稳定潜泳既可由入水/下潜动画的原生方法轨完成，也可由真实潜泳状态进入。
## 幂等更新受击状态，不让重复状态通知重新触发索敌循环。
func _enter_underwater() -> void:
	if not _owns_live_swim_pose() or not is_swimming:
		return
	move_component.update_move_mode(MoveComponent.E_MoveMode.Speed)
	if curr_be_attack_status != E_BeAttackStatusZombie.IsDownPool:
		curr_be_attack_status = E_BeAttackStatusZombie.IsDownPool
	shadow.hide()
	_set_swim_gap(false)

#region 动画方法轨
func jump_to_pool_end() -> void:
	_enter_underwater()

func up_to_attack_start() -> void:
	if _owns_live_swim_pose() and is_swimming:
		if curr_be_attack_status != E_BeAttackStatusZombie.IsNorm:
			curr_be_attack_status = E_BeAttackStatusZombie.IsNorm

func down_to_pool() -> void:
	_enter_underwater()
#endregion
