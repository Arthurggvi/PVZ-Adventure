extends Plant000Base
class_name Plant007Chomper

## 冻结的冒险转职机制；没有词条时保留原生与裂隙攻击路径。
const PromotionEffects = preload("res://scripts/adventure/research/adventure_chomper_promotion_effects.gd")
## 用冻结转职次数决定帽子数量。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_chomper_promotion_art.gd")
## 单株独立控制器，入树前按书目配置。
var _promotions: PromotionEffects
var _phase_action: PhaseTargetAction
var _echo_check_left: float = 0.0

## [param event] 是出生修饰器冻结的转职事件；不修改裂隙配置。
func configure_promotion(event: Dictionary) -> void:
	if _promotions == null:
		_promotions = PromotionEffects.new()
	_promotions.configure(event)

## 咬合时重新查询范围内目标，避免攻击已抬头的僵王。
@onready var detect_component: DetectComponent = $DetectComponent

## 咀嚼时间计时器
@onready var chew_timer: SpeedTimer = $ChewTimer
## 原版不可吞噬目标每次承受40点基础伤害；裂隙可独立配置。
@export var eat_attack: int = 40
## 时空裂隙的独立数值攻击模式，保持原有伤害及恢复间隔。
var numeric_bite: bool = false
## 成功吞噬后的咀嚼秒数；裂隙数值模式仍作为恢复间隔。
@export var eat_CD: float = 40.0
## 原生2秒咬合动画压缩至约1.05秒，复现初代节奏。
const CLASSIC_BITE_SCALE: float = 2.0 / 1.05
## 裂隙沿用原来的咬合动画播放速度。
const RIFT_BITE_SCALE: float = 1.5

@export_group("动画状态")
## 是否啃咬
@export var is_bite := false
## 是否咀嚼
@export var is_chewing = false


## 在原生状态材质和动画就绪前，将帽堆装到上颚分件。
func _ready() -> void:
	if plant_spawn_profile != null:
		var rank: int = plant_spawn_profile.promotion_tier() # 星级与具体转职路线不影响帽子数量。
		if rank > 0:
			PromotionArt.apply_to_body($Body/BodyCorrect, rank)
	super()
	set_physics_process(character_init_type == E_CharacterInitType.IsNorm and _phase_action == null \
		and _promotions != null and not numeric_bite and _promotions.has_echoes())


func ready_norm() -> void:
	super()
	## 基础咀嚼时间不含倍率，进入角色时同步已有速度因素。
	chew_timer.base_wait_time = _promotions.chew_duration(eat_CD) if _promotions != null and not numeric_bite else eat_CD
	refresh_character_skill_attack_rate()

func ready_norm_signal_connect():
	super()
	signal_update_speed.connect(owner_update_speed)
	detect_component.signal_can_attack.connect(change_is_attack.bind(true))
	_phase_action = PhaseTargetAction.install(self, _bite_ready, _begin_prepared_bite, _cancel_prepared_bite)
	detect_component.configure_phase_contact(DetectComponent.PhaseContactMode.PREPARED_ACTION, _phase_action)
	# 普通战局的残影主动接触；学校仍由独立 PhaseTargetAction 控制。
	set_physics_process(_phase_action == null and _promotions != null and not numeric_bite and _promotions.has_echoes())

func _physics_process(delta: float) -> void:
	if _promotions == null or not _bite_ready() or not phase_allows_aim() or not phase_allows_attack():
		return
	_echo_check_left -= delta
	if _echo_check_left > 0.0:
		return
	_echo_check_left = 0.05
	if _promotions.has_echo_target(self,detect_component):
		_begin_bite()


## 速度改变保留剩余咀嚼进度，零速由计时器暂停，避免除零。
func owner_update_speed(speed_product:float):
	chew_timer.set_speed_scale(speed_product * character_skill_attack_rate)

## 咀嚼使用现有变速时钟，咬合动画的独立分支同步，不改待机。
func refresh_character_skill_attack_rate() -> void:
	owner_update_speed(speed_factor_product())
	var bite_scale: float = RIFT_BITE_SCALE if numeric_bite else CLASSIC_BITE_SCALE # 两种模式保留各自节奏。
	$AnimationTree.set("parameters/StateMachine/Bite/TimeScale/scale", bite_scale * character_skill_attack_rate)

## 同一原生就绪资格供正常索敌与准备凭证使用。
func _bite_ready() -> bool:
	if is_death or is_queued_for_deletion() or is_sleeping or is_cold_frozen() or not detect_component.is_enabling or is_chewing or is_bite:
		return false
	var playback: AnimationNodeStateMachinePlayback = $AnimationTree.get("parameters/StateMachine/playback")
	return playback != null and playback.get_current_node() not in [&"Chomper_chew", &"Chomper_swallow"]

func _begin_prepared_bite() -> bool:
	var echo: bool = _promotions != null and not numeric_bite and _promotions.has_echo_target(self,detect_component)
	if not is_instance_valid(detect_component.first_phase_contact()) and not echo:
		return false
	_begin_bite()
	return true

func _cancel_prepared_bite() -> void:
	is_bite = false
	if _promotions != null:
		_promotions.clear_echoes()
	var playback: AnimationNodeStateMachinePlayback = $AnimationTree.get("parameters/StateMachine/playback")
	if playback != null:
		playback.start(&"Chomper_chew" if is_chewing else &"Chomper_idle")

func phase_holds_animation() -> bool:
	return is_instance_valid(_phase_action) and _phase_action.holds_animation()

func can_relocate() -> bool:
	return not is_instance_valid(_phase_action) or _phase_action.state != PhaseTargetAction.State.EXECUTING

## 改变是否正在攻击,即攻击范围内是否有敌人
func change_is_attack(is_attack:bool):
	if is_attack:
		if _promotions != null and not numeric_bite:
			var playback: AnimationNodeStateMachinePlayback = $AnimationTree.get("parameters/StateMachine/playback") # 吞咽结束轨道才启动下一轮残影。
			if playback != null and playback.get_current_node() in [&"Chomper_chew", &"Chomper_swallow"]:
				return
		## 不在咀嚼状态,并且不在啃咬状态
		if not is_chewing and not is_bite:
			_begin_bite()

## 开始原生咬合；转职残影同步读取本株动画姿态。
func _begin_bite() -> void:
	is_bite = true
	if _promotions != null and not numeric_bite:
		_promotions.begin_bite(self)

## 咀嚼完成
func _on_chew_timer_timeout() -> void:
	if _promotions != null and not numeric_bite:
		var playback: AnimationNodeStateMachinePlayback = $AnimationTree.get("parameters/StateMachine/playback") # 等到真实咀嚼状态接管，避免同帧越过吞咽。
		if playback != null and playback.get_current_node() == &"Bite":
			chew_timer.start_scaled(0.025)
			return
	is_chewing = false
#endregion

#region 动画轨道调用
## 吞咽动画结束
func swallow_end():
	if _promotions != null and not numeric_bite:
		_promotions.finish_swallow(self)
	if is_instance_valid(detect_component.update_first_enemy()):
		_begin_bite()

## 啃咬动画结束
func bite_end():
	if is_instance_valid(_phase_action) and not _phase_action.admit_cue(bite_end):
		return
	is_bite = false
	if is_instance_valid(_phase_action):
		_phase_action.finish()
	if _promotions != null:
		_promotions.clear_echoes()
	## 如果没有啃咬到僵尸
	if not is_chewing:
		if is_instance_valid(detect_component.update_first_enemy()):
			_begin_bite()
#endregion

## 咬合关键帧重新选取有效目标；吞噬、撕咬与裂隙数值攻击各自结算。
func _eat_zombie() -> void:
	if is_instance_valid(_phase_action) and not _phase_action.admit_cue(_eat_zombie):
		return
	SoundManager.play_character_SFX(&"BigChomp")
	var enemy: Character000Base = detect_component.first_phase_contact() if is_instance_valid(_phase_action) else detect_component.update_first_enemy() # 复核范围、行及受击窗口。
	if _promotions != null and not numeric_bite:
		# 原行目标离场时，已出现的邻行残影仍可独立完成本轮咬合。
		if _promotions.attack(self, detect_component, enemy, eat_attack, _can_swallow):
			_start_chewing()
		return
	if not (enemy is Zombie000Base or enemy is ZB000Base or enemy is EnemyStructureBase):
		return
	if numeric_bite:
		# 保留裂隙原生基座的定额伤害及恢复节奏。
		_bite_target(enemy)
		_start_chewing()
		return
	if enemy is Zombie000Base and _can_swallow(enemy):
		# 仅实际吞噬成功才开始消化。
		if enemy.be_chomper_eat():
			_start_chewing()
		return
	# 巨人、僵王及不可吞噬设施持续撕咬，不播放咀嚼或吞咽。
	_bite_target(enemy)

## [param enemy] 为有效普通僵尸；大型融合、石像与钟楼重机只走撕咬结算。
func _can_swallow(enemy: Zombie000Base) -> bool:
	if enemy.zombie_type == CharacterRegistry.ZombieType.Z024Gargantuar:
		return _promotions != null and not numeric_bite and _promotions.can_swallow_gargantuar()
	return not enemy.zombie_type in [
		CharacterRegistry.ZombieType.Z029LargeFusion, CharacterRegistry.ZombieType.Z028StoneStatue,
		CharacterRegistry.ZombieType.Z065Loom, CharacterRegistry.ZombieType.Z066StandingClock]

## [param enemy] 承受常规数值伤害，沿用减伤、防具与Boss受击窗口。
func _bite_target(enemy: Character000Base) -> void:
	enemy.be_attacked_bullet(battle_damage(eat_attack), BulletRegistry.AttackMode.Penetration, false, false)

## 吞噬成功后启动变速计时器；裂隙数值模式也复用恢复计时器。
func _start_chewing() -> void:
	if _promotions != null and not numeric_bite:
		# 每轮恢复完整基础周期，击杀只扣当前周期；减半词条乘算。
		var duration: float = _promotions.chew_duration(eat_CD) - _promotions.take_chew_reduction()
		chew_timer.start_scaled(maxf(0.001, duration))
	else:
		chew_timer.start_scaled()
	is_chewing = true
