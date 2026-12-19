## 不日城新闻机的摄影与追光。只订阅本场原生动作，不接管角色、弹体或主相机。
extends Node

## 本局第一次实际发射或有效受击；种植、初始演员登记及单独预置Boss不会开机。
signal first_contact

## 同等级热点至少停留的秒数，防止齐射把画面撕成快速跳切。
const MIN_SHOT_SECONDS: float = 1.65
## 灯手先找到目标，摄影师随后收紧镜头的间隔，单位为秒。
const CAMERA_REACTION: float = 0.32
## 单位为世界像素；从实际脚点上移至角色身体中部。
const TORSO: Vector2 = Vector2(0.0, -35.0)
## 白爵士的受击体上缘约在脚点上方141像素；取面部与胸口之间，车门落在镜头底部。
const DUKE_CHEST: Vector2 = Vector2(0.0, -103.0)
## 追灯云台的无阻尼角频率（弧度/秒）和阻尼衰减率；静止目标首次越过约7%。
const LAMP_FREQUENCY: float = 11.0
## 小于无阻尼频率，因此灯手换目标时能短暂扫过落点后压回来。
const LAMP_DECAY: float = 7.0

## 拍摄动作对航线的缓慢修正，独立于灯手快速扫过的角度。
var flight_bias: Vector2 = Vector2.ZERO
## 当前机腹追光的落点，同时供甲板、道路及原生主体采样。
var spot_position: Vector2 = Vector2(700.0, 510.0)
## 当前新闻摄影机的世界坐标取景框，所有电视共享此次真实战斗采样。
var capture_rect: Rect2 = Rect2()
## 导演自己的连续秒数，波次节目跳段时仍保留取景惯性。
var _clock: float = 0.0
## 当前热点的真实世界坐标，来自登记时的角色动作或伤害。
var _focus: Vector2 = Vector2.ZERO
## 构图的理想宽度，以世界像素区分全车、动作和特写。
var _shot_width: float = 280.0
## 镜头沿弹道保留的侧向空间；追光始终落在真实主体上。
var _frame_lead: float = 0.0
## 连续普通命中中，下一次可把镜头切回真实射手的时刻。
var _next_source_at: float = 0.0
## 只在本场首次交火向节目时钟发出一次通知，后续动作仍正常调度镜头。
var _first_contact_sent: bool = false
## 当前热点等级，普通射击、普通命中、重击、种植、Boss依次优先。
var _rank: int = 0
## 当前机位建立、允许同级转场、热点过期的导演时刻。
var _established_at: float = -10.0
## 同等级或低等级热点可以申请下一次转场的时刻。
var _hold_until: float = -10.0
## 若无更多真实动作，超过此时刻后回到车台全景。
var _expires_at: float = -10.0
## 只在入场特写段跟踪Boss位置，不持有跨场景的强引用。
var _arrival_actor: WeakRef
## 主技能的移动光斑，始终是这台新闻机拍到的实际世界区域。
var _lighting_frame:=Rect2()
## 灯门关闭后极短的直播惯性，随后归还交火导演。
var _lighting_until:=-1.
## 灯手的横纵移速（世界像素/秒），换目标时保留，让光束有可见的追过与回正。
var _lamp_velocity: Vector2 = Vector2.ZERO


## 为已入树的 [param actor] 连接实际射击和真实扣血信号；随实体或导演释放自动解除。
func watch_actor(actor: Node2D) -> void:
	# 常规射手使用此根武器；独立技能和其他武器造成的实际伤害仍由目标的生命组件报告。
	var weapon: Node = actor.get_node_or_null(^"AttackComponent")
	if weapon != null and weapon.has_signal(&"signal_shoot_bullet"):
		var shot_callback: Callable = _on_shot.bind(actor) # 复用原武器的发射通知，不逐弹挂载脚本。
		if not weapon.is_connected(&"signal_shoot_bullet", shot_callback):
			weapon.connect(&"signal_shoot_bullet", shot_callback)
	var health: Node = actor.get_node_or_null(^"%HpComponent") # 正式生命组件确认战斗扣血后才发出通知。
	if health != null and health.has_signal(&"combat_health_lost"):
		var impact_callback: Callable = _on_impact.bind(actor) # 只登记当前角色，不保存演员表或遍历弹体。
		if not health.is_connected(&"combat_health_lost", impact_callback):
			health.connect(&"combat_health_lost", impact_callback)


## [param feet] 为本次实际种植的世界脚点；由关卡区分初始枚举与新种植信号。
func planted(feet: Vector2) -> void:
	_consider(feet + TORSO, 4, 2.4, 208.0, 19.0)


## [param actor] 为已登记的原生Boss；只在入场特写期间跟随机动座驾。
func boss_arrived(actor: Node2D) -> void:
	_arrival_actor = weakref(actor)
	_consider(actor.to_global(DUKE_CHEST), 5, 4.8, 408.0, -29.0)


## 为广播相机指定 [param center] 附近宽 [param width] 的实际战场。只在灯光动作期间接管，种植与原有亮相特写优先。
func light_camera(center:Vector2,width:float) -> void:
	var size:=Vector2(width,width*.5625) # 直播画幅为十六比九。
	_lighting_frame=Rect2(center-size*.5,size)
	_lighting_until=_clock+.126


## [param actor] 的原生发射动画刚提交弹道，向行内留出前导空间。
func _on_shot(actor: Node2D) -> void:
	_announce_contact()
	var source_turn: bool = _clock >= _next_source_at and (_rank <= 2 or _clock >= _expires_at) # 连发命中持续刷新的情况下，每隔约六秒保留一轮反打射手的角度。
	if source_turn:
		_next_source_at = _clock + 5.8
	_consider(actor.global_position + TORSO, 2 if source_turn else 1, 2.0, 282.0, 49.0, source_turn)


## [param amount] 是本次实际扣血量，[param actor] 为受击主体。普通齐射不会中断重击镜头。
func _on_impact(amount: int, actor: Node2D) -> void:
	if amount <= 0:
		return
	_announce_contact()
	var impact_point: Vector2 = actor.global_position + Vector2(0, -48) # 捕捉身躯和桶盔的反应，左侧可见逼近的弹道。
	if amount >= 100:
		_consider(impact_point, 3, 2.8, 220.0, -24.0)
	else:
		_consider(impact_point, 2, 2.2, 264.0, -28.0)


## 先登记再分发，节目入场回调即使同步触发新的真实动作也不会重复开播。
func _announce_contact() -> void:
	if not _first_contact_sent:
		_first_contact_sent = true
		first_contact.emit()


## [param point] 是动作发生点，[param rank] 是新闻优先级，[param duration] 是无后续动作时的停留秒数，[param width] 是实际取景宽度。
## [param lead] 以世界像素给飞行方向留空间；[param source_turn] 仅允许长时间齐射时的发射镜头预订下一次普通剪辑。
func _consider(point: Vector2, rank: int, duration: float, width: float, lead: float, source_turn: bool = false) -> void:
	if _clock < _hold_until and rank <= _rank and not source_turn:
		return
	if _clock < _expires_at and rank < _rank:
		return
	var same_shot: bool = _clock < _expires_at and _focus.distance_squared_to(point) < 100.0 * 100.0 # 同一片交火保持当前机位。
	if not same_shot or rank > _rank or source_turn:
		_established_at = _clock
		_hold_until = _clock + MIN_SHOT_SECONDS
	_focus = point
	_shot_width = width
	_frame_lead = lead
	_rank = rank
	_expires_at = _clock + duration


## [param seconds] 是去除战斗倍速的步长，[param motion_time] 跟随车辆行程，[param deck] 是原生车台。
## 更新共享取景框、机身位置和追光落点。战斗、HUD及点击坐标继续由原生镜头管理。
func advance(seconds: float, motion_time: float, deck: Rect2) -> void:
	_clock += seconds
	var wide: Rect2 = deck.grow(18.0) # 空镜覆盖整块可种植甲板。
	var wide_center: Vector2 = wide.get_center() # 聚光搜索以车台中部为参考。
	var hot: bool = _clock < _expires_at # 热点过期后自动拉回环境全景。
	if _rank == 5 and hot and _arrival_actor != null:
		var boss := _arrival_actor.get_ref() as Node2D # 入场这几秒只读一个弱引用。
		if is_instance_valid(boss):
			_focus = boss.to_global(DUKE_CHEST)
	var looking: Vector2 = wide_center + Vector2(sin(motion_time * 0.38) * 95.0, -16.0) # 安静时简短巡扫车台中心。
	if hot:
		looking = _focus
	var frame: Rect2 = wide # 先让光束找到动作，再让新闻镜头切入。
	if hot and _clock >= _established_at + CAMERA_REACTION:
		var extent := Vector2(_shot_width, _shot_width * 0.56) # 使胸部、命中区域和相邻弹道同时入镜。
		var field: Rect2 = deck.grow_individual(95.0, 118.0, 365.0, 70.0) # 右侧留给原生来敌与Boss座驾。
		var origin: Vector2 = (looking + Vector2(_frame_lead, 0.0) - extent * 0.5).clamp(field.position, field.end - extent) # 射手与受击目标使用相反的弹道余量，灯手仍盯住主体。
		frame = Rect2(origin, extent)
	elif hot and capture_rect.has_area():
		frame = capture_rect # 操作员响应期间保留原有镜头，避免转场先闪回全景。
	if _clock<_lighting_until and (not hot or _rank<4):
		var field:=deck.grow_individual(84.,140.,378.,79.) # 保持画面内有车厢实体。
		frame=_lighting_frame
		looking=frame.get_center()
		frame.position=frame.position.clamp(field.position,field.end-frame.size)
	elif _arrival_actor!=null and is_instance_valid(_arrival_actor.get_ref()) and _rank<4 and hot:
		var center:=frame.get_center() # 直播包围战时，普通命中镜头同时留出一旁的攻击者。
		frame.size*=maxf(1.,372./maxf(1.,frame.size.x))
		frame.position=center-frame.size*.5
	var camera_blend: float = 1.0 - exp(-seconds * 5.1) # 空间和焦段使用同一响应时间。
	if capture_rect.has_area():
		capture_rect = Rect2(capture_rect.position.lerp(frame.position, camera_blend), capture_rect.size.lerp(frame.size, camera_blend))
	else:
		capture_rect = frame
	_aim_lamp(looking, seconds)
	var offset: Vector2 = (looking - wide_center) * Vector2(0.20, 0.16) # 机身比机腹灯响应更慢，始终从远侧车道拍摄。
	flight_bias = flight_bias.lerp(offset.clamp(Vector2(-66.0, -27.0), Vector2(85.0, 27.0)), 1.0 - exp(-seconds * 0.95))


## 将灯手追向 [param target]，按 [param seconds] 精确推进带阻尼的云台，暂停或帧率波动不导致炸跳。
func _aim_lamp(target: Vector2, seconds: float) -> void:
	var offset: Vector2 = spot_position - target # 云台相对最新瞄准点的位置误差。
	var rate: float = sqrt(LAMP_FREQUENCY * LAMP_FREQUENCY - LAMP_DECAY * LAMP_DECAY) # 欠阻尼的实际振荡角频率。
	var oscillation: float = cos(rate * seconds) # 保留本步初始位置分量。
	var impulse: float = sin(rate * seconds) / rate # 将初速度及弹性拉力精确积分到本步末端。
	var attenuation: float = exp(-LAMP_DECAY * seconds) # 越过后迅速收敛，长距离跳靶也不会持续摇摆。
	spot_position = target + (offset * oscillation + (_lamp_velocity + offset * LAMP_DECAY) * impulse) * attenuation
	_lamp_velocity = (_lamp_velocity * oscillation - (_lamp_velocity * LAMP_DECAY + offset * LAMP_FREQUENCY * LAMP_FREQUENCY) * impulse) * attenuation
