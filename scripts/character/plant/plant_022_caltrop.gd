extends Plant000Base
class_name Plant022Caltrop

const SpikeRules = preload("res://scripts/character/plant/spike_attack_rules.gd")
const SpikeEffects = preload("res://scripts/adventure/research/spike_promotion_effects.gd")
## 战场、卡面与图鉴使用同一套尖刺颜色。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_caltrop_promotion_art.gd")
## 普通地刺不创建转职运行时；冻结事件在真实植株入树前安装。
var _promotion: SpikeEffects

func configure_promotion(event: Dictionary) -> void:
	if _promotion == null:
		_promotion = SpikeEffects.new()
		_promotion.name = &"SpikePromotionEffects"
		_promotion.configure(self, event)
		add_child(_promotion)
	else:
		_promotion.configure(self, event)
## 攻击关键帧查询可受击目标的范围检测组件。
@onready var detect_component: DetectComponent = $DetectComponent
## 每次攻击造成的伤害。
@export var attack_value := 20
@export_group("动画状态")
@export var is_attack := false
## 防止同步碾压反击重入；允许未被消灭的植株在下一次独立命中重新结算。
var _resolving_crush: bool = false

## 读取冻结的出战转数，在原生角色初始化前为尖刺设置材质。
func _ready() -> void:
	if plant_spawn_profile != null:
		var rank: int = plant_spawn_profile.promotion_tier() # 选择颜色时不区分同一档的技能分支。
		if rank > 0:
			PromotionArt.apply_to_body($Body/BodyCorrect, rank)
	super()

func ready_norm_signal_connect():
	super()
	detect_component.configure_phase_contact(DetectComponent.PhaseContactMode.PULSE)
	detect_component.signal_phase_preparation_changed.connect(func(value: bool): is_attack = value)
	detect_component.signal_can_attack.connect(func(): is_attack = true)
	detect_component.signal_not_can_attack.connect(func(): is_attack = false)

## 待机仍随机播放，但初代扎刺周期不受随机动画速度影响。
func init_random_speed():
	super()
	refresh_character_skill_attack_rate()

## 0.75 秒攻击动画以 0.75 倍速播放；抵消仅用于表现的初始随机倍率。
func refresh_character_skill_attack_rate() -> void:
	var visual_rate: float = influence_speed_factors.get(E_Influence_Speed_Factor.InitRandomSpeed, 1.0)
	$AnimationTree.set("parameters/StateMachine/BlendTree/TimeScale/scale",
		0.75 * character_skill_attack_rate / maxf(0.001, visual_rate))

func _attack_once():
	SpikeRules.strike(self, detect_component, battle_damage(attack_value), BulletRegistry.AttackMode.Real, _promotion, _resolve_crush)

## [param character] 为碾压来源，也允许无来源的环境压扁。
func be_flattened_from_enemy(character: Character000Base):
	_resolve_crush(character,0)

## 车辆的特殊主伤与斩杀附伤同击，避免致死表现分流。
func _resolve_crush(character: Character000Base,extra_damage: int) -> void:
	if is_instance_valid(character) and not Relations.can_target(character, self):
		return
	if _resolving_crush or is_death or is_queued_for_deletion():
		return
	_resolving_crush = true
	SpikeRules.counter_vehicle(character,extra_damage)
	super.be_flattened_from_enemy(character)
	_resolving_crush = false

## 有效碾压后仍存活时的原生表现回调。
func show_crush_contact() -> void:
	if _promotion!=null:
		_promotion.crush_feedback()
