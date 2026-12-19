## 战壕步兵的行军、瞄准、冲锋、伏倒与遗体共用骨架和光照。索敌、碰撞、阵营、击杀归属都留在原生僵尸上。
extends Node2D

## 从左到右为刺刀兵、步枪兵、重机枪、爆破手、军官、电台、装甲车和喷火兵。
enum Job { LINE, RIFLE, MG, PACK, OFFICER, RADIO, ARMOR, FLAME }
## 有明确开始和中断条件的动作。
enum Act { WALK, AIM, BURST, CALL, RUSH, DOWN, FALL, THROW, BURN, DROP }
## 战斗原生坐标与实时投影之间的接口。
const Cast := preload("res://scripts/adventure/haze/cast.gd")
## 车组座舱与独立射手的投影接口。
const Carrier := preload("res://scripts/adventure/haze/carrier.gd")
## 地面、预演共用的活动骨架。
const Rig := preload("res://scripts/adventure/haze/rig.gd")
## 弹震与跌落用的关节约束。
const Collapse := preload("res://scripts/adventure/haze/collapse.gd")
## 在倒地后仍保留冲锋惯性。
var forward := false
## 仅存活、展示时有效的原生载体。
var host: Zombie000Base
## 爆炸负伤后弃枪，匍匐前进。剩余生命和原生索敌均保留。
var injured := false
## 当前职责。
var job := Job.LINE
## 当前动作。
var act := Act.WALK
## 剩余动作时长。
var remaining := 0.
## 下一个主动动作的可用时间。
var wait := 0.
## 机枪下一发的计时。
var burst := 0.
## 身体摆动相位。
var gait := .0
## 步伐强度。
var stride := .0
## 枪管后坐。
var recoil := .0
## 受击亮度。
var wound := .0
## 上一次生命读数。
var hp := 0
## 单位相位差。
var style := 0.
## 死亡或被炸起后的秒数。
var age := .0
## 落地状态。
var grounded := false
## 翻滚和离座时先与活体同层，第一次着地才移入泥面，两次树通知之间仍持有同一副骨架。
var settling := false
## 身体腾空与分离。
var scattered := false
## 火焰灼黑。
var charred := false
## 原生状态控制与局部着色。
var cold := false
## 上次行军位置。
var previous_x := .0
## 一次性自毁状态。
var armed := false
## 刺刀冲击已结算。
var spent := false
## 所属自然波。
var wave := 0
## 波内的原始次序，决定先遣兵和弹幕观察员。
var rank := 0
## 从出生开始累计的可行动时间，不受过场和硬控影响。
var service := .0
## 当前动作的完整时长，投掷和伞降需要归一化进度。
var duration := .0
## 伞兵的预选落点或炮击坐标。
var destination: PlantCell
## 本次投掷是否已经松手。
var thrown := false
## 可中断的徐进射击还要引导几轮。
var corrections := 0
## 防空警报的个体反应秒数。普通卧倒不使用此动画。
var panic := -1.
## 履带甩出的血和泥截至哪一次行程，单位米。
var tread_at := .0
## 车轮压到目标前的间隔。
var contact := .0
## 履带声切片的重触发时间。
var engine := .0
## 机枪与火焰每轮补给前剩余的开火时长。
var volley := .0
## 喷火枪扳机打开后的实长，单位棋盘像素。
var reach := .0
## 碾轧中的残骸俯伏程度。
var pressed := .0
## 车被击毁时当前车底的横坐标。
var skid := .0
## 进入战场后的瞄准次数。
var volleys := 0
## 士兵趴倒时的原生近战开关。
var withheld := false
## 当前局部移速乘数。
var pace := -1.

## 与战场共享的投影。交接给遗体后活体不再占用槽位。
var cast: Cast
## 身体和装备的联动骨架。
var actor: Rig
## 失去支撑时的独立关节解算。
var collapse: Collapse
## 触地声、投影与命中反馈。
var effects: Node
## 刚完成击发的局部时刻，负数表示尚未开火。
var since_shot := -1.
## 换弹动作，随长点射结束开始。
var feed := .0
## 人物着地侧，零表示此帧没有新脚印。
var planted := 0
## 爆心推动的位移方向。
var knock := .0
## 踉跄后回稳所需的局部时间。
var stagger := .0
## 受伤到失去双腿的时差。
var limp := .0
## 尸体静止前的最后一次有效移动方向。
var drift := Vector2.ZERO

## 在 [param scene] 取得骨架与环境光。[param fx] 只接收脚步和落地反馈。
func bind(scene: Node,fx: Node) -> void:
	cast = scene.cast
	effects = fx
	material = scene.ink
	actor = cast.hire(job,style)
	if job==Job.ARMOR:
		position.x = 59.
	if actor==null:
		return
	actor.distance = 1.058+style*.139
	actor.phase = gait
	actor.time = style*3.1
	actor.stride = .16
	actor.aim = float(act==Act.AIM)
	actor.deploy = actor.aim if job==Job.MG else .0
	actor.call_order = float(act==Act.CALL)
	actor.pose()
	_submit()

## 选卡展示时按 [param seconds] 让角色转头呼吸，双脚保持接地。
func idle(seconds: float) -> void:
	if not is_instance_valid(actor):
		return
	actor.time = seconds+style*2.73
	actor.pose()
	_submit()

## 以当前重心绘制。在骨架与投影之间只传递位置和朝向。
func _submit() -> void:
	actor.upload(actor.bones[Rig.Joint.HIP].origin-Vector3(0.,.84,0.))
	cast.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()

## 把关节 [param index] 上的局部点 [param at] 投影到相对于脚下的坐标。
func pin(index: int,at: Vector3=Vector3.ZERO) -> Vector2:
	if not is_instance_valid(actor):
		return Vector2.ZERO
	return cast.project(actor,actor.bones[index]*at)*scale

## 返回射击轴最前端。步枪以枪管而非刺刀尖为出膛点。
func muzzle() -> Vector2:
	if job==Job.FLAME:
		return pin(Rig.Joint.GUN,Vector3(-.946,.096,.0))
	return pin(Rig.Joint.GUN,Vector3(-1.22,.135,.0) if job==Job.MG else Vector3(-.893,.124,.0))

## 击发只重置枪机与反冲，长点射保留当前趴姿。
func fired() -> void:
	recoil = 1.
	since_shot = .0

## 记录 [param center] 相对于士兵的侧向冲击，保留失衡前的实际姿势。
func stagger_from(center: Vector2) -> void:
	knock = clampf((host.global_position.x-center.x)/68.,-1.,1.)
	if absf(knock)<.26:
		knock = -.51 if style<.5 else .51
	stagger = 1.

## 按 [param value] 当前权重和 [param active] 的目标，在 [param rate] 的收敛速度下平滑转姿。[param seconds] 为真实步长。
static func blend(value: float,active: bool,rate: float,seconds: float) -> float:
	return lerpf(value,float(active),1.-exp(-seconds*rate))

## 为 [param unit] 装配 [param role] 的衣装；[param serial] 决定步伐差，展示演员不介入战斗。
func dress(unit: Zombie000Base, role: int, serial: int) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	host = unit
	job = role
	gait = fmod(serial*4.02,TAU)
	style = fmod(serial*.618,1.)
	previous_x = unit.global_position.x
	# 原生断肢会脱离已隐藏的 Body，重新挂到行节点。只解绑本个体的旧贴图轨，保留血量阈值和阶段信号。
	var tracks: Array[ResourceBodyChange] = [] # 空轨数与原来的阶段数一致。
	tracks.resize(unit.hp_stage_change_component.boundary_value_hp.size())
	unit.hp_stage_change_component.body_change = tracks
	# 旧动画的脚点只提供平均速度。把逐帧位移交还给移动组件，避免两套步态同时牵动身体。
	var walk: MoveComponent = unit.move_component # 原有减速、击退和停步仍走角色移动组件。
	if walk.move_mode==MoveComponent.E_MoveMode.Ground:
		var travel := walk.get_uncontrolled_travel_speed() # 原生完整步态的均速。
		walk.update_move_mode(MoveComponent.E_MoveMode.Speed)
		var base := walk.get_uncontrolled_travel_speed() # 同一角色在速度模式下的均速。
		if base>.0 and travel>.0:
			walk.ori_speed *= travel/base
		walk.update_only_move_speed(walk.curr_speed_move)
	unit.body.hide()
	# 原生灰烬会自行离开宿主，单独压下它的绘制，保留其计时和死亡通知。尸体由当前军装骨架接手。
	if is_instance_valid(unit.charred_component):
		unit.charred_component.modulate.a = .0
	unit.add_child(self)
	z_index = 1
	hp = unit.hp_component.curr_hp
	wait = .95+1.53*style
	if job==Job.MG or job==Job.RADIO:
		wait += 1.68

## [param role] 为壕边展示的兵种，[param index] 对应站位。只画姿态，不生成额外敌军。
func preview(role: int,index: int) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	job = role
	style = fmod(index*.619,1.)
	gait = index*1.29
	if role==Job.MG:
		act = Act.AIM
	if role==Job.RADIO:
		act = Act.CALL
	queue_redraw()

## [param rate] 只控制自己的步态，保持原生击退、减速和冻结。
func move(rate: float) -> void:
	if pace != rate:
		pace = rate
		host.move_component.set_move_rate_source(get_instance_id(),rate)

## [param stop] 暂停扑倒士兵的啃咬，起身时恢复其它控制因素。
func hold_bite(stop: bool) -> void:
	if stop == withheld:
		return
	withheld = stop
	host.attack_component.update_is_attack_factors(not stop, AttackComponentBase.E_IsAttackFactors.Character)

## [param mode] 下一动作，[param seconds] 用本局有效秒计时。
func command(mode: Act, seconds: float) -> void:
	if act==Act.BURST and mode==Act.WALK:
		feed = 1.52
	act = mode
	remaining = seconds
	duration = seconds
	hold_bite(mode in [Act.DOWN,Act.THROW,Act.DROP,Act.BURN] or (job==Job.ARMOR and not host.is_hypno))
	move((3.6 if job==Job.PACK else 3.12) if mode==Act.RUSH else (1. if mode==Act.WALK else 0.))
	if mode==Act.RUSH:
		spent = false
		armed = job==Job.PACK
	if mode==Act.BURST:
		burst = 0.

## [param step] 为战斗时间。支撑相位由真实位移驱动，持枪、起立和跌倒可随时被新的动作打断。
func pose(step: float) -> void:
	planted = 0
	if not is_instance_valid(actor):
		return
	var hurt := hp>host.hp_component.curr_hp # 连续命中不产生连续白闪。
	hp = host.hp_component.curr_hp
	wound = .14 if hurt else maxf(0.,wound-step)
	recoil = maxf(0.,recoil-step*6.47)
	cold = host.is_cold_frozen()
	scale.x = -1. if host.is_hypno else 1.
	var signed_step := previous_x-host.global_position.x # 车辆倒退时车轮反向转动。
	var dx := absf(signed_step) # 以真实走过的路程控制左右脚。
	previous_x = host.global_position.x
	actor.skin.set_shader_parameter(&"chill",float(cold))
	actor.skin.set_shader_parameter(&"damage",1.-host.hp_component.living_health_fraction())
	if host.is_hard_controlled() or cold:
		actor.skin.set_shader_parameter(&"hurt",wound*3.1)
		cast.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	if job==Job.ARMOR:
		var truck := actor as Carrier # 车体位移独立于乘员动作。
		truck.time += step
		truck.cower = blend(truck.cower,act==Act.DOWN,6.3,step)
		truck.hurt = wound*2.7
		truck.advance(step,clampf(signed_step,-13.,13.)/Cast.PPM)
		truck.pose()
		_submit()
		return
	if since_shot>=.0:
		var notch := .261 if job==Job.RIFLE else .026 # 步枪抬栓后退壳，机枪连续抛壳。
		if since_shot<notch and since_shot+step>=notch and not injured:
			effects.eject(self,job==Job.MG)
		since_shot += step
	actor.time += step
	var running := act==Act.RUSH and not host.is_attack # 撞阵后不再原地踏步。
	var walking := (dx>.014 and dx<18.) or (injured and not host.is_attack) # 击退或换行不跨过整步。
	actor.rush = blend(actor.rush,running,8.9,step)
	var before := floori(gait/PI) # 支撑腿即将交换。
	if walking and dx<18.:
		gait += minf(.84,dx*TAU/(Cast.PPM*lerpf(Rig.WALK_LENGTH,actor.distance,actor.rush)))
	if floori(gait/PI)!=before and act in [Act.WALK,Act.RUSH] and not host.is_attack:
		planted = 1 if floori(gait/PI)%2==0 else -1
	gait = fposmod(gait,TAU)
	stride = blend(stride,walking,11.6,step)
	stagger = maxf(.0,stagger-step*1.53)
	actor.stride = stride
	actor.phase = gait
	# 投出后手腕顺势落下，中途受击也只就近收回，避免转入冲锋时倒放投掷。
	if act==Act.THROW:
		actor.hurl = clampf(1.-remaining/maxf(duration,.01),.0,1.)
	else:
		actor.hurl = move_toward(actor.hurl,1. if actor.hurl>.5 else .0,step*6.)
	actor.suspended = blend(actor.suspended,act==Act.DROP,9.,step)
	var sight := act in [Act.AIM,Act.BURST,Act.BURN] # 架脚动作不会在连射间隙复位。
	var cycle := job==Job.RIFLE and since_shot>=.0 and since_shot<.456 and not injured and act==Act.WALK # 枪托贴在肩头等拉栓。
	actor.aim = blend(actor.aim,sight or cycle,4.17 if job==Job.MG else 6.52,step)
	if job==Job.MG:
		var speed := .83 if sight else (3.03 if act==Act.DOWN else 1.159) # 炮击打断架枪时直接伏倒。
		actor.deploy = move_toward(actor.deploy,float(sight),step*speed)
	var final_call := act==Act.CALL and remaining<.347 # 吹响前向前压手，语音通话随拨号动作起伏。
	var order := .5+.5*sin(actor.time*13.) if job==Job.RADIO else float(final_call) # 装具交互。
	actor.signal_motion = lerpf(actor.signal_motion,order,1.-exp(-step*14.))
	actor.call_order = blend(actor.call_order,act==Act.CALL,6.1,step)
	var duck := act==Act.DOWN # 炮弹瞬时伏地，防空警报要先循声抬头。
	if panic>=.0 and duck:
		panic += step
		var delay := .088+.392*style # 前后排先后慌乱。
		var glance := smoothstep(.0,.119,panic)*(1.-smoothstep(delay,delay+.191,panic)) # 第一拍朝天看。
		var peek := smoothstep(2.1,2.7,panic)*(1.-smoothstep(8.46,9.13,panic)) # 只有机群过境前会冒头。
		actor.glance = glance+peek*.353*pow(maxf(.0,sin(panic*3.57+style*31.6)),4.)
		actor.terror = smoothstep(.0,.13,panic)
		duck = panic>=delay
	else:
		panic = -1.
		actor.glance = move_toward(actor.glance,.0,step*5.)
		actor.terror = move_toward(actor.terror,.0,step*3.9)
	actor.cower = blend(actor.cower,duck,8.9 if duck else (6.42 if running else 3.78),step)
	actor.bite = blend(actor.bite,host.is_attack and not injured and act!=Act.DOWN,8.37,step)
	actor.crawl = blend(actor.crawl,injured,5.38,step)
	actor.hurt = maxf(.0,wound*3.1)
	actor.kick = recoil
	actor.bolt = .0
	if job==Job.RIFLE and since_shot>.0 and act!=Act.DOWN:
		actor.bolt = smoothstep(.12,.39,since_shot)*(1.-smoothstep(.426,.74,since_shot))*(1.-actor.rush)
	if job==Job.MG:
		feed = maxf(.0,feed-step)
		actor.bolt = smoothstep(.0,.49,feed)*(1.-smoothstep(1.07,1.52,feed))
	actor.stagger = knock*sin(PI*stagger)*.288
	actor.pose()
	if injured:
		actor.travelled += minf(.114,dx/Cast.PPM)
		limp += step
		actor.injure(limp,knock)
	_submit()

## 以 [param vx] 像素每秒的速度推开残骸。[param shot] 对应爆风，先沿原姿势腾空再受重力。
func toss(shot: bool,vx: float) -> void:
	if not is_instance_valid(actor) or job==Job.ARMOR or pressed>.0:
		return
	age = .0
	scattered = scattered or shot
	grounded = false
	collapse = Collapse.new()
	var push := vx/Cast.PPM # 换算为模型世界速度。
	var rise := 3.23+style*1.65 if shot else (.39 if forward else .21) # 近爆和中弹的离地高度。
	var twist := signf(-push)*(3.26+2.11*style) if shot else (2.36 if forward else -1.73) # 扑倒方向。
	collapse.take(actor,Vector3(push,rise,style-.49),twist,scattered,cold)
	set_process(true)

## 转交 [param source] 的同一具骨架。根据 [param blasted]、[param burnt] 分别保留爆心方向与焦痕。
func remains(source: Node2D,blasted: bool,burnt: bool) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	job = source.job
	material = source.material
	style = source.style
	host = null
	effects = source.effects
	actor = source.actor
	source.actor = null
	cast = source.cast
	act = Act.FALL
	charred = burnt
	forward = source.act==Act.RUSH or source.injured or style>.74
	cold = source.cold
	actor.hurt = .0
	if job==Job.ARMOR:
		var truck := actor as Carrier # 击毁时乘员从实际座位飞出，同时车身失去驱动力。
		skid = position.x
		truck.roll = .0
		truck.skin.set_shader_parameter(&"damage",1.)
		effects.unseat(self,truck)
		set_process(true)
		return
	actor.skin.set_shader_parameter(&"burn",float(charred))
	actor.skin.set_shader_parameter(&"damage",1.)
	actor.skin.set_shader_parameter(&"signal_lamp",.0)
	var force := -94. if forward else 31. # 原地中弹后坐，奔跑中扑倒。
	if blasted:
		force = (-1. if source.knock<=.0 else 1.)*(78.+style*64.)
	toss(blasted,force)
	_submit()

## [param delta] 为残骸独立的物理步进。触地后停止更新，直到下一发炮弹将其掀起。
func _process(delta: float) -> void:
	if pressed>.0:
		pressed += delta
		scale.y = maxf(.14,1.-pressed*4.61)
		position.x -= 76.*delta
		modulate.a = 1.-smoothstep(.091,.36,pressed)
		if pressed>.36:
			set_process(false)
			effects.dead.erase(self)
			queue_free()
		return
	if act==Act.FALL and job==Job.ARMOR:
		_roll(delta)
		return
	if act!=Act.FALL or not is_instance_valid(actor) or collapse==null:
		set_process(false)
		return
	age += delta
	collapse.advance(delta)
	actor.rush = maxf(.0,actor.rush-delta*2.7)
	actor.skin.set_shader_parameter(&"dim",smoothstep(.03,1.14,age))
	drift = pin(Rig.Joint.HIP)
	if collapse.thud>0.:
		_settle()
		if is_instance_valid(effects):
			effects.touch(position+Vector2(drift.x,0),collapse.thud,scattered)
		collapse.thud = .0
	_submit()
	if age>=2.72:
		_settle()
		set_process(false)

## 只有车体和乘员从行上方落下。投影回到植物下方时保持同一个世界脚点。
func _settle() -> void:
	grounded = true
	if not is_instance_valid(effects) or get_parent()==effects.ground or is_queued_for_deletion():
		return
	settling = true
	reparent(effects.ground)
	z_index = 0
	settling = false

## 投影仍由原生行管理遮挡顺序、魅惑翻转和退出。
func _draw() -> void:
	if is_instance_valid(cast) and is_instance_valid(actor):
		cast.paint(actor,self)

## 换行时原生僵尸会暂离再入树。保留同一槽位，已交接给残骸的网格也不再归还。
func _exit_tree() -> void:
	if settling or (is_instance_valid(host) and host.is_changing_lane):
		return
	if is_instance_valid(actor) and is_instance_valid(cast) and not cast.is_queued_for_deletion():
		cast.release(actor)

## [param step] 是失去驱动力后本次翻滚耗时。车体在两次撞地后停住。
func _roll(step: float) -> void:
	var truck := actor as Carrier # 留用原来车体的战损、湿度和表面。
	if not is_instance_valid(truck):
		set_process(false)
		return
	var was := age # 越过接地时刻的单次撞击。
	age += step
	var slide := clampf(age/1.39,.0,1.) # 失速后泥地阻力使车体滑行变短。
	position.x = skid-84.*(2.-slide)*slide
	truck.roll = age
	truck.time += step
	truck.advance(step,step*(1.-slide)*1.46)
	truck.pose()
	truck.skin.set_shader_parameter(&"dim",smoothstep(.31,1.76,age))
	_submit()
	if was<.823 and age>=.823:
		_settle()
		effects.touch(position,7.41,true)
		var tank := position+Vector2(74,-21) # 车尾随最后一次触地起火，和甩向另一侧的乘员留出距离。
		effects.blast(tank,true,.718)
		effects.war.score.cue(&"punch",tank,-6.3,.784)
		effects.tracks.stain(position,.84)
		effects.spark(position,Color(1.,.26,.036),1.)
	if age>2.68:
		set_process(false)

## 卷入履带的残躯只能被碾过一次，随后腾出投影格。
func press() -> void:
	pressed = .001
	set_process(true)
