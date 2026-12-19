## 独轮车僵尸。直线蹬车、压身、腾空和失衡分拍；沿用跳跳的真实越障、反弹和落地通知。
extends Zombie019Pogo

## 跟随原生 Body 的原画层。
const PlayerCels := preload("res://scripts/character/zombie/carnival/performer.gd")
## 单轮也可作为独立道具被吸走。
const Props := preload("res://scripts/character/zombie/carnival/trinkets.gd")
## 六行原画。最后两行为起跳和险些摔倒。
var _ink := load("res://assets/adventure/carnival/rush/coaster.webp") as Texture2D
## 车铃、棘轮与擦过耳边的破风声。
const RING := preload("res://assets/adventure/carnival/rush/pedal.ogg")
## 落地时轮胎在木地板上来回蹭两下。
const SKID := preload("res://assets/adventure/carnival/rush/skid.ogg")
## 连跳只缩短准备和腾空，保留完整的动作秒供玩家反击。
const RECOVERY := 0.48
## 扭转方向的蹬踏表，以红鞋的位置为准。
const PEDAL := [0,1,3,4,5,6,7,2]
## 失衡剖成四个形状，前栽时允许下盘微微向右滑。
const SWAY := [20,21,21,22,22,23,23]
## 步行时轮替的四个姿势。
const FOOT := [8,8,9,9,8,8,11,9]
## 徒步咀嚼。
const BITE := [8,9,10,10,11,11]
## 实际落地后剩余的失衡动作秒。
var _stumble := 0.0
## 以 1.65 个平骑动作秒为连跳间隔，跨过空道后重新从基础速度起跳。
var _grace := 0.0
## 已完成的连续越障次数，上限三次。
var _chain := 0
## 低频读取原生重叠列表，避免每帧尝试搜索。
var _probe := 0.0
## 一场动作的细节使用同一张道具页。
var _trinkets := load(Props.ATLAS_PATH) as Texture2D

## 原生出生和预览都能看到整辆车。失去时磁力菇复制的是独轮。
func _ready() -> void:
	super()
	big_jump_cells = 2
	var paper := PlayerCels.new() # 长身形以车轮触点对齐棋盘。
	paper.dress(self,_ink,155.0)
	Props.dress(iron_node,1,53.0)

## 跳跳原随机弹跳时间不能让骑手跳过第一次压身。
func ready_norm() -> void:
	super()
	_bounce_elapsed = 0.0
	_height = STICK_GROUND_OFFSET

## 每次完整越过两格才加速，不叠加到步行、寒冷和落地僵直。
func _tempo() -> float:
	return 1.0 + 0.25 * _chain

## 使用贴近轮前沿的现有探测区，按行进方向选最近的可越过目标。魅惑后向右判断。
func _ahead() -> Character000Base:
	var first: Character000Base # 离车轮最近的前方躯体。
	for enemy: Character000Base in detect_component_pogo.get_all_enemy_can_be_attacked(): # 保留原生低矮和隐匿过滤。
		if not (enemy is Plant000Base or enemy is Zombie000Base) or not Relations.can_target(self,enemy):
			continue
		if (enemy.global_position.x-global_position.x)*direction_x_root > 0.0:
			continue
		if first == null or (enemy.global_position.x-first.global_position.x)*direction_x_root > 0.0:
			first = enemy
	return first

## [param delta] 为游戏秒。只在平骑时找目标。派生动作继承强制位移、雨伞、黄油与高坚果打断。
func _process(delta: float) -> void:
	if is_show or is_death:
		return
	if not is_pogo:
		super(delta)
		return
	if is_zombie_mode and global_position.x < eat_brain_glo_pos_x_in_zombie_mode:
		loss_iron_item()
		return
	if move_component.is_forced_airborne() or move_component.is_fleeing() or not phase_allows_attack():
		if _bounce != Bounce.Travel or _stumble > 0:
			_reset_bounce()
		return
	var dt := delta * move_component.curr_speed_product # 冰减速和受控动作时间使用原生倍率。
	if dt <= 0 or is_action_suspended():
		return
	if _bounce == Bounce.Vault:
		super(delta*_tempo())
		queue_redraw()
		return
	if _stumble > 0:
		_stumble = maxf(0.0,_stumble-dt)
		queue_redraw()
		if _stumble <= 0:
			move_component.update_only_move_speed()
			_probe = 0.0
		return
	if _bounce == Bounce.Windup:
		_bounce_elapsed += dt*_tempo()
		if _bounce_elapsed >= .32:
			var target := _ahead() # 在脚离地前复查，临时铲除能骗掉一次起跳。
			if target == null:
				_reset_bounce()
				return
			_bounce_elapsed = 0.0
			_start_vault(target)
			queue_redraw()
			SoundManager.play_world_sfx(RING,self,global_position,-7.0,1.0+.07*_chain,&"unicycle",true,1)
		return
	_grace = maxf(_grace-dt,0.0)
	if _grace <= 0:
		_chain = 0
	_probe -= dt
	if _probe <= 0:
		_probe = 0.075
		if _ahead() != null:
			_bounce = Bounce.Windup
			_bounce_elapsed = 0.0
			move_component.update_only_move_speed(0.0)

## 脚点用原生格距，轮子以抛物线离地。只在真正离开地面后切换跳跃判定。
func _update_bounce_visual() -> void:
	if _bounce == Bounce.Vault:
		var u := clampf(_bounce_elapsed/BOUNCE_SECONDS,0.0,1.0) # 轨迹时间与水平位移共享进度。
		_height = STICK_GROUND_OFFSET + 428.0*u*(1.0-u)
		if u > 0.09 and u < 0.91 and curr_be_attack_status == E_BeAttackStatusZombie.IsNorm:
			curr_be_attack_status = E_BeAttackStatusZombie.IsJump
	else:
		_height = STICK_GROUND_OFFSET
	if _height <= STICK_GROUND_OFFSET + 1 and curr_be_attack_status == E_BeAttackStatusZombie.IsJump:
		curr_be_attack_status = E_BeAttackStatusZombie.IsNorm

## 完成真实越障后触发一次落地。冻结在落地帧期间不会提前连跳。
func _finish_bounce() -> void:
	_bounce = Bounce.Travel
	_bounce_elapsed = 0.0
	_blocking_nut = null
	_update_bounce_visual()
	_chain = mini(_chain+1,3)
	_grace = 1.65
	_stumble = RECOVERY
	move_component.update_only_move_speed(0.0)
	SoundManager.play_world_sfx(SKID,self,global_position,-6.0,1.0+.05*_chain,&"unicycle_stop",true,2)
	signal_big_jump_landed.emit(_vault_start_x,global_position.x)
	pogo_landed.emit()
	($Body/Footlights as PlayerCels).thump.emit(global_position,.27)
	if not move_component.is_forced_airborne():
		UmbrellaRepulsion.clear_air(self)

## 受强制位移时立即收轮。飞行解除由原生组件控制。
func _reset_bounce() -> void:
	_chain = 0
	_grace = 0.0
	_stumble = 0.0
	queue_redraw()
	super()

## 恐惧反转朝向时结束原方向失衡。
func refresh_flee_direction() -> void:
	super()
	if is_pogo and is_instance_valid(move_component) and move_component.is_fleeing():
		_reset_bounce()

## 魅惑不能把上一跳的连跳速度传给新的阵营。
func _on_hypnotized() -> void:
	super()
	if is_pogo:
		_reset_bounce()

## 撞上高坚果时独轮自己向前滚掉，保留原生失去铁器判定。
func _drop_broken_stick() -> void:
	($Body/Footlights as PlayerCels).stumble(&"spoke")
	var wheel := Props.prop(1,53.0) # 单独掉轮，原来的骑手在当前位置着地。
	get_parent().add_child(wheel)
	wheel.global_position = global_position - Vector2(0,26+_height)
	var fall := wheel.create_tween() # 绑定道具，退场清理时一起终止。
	fall.set_parallel()
	fall.tween_property(wheel,^"global_position:x",global_position.x-58.0*direction_x_root,.46)
	fall.tween_property(wheel,^"global_position:y",global_position.y-23.0,.27).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	fall.tween_property(wheel,^"rotation",-2.6*direction_x_root,.46)
	fall.tween_property(wheel,^"modulate:a",0.0,.20).set_delay(.26)
	fall.chain().tween_callback(wheel.queue_free)

## 空中被吸走铁轮后改回步行啃咬，运动余量由跳跳的卸装恢复逻辑接管。
func loss_iron_item() -> void:
	if curr_be_attack_status == E_BeAttackStatusZombie.IsJump:
		curr_be_attack_status = E_BeAttackStatusZombie.IsNorm
	_stumble = 0.0
	_bounce = Bounce.Travel
	_blocking_nut = null
	queue_redraw()
	super()

## 轮上飞越时，落点保留一颗星。触地只激起一次扁环，不在半空拖出跨行的连线。
func _draw() -> void:
	if not is_pogo or is_death or is_show:
		return
	if _bounce == Bounce.Vault:
		var u := _bounce_elapsed/BOUNCE_SECONDS # 真实水平进度。
		var at := to_local(Vector2(_vault_start_x+_vault_distance,global_position.y)) # 此时棋盘上投影的落点。
		var size := 20.0 + 6.0*u # 预告向上抬一小段防止埋入边缘。
		draw_texture_rect_region(_trinkets,Rect2(at-Vector2(size*.5,size),Vector2.ONE*size),Rect2(528,0,176,176))
	elif _stumble > RECOVERY-.19:
		var t := (RECOVERY-_stumble)/.19 # 轮胎接地膨胀冲击。
		draw_set_transform(Vector2.ZERO,0.0,Vector2(1.0,.30))
		draw_arc(Vector2.ZERO,18.0+29.0*t,.1,TAU-.1,24,Color(1.0,.84,.32,1.0-t),3.3,true)
		draw_set_transform(Vector2.ZERO)

## [param paper] 显示实际起落时刻对应的画，[param _dt] 为原画层已累计的动作秒。
func carnival_pose(paper: PlayerCels, _dt: float) -> void:
	if is_show:
		paper.pose(0)
	elif not is_pogo:
		if _recovering_stick:
			paper.pose(11,Vector2.UP*_height)
		elif is_attack:
			paper.pose(BITE[paper.exposure(.62,BITE.size())])
		else:
			paper.pose(FOOT[paper.exposure(.88,FOOT.size())])
	elif _stumble > 0.0:
		var i: int = SWAY[clampi(int((1.0-_stumble/RECOVERY)*SWAY.size()),0,SWAY.size()-1)] # 脚轮中心和画幅中心不一定重合。
		var x := -34.0 if i == 21 else (3.0 if i == 22 else 0.0) # 把打滑控制在轮胎半径内。
		paper.pose(i,Vector2(x,0))
	elif _bounce == Bounce.Vault:
		var u := _bounce_elapsed/BOUNCE_SECONDS # 在最高点持住劈叉姿势。
		paper.pose(17 if u<.24 else (18 if u<.69 else 19),Vector2.UP*(_height-STICK_GROUND_OFFSET))
	elif _bounce == Bounce.Windup:
		paper.pose(16 if _bounce_elapsed>.08 else 7)
	else:
		paper.pose(PEDAL[paper.exposure(.89,PEDAL.size())])
