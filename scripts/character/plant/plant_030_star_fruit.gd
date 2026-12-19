## 杨桃保留原生五个弹口和攻击动画，转职齐射只挂在原生攻击回调。
extends Plant000Base
class_name Plant030StarFruit

## 实战、卡面和图鉴共用的转职外观。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_starfruit_promotion_art.gd")

## 发射、持续接触和派生星弹共用战场运行时。
const StarVolley = preload("res://scripts/adventure/research/starfruit_volley.gd")
## 相位生产只冻结离手参数。
const Deferred = preload("res://scripts/battle/phase_deferred_call.gd")
## 未转职的星弹也提交到同一个共享画布。
const StarVisual = preload("res://scripts/adventure/research/starfruit_visual.gd")
## 原生攻击时钟上的星角锁定及预亮。
const StarAttack = preload("res://scripts/character/components/attack_behavior_component/component_attack_bullet_starfruit.gd")
## 原生五路弹口及攻击节奏。
@onready var attack_component: StarAttack = $AttackComponent
## 卡牌冻结的普通星弹词条，随实际出手传播。
var _traits: int = 0
## 恒星开启五个间隙方向。
var _stellar: bool = false
## 彗星在原本五个方向释放蓝星。
var _comet: bool = false
## 明星只由第三次原生齐射触发。
var _celebrity: bool = false
## 只记录原生攻击次数，子弹与亡语都不会更新。
var _volley_count: int = 0

## 从冻结卡片读取转数，配饰随后跟随原生表情和射击动作。
func _ready() -> void:
	if plant_spawn_profile != null:
		PromotionArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()

## [param events] 是出战卡冻结的杨桃转职事件，尚未入树即可应用。
func configure_promotions(events: Array[Dictionary]) -> void:
	for effect: Dictionary in events: # 每阶为卡牌已校验的单选技能。
		match String(effect.get("kind", "")):
			"starfruit_lurk": battle_hidden_from_zombies = true
			"starfruit_aim": _traits |= Bullet008Star.Trait.AIM
			"starfruit_stellar": _stellar = true
			"starfruit_pierce": _traits |= Bullet008Star.Trait.PIERCE
			"starfruit_comet": _comet = true
			"starfruit_refract": _traits |= Bullet008Star.Trait.REFRACT
			"starfruit_celebrity": _celebrity = true
			"starfruit_stream": _traits |= Bullet008Star.Trait.STREAM

## 正常入场时接管同一个动画发射信号，并为蛰伏提供辨识。
func ready_norm_signal_connect() -> void:
	super()
	signal_update_speed.connect(attack_component.owner_update_speed)
	if battle_hidden_from_zombies:
		body.set_other_color(BodyCharacter.E_ChangeColors.StarFruitLurk, Color(0.62, 0.92, 0.84, 0.57))
	if attack_component.shoot_override.is_valid():
		return # 外部配方提供的弹药沿用自己的原生触发条件。
	if _traits != 0 or _stellar or _comet or _celebrity:
		attack_component.install_shoot_override(_release_volley, AttackComponentBulletBase.PayloadTargetRequirement.UNBOUND)
	elif is_instance_valid(Global.main_game) and is_instance_valid(Global.main_game.battle_phase_policy):
		# 此处只配置原生退场外观，不必提前创建冻结中的弹体。
		attack_component.native_star_exit = true
	else:
		attack_component.signal_bullet_instantiated.connect(_prepare_native_star)
	if is_instance_valid(Global.main_game):
		attack_component.enable_starfruit_aim(Global.main_game, (_traits & Bullet008Star.Trait.PIERCE) != 0, (_traits & Bullet008Star.Trait.AIM) != 0)

## 仅为本株原生发射的 [param bullet] 启用星弹退场，其他物种复用弹体时保持自己的演出。
func _prepare_native_star(bullet: Bullet000Base) -> void:
	if bullet is Bullet008Star and is_instance_valid(attack_component.bullets):
		bullet.enable_native_exit(StarVisual.for_bullets(attack_component.bullets))

## 冻结本轮攻击。紫星夹在相邻弹道中间，蓝星与普通星共用原方向。
func _release_volley() -> void:
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(self) # 所有派生子弹保留本轮战斗归属。
	if shot == null:
		return
	var origins := PackedVector2Array() # 离手时的真实星角位置，不保留动画挂点。
	var rays := PackedVector2Array() # 离手时的方向；黑白阶段只用原生五向。
	for index: int in attack_component.markers_2d_bullet.size(): # 先冻结全轮，再发布攻击信号。
		origins.append(attack_component.markers_2d_bullet[index].global_position)
		rays.append(attack_component.release_direction(index))
	var meteor: bool = false # 第三轮原生齐射才产生明星凭证。
	if _celebrity:
		_volley_count += 1
		if _volley_count == 3:
			_volley_count = 0
			meteor = true
	attack_component.signal_shoot_bullet.emit()
	attack_component.play_throw_sfx()
	if attack_component.phase_charges_unbound():
		var cost: int = origins.size() * (1 + int(_stellar) + int(_comet)) # 星角组的真实即时实例化量。
		battle_phase_policy.store_committed_attack(Deferred.capture(StarVolley.execute.bind(shot, origins, rays, global_position, _traits, _stellar, _comet, meteor), cost))
		return
	StarVolley.emit(shot, origins, rays, _traits, _stellar, _comet, meteor, attack_component)
