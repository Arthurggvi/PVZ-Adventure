## 持杆时按落地节拍选择前进、原地蓄跳或越过植物，失去跳杆后步行啃食。
extends Zombie000Base
class_name Zombie019Pogo

## 初代每跳 80 个 10 毫秒逻辑刻。
const BOUNCE_SECONDS := 0.8
## 跨越开始 10 个逻辑刻后撞上高坚果。
const BONK_SECONDS := 0.1
## 弹簧压缩从落地前 7 个逻辑刻开始，随后播放至最后一帧。
const SPRING_START_SECONDS := 0.73
## 落地前 5 个逻辑刻播放跳杆音效。
const SPRING_SOUND_SECONDS := 0.75
## 原始 40 帧/秒相对导入动画 12 帧/秒的倍率。
const SPRING_ANIM_RATE := 40.0 / 12.0
## 越过目标中心后继续前进的距离，按本项目格宽折算。
const VAULT_CLEARANCE := 24.0
## 持杆姿势原点距杆尖贴地还需上移的本地像素数。
const STICK_GROUND_OFFSET := 8.0

## 脑子前卸掉跳杆的世界坐标，仅我是僵尸模式使用。
@export var eat_brain_glo_pos_x_in_zombie_mode: float = 50.0
## 动画轨道提供的本地姿势原点，保留持杆、行走和死亡姿势之间的混合。
@export var pogo_pose_origin: Vector2 = Vector2.ZERO:
	set(value):
		pogo_pose_origin = value
		_apply_bounce_pose()

## 供动画树和土豆雷识别持杆状态。
var is_pogo := true
## 额外升阶指定的跨越格数，0 使用目标植物的位置。
var big_jump_cells := 0
## [param before_x] 和 [param after_x] 分别为跨越起点和落点的世界坐标。
signal signal_big_jump_landed(before_x: float, after_x: float)
## 跳杆本次与地面真实接触，前进、蓄跳和越障均可触发一次。
signal pogo_landed

## 弹跳阶段分别为常规前进、原地蓄跳、向前越过植物。
enum Bounce { Travel, Windup, Vault }

## 当前弹跳阶段。
var _bounce := Bounce.Travel
## 当前弹跳已经过的游戏秒数。
var _bounce_elapsed := 0.0
## 卸杆后由步行状态机接管脚点前，原生落地与姿势过渡仍占用移动门禁。
var _recovering_stick := false
## 越过植物的起点世界坐标。
var _vault_start_x := 0.0
## 本次越过植物的有符号水平距离，单位为世界像素。
var _vault_distance := 0.0
## 跨越路线上的高坚果，移除后可以继续跨越。
var _blocking_nut: Plant024TallNut
## 叠加在当前姿势原点上的抬升量，卸杆后逐渐回到零，单位为本地像素。
var _height := 0.0:
	set(value):
		_height = value
		_apply_bounce_pose()
## 前方植物检测区，过滤同行可跨越目标。
@onready var detect_component_pogo: DetectComponent = $DetectComponentPogo
## 随弹跳改变高度的美术节点，受击框和影子留在地面。
@onready var body_correct: Node2D = $Body/BodyCorrect
## 弹簧动画通过时间定位采样，步行和啃食仍由动画树推进。
@onready var _animation_tree: AnimationTree = $AnimationTree
## 跳杆压缩片段的实际末个姿势关键帧（片段尾部还有空白时间）。
@onready var _spring_clip: Animation = $AnimationPlayer.get_animation(&"Zombie_pogo_pogo")
## 原生连续姿势轨的身份；不依赖资源中轨道的排列次序。
@onready var _spring_track: int = _spring_clip.find_track(^"Body/BodyCorrect/Anim_innerarm2:position", Animation.TYPE_VALUE)
## 只定位到实际末帧，不向非循环片段结束边界重复寻帧。
@onready var _spring_last_frame: float = _spring_clip.track_get_key_time(_spring_track, _spring_clip.track_get_key_count(_spring_track) - 1)
## 卸杆落地时读取真实状态机，不使用额外定时器猜测混合完成时刻。
@onready var _pose_playback: AnimationNodeStateMachinePlayback = _animation_tree.get("parameters/StateMachine/playback")

## 初始化持杆战斗状态并错开同批僵尸的弹跳节拍。
func ready_norm() -> void:
	super()
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	_bounce_elapsed = randf_range(0.0, BOUNCE_SECONDS)
	_update_bounce_visual()

## 预览采用原版弹跳末帧的站姿。
func ready_show() -> void:
	super()
	_height = STICK_GROUND_OFFSET
	_sample_spring(_spring_last_frame)

## 掉头时立即卸掉跳杆，避免无头僵尸继续弹跳。
func ready_norm_signal_connect() -> void:
	super()
	hp_stage_change_component.signal_hp_stage_change.connect(_on_hp_stage_changed)

## [param delta] 是本帧的游戏秒数，应用寒冷、黄油和升阶速度倍率。
func _process(delta: float) -> void:
	if is_show or is_death:
		return
	# elapsed 是角色速度修正后的时间，停顿状态下为零。
	var elapsed: float = delta * move_component.curr_speed_product
	if not is_pogo:
		_update_disarmed_recovery(elapsed)
		return
	if move_component.is_forced_airborne() or not phase_allows_attack():
		# 抛飞或迷雾接管原生移动后，废弃旧跨越起点，恢复时不得补算其间位移或伤害。
		if _bounce_elapsed != 0.0 or _bounce != Bounce.Travel or _height != STICK_GROUND_OFFSET:
			_reset_bounce()
		return
	if is_zombie_mode and global_position.x < eat_brain_glo_pos_x_in_zombie_mode:
		loss_iron_item()
		return
	if elapsed <= 0.0:
		return

	# 上一帧和本帧的弹跳时间，用来处理一次性的压缩、音效及水平移动。
	var before: float = _bounce_elapsed
	_bounce_elapsed = minf(before + elapsed, BOUNCE_SECONDS)
	if before < SPRING_SOUND_SECONDS and _bounce_elapsed >= SPRING_SOUND_SECONDS:
		SoundManager.play_character_SFX(&"pogo_zombie")
	if _bounce == Bounce.Vault:
		# 高坚果被铲除或死亡时解除阻挡。新进入检测区的高坚果同样有效。
		var blocked: bool = (
			is_instance_valid(_blocking_nut)
			and not _blocking_nut.is_death
			and not _blocking_nut.is_queued_for_deletion()
			and _bounce_elapsed >= BONK_SECONDS
		)
		# 撞击帧最多走到预定撞击时刻，避免低帧率下穿过高坚果。
		var travel_end: float = maxf(before, minf(_bounce_elapsed, BONK_SECONDS)) if blocked else _bounce_elapsed
		var move_x: float = _vault_distance * (travel_end - before) / BOUNCE_SECONDS # 本帧跨越位移。
		position.x += move_x
		move_component.move_y_correct(-move_x)
		if blocked:
			_update_bounce_visual()
			SoundManager.play_other_SFX(&"bonk")
			_drop_broken_stick()
			loss_iron_item()
			return

	if _bounce_elapsed >= BOUNCE_SECONDS:
		_update_bounce_visual() # 先呈现真实触地，再发出落地事件。
		_finish_bounce()
		if is_death or not is_pogo:
			return
	_update_bounce_visual()
	# 持杆弹跳有自己的动作时钟，不属于普通 JumpComponent。
	if not move_component.is_forced_airborne() and _height > STICK_GROUND_OFFSET + 1.0:
		UmbrellaRepulsion.intercept_air(self)

## 保护伞接管水平抛飞；保留跳杆身份，撤销旧越障轨迹，不叠写本体位置。
func redirect_umbrella(distance: float) -> bool:
	if not is_pogo or is_death or not move_component.apply_forced_displacement(Vector2(distance,0),0.45,85.0):
		return false
	_reset_bounce()
	return true

## 取消原生跨越并将持杆姿势归到下一跳的地面起点；不伪造落地或跨越伤害。
func _reset_bounce() -> void:
	_bounce = Bounce.Travel
	_bounce_elapsed = 0.0
	_vault_distance = 0.0
	_blocking_nut = null
	move_component.update_only_move_speed()
	_update_bounce_visual()

## 完成一跳后按当前植物位置决定下一跳，原地蓄跳仅需一次。
func _finish_bounce() -> void:
	if _bounce == Bounce.Vault:
		signal_big_jump_landed.emit(_vault_start_x, global_position.x)
	pogo_landed.emit()
	if not move_component.is_forced_airborne():
		UmbrellaRepulsion.clear_air(self)
	if is_death or not is_pogo:
		return # 落地监听者可以同步卸杆或结束角色，不再启动下一跳。
	_bounce_elapsed = 0.0
	# target 是检测区内离僵尸最近的同行植物，已越过的植物不再参与。
	var target: Character000Base
	if not move_component.is_fleeing():
		# enemy 是前方检测区内可交互的存活角色。
		for enemy: Character000Base in detect_component_pogo.get_all_enemy_can_be_attacked():
			if (
				(enemy is Plant000Base or enemy is Zombie000Base)
				and Relations.can_target(self, enemy)
				and (enemy.global_position.x - global_position.x) * direction_x_root <= 0.0
				and (target == null or (enemy.global_position.x - target.global_position.x) * direction_x_root > 0.0)
			):
				target = enemy
	if target == null:
		_bounce = Bounce.Travel
		move_component.update_only_move_speed()
	elif _bounce == Bounce.Windup:
		_start_vault(target)
	else:
		_bounce = Bounce.Windup
		move_component.update_only_move_speed(0.0)

## [param target] 是本次要越过的植物，以其世界坐标决定普通落点。
func _start_vault(target: Character000Base) -> void:
	_bounce = Bounce.Vault
	_vault_start_x = global_position.x
	_vault_distance = target.global_position.x - VAULT_CLEARANCE * absf(global_scale.x) * direction_x_root - _vault_start_x
	_blocking_nut = target as Plant024TallNut
	if big_jump_cells > 0 and is_instance_valid(Global.main_game):
		# 以当前位置最近的种植格计算对应地图的列距。
		var cell: PlantCell = Global.main_game.board.nearest_cell(global_position, lane)
		if cell != null:
			_vault_distance = -Global.main_game.board.local_pitch(cell).x * float(big_jump_cells) * direction_x_root

## 按初代的曲线改变高度，并在每次触地时采样跳杆压缩动作。
func _update_bounce_visual() -> void:
	# height 是当前阶段的最高点，按本项目美术的 0.8 倍比例折算。
	var height: float = 32.0
	match _bounce:
		Bounce.Windup:
			height = 40.0
		Bounce.Vault:
			height = 72.0
	# phase 是三角形弹跳曲线，再用反二次曲线在顶点放慢。
	var phase: float = 1.0 - absf(2.0 * _bounce_elapsed / BOUNCE_SECONDS - 1.0)
	_height = STICK_GROUND_OFFSET + height * phase * (2.0 - phase)
	# 压缩与腾空读取同一周期；跨落地零点时保持上一跳压缩连续，出生错相也不再错帧。
	var spring_elapsed: float = fposmod(_bounce_elapsed - SPRING_START_SECONDS, BOUNCE_SECONDS)
	_sample_spring(minf(spring_elapsed * SPRING_ANIM_RATE, _spring_last_frame))

## 采样 [param pose_time] 所对应的真实弹簧姿势，而不是播放结束事件。
func _sample_spring(pose_time: float) -> void:
	_animation_tree.set("parameters/StateMachine/PogoPose/Seek/seek_request", pose_time)

## 合成动画原点和弹跳抬升；任一输入变化时立即刷新美术，脚点、受击框和影子仍在地面。
func _apply_bounce_pose() -> void:
	if is_instance_valid(body_correct):
		body_correct.position = pogo_pose_origin + Vector2.UP * _height

## [param plant] 是阻跳范围内的高坚果，仅在本次跨越时记录。
func jump_be_stop(plant: Plant000Base) -> void:
	if is_pogo and _bounce == Bounce.Vault and Relations.can_target(self, plant) and plant.global_position.x <= global_position.x:
		_blocking_nut = plant as Plant024TallNut

## 复制当前跳杆零件作为撞击掉落物，主动画立即切换为步行。
func _drop_broken_stick() -> void:
	# 掉落物独立于僵尸的身体和动画树。
	var stick: Node2D = iron_node.duplicate(0) as Node2D
	get_parent().add_child(stick)
	stick.global_transform = iron_node.global_transform
	stick.show()
	# 补间将跳杆翻落至地面，然后淡出。
	var drop: Tween = stick.create_tween()
	drop.set_parallel().tween_property(stick, ^"global_position:y", global_position.y, 0.25)
	drop.tween_property(stick, ^"rotation", stick.rotation - 1.4, 0.25)
	drop.chain().tween_property(stick, ^"modulate:a", 0.0, 0.25)
	drop.chain().tween_callback(stick.queue_free)

## 卸掉跳杆并恢复行走、啃食及土豆雷的正常判定。
func loss_iron_item() -> void:
	if not is_pogo:
		return
	super()
	is_pogo = false
	$Body/BodyCorrect/Stick1.hide()
	$Body/BodyCorrect/Stick2.hide()
	$Body/BodyCorrect/Hand3.hide()
	detect_component_pogo.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	if not is_death:
		_recovering_stick = true
		move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsAnimGap)
		move_component.update_move_mode(MoveComponent.E_MoveMode.Ground)
		move_component.update_only_move_speed()

## [param elapsed] 为有效动作秒数；落地和持杆混合均结束后才交还脚点及啃食。
func _update_disarmed_recovery(elapsed: float) -> void:
	if not _recovering_stick:
		return
	_height = move_toward(_height, 0.0, elapsed * 200.0)
	if _height > 0.0 or _pose_playback.get_current_node() != &"Zombie_pogo_walk" \
			or _pose_playback.get_fading_from_node() != &"" or move_component.is_forced_airborne():
		return
	_recovering_stick = false
	move_component.update_previous_ground_global_x()
	move_component.update_move_factor(false, MoveComponent.E_MoveFactor.IsAnimGap)
	attack_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)

## [param stage] 为身体受损阶段，1 表示掉头。
func _on_hp_stage_changed(stage: int) -> void:
	if stage == 1:
		loss_iron_item()

## 死亡时终止跳跃，并在地面播放死亡动作。
func character_death() -> void:
	super()
	loss_iron_item()
	_recovering_stick = false
	_height = 0.0

## 持杆期间仅允许寒冷减速，落地后恢复完全冻结资格。
func can_cold_freeze() -> bool:
	return not is_pogo and super()

## 持杆时只受减速，落地后仍可正常承受原生冻伤。
func accepts_freeze_damage() -> bool:
	return not is_pogo and super()

## 成功登记黄油后才中断弹跳，贴图由公共入口按落地后的头部位置放置。
func on_butter_control() -> void:
	if is_pogo:
		_reset_bounce()

## 恐惧合成朝向后终止已锁定的向前跨越，改用普通移动真正向反方向逃跑。
func refresh_flee_direction() -> void:
	super()
	if is_pogo and is_instance_valid(move_component) and move_component.is_fleeing():
		_bounce = Bounce.Travel
		_blocking_nut = null
		move_component.update_only_move_speed()

## 被魅惑后掉头弹跳，终止已经锁定的跨越路线。
func _on_hypnotized() -> void:
	super()
	if is_pogo:
		_bounce = Bounce.Travel
		_blocking_nut = null
		move_component.update_only_move_speed()
