## 浮光水客。保留原生分件动画、碰撞、伤害、阵营和死亡，附加动作只控制自身划行与手中的物件。
extends Zombie001Norm

## [param kind] 指定触水物件，[param origin]、[param impulse] 是战场世界像素及其初速。观赏模型不会派发。
signal contact(kind: StringName, origin: Vector2, impulse: Vector2)

## 独立装束与动作骨架，图鉴、备战和实际战斗使用同一套分件。
const Rig := preload("res://scripts/character/zombie/sunlit_stream/rig.gd")
## 法定物种编号，任何变体或关卡都不靠场景名称识别。
const Species := CharacterRegistry.ZombieType
## 抛线、浮标下沉、收竿、出水与休息的肢体节拍。
enum Cast { WAIT, THROW, FLOAT, DIP, REEL, LIFT, REST }
## 本次抛竿每个动作的秒数，收竿实际距离由伸线量裁剪。
const SPANS := [1.55,.68,2.25,.89,.83,1.1,3.45]
## 一次收线最多把自己拉近的逻辑像素。移动全走原生组件，遇到目标马上改为啃食。
const PULL := 92.
## 仅在本行查找两格内随流移动的睡莲。
const REACH := 183.
## 第一把荷叶伞可挡四颗普通豌豆。
const UMBRELLA_HP := 80
## 场景从本局降雨强度写入，晴天归零。
var rain := 0.
## 原生身体入树时才创建附加骨架。树外整理动画的临时样本不分配无父节点的装备。
@onready var costume := Rig.new()
## 只负责钓获、帽檐和摆幅，不消耗出怪随机数。
var dice := RandomNumberGenerator.new()
## 活动时间随冰冻和减速变化。
var age := .0
## 当前抛竿阶段及该阶段内已经过去的秒数。
var cast := Cast.WAIT
## 竿梢到达上一个关键位置后的时间。
var cast_time := .0
## 钩住的叶子只观察、不挪动、不受额外伤害。
var hook: Plant000DownBase
## 漂的位置保留在世界空间，避免收线时浮漂跟着人跑。
var float_pin := Vector2.ZERO
## 使用战场已存好的稳定引用，漂流换列只移动格子，不反复复制棋盘。
var rows: Array[Array] = []
## 撑伞者每 0.12 行动秒观察一次，贴到植物时立即举盾。
var check_at := .0
## 本轮是否有意外钓获，空值为正常滑行。
var catch_kind: StringName = &""
## 收竿的计划行程，实际啃食、击退和换行可随时截断。
var travel := .0
## 自上次起篙以来的时间。
var stroke := .0
## 荷叶、竹筏和玻璃罐损坏后不再恢复。
var broken := false
## 荷叶伞从伞顶落到身前的动画进度，0–1。
var shield := .0
## 伞叶积水的比例，撑开挡豆以后停止接雨。
var fill := .0
## 淋湿或萤火散去后发愣的剩余秒数。
var wonder := .0
## 萤火罐已经受到的独立有效命中数。
var strikes := 0
## 捕虫网下一轮扬起的时刻，按本体行动秒计算。
var chase_at := 3.8
## 真实交战与图鉴、选卡分开计时。
var live := false
## 断头与角色死亡可能间隔数秒。道具只在第一次离手时交给水流。
var released := false
## 盔甲容量与破裂信号均交给角色血量组件。
@onready var health := hp_component as HpComponentZombie

## 每个水客有自己的装备。抓取正式骨架的身体变换后再装配，展示敌人不连接战斗信号。
func _ready() -> void:
	super()
	dice.randomize()
	live = character_init_type==E_CharacterInitType.IsNorm
	costume.mount(self)
	if not live:
		return
	# 竹筏的三段裂纹由分件骨架按剩余值连续绘制，不另替换本体纹理。
	if zombie_type==Species.Z068Punter:
		hp_stage_change_component.body_change_armor1.resize(hp_stage_change_component.boundary_value_hp_armor1.size())
	if zombie_type in [Species.Z068Punter,Species.Z069LotusImp]:
		health.signal_armor1_death.connect(_unfasten)
	if zombie_type==Species.Z070FireflyCatcher:
		health.received_attack.connect(_hit_jar)
		chase_at = dice.randf_range(2.5,4.2)
	hp_stage_change_component.signal_hp_stage_change.connect(_injured)
	signal_character_death.connect(_leave,CONNECT_ONE_SHOT)
	# 速度模式遵守移动组件的攻击锁、场外加速、冰冻、击退和倒转方向，不直接挪动全局坐标。
	move_component.update_move_mode(MoveComponent.E_MoveMode.Speed)

## [param delta] 是游戏时间。受控时不蓄积下一次冲刺，展示模型只呼吸和摆动。
func _process(delta: float) -> void:
	if is_death or retiring_from_battle or is_queued_for_deletion():
		return
	if not live:
		age += delta
		costume.pose(self,delta)
		return
	var step := delta*maxf(.0,move_component.curr_speed_product) # 统一以角色实际动作时钟计算秒数。
	if is_hard_controlled() or move_component.is_forced_moving() or curr_be_attack_status==E_BeAttackStatusZombie.IsDraggedUnder:
		step = .0
	var pace := 1. # 仅影响自身移动，不改变攻击频率和外部减速来源。
	age += step
	if step>.0 and is_swimming:
		wonder = maxf(.0,wonder-step)
		match zombie_type:
			Species.Z067Angler:
				pace = _fish(step)
			Species.Z068Punter:
				pace = _punt(step)
			Species.Z069LotusImp:
				pace = _umbrella(step)
			Species.Z070FireflyCatcher:
				pace = _catch_light()
			Species.Z071BottleDrifter:
				pace = .79+.11*sin(age*2.08)
		if wonder>.0:
			pace = .0
	if is_hard_controlled() or is_attack:
		pace = 1.
	if not is_equal_approx(move_component.curr_speed_move,pace):
		move_component.update_only_move_speed(pace)
	costume.pose(self,step)

## [param distance] 为面前的最远距离。只读当前行的真实承托，格子回收或催眠后不再引用原目标。
func _nearest_pad(distance: float) -> Plant000DownBase:
	if is_hypno or not is_instance_valid(Global.main_game) or Global.main_game.board==null:
		return null
	if rows.is_empty():
		rows = Global.main_game.board.logical_rows()
	if lane<0 or lane>=rows.size():
		return null
	var nearest: Plant000DownBase # 只在本次落钩或检查防御时使用。
	for cell: PlantCell in rows[lane]: # 一行最多十三格，收竿期间不扫描。
		var leaf := cell.get_support_plant() # 已经随流出画的格子没有承托。
		if not is_instance_valid(leaf) or leaf.is_death or leaf.plant_type!=CharacterRegistry.PlantType.P017LilyPad:
			continue
		var dx := global_position.x-leaf.global_position.x # 上游方向为正。
		if dx>5. and dx<=distance:
			distance = dx
			nearest = leaf
	return nearest

## 返回 [param step] 秒后应使用的移动倍率。正常收线约一格，勾到叶子只滑到它面前。
func _fish(step: float) -> float:
	if is_attack or not move_component.is_move or is_hypno:
		hook = null
		cast = Cast.WAIT
		cast_time = .0
		catch_kind = &""
		return 1.
	cast_time += step
	if cast_time>=SPANS[cast]:
		cast_time -= SPANS[cast]
		cast = (cast+1)%SPANS.size() as Cast
		match cast:
			Cast.THROW:
				hook = _nearest_pad(REACH)
				float_pin = _tip_target()
			Cast.FLOAT:
				_touch(&"bob",float_pin)
			Cast.DIP:
				_touch(&"bob",float_pin)
			Cast.REEL:
				travel = PULL
				if _holding():
					travel = clampf(global_position.x-float_pin.x-29.,.0,REACH-29.)
				else:
					var draw := dice.randf() # 几次收竿才有一次意外钓获。
					catch_kind = &"shoe" if draw<.094 else (&"fry" if draw<.23 else &"")
				_touch(&"yank",float_pin)
			Cast.LIFT:
				hook = null
			Cast.REST:
				if catch_kind!=&"":
					_touch(catch_kind,costume.point(&"bobber"),Vector2(-32.,-65.))
				catch_kind = &""
	if cast in [Cast.THROW,Cast.FLOAT,Cast.DIP,Cast.REEL] and _holding():
		float_pin = hook.global_position-Vector2(.0,8.)
	if cast==Cast.DIP and cast_time-step<.48 and cast_time>=.48:
		_touch(&"bob",float_pin)
	if cast==Cast.REEL:
		var phase := clampf(cast_time/SPANS[cast],.0,1.) # 正弦速度积分等于真实计划距离。
		return travel*PI*sin(phase*PI)/(2.*SPANS[cast]*move_component.ori_speed)
	if cast==Cast.LIFT and catch_kind!=&"":
		return .0
	return .39 if cast in [Cast.DIP,Cast.FLOAT] else .78

## 断线、叶子消失和换行即时生效，不凭过期的物理格子位置跨行钓取。
func _holding() -> bool:
	return is_instance_valid(hook) and not hook.is_death and hook.is_inside_tree() and hook.lane==lane and not is_hypno

## 没有可钓的睡莲时，让浮标落在前方水面。
func _tip_target() -> Vector2:
	return hook.global_position-Vector2(0.,8.) if _holding() else shadow.global_position-Vector2(REACH,0.)

## [param step] 推进竹篙节拍。落篙点与骨架末端共用同一位置，滑行后有一小段顺流回漂。
func _punt(step: float) -> float:
	if broken or is_attack or not move_component.is_move:
		return 1.
	stroke = fposmod(stroke+step,3.78)
	if stroke-step<.54 and stroke>=.54:
		_touch(&"pole",costume.point(&"pole"))
	if stroke-step<1.63 and stroke>=1.63:
		_touch(&"lift",costume.point(&"pole"))
	if stroke<.54:
		return .19
	if stroke<1.63:
		return .19+3.22*sin(PI*(stroke-.54)/1.09)
	if stroke<2.77:
		return 1.39*(1.-smoothstep(1.63,2.77,stroke))
	return -.32*sin(PI*(stroke-2.77)/1.01)

## [param step] 推进积水与举盾。只授予一次独立护甲，防止反复接近、离开同一株植物刷盾。
func _umbrella(step: float) -> float:
	if broken:
		return 1.62
	var near := shield>.0 or is_attack # 已撑起的伞不再搜索目标。
	if not near and age>=check_at:
		check_at = age+.12
		near = _nearest_pad(115.)!=null
	if near:
		var before := shield # 叶缘真正挡在身前才加入伤害结算。
		shield = minf(1.,shield+step*2.93)
		if before<.69 and shield>=.69:
			health.max_hp_armor1 = UMBRELLA_HP
			health.curr_hp_armor1 = UMBRELLA_HP
			health.armor_1_control.visible = true
			_touch(&"brace",shadow.global_position)
		return 1.11
	fill = clampf(fill+step*(rain*.41-.037),0.,1.)
	if fill>=1.:
		broken = true
		wonder = 1.6
		_touch(&"wash",costume.point(&"parasol"))
	return 1.43

## 入夜每隔数秒追一只萤火，停顿期间的光点沿真实网口移动。
func _catch_light() -> float:
	if broken:
		return .98
	if age>chase_at+1.04:
		chase_at = age+dice.randf_range(5.8,8.2)
	return .0 if age>=chase_at else .92

## [param raw] 跳过零伤害通知。罐子碎一次，三次命中与死亡不能重复释放萤火。
func _hit_jar(raw: int) -> void:
	if raw<=0 or broken or is_death:
		return
	strikes += 1
	if strikes>=3:
		_free_lights()

## 只释放一次携带的光，存活时停步看两秒。
func _free_lights() -> void:
	if broken:
		return
	broken = true
	wonder = 2.
	_touch(&"flies",costume.point(&"jar"))

## 防具耗尽时掉落独立竹节或破叶，血量、攻击目标、波次和僵尸身份保持不变。
func _unfasten() -> void:
	if broken or not live:
		return
	broken = true
	if zombie_type==Species.Z068Punter:
		_touch(&"raft",shadow.global_position)
		_touch(&"bamboo_hat",costume.point(&"hat"),Vector2(21.,-69.))
		_touch(&"shaft",costume.point(&"shaft"),Vector2(-17.,-27.))
		wonder = .54
	else:
		_touch(&"torn",costume.point(&"parasol"),Vector2(-33.,-34.))

## 只投递到当前关卡，脱离原生回收、失败清场和图鉴时不再生成漂浮物。
func _touch(kind: StringName, origin: Vector2, impulse := Vector2.ZERO) -> void:
	if live and not retiring_from_battle and contact.has_connections():
		contact.emit(kind,origin,impulse)

## [param stage] 为原生躯干的受伤阶段下标。断头的同帧松手，让帽子从尚未隐藏的头顶落下。
func _injured(stage: int) -> void:
	if stage==hp_stage_change_component.boundary_value_hp.size()-1:
		_leave()

## 无断头的致命伤害直接走死亡信号。落物只出现一次，原角色仍走水中断肢和死亡。
func _leave() -> void:
	if not live or retiring_from_battle or released:
		return
	released = true
	move_component.update_only_move_speed(1.)
	match zombie_type:
		Species.Z067Angler:
			_touch(&"sun_hat",costume.point(&"hat"),Vector2(18.,-49.))
			_touch(&"float",float_pin if cast in [Cast.FLOAT,Cast.DIP] else costume.point(&"bobber"))
		Species.Z068Punter,Species.Z069LotusImp:
			_unfasten()
		Species.Z070FireflyCatcher:
			_free_lights()
		Species.Z071BottleDrifter:
			_touch(&"cap",costume.point(&"hat"),Vector2(26.,-58.))
			_touch(&"bottle",costume.point(&"bottle"),Vector2(-16.,-39.))
	costume.release()
	set_process(false)
