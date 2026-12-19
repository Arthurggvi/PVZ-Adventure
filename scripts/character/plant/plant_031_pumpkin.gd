extends Plant000Base
class_name Plant031Pumpkin

## 前后壳配色跟随卡片转数，受损时继续使用原生换帧。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_pumpkin_promotion_art.gd")

const PromotionEffects = preload("res://scripts/adventure/research/pumpkin_promotion_effects.gd")
var _promotions: PromotionEffects

## Install only the selected traits before the shell enters the board.
func configure_promotion(uid: String,event: Dictionary) -> void:
	var health := get_node("HpComponent") as HpComponentPlant
	match str(event.kind):
		"pumpkin_transfer":
			health.shell_transfer_multiplier=float(event.multiplier)
			return
		"pumpkin_cap":
			health.shell_hit_cap_fraction=float(event.fraction)
			health.crush_health_fraction=float(event.crush_fraction)
			return
		"pumpkin_regen":
			battle_negative_effect_immune=true
			health.shell_negative_immunity=true
	if _promotions==null:
		_promotions=PromotionEffects.new()
		_promotions.name=&"PumpkinPromotionEffects"
		add_child(_promotions)
	_promotions.configure(self,uid,event)

## First aid applies only once a real first crack threshold has been reached.
func can_repair(uid: String) -> bool:
	return not is_death and not is_queued_for_deletion() and _promotions!=null and _promotions.can_repair(uid) \
		and is_instance_valid(hp_stage_change_component) and hp_component.curr_hp<=hp_stage_change_component.boundary_value_hp[0]

func mark_repair_replacement() -> void:
	if _promotions!=null:
		_promotions.repair_replacement=true
		mark_death_reward_repair()

## 正常死亡、玩家铲除与明确修理替换均允许亡语；系统清场不发放收益。
func character_death():
	if not is_death and _promotions!=null and can_trigger_death_reward(DeathRewardPolicy.INCLUDING_REPAIR):
		_promotions.on_death()
	super()

@onready var hp_stage_change_component: HpStageChangeComponent = $HpStageChangeComponent
@onready var pumpkin_back: Sprite2D = $Body/BodyCorrect/Pumpkin_back


## 从冻结出战卡读取转数，入场时给前后壳应用同一配色。
func _ready() -> void:
	if plant_spawn_profile != null:
		PromotionArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()

func ready_norm():
	super()
	pumpkin_back.z_index -= 1


func ready_norm_signal_connect():
	super()
	## 血量状态变化组件
	hp_component.signal_hp_loss.connect(hp_stage_change_component.judge_body_change)
	hp_component.signal_hp_loss.connect(_recover_crack_visual)

## Healing can cross a crack boundary backwards; restore the original front first.
func _recover_crack_visual(hp:int, is_drop:bool) -> void:
	if is_drop or is_death or hp<=0:
		return
	var stage:int=-1
	for i:int in hp_stage_change_component.boundary_value_hp.size():
		if hp<=hp_stage_change_component.boundary_value_hp[i]:
			stage=i
	if stage>=hp_stage_change_component.curr_hp_stage:
		return
	var front:Sprite2D=$Body/BodyCorrect/Pumpkin_front
	front.texture=preload("res://assets/reanim/Pumpkin_front.png")
	hp_stage_change_component.restore_body_stages(Vector3i(stage,-1,-1))
