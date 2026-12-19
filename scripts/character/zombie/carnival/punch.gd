## 人间大炮僵尸。炮车用原生二类装甲，炮手和发射后的小鬼都是真实战斗角色。
extends "res://scripts/character/zombie/zombie_007_screendoor.gd"

## 分格原画控制器。
const PlayerCels := preload("res://scripts/character/zombie/carnival/performer.gd")
## 轮轴、车身、纸星。
const Bandwagon := preload("res://scripts/character/zombie/carnival/bandwagon.gd")
## 落点靶，飞行时由小鬼接管。
const Footfall := preload("res://scripts/character/zombie/carnival/footfall.gd")
## 与大力士同一个搭档，普通投送没有铅球震伤。
const Penny := preload("res://scripts/character/zombie/carnival/penny.gd")
## 推车、口令、敬礼、徒步和倒地。
var _ink := load("res://assets/adventure/carnival/rush/punch.webp") as Texture2D
## 连响两下的发条。
const WIND := preload("res://assets/adventure/carnival/rush/wagon_wink.ogg")
## 彩纸破裂声。
const WHOOP := preload("res://assets/adventure/carnival/rush/spring_puff.ogg")
## 弹簧摔散的滑音。
const RIM := preload("res://assets/adventure/carnival/rush/sideseat.ogg")
## 每次行礼之间的游戏秒数。
const PERIOD := 15.0
## 第一次响铃的提前量。
const LEAD := 1.48
## 推行画序，脚步止于伸直的手臂。
const PUSH := [0,0,1,1,2,2,1]
## 车子仍能挡住正面子弹时为真。
var _cart := true
## 车体离开时是否已经交给磁力菇。
var _intact := false
## 剩余快速齐射次数，只能从生成前的节目入口赋值。
var _quick := 0
## 第几次从车厢里同时蹦出两个人。
var _misfire_at := 0
## 小鬼确实生成才计数。
var _shots := 0
## 从创建点推行前的世界横坐标。
var _start := 0.0
## 后场停车的世界横坐标，在棋盘以内召唤时取当前列。
var _stop := 0.0
## 推行进度，1 表示已经站稳。
var _entered := 0.0
## 距下次发射的剩余秒数。
var _due := PERIOD
## 行礼时锁定的真实目标格。
var _target: PlantCell
## 尚未发射时的瞄准圈。故障后该节点熄灭，临时作为银幕追焦的定位标。
@onready var _sight := Node2D.new()
## 故障时炮手原地起飞，到落地前仍属于旧行。
var _trip: ImpThrowPlan
## 炮手独立飞行时钟。
var _flight := 0.0
## 落地和车体被打掉两种硬直的剩余时间。
var _dizzy := 0.0
## 身体原画。
var _paper: PlayerCels
## 失去炮车后由本行回收残骸。
@onready var _wagon := Bandwagon.new()

## 仅在生成前由主持人点名召唤的车队使用，前两炮连续起发。
func encore() -> void:
	if not is_inside_tree():
		_quick = 2
		_due = .86

## 车在炮手之前，反面展示也能看清敬礼的手。
func _ready() -> void:
	super()
	_paper = PlayerCels.new()
	_paper.dress(self,_ink,140,16)
	body.add_child(_wagon)
	for old: Node in iron_node.get_children(): # 磁力蘑菇带走整辆车壳，隐藏旧铁门。
		if old is CanvasItem:
			(old as CanvasItem).hide()
	iron_node.add_child(Bandwagon.part(0,92))
	_sight.z_as_relative = false
	_sight.z_index = 274
	_sight.draw.connect(_draw_mark)
	_sight.hide()
	add_child(_sight)
	set_physics_process(not is_show)
	carnival_pose(_paper,0)

## 限制推行终点，技能在场内点名时就地停车，不向场外倒退。
func ready_norm() -> void:
	super()
	_misfire_at = randi_range(1,7)
	_start = global_position.x
	_stop = -INF
	for cell: PlantCell in Global.main_game.board.row_cells(lane): # 用实际种植区最后一列的脚点。
		_stop = maxf(_stop,cell.get_spawn_global_position().x)
	_stop = minf(_stop,_start) if is_finite(_stop) else _start
	if _stop<_start:
		begin_right_entry(_stop)
	else:
		_entered = 1.0
	(hp_component as HpComponentZombie).signal_armor2_death.connect(_wreck,CONNECT_ONE_SHOT)
	_lock(true)

## 推车不使用通用的场外加速。
func judge_battlefield_update_speed() -> void:
	pass

## 车体尚在时，遵循车辆的接触判定。
func is_vehicle() -> bool:
	return _cart

## 只有车主亲自上天时处于原生空中状态。
func is_native_airborne() -> bool:
	return _trip!=null

## 处理整车被磁力菇吸走的情况，保留原生卸甲回执。
func be_magnet_iron() -> void:
	_intact = true
	super()
	_intact = false

## 车轮遇到地刺直接报废，幸存者仍然要徒步前进。
func be_caltrop() -> void:
	if _cart and not is_death:
		(hp_component as HpComponentZombie).remove_magnetic_armor(false)

## [param locked] 在车毁、落地时只恢复此角色持有的两个行动标识。
func _lock(locked: bool) -> void:
	move_component.update_move_factor(locked,MoveComponent.E_MoveFactor.IsCharacter)
	attack_component.change_is_enabling(not locked,ComponentNormBase.E_IsEnableFactor.Character)

## 车毁时立即撤下未出手的瞄准圈。已经飞出的小鬼保留自己的计划。
func _wreck() -> void:
	if not _cart:
		return
	_cart = false
	_target = null
	_sight.hide()
	_wagon.spill(_intact)
	if not _intact and not is_death:
		SoundManager.play_world_sfx(RIM,self,global_position,-8.0,1.0,&"cart_spill",true,2)
	if _trip==null:
		_dizzy = .56

## [param delta] 是游戏秒。站定后才计时，失控时不吞掉行礼、发射或恢复时间。
func _physics_process(delta: float) -> void:
	if is_death or retiring_from_battle or is_queued_for_deletion():
		set_physics_process(false)
		return
	if is_action_suspended() or speed_factor_product()<=0.0 or move_component.has_lane_shift():
		return
	var dt := delta*action_rate() # 按游戏时间投送，时钟类效果只乘一次。
	if _trip!=null:
		_fly(dt)
	elif not _cart:
		_dizzy -= dt
		if _dizzy<=0.0:
			_lock(false)
			set_physics_process(false)
	elif _entered<1.0:
		_entered = minf(1.0,_entered+dt/(.32 if _quick>0 else 1.34))
		var at := lerpf(_start,_stop,1.0-pow(1.0-_entered,1.6)) # 快推、缓刹。
		var slope: MainGameSlope = Global.main_game.main_game_slope # 遵循坡面与当前行基准。
		if is_instance_valid(slope):
			move_y_zombie(slope.get_all_slope_y(at)-slope.get_all_slope_y(global_position.x))
		global_position.x = at
		move_component.update_previous_ground_global_x()
	else:
		_due -= dt
		if _due<=LEAD:
			_take_aim()
		if _due<=0.0:
			_salvo()

## 在本行中后部选点，优先照顾已有植物的格子。魅惑后改为把友方小鬼投送到最右两列。
func _take_aim() -> void:
	if not is_instance_valid(_target) or _target.combat_lane!=lane:
		var candidates: Array[PlantCell] = [] # 没有植物也照常执行。
		var occupied: Array[PlantCell] = [] # 同一格有多株不增加权重。
		var board: BoardRuntime = Global.main_game.board # 使用局内有效列。
		for cell: PlantCell in board.row_cells(lane): # 标准九列取第二到第六列。
			var col := cell.row_col.y # 这里从零计数。
			if is_hypno:
				if col<board.extent.y-2:
					continue
			elif col<1 or col>mini(5,board.extent.y-2):
				continue
			candidates.append(cell)
			if not is_hypno and cell.get_curr_plant_num()>0:
				occupied.append(cell)
		if candidates.is_empty():
			return
		_target = occupied.pick_random() if not occupied.is_empty() and randf()<.56 else candidates.pick_random()
		SoundManager.play_world_sfx(WIND,self,global_position,-7.0,1.53 if _quick>0 else 1.0,&"cart_roll",true,2)
	_sight.global_position = _target.get_spawn_global_position()
	_sight.show()
	_sight.queue_redraw()

## 飞行后半段由小鬼继续画同一个靶圈。
func _draw_mark() -> void:
	if is_instance_valid(_target):
		Footfall.warn(_sight,Vector2(0,-16),.54*_charge(),true)

## 从行礼到双手捂耳的动作进度，取值零到一。
func _charge() -> float:
	return clampf(1.0-_due/(1.0 if _quick>0 else LEAD),0.0,1.0)

## 用实物喇叭口 [param mouth] 和目标脚点 [param at] 生成一次性轨迹，与炮车寿命解耦。
func _plan(mouth: Vector2, at: Vector2) -> ImpThrowPlan:
	var plan := ImpThrowPlan.new() # 空中释放位置换算到同一行的脚点。
	var row: ZombieRow = Global.main_game.zombie_manager.all_zombie_rows[lane] # 挂入实际目标行。
	plan.spawn_position = Vector2(mouth.x,row.zombie_create_position.global_position.y)
	plan.release_position = mouth+Vector2(0,22)
	plan.landing_position = at
	plan.duration = clampf(.70+absf(at.x-mouth.x)*.00093,.91,1.28)
	plan.arc_lift = 414.0+minf(195,absf(at.x-mouth.x)*.32)
	return plan

## 出手时才登记真小鬼。失败一次不会消耗齐射次数，也不会立即重试刷满一行。
func _salvo() -> void:
	_sight.hide()
	_due += 1.0 if _quick>0 else PERIOD
	if not is_instance_valid(_target):
		return
	var plan := _plan(_wagon.mouth(),_target.get_spawn_global_position()) # 锁定落点，发射以后可被伞弹开。
	_target = null
	var manager: ZombieManager = Global.main_game.zombie_manager # 子代继承波次和掉落许可。
	var chilling: Timer = all_timer[E_TimerType.IceDecelerate] # 飞行期间保留原来的寒冷剩余秒数。
	var seconds := chilling.time_left if is_instance_valid(chilling) else 0.0 # 没有冰冻计时器就不附加状态。
	var args := { # 技能召唤的车队不会推进普通波次。
		E_ZInitAttr.CharacterInitType: E_CharacterInitType.IsNorm,
		E_ZInitAttr.Lane: lane,
		E_ZInitAttr.CurrWave: curr_wave,
		E_ZInitAttr.IsMiniZombie: is_mini_zombie,
		E_ZInitAttr.IsPotZombie: is_pot_zombie,
		E_ZInitAttr.ParticipatesNaturalRefresh: participates_natural_refresh,
		E_ZInitAttr.AllowsLootDrops: allows_loot_drops,
		E_ZInitAttr.StartsHypnotized: is_hypno,
	}
	var imp := manager.create_norm_zombie(CharacterRegistry.ZombieType.Z025Imp, # 沿用原生抛入和退场。
		manager.all_zombie_rows[lane],args,plan.spawn_position,Penny.prepare.bind(plan,seconds,false),inherited_child_modifier())
	if not is_instance_valid(imp) or is_death or not _cart:
		return
	_shots += 1
	if _quick>0:
		_quick -= 1
		if _quick==0:
			_due += PERIOD-1.0
	_wagon.shoot()
	_paper.thump.emit(plan.release_position,.51)
	SoundManager.play_world_sfx(WHOOP,self,global_position,-4.0,1.0,&"cart_pop",true,2)
	if _shots>=_misfire_at and _quick==0:
		# 保留同一炮手的血量与状态。小鬼的伞弹回计划不再改写炮手的飞行。
		_trip = _plan(global_position+Vector2(36,-55),plan.landing_position+Vector2(49*direction_x_root,0))
		_trip.arc_lift += 249
		_trip.duration = plan.duration+.32
		_flight = 0.0
		curr_be_attack_status = E_BeAttackStatusZombie.IsJump
		(hp_component as HpComponentZombie).remove_magnetic_armor(false)
		_sight.global_position = body.to_global(Vector2(33,-75))
		_paper.follow.emit(_sight)

## 炮手以 [param dt] 秒更新一次真身和碰撞。落座时向前台报告这次失手。
func _fly(dt: float) -> void:
	_flight = minf(_trip.duration,_flight+dt)
	var air := _trip.sample(_flight) # 只对脚点作水平平移，抬高由身体控制。
	var flying := move_component.apply_native_flight_displacement(Vector2(air.x-global_position.x,0)) # 中断时立即回到地面。
	if flying and _flight<_trip.duration:
		body.set_forced_lift(maxf(0,global_position.y-air.y))
		return
	_trip = null
	body.set_forced_lift(0)
	if curr_be_attack_status==E_BeAttackStatusZombie.IsJump:
		curr_be_attack_status = init_be_attack_status
	_dizzy = .89
	if flying:
		_paper.stumble(&"backfire",Vector2(13,-58))
		_paper.thump.emit(global_position,.49)
		Footfall.land(PackedVector2Array([global_position]),34)
		SoundManager.play_world_sfx(RIM,self,global_position,-6.0,.72,&"cart_ouch",true,2)

## 身体 [param paper] 独立于轮轴。用 [param dt] 推动车身回弹，角色重心顺着敬礼的方向落地。
func carnival_pose(paper: PlayerCels, dt: float) -> void:
	if _trip!=null:
		var u := _flight/_trip.duration # 起飞、翻跟头、空中敬礼、坐下。
		var cel := 8 if u<.27 else (9 if u<.46 else (10 if u<.88 else 11)) # 飞行轨迹不靠身体缩放。
		paper.pose(cel,Vector2(0,-17 if cel==10 else 0),-.09*sin(12*u))
		_sight.global_position = body.to_global([Vector2(-23,-82),Vector2(-14,-42),Vector2(-37,-43),Vector2(12,-56)][cel-8])
		return
	if not _cart:
		if _dizzy>0:
			var fall := _flight>0 # 空中失手要比原地拆车多一拍落座。
			paper.pose(11 if fall and _dizzy>.23 else 7,Vector2(0 if fall else 43*_dizzy/.56,0))
			if fall:
				_sight.global_position = body.to_global(Vector2(12,-56) if _dizzy>.23 else Vector2(-7,-77))
		else:
			paper.pose(14+paper.exposure(.49,2) if is_attack else 12+paper.exposure(.75,2))
		return
	var u := _charge() # 俯身捂耳前竖起食指。
	var hp := hp_component as HpComponentZombie # 本体共用生命条，车厢单独看二类防具。
	var dent := not is_show and hp.curr_hp_armor2*2<=hp.max_hp_armor2 # 图鉴固定显示满耐久的车。
	_wagon.roll(_start-global_position.x if not is_show else 0.0,u,dent,dt)
	var i := 3 # 停车敬礼。
	var x := 52.0 # 车把旁的站位。
	if not is_show and _entered<1.0:
		i = PUSH[paper.exposure(.56,PUSH.size())]
		x = [49.0,43.0,56.0][i]
	elif _wagon._recoil<.32:
		i = 6
		x += 15*sin(PI*_wagon._recoil/.32)
	elif u>0:
		i = 4 if u<.54 else 5
	elif not is_show and fmod(paper.clock,3.6)>.86:
		i = 1 if fmod(paper.clock,.98)>.35 else 0
		x = 44.0 if i==1 else 49.0
	paper.pose(i,Vector2(x,0))

## 换边时立即改投友方，撤销旧阵营的瞄准，保留车上已有的装填时长。
func _on_hypnotized() -> void:
	super()
	if _cart:
		_target = null
		_sight.hide()
		_due = maxf(_due,.83)
		_lock(true)

## 空中死亡没有落座回执，旧靶圈也不能留在地面。
func character_death() -> void:
	if _trip!=null:
		body.set_forced_lift(0)
		_trip = null
	_target = null
	_sight.hide()
	if _cart:
		_wagon.hide()
	set_physics_process(false)
	super()
