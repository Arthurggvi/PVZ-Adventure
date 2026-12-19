extends Plant000Base
class_name Plant037Garlic

## 大蒜绷带、墨镜、染色和烟共用原生脸部挂点。
const GarlicArt = preload("res://scripts/adventure/plant_art/adventure_garlic_promotion_art.gd")

## 大蒜原生破损阶段控制。
@onready var hp_stage_change_component: HpStageChangeComponent = $HpStageChangeComponent
## 非静态词条挂载在单株；原版无词条时不创建运行时。
const PromotionEffects = preload("res://scripts/adventure/research/garlic_promotion_effects.gd")
## 此株实际选择的运行时，不读取后续库存变化。
var _promotions: PromotionEffects

## 实战入树时按本株冻结转数装配脸部外观。
func _ready() -> void:
	if plant_spawn_profile != null:
		GarlicArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()

## [param event] 为冻结书目的非静态事件，在出生前安装数值或运行时。
func configure_promotion(event: Dictionary) -> void:
	if event.kind=="garlic_tough_skin":
		var health:HpComponentPlant=get_node("HpComponent") as HpComponentPlant # 专用非碾压上限。
		health.non_crush_hit_cap_fraction=float(event.fraction)
		return
	if _promotions==null:
		_promotions=PromotionEffects.new()
		_promotions.name=&"GarlicPromotionEffects"
		add_child(_promotions)
	_promotions.configure(self,event)

## 原版身体阶段连接不变。
func ready_norm_signal_connect():
	super()
	hp_component.signal_hp_loss.connect(hp_stage_change_component.judge_body_change)

## [param attack_zombie] 为完成一次原生啃食的真实僵尸；仍按原版逻辑换行。
func _be_zombie_eat_once_special(attack_zombie:Zombie000Base):
	if not is_instance_valid(attack_zombie) or attack_zombie.has_garlic_reaction() or is_death:
		return
	if _promotions!=null:
		_promotions.on_bite(attack_zombie)
	attack_zombie.update_lane_on_eat_garlic()

## [param scope] 为原生碾压/秒杀攻击归因；仍走防御和实际死亡入口。
## 只有确实绕开实伤事件的战斗必杀才补计对应的奖励。
func be_hit_instantly(scope:CombatHitScope,suppress_language:bool=false)->void:
	if _promotions==null:
		super(scope,suppress_language)
		return
	var shot:=RepeaterShotContext.from_plant(self) # 死亡之前记录真正战局。
	var before:Vector4i=_promotions.capture_loss() # 只用于防止末击重复奖励。
	super(scope,suppress_language)
	_promotions.credit_instant_death(shot,before)

## 原生大保龄球等强制战斗击杀也只计实际损失；不修改铲除或存档清理。
func be_attack_to_death(trigger_be_attack_SFX:=true):
	if _promotions==null:
		super(trigger_be_attack_SFX)
		return
	var shot:=RepeaterShotContext.from_plant(self)
	var before:Vector4i=_promotions.capture_loss()
	super(trigger_be_attack_SFX)
	_promotions.credit_instant_death(shot,before)

## 在原生占用释放前冻结并施加亡语；铲除、替换、清场不属于战斗死亡。
func character_death():
	if not is_death and _promotions!=null and can_trigger_death_reward(DeathRewardPolicy.COMBAT):
		_promotions.on_death(RepeaterShotContext.from_plant(self))
	super()
