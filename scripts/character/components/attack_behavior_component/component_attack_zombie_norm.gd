extends AttackComponentBase
class_name AttackComponentZombieNorm
## 普通僵尸攻击组件

## 僵尸完成最后一口啃食时播放的原版吞咽音效。
const Relations = preload("res://scripts/battle/combat_relations.gd")
const PLANT_EATEN_SFX := preload("res://assets/audio/sounds/gulp.ogg")

@export_group("每秒伤害值")
@export var init_attack_value_per_min :int = 100

## 每分钟攻击值
var curr_attack_value_per_min :int = 100
enum E_AttackValueFactor{
	Death,			## 死亡，攻击力置为0
	Speed,			## 攻击速度，
	PaperDrop,		## 报纸掉落，攻击力翻倍
	JacksonEnter,	## 舞王入场时,攻击值为0
	AdventureBiteBoost, ## Temporary tier flag bite bonus
	AdventureSpeciesBite, ## Permanent / accumulating species traits
	AdventureSpeciesRage, ## Paper-loss multiplier independent of normal bite
	EncounterBite, ## 遭遇独立累计啃咬倍率，不覆盖物种/等阶成长。
}

var attack_value_factor:Dictionary[E_AttackValueFactor, float] = {}
## 距离下一口累计的动作帧；变速保留已推进的小数进度。
var frame_counter := 0.0
## Landed hit event, not merely target acquisition. Allows debuffs to be gated by bite.
signal bite_landed(target: Node, amount: int)
## [param amount] 本次啃咬实际消耗的全部血池（含真实代伤份额）；仅需要观察时采集回执。
signal bite_damage_resolved(amount: int)
## 首次有效啃咬尝试的独立倍率；实际出手后复位，默认1。
var first_bite_multiplier: float = 1.0

## 原作物种真正啃食大蒜时才创建独立厘秒时钟。
const GarlicChew = preload("res://scripts/character/zombie/garlic_classic_chew.gd")
var _garlic_chew: GarlicChew


func _ready() -> void:
	super()
	curr_attack_value_per_min = init_attack_value_per_min
	set_physics_process(is_attack_res)

## 只在攻击许可打开时运行啃咬物理时钟。无目标时不空转。
func attack_start() -> void:
	set_physics_process(true)
	super()

## 保留普通啃咬间隔余量；离开目标时清理专属连续啃咬状态。
func attack_end() -> void:
	set_physics_process(false)
	if _garlic_chew != null and (not is_instance_valid(detect_component)
			or not is_classic_garlic_target(detect_component.enemy_can_be_attacked)):
		_garlic_chew.reset()
	super()

## 接收角色速度变更信号。[param speed_product] 也可能来自舞团的共享速度。
func owner_update_speed(speed_product: float) -> void:
	# 冷寒状态退出可能晚于攻击组件离树，此时不能再读取角色行动倍率。
	if not is_inside_tree() or not is_instance_valid(owner):
		return
	# 独立行动倍率已作用于间隔，只让其他原生速度来源改变每口伤害。
	var action_speed: float = owner.action_rate() # 暂停期间没有出手，恢复时将重新合成每口伤害。
	if action_speed > 0.0:
		update_attack_value(speed_product / action_speed, E_AttackValueFactor.Speed)


## 推进一次物理帧的啃咬进度；到达出手间隔时返回 true 并保留余量。
func _advance_bite_interval() -> bool:
	frame_counter += owner.action_rate()
	if frame_counter < 8.0:
		return false
	frame_counter -= 8.0
	return true

## [param factor] 仅提高等阶基础啃食值，现有独立伤害因子保持原值。
func scale_base_attack(factor: float) -> void:
	restore_base_attack(roundi(init_attack_value_per_min * factor))

## [param amount] 是已经结算好的出场攻击基数；复制时保留本实例的速度与攻击增益因子。
func restore_base_attack(amount: int) -> void:
	init_attack_value_per_min = maxi(0, amount)
	curr_attack_value_per_min = int(init_attack_value_per_min * GlobalUtils.get_dic_product(attack_value_factor))

## 修改攻击值
func update_attack_value(value:float, influence_factor:E_AttackValueFactor):
	attack_value_factor[influence_factor] = value
	var res_product = GlobalUtils.get_dic_product(attack_value_factor)
	curr_attack_value_per_min = int(init_attack_value_per_min * res_product)

## [param target] 为正式检测命中的真实植物。
func is_classic_garlic_target(target: Variant) -> bool:
	return is_instance_valid(target) and target is Plant037Garlic and owner is Zombie000Base and Relations.can_target(owner, target) and GarlicChew.supports(owner)

## 将 [param amount] 的原版啃食基础伤害乘入项目独立攻击倍率；速度已由专用时钟消费。
func classic_garlic_damage(amount: int) -> float:
	var factor: float = float(init_attack_value_per_min)/100.0 # 等阶及基础攻击力。
	for key: int in attack_value_factor: # 排除随机步速和寒冷等速度因素的重复乘算。
		if key != E_AttackValueFactor.Speed:
			factor *= float(attack_value_factor[key])
	return float(amount)*factor

## [param delta] 为物理秒；接管原作大蒜时钟后不再进入普通八帧啃食。
func advance_classic_garlic(delta: float) -> bool:
	var zombie := owner as Zombie000Base # 实际攻击者。
	if zombie==null or not is_instance_valid(detect_component):
		return false
	if zombie.has_garlic_reaction():
		return true
	var target: Variant = detect_component.enemy_can_be_attacked # 原生真实目标。
	if not is_classic_garlic_target(target):
		if _garlic_chew!=null:
			_garlic_chew.reset()
		return false
	if not is_enabling or not is_attack_res or target.is_death or target.is_queued_for_deletion():
		return true
	if _garlic_chew==null:
		_garlic_chew=GarlicChew.new()
	_garlic_chew.advance(self,target as Plant000Base,delta)
	return true

func _physics_process(delta: float) -> void:
	if advance_classic_garlic(delta):
		return
	if is_enabling and is_attack_res and not owner.is_action_suspended():
		if _advance_bite_interval() and is_instance_valid(detect_component.enemy_can_be_attacked):
			# 保留本次命中的目标，扣血触发死亡时检测组件可能会切换目标。
			var target: Character000Base = detect_component.enemy_can_be_attacked
			if target is Plant000Base and target.battle_hidden_from_zombies:
				return
			# 计算这 8 帧累计的啃食伤害，并应用攻击者当前的伤害修正。
			var damage: int = owner.hp_component.outgoing_damage(
				int(curr_attack_value_per_min * delta * 8))
			_apply_bite(target, damage)


## 施加一次啃食伤害，植物首次被啃死时播放吞咽音效。
## [param target] 检测组件确认有效的本次受击目标。
## [param damage] 交给目标生命组件结算的啃食伤害。
func _apply_bite(target: Character000Base, damage: int) -> void:
	if not Relations.can_target(owner, target):
		return
	if owner is Character000Base and not owner.phase_allows_attack():
		return
	if target is Zombie000Base and not target.hurt_box_component.is_in_battle_view():
		return
	# 记录扣血前的状态，避免对已经死亡的植物重复播放。
	var was_living_plant := target is Plant000Base and not target.is_death
	var contact: Vector2 = target.hurt_box_component.global_position if is_instance_valid(target.hurt_box_component) else target.global_position # 伤害可销毁植株，先采样。
	var amount: int=damage # 所有实际啃咬（含梯子与动画闭颌）经过同一入口。
	if amount>0 and not target.is_death and not target.is_queued_for_deletion():
		amount=roundi(amount*first_bite_multiplier)
		first_bite_multiplier=1.0
	var receipt: Variant={} if bite_damage_resolved.has_connections() else null # 普通攻击无需新字典。
	target.be_zombie_eat(amount,owner,receipt)
	if was_living_plant and amount > 0 and is_instance_valid(target) and owner is Zombie000Base:
		UmbrellaRepulsion.on_bite(target as Plant000Base, owner as Zombie000Base)
	if receipt is Dictionary:
		var loss: int=CombatHitScope.receipt_loss(receipt) # 实际损失，不把过量攻击当作治疗。
		if loss>0:
			bite_damage_resolved.emit(loss)
	if amount>0 and is_instance_valid(target):
		bite_landed.emit(target,amount)
	if was_living_plant and is_instance_valid(target) and target.is_death:
		SoundManager.play_world_sfx(PLANT_EATEN_SFX, self, contact, 0.0, 1.0, &"bite_finish")


## 攻击一次发亮，动画调用
func attack_once():
	if owner.is_action_suspended() or (owner is Zombie000Base and owner.has_garlic_reaction()):
		return
	if is_instance_valid(detect_component.enemy_can_be_attacked) and not owner.is_death:
		var target: Character000Base = detect_component.enemy_can_be_attacked # 动画释放当帧的接触对象。
		if not Relations.can_target(owner, target):
			return
		if is_classic_garlic_target(target):
			return # 原版厘秒时钟独占闭颌事件，防止旧动画轨重复触发。
		if target is Plant000Base and target.battle_hidden_from_zombies:
			return
		if target is Zombie000Base and not target.hurt_box_component.is_in_battle_view():
			return
		var contact: Vector2 = target.hurt_box_component.global_position if is_instance_valid(target.hurt_box_component) else target.global_position # 取活动甲板上的触点。
		target.be_zombie_eat_once(owner)
		SoundManager.play_character_SFX(&"Chomp", self, contact)
	elif not owner.is_hypno and is_instance_valid(detect_component.brain):
		#detect_component = detect_component as DetectComponentZombie
		var contact: Vector2 = detect_component.brain.global_position # 脑子在地图上的世界锚点。
		detect_component.brain.be_attack_once(25)
		SoundManager.play_character_SFX(&"Chomp", self, contact)

func apply_owner_faction() -> void:
	frame_counter = 0.0
	if _garlic_chew != null:
		_garlic_chew.reset()
	super()
