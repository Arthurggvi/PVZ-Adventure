## 约翰四招的独立战斗适配；只订阅原演出事件，不另建动作时钟、抽招器或增援系统。
extends Node

## 主线约翰的蓄力及震击移速配置。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")
## 正式战局、轮次和目标资格。
const Context = preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
## 撕裂重力的定位和原生碾压结算。
const Gravity = preload("res://scripts/character/zombie_boss/john/john_gravity_combat.gd")
const GroundImpact = preload("res://scripts/character/zombie_boss/john/john_gravity_resolver.gd")
## 抛射恒星与原光球共用的同行焚化。
const Stellar = preload("res://scripts/character/zombie_boss/john/john_stellar_combat.gd")
## 过载原事件弹道的首个植物接触结算。
const Barrage = preload("res://scripts/character/zombie_boss/john/john_barrage_combat.gd")
## 被震击点燃的僵尸自身持有移动加速。
const FieldBurn=preload("res://scripts/character/zombie_boss/john/john_field_burn.gd")
const EchoVisuals=preload("res://scripts/character/zombie_boss/john/phase_two/gravity_echoes.gd")
var _echo_visuals:EchoVisuals=EchoVisuals.new()
## 对应本节点的真实僵王。
var _boss: ZB000Base
## 原表现驱动器，准备完成后才发送 action_started。
var _presentation: Node2D
## 每次实际出招独立的战局快照，取消后不能继续使用。
var _context: Context
## 当前技能的战斗部分是否已经开始。
var _active: bool = false
## 本动作的重力结算和归位状态。
var _gravity: Gravity = Gravity.new()
## 本动作的恒星波前和去重状态。
var _stellar: Stellar = Stellar.new()
## 本动作的原弹幕事件游标和一次命中状态。
var _barrage: Barrage = Barrage.new()

## [param boss] 必须由 wrapper 的 combat_enabled/IsNorm 门禁接入；[param presentation] 保留原动作时间轴。
func bind(boss: ZB000Base, presentation: Node2D) -> void:
	_boss = boss
	_presentation = presentation
	presentation.connect(&"action_started", _on_started)
	presentation.connect(&"action_sampling", _before_sample)
	presentation.connect(&"action_sampled", _after_sample)
	presentation.connect(&"action_cue", _on_cue)
	presentation.connect(&"action_finished", _on_finished)
	presentation.connect(&"action_cancelled", _on_finished)
	boss.signal_character_death.connect(stop)

## [param action] 为准备完毕的真实出招；展示角色、未登记实例和跨战局调用不取得伤害资格。
func _on_started(action: StringName) -> void:
	stop()
	_context = Context.new()
	_active = _context.begin(_boss)
	if not _active:
		_context.release()
		return
	if bool(_boss.get("phase_two_overloaded")) and MainlineBalance.active(_context.game):
		_presentation.set("charge_duration_factor", MainlineBalance.CHARGE_DURATION_FACTOR)
	if action == &"stomp":
		_gravity.begin(_context)
	elif action == &"barrage":
		_barrage.begin(_context, _presentation)

## [param action]、[param time] 是原表现即将采样的动作和真实秒数；根定位先于姿态和场景光更新。
func _before_sample(action: StringName, time: float) -> void:
	if not _active:
		return
	if not _context.is_active():
		stop()
		return
	if action == &"stomp":
		_gravity.sample(time)

## [param action]、[param time] 使用完成姿态采样的同帧光球坐标或弹幕时钟。
func _after_sample(action: StringName, time: float) -> void:
	if not _active:
		return
	if not _context.is_active():
		stop()
		return
	if action == &"stomp" and bool(_boss.get("phase_two_overloaded")):
		_echo_visuals.advance(_context,_presentation,_gravity.echo_cells)
	elif action == &"stellar":
		_stellar.sample()
	elif action == &"barrage":
		_barrage.sample(time)

## [param event] 是既有视觉关键帧：落砸 9.7 秒、恒星释放 15.9 秒、震击黑洞爆闪 9.42 秒。
func _on_cue(event: StringName) -> void:
	if not _active or not _context.is_active():
		return
	match event:
		&"stomp_impact":
			_gravity.impact()
		&"entrance_impact":
			GroundImpact.landing_impact(_context)
		&"stellar_release":
			_stellar.begin(_context, _presentation)
		&"earthbreaker_impact":
			var extended: Node = _presentation.get("_extended") as Node
			if is_instance_valid(extended):
				GroundImpact.earthbreaker_impact(_context, extended.earthbreaker_foot())
		&"earthbreaker_eruption":
			_ignite_field()

## 全场六秒灼烧只传原生时长，不改半秒跳频或每跳 2% 本体最大生命的默认强度。
func _ignite_field() -> void:
	var enraged: bool = bool(_boss.get("phase_two_overloaded")) # 本次震击是否来自解除限制的约翰。
	var duration: float = 8.0 if enraged else 6.0 # 全场灼烧战斗秒数。
	var speed: float = MainlineBalance.EARTHBREAKER_SPEED if enraged and MainlineBalance.active(_context.game) else 1.6 # 只加速被点燃的敌人。
	FieldBurn.apply(_context, duration, speed)
	if enraged:print("JOHN_PHASE2_EARTHBREAKER_BURN seconds=",duration)

func _on_finished(_action: StringName) -> void:
	stop()

## 死亡、取消、完整结束和场景退出幂等收尾，不发布伪造的技能结束信号。
func stop() -> void:
	_active = false
	_echo_visuals.stop()
	_gravity.stop()
	_stellar.stop()
	_barrage.stop()
	if _context != null:
		_context.release()
	_context = null

## 不留跨场景的弹道、落点或定位引用；目标自己的六秒状态沿原生边界清理。
func _exit_tree() -> void:
	stop()
