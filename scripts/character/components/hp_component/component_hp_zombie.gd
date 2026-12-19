extends HpComponent
class_name HpComponentZombie
## 僵尸血量组件
## Extra hit points from abilities are an independent pool, not a helmet.
var bonus_armor: int = 0
signal bonus_armor_changed(remaining: int)
var damage_transfer := DamageTransferEffect.new()
## Armor-only DR is applied after shared block/DR, and never on body/bonus armor.
var armor1_reduction := DamageReductionEffect.new()
## Fragile equipment (balloons) takes exactly one hit per received attack,
## regardless of attack power. Forced scripted removal retains native behavior.
var armor1_fixed_damage_per_hit := 0
## 可选战斗规则；缺省为零，不改变原生血池。屏障是有限次命中而不是新增生命池。
var hit_barrier_charges: int = 0
## 单次本体伤害上限占最大生命比例；0为无限制。
var body_hit_cap_fraction: float = 0.0
## 实际范围伤害的独立减免比例；直击不受影响。
var area_damage_reduction: float = 0.0

func configure_fragile_armor1(hit_count: int) -> void:
	if hit_count <= 0:
		push_error("Fragile armor needs a positive hit count")
		return
	max_hp_armor1 = hit_count
	curr_hp_armor1 = hit_count
	armor1_fixed_damage_per_hit = 1
var armor2_reduction := DamageReductionEffect.new()
## 独立限时来源对装备防具的易伤倍率，不参与本体、临时护盾或强制卸甲。
var _gear_vulnerability_sources: Dictionary[int, float] = {}

## [param source_id] 效果来源；[param factor] 防具伤害倍率，1 撤销。重复命中同来源覆盖而非叠乘。
func set_gear_vulnerability_source(source_id: int, factor: float) -> void:
	if not is_finite(factor) or factor < 1.0:
		return
	if is_equal_approx(factor, 1.0):
		_gear_vulnerability_sources.erase(source_id)
	else:
		_gear_vulnerability_sources[source_id] = factor

## [param raw] 是进入防具前的伤害容量，[param armor_multiplier] 仅放大防具损伤。
## 返回未放大的剩余容量，防具减伤与破甲增伤不会污染向内层溢出的伤害。
func _hit_armor2(raw: int, armor_multiplier: float = 1.0, receipt: Variant = null, fixed_point: bool = false) -> int:
	if raw <= 0 or curr_hp_armor2 <= 0:
		return maxi(0, raw)
	var before: int = curr_hp_armor2 # 防具破坏前的实际生命池。
	var factor: float = _equipment_hit_factor(armor_multiplier) # 强制卸甲保留原生的一倍容量。
	var mitigated: int = raw if _bypass_damage_block or fixed_point else armor2_reduction.reduce_gear(roundi(float(raw) * factor)) # 仅本层消耗翻倍。
	if mitigated < before:
		curr_hp_armor2 = before - mitigated
		return 0
	if receipt is Dictionary and not _bypass_damage_block:
		receipt["armor_broken"] = int(receipt.get("armor_broken", 0)) + 1 # 真实破甲边界，先于回调可能重新授甲。
	curr_hp_armor2 = 0
	var retained: float = 1.0 if _bypass_damage_block or fixed_point else (1.0 - armor2_reduction.raw_reduction()) * factor # 每点原始容量能消耗的防具生命。
	return 0 if retained <= 0.0 else maxi(0, raw - ceili(float(before) / retained))

## [param raw] 与 [param armor_multiplier] 沿用二类防具的容量单位；气球固定命中次数不变。
func _hit_armor1(raw: int, armor_multiplier: float = 1.0, receipt: Variant = null, fixed_point: bool = false) -> int:
	if raw <= 0 or curr_hp_armor1 <= 0:
		return maxi(0, raw)
	if armor1_fixed_damage_per_hit > 0 and not _bypass_damage_block and not fixed_point:
		if receipt is Dictionary and curr_hp_armor1 <= armor1_fixed_damage_per_hit:
			receipt["armor_broken"] = int(receipt.get("armor_broken", 0)) + 1 # 固定受击次数防具同样有真实破坏边界。
		curr_hp_armor1 = maxi(0, curr_hp_armor1 - armor1_fixed_damage_per_hit)
		return 0 # The balloon absorbs the entire projectile even when it pops.
	var before: int = curr_hp_armor1 # 一类防具破坏前的实际生命。
	var factor: float = _equipment_hit_factor(armor_multiplier) # 仅数值防具接受额外消耗倍率。
	var mitigated: int = raw if _bypass_damage_block or fixed_point else armor1_reduction.reduce_gear(roundi(float(raw) * factor)) # 本体不接收该倍率。
	if mitigated < before:
		curr_hp_armor1 = before - mitigated
		return 0
	if receipt is Dictionary and not _bypass_damage_block:
		receipt["armor_broken"] = int(receipt.get("armor_broken", 0)) + 1
	curr_hp_armor1 = 0
	var retained: float = 1.0 if _bypass_damage_block or fixed_point else (1.0 - armor1_reduction.raw_reduction()) * factor # 溢出仍以原始伤害容量计算。
	return 0 if retained <= 0.0 else maxi(0, raw - ceili(float(before) / retained))

## [param multiplier] 是战斗攻击携带的防具增伤；脚本强制操作与非法数值均回退一倍。
func _equipment_hit_factor(multiplier: float) -> float:
	if _bypass_damage_block or not is_finite(multiplier):
		return 1.0
	var factor: float = maxf(1.0, multiplier) # 真正承伤者装备易伤仅在此处组合。
	for vulnerability: float in _gear_vulnerability_sources.values(): # 独立来源乘算，通常只有一个乱流裂甲来源。
		factor *= vulnerability
	return factor

var _handling_transferred_hit := false
var _resolving_hit := false
var _armor_granted_in_hit := 0
## One positive attack attempt; emitted before reductions/shield routing.
signal received_attack(raw_damage: int)
## [param amount] 实际战斗血池损失；[param cause] 本击真实伤害归因。[param tags] 为最终承伤事务的类型位。
signal combat_damage_resolved(amount: int, cause: CombatHitScope.DeathCause, tags: int)

func grant_bonus_armor(amount: int) -> void:
	if amount <= 0 or is_death:
		return
	bonus_armor += amount
	if _resolving_hit:
		_armor_granted_in_hit += amount
	bonus_armor_changed.emit(bonus_armor)

func _absorb_bonus_armor(amount: int) -> int:
	# Direct gear removal and forced HP loss must bypass temporary shields.
	if _bypass_damage_block:
		return maxi(0, amount)
	var absorbed: int = mini(bonus_armor, maxi(0, amount))
	if absorbed > 0:
		bonus_armor -= absorbed
		bonus_armor_changed.emit(bonus_armor)
	return maxi(0, amount - absorbed)

## 保护者对 [param amount] 点转移伤害独立结算减伤与护甲。[param mode] 为伤害类型。
## [param drop]、[param sfx] 和 [param extra_drop] 保留原伤害的表现开关。
## [param armor_multiplier] 同原始攻击传给保护者；返回本次实际击杀的僵尸。
## [param bonus_damage] 保留原目标命中前冻结的附伤；[param bonus_cap] 上限交给实际承伤者结算，-1 不限制。
## [param receipt] 可选回执字典，沿同一转移链报告保护者的实际损失。
## [param hit_scope] 原样传递结算群组，只在最终承伤者处消费资格。
func accept_transferred_hit(amount: int, mode: BulletRegistry.AttackMode,
		drop: bool, sfx: bool, extra_drop: bool, armor_multiplier: float = 1.0,
		bonus_damage: int = 0, bonus_cap: int = -1, receipt: Variant = null,
		hit_scope: CombatHitScope = null) -> Zombie000Base:
	var previous: bool = _handling_transferred_hit # 内层伤害不能提前解除外层保护者的转移锁。
	_handling_transferred_hit = true
	# 主伤与附伤作为同一个转移命中结算，不能重新采样保护者的已损生命。
	var casualty: Zombie000Base = apply_hit(amount, mode, drop, sfx, extra_drop, armor_multiplier, bonus_damage, bonus_cap, receipt, hit_scope)
	_handling_transferred_hit = previous
	return casualty

@onready var progress_bar_hp_armor_2: ProgressBar = %ProgressBarHpArmor2
@onready var label_hp_armor_2: Label = %LabelHpArmor2
@onready var progress_bar_hp_armor_1: ProgressBar = %ProgressBarHpArmor1
@onready var label_hp_armor_1: Label = %LabelHpArmor1

@onready var armor_2_control: Control = %Armor2Control
@onready var armor_1_control: Control = %Armor1Control
@onready var hp_control: Control = %HpControl

## 一类防具的数值尚未写入血条，隐藏期间延后到显示时刷新。
var _armor1_display_dirty: bool = false
## 二类防具的数值尚未写入血条，隐藏期间延后到显示时刷新。
var _armor2_display_dirty: bool = false

@export_group("防具血量")
## 一类防具的满血值，也是血条比例的分母；零表示没有防具。
@export var max_hp_armor1:int
## 一类防具的实际剩余生命；降到零立即隐藏血条并发射破甲信号。
var curr_hp_armor1:int:
	set(value): # value 为本次更新后的一类防具生命，负值按零处理。
		value = max(value, 0)
		curr_hp_armor1 = value
		_armor1_display_dirty = true
		_flush_armor1_display()

		if value == 0:
			armor_1_control.visible = false
			signal_armor1_death.emit()


## 二类防具的满血值，也是血条比例的分母；零表示没有防具。
@export var max_hp_armor2:int
## 二类防具的实际剩余生命；降到零立即隐藏血条并发射破甲信号。
var curr_hp_armor2:int:
	set(value): # value 为本次更新后的二类防具生命，负值按零处理。
		value = max(value, 0)
		curr_hp_armor2 = value
		_armor2_display_dirty = true
		_flush_armor2_display()

		if value == 0:
			armor_2_control.visible = false
			signal_armor2_death.emit()

## 一类防具受击音效
@export var sfx_be_attack_armor1 := SoundManagerClass.TypeBeAttackSFX.Null
## 二类防具受击音效
@export var sfx_be_attack_armor2 := SoundManagerClass.TypeBeAttackSFX.Null

## 临界值状态（0为满血状态，每次到下一个状态 +1）
var curr_hp_stage:= 0
var curr_hp_stage_armor1:= 0
var curr_hp_stage_armor2:= 0

## 死亡后每4帧掉一次血
var num_frame := 0

signal signal_hp_armor1_loss(curr_hp_armor1:int, curr_hp:int, is_no_drop:bool)
signal signal_hp_armor2_loss(curr_hp_armor2:int, curr_hp:int, is_no_drop:bool)

## 一类防具死亡（掉落）信号
signal signal_armor1_death
## 二类防具死亡（掉落）信号
signal signal_armor2_death

## 僵尸掉血信号（只有僵尸使用）,参数为损失的血量值
signal signal_zombie_hp_loss(all_loss_hp:int)

func _ready() -> void:
	super()
	armor_1_control.visibility_changed.connect(_flush_armor1_display)
	armor_2_control.visibility_changed.connect(_flush_armor2_display)
	self.curr_hp_armor1 = max_hp_armor1
	self.curr_hp_armor2 = max_hp_armor2
	# 存活时不注册无效物理帧；死亡信号发出后按原四帧周期推进余血。
	signal_hp_component_death.connect(_refresh_decay_processing)
	owner_character.signal_character_death.connect(_refresh_decay_processing)
	_refresh_decay_processing()

## 将一类防具的当前血量写入可见血条；隐藏期间只保留刷新标记。
func _flush_armor1_display() -> void:
	if _armor1_display_dirty and armor_1_control.is_visible_in_tree():
		_armor1_display_dirty = false
		label_hp_armor_1.text = str(curr_hp_armor1)
		progress_bar_hp_armor_1.value = float(curr_hp_armor1) / max_hp_armor1 if max_hp_armor1 != 0 else 0.0

## 将二类防具的当前血量写入可见血条；隐藏期间只保留刷新标记。
func _flush_armor2_display() -> void:
	if _armor2_display_dirty and armor_2_control.is_visible_in_tree():
		_armor2_display_dirty = false
		label_hp_armor_2.text = str(curr_hp_armor2)
		progress_bar_hp_armor_2.value = float(curr_hp_armor2) / max_hp_armor2 if max_hp_armor2 != 0 else 0.0

## 仅在角色已进入死亡状态且还有原生余血时登记物理帧。
func _refresh_decay_processing() -> void:
	set_physics_process(owner_character.is_death and curr_hp > 0)

## [param delta] 为物理秒数；保留原四帧衰减节奏及生命阈值。
func _physics_process(delta: float) -> void:
	if not owner_character.is_death or curr_hp == 0:
		set_physics_process(false)
		return
	num_frame = wrapi(num_frame + 1, 0, 4)
	if num_frame == 0:
		curr_hp -= max(int(delta * 50 * 4), 1)
		if curr_hp == 0:
			set_physics_process(false)


func get_all_hp():
	return bonus_armor + curr_hp_armor1 + curr_hp_armor2 + curr_hp

## [param amount] 为强制调整量；[param mode] 决定分流，[param drop]、[param sfx]、[param extra_drop] 保留表现开关。
## 全量强制致死清除旧护甲及破甲回调中新授的护甲；部分卸甲和未死亡者保留原有护甲规则。
## [param hit_scope] 保留强制处决的真实死因，不改变护甲分流。
func apply_unblocked_loss(amount: int,
		mode: BulletRegistry.AttackMode = BulletRegistry.AttackMode.Norm,
		drop: bool = true, sfx: bool = true, extra_drop: bool = true, hit_scope: CombatHitScope = null) -> void:
	if not owner_character.phase_allows_forced_loss():
		return # 拒绝旁路处决必须早于防具写入。
	var full_elimination: bool = amount >= get_all_hp() # 必须在回调授甲前冻结本次是否请求清空全部血池。
	if full_elimination and bonus_armor > 0:
		bonus_armor = 0
		bonus_armor_changed.emit(0)
	super.apply_unblocked_loss(amount, mode, drop, sfx, extra_drop, hit_scope)
	if full_elimination and is_death and bonus_armor > 0:
		bonus_armor = 0 # 报纸破损可能在本次旁路中授甲；死亡后不能留下幽灵生命池。
		bonus_armor_changed.emit(0)


## 磁力菇定向卸甲，不进入普通伤害分流；临时护甲、另一件装备及本体均保持原值。
## 属性 setter 仍触发装备破坏回调；保留原有血量变化与防具外观更新通知。
func remove_magnetic_armor(first_armor: bool) -> void:
	if not owner_character.phase_allows_hit():
		return
	var removed: int = curr_hp_armor1 if first_armor else curr_hp_armor2
	if removed <= 0:
		return
	if first_armor:
		curr_hp_armor1 = 0
		signal_hp_armor1_loss.emit(0, curr_hp, true)
	else:
		curr_hp_armor2 = 0
		signal_hp_armor2_loss.emit(0, curr_hp, true)
	signal_zombie_hp_loss.emit(removed)

## [attack_value:int] 掉血的值
## [bullet_mode:AttackMode]: 伤害类型
## [is_drop_on_death:bool] 死亡时是否有掉落
## [trigger_be_attack_SFX:bool]:是否触发受击音效
## [is_drop_2:bool] 是否有掉落额外条件
## [param attack_value] 主伤；[param bullet_mode] 分流模式；[param is_drop_on_death] 致死掉落开关。
## [param trigger_be_attack_SFX] 受击音效；[param is_drop_2] 额外掉落条件。
## [param bonus_damage] 同击附伤；[param bonus_cap] 为劣化放大后的附伤上限，-1 不限制。
## [param receipt] 可选本次伤害回执，不持久保存到生命组件。
## [param hit_scope] 可选结算群组；没有传入时保持原有逐击行为。
func Hp_loss(attack_value:int, bullet_mode :BulletRegistry.AttackMode =BulletRegistry.AttackMode.Norm,
		is_drop_on_death=true, trigger_be_attack_SFX:=true, is_drop_2:=true,
		bonus_damage: int = 0, bonus_cap: int = -1, receipt: Variant = null,
		hit_scope: CombatHitScope = null):
	apply_hit(attack_value, bullet_mode, is_drop_on_death, trigger_be_attack_SFX, is_drop_2, 1.0, bonus_damage, bonus_cap, receipt, hit_scope)

## 结算 [param attack_value] 点伤害和 [param bullet_mode] 分流。
## [param is_drop_on_death]、[param trigger_be_attack_SFX] 和 [param is_drop_2] 沿用普通命中表现。
## [param armor_multiplier] 仅放大装备防具损伤，默认一倍；临时生命池与本体沿用原伤害。
## [param bonus_damage] 普通、穿透或背击携带的同击附伤；[param bonus_cap] 为放大后上限，-1 不限制。
## [param receipt] 可选字典，报告实际承伤者及损失；无敌、旧尸体和强制生命调整均记零战斗损失。
## [param hit_scope] 在保护者转移完成后、发出受击事件前消费；重复承伤回报零损失并标记 duplicate_hit，区别于格挡归零。
## [param pre_resolved_damage] 默认为 -1，使用正式减伤结算。矩阵仅在核对原生路径且无前置回调时，
## 可传入本组件对同击完成减伤后的非负值；护甲分流照常执行，转伤时由保护者重新结算。
## 返回本次从存活变死亡的实际受击者；转移伤害时可返回保护者。
func apply_hit(attack_value: int, bullet_mode: BulletRegistry.AttackMode,
		is_drop_on_death: bool, trigger_be_attack_SFX: bool, is_drop_2: bool = true,
		armor_multiplier: float = 1.0, bonus_damage: int = 0, bonus_cap: int = -1,
		receipt: Variant = null, hit_scope: CombatHitScope = null, pre_resolved_damage: int = -1) -> Zombie000Base:
	var has_receipt: bool = receipt is Dictionary # 只在完成命中资格和代伤分流后才发布接收者。
	if has_receipt:
		reset_hit_receipt(receipt, null)
	if not _can_receive_battle_view_hit():
		return null
	if hit_scope != null and not hit_scope.permits_target(owner_character):
		return null
	# 护卫接收原始伤害，再独立结算格挡、减伤和护甲。
	# 强制扣血、已转移的伤害和锁定中毒者的周期伤害不能再次转移。
	if not _bypass_damage_block and not _handling_transferred_hit and damage_transfer.has_sources() and not is_damage_immune() \
			and owner_character is Zombie000Base and (hit_scope == null or hit_scope.allow_zombie_transfer):
		var protector: Zombie000Base = damage_transfer.select_protector(owner_character)
		if protector != null:
			var protector_hp: HpComponentZombie = protector.hp_component as HpComponentZombie
			return protector_hp.accept_transferred_hit(attack_value, bullet_mode,
					is_drop_on_death, trigger_be_attack_SFX, is_drop_2, armor_multiplier, bonus_damage, bonus_cap, receipt, hit_scope)
	# 转移先决定真正承伤者；不能在原接触目标提前占用资格。
	if hit_scope != null and not hit_scope.try_claim(owner_character):
		if has_receipt:
			receipt["duplicate_hit"] = true
		return null
	if has_receipt:
		receipt["recipient"] = owner_character
		if curr_hp_armor2 > 0:
			receipt["had_armor2"] = true # 被本击破甲也能保留命中前的阻挡资格。
	if hit_scope != null and hit_scope.adjust_damage.is_valid() and not _bypass_damage_block:
		var adjusted: Vector2i=hit_scope.adjust_damage.call(attack_value,bonus_damage,owner_character)
		attack_value=adjusted.x
		bonus_damage=adjusted.y
		pre_resolved_damage=-1
	# 附魔反应必须采样实际承伤者的命中前状态，而非接触到的护卫对象。
	if has_receipt and hit_scope != null and hit_scope.capture_reactions:
		receipt["was_frozen"] = owner_character.is_cold_frozen()
		receipt["was_cold"] = owner_character.is_cold_slowed()
		if owner_character is Zombie000Base:
			var movement: MoveComponent = owner_character.move_component # 已存在的真实强制轨迹。
			receipt["forced_direction"] = movement.horizontal_forced_direction() if is_instance_valid(movement) else 0.0
	# 只有本次受击产生的状态变化算击杀，已死亡的角色不重复回报。
	var was_alive: bool = not is_death
	var raw_damage: int = attack_value + maxi(0, bonus_damage) # 附伤不另发攻击事件，也不另扣一次脆弱防具。
	var combat_loss: bool = was_alive and raw_damage > 0 and not _bypass_damage_block # 只允许实际战斗血池损失产光，卸甲与处决不算。
	# Ordinary hits are mitigated once before any health-pool routing.
	if raw_damage > 0 and not is_death and not _bypass_damage_block and received_attack.has_connections():
		# 受击监听器可同步改变减伤，需在发射前丢弃预先计算的数值。
		pre_resolved_damage = -1
		received_attack.emit(raw_damage)
	# Balloons count actual projectile impacts, even when ordinary flat
	# block or damage reduction would round a positive impact to zero.
	# Immunity and a separate temporary shield still take precedence.
	var fragile_hit: bool = armor1_fixed_damage_per_hit > 0 \
			and curr_hp_armor1 > 0 and raw_damage > 0 \
			and not is_damage_immune() and not _bypass_damage_block \
			and (hit_scope == null or not (hit_scope.ignore_equipment or hit_scope.maximum_health_loss))
	var is_regular_hit: bool = bullet_mode != BulletRegistry.AttackMode.BowlingFront \
		and bullet_mode != BulletRegistry.AttackMode.BowlingSide and bullet_mode != BulletRegistry.AttackMode.Hammer # 特殊模式在分流时决定伤害。
	if is_regular_hit:
		if hit_scope != null and hit_scope.direct_health_loss and not _bypass_damage_block:
			attack_value = 0 if is_damage_immune() else maxi(0,attack_value)
		elif pre_resolved_damage >= 0 and bullet_mode == BulletRegistry.AttackMode.Real:
			attack_value = pre_resolved_damage
		else:
			attack_value = resolve_damage(attack_value, bonus_damage, bonus_cap)
		if hit_scope == null or not hit_scope.maximum_health_loss:
			attack_value = reduce_area_damage(attack_value,hit_scope) # 实际范围份额在原减伤后单独结算。
		if fragile_hit:
			attack_value = maxi(1, attack_value)
		# 无实际扣血时保持受击事件与波次报告，省去空的护甲分流。
		if attack_value <= 0 and not is_death and not _resolving_hit:
			signal_zombie_hp_loss.emit(0)
			return null
	if has_receipt:
		receipt["resolved_damage"] = attack_value # 进入护甲路由前的实际容量，用于溢出弹换回来源容量。
	var flag_loss: int # 1 为本体受击，2 和 4 分别为两类防具受击。
	var loss_hp: int # 本击真实损失，供后续原有信号按顺序派发。
	var previous_scope: CombatHitScope = active_body_hit_scope # 死亡前观察与扣血后通知应读取同一事务。
	active_body_hit_scope = hit_scope
	var remaining_hp: int = curr_hp - attack_value # 命中前回调与减伤已经完成，以当前血量判定。
	if (bullet_mode == BulletRegistry.AttackMode.Real and attack_value > 0
			and remaining_hp > maxi(0, death_hp) and not is_death
			and not has_receipt and hit_scope == null and not combat_body_filter.is_valid()
			and curr_hp_armor1 == 0 and bonus_armor == 0 and hit_barrier_charges == 0 and body_hit_cap_fraction <= 0.0
			and not _bypass_damage_block and not _handling_transferred_hit and not _resolving_hit
			and not is_visible_in_tree() and get_script() == HpComponentZombie):
		# 此时只写入本体血量，血条与死亡通知均不会在写入期间触发。
		curr_hp = remaining_hp
		flag_loss = 1
		loss_hp = attack_value
	else:
		var ori_hp = get_all_hp() # 受击监听已运行，开始记录本次实际血池损失。
		_resolving_hit = true
		_armor_granted_in_hit = 0
		flag_loss = ZombieDamageRouter.route(self, bullet_mode, attack_value, armor_multiplier, receipt, hit_scope)
		var res_hp = get_all_hp() # 破甲回调可能授甲，实际掉血需要加回同击新授生命。
		loss_hp = maxi(0, ori_hp - res_hp + _armor_granted_in_hit)
		_resolving_hit = false
		_armor_granted_in_hit = 0
	if has_receipt:
		receipt["actual_loss"] = loss_hp if combat_loss else 0
		receipt["body_loss"] = int(receipt.get("body_loss", 0)) if combat_loss else 0
		receipt["casualty"] = owner_character if was_alive and is_death else null

	var is_drop: bool = is_drop_2 and (is_drop_on_death or not owner.is_death) # 保留本击的掉落资格。

	if combat_loss and loss_hp > 0 and combat_health_lost.has_connections():
		combat_health_lost.emit(loss_hp) # 已扣除减伤、过量伤害并补回本击新授护甲，保护者在自己的组件报告。
	if combat_loss and loss_hp > 0 and combat_damage_resolved.has_connections():
		combat_damage_resolved.emit(loss_hp, hit_scope.death_cause if hit_scope != null else CombatHitScope.DeathCause.NORMAL, hit_scope.hit_tags if hit_scope != null else 0)
	active_body_hit_scope = previous_scope
	## 组件发射掉血信号,僵尸发射僵尸掉血信号给僵尸管理器处理残半刷新
	signal_zombie_hp_loss.emit(loss_hp)
	if flag_loss & 1:
		signal_hp_loss.emit(curr_hp, is_drop)
		## 如果有受击音效并且触发受击音效
		if sfx_be_attack_body != SoundManager.TypeBeAttackSFX.Null and trigger_be_attack_SFX:
			_play_hit_sound(sfx_be_attack_body)

	if flag_loss & 2:
		signal_hp_armor1_loss.emit(curr_hp_armor1, curr_hp, is_drop)
		## 如果有受击音效并且触发受击音效
		if sfx_be_attack_armor1 != SoundManager.TypeBeAttackSFX.Null and trigger_be_attack_SFX:
			_play_hit_sound(sfx_be_attack_armor1)

	if flag_loss & 4:
		signal_hp_armor2_loss.emit(curr_hp_armor2, curr_hp, is_drop)
		## 如果有受击音效并且触发受击音效
		if sfx_be_attack_armor2 != SoundManager.TypeBeAttackSFX.Null and trigger_be_attack_SFX:
			_play_hit_sound(sfx_be_attack_armor2)
	return owner_character as Zombie000Base if was_alive and is_death else null

## 小僵尸大麻烦更新僵尸血量
func update_mini_zombie_hp():
	max_hp /= 2
	max_hp_armor1 /= 2
	max_hp_armor2 /= 2

	curr_hp = max_hp
	curr_hp_armor1 = max_hp_armor1
	curr_hp_armor2 = max_hp_armor2

## 在无外部回调的连续结算区间，提交经过原生审计、不破甲、不致死的真实伤害。
## [param amount] 为本次本体减伤结果。一类防具沿用正式减伤及取整，实扣单独计算。
## [param scope] 是本次普通真实伤害的独立命中群组。承伤去重和两级通知仍逐击发生。
## [param receipt] 仅在直击与放电时传入，保留真实承伤者、重复命中和各血池实扣。
## 仅供已核验视口、监听、分流、刷新及阶段边界的调用方使用，其他命中使用 [method apply_hit]。
func apply_verified_real_hit(amount: int, scope: CombatHitScope, receipt: Variant = null) -> void:
	if receipt != null:
		reset_hit_receipt(receipt, owner_character)
	if not scope.try_claim(owner_character):
		if receipt != null:
			receipt["duplicate_hit"] = true
		return
	var armor_before: int = curr_hp_armor1 # 审计保证防具不会耗尽、溢出或跨过换装线。
	var actual: int = amount # 无防具时全部进入本体。
	if armor_before > 0:
		_hit_armor1(amount, 1.0, receipt)
		actual = armor_before - curr_hp_armor1
	else:
		apply_body_loss(amount, scope.death_cause)
	if receipt != null:
		receipt["resolved_damage"] = amount
		receipt["body_loss"] = 0 if armor_before > 0 else actual
		receipt["actual_loss"] = actual
	signal_zombie_hp_loss.emit(actual)
	if armor_before > 0:
		signal_hp_armor1_loss.emit(curr_hp_armor1, curr_hp, true)
	else:
		signal_hp_loss.emit(curr_hp, true)


## [param amount] 实际进入本体的非负伤害，[param fraction] 可处决存活生命比例。
## 不越过原生免疫、特殊换体及阶段保护；返回同击最终本体伤害，仍走原生死亡与回执。
func resolve_execution(amount: int,fraction: float) -> int:
	if fraction<=0.0 or amount<=0 or _bypass_damage_block or is_death or is_damage_immune() or combat_minimum_hp>death_hp:
		return amount
	if not owner_character is Zombie000Base or owner_character.is_hypno or not owner_character.can_receive_negative_effects() or not would_die_from_damage(curr_hp):
		return amount
	var remaining: int=maxi(0,curr_hp-amount-death_hp)
	var maximum: int=maxi(1,max_hp-death_hp)
	return maxi(amount,curr_hp-death_hp) if float(remaining)/maximum<=fraction else amount

## [param damage] 已原生减伤的伤害，[param scope] 实际份额语义。仅 AREA 受独立抗爆保护。
func reduce_area_damage(damage: int,scope: CombatHitScope) -> int:
	if _bypass_damage_block or scope==null or not (scope.hit_tags & CombatHitScope.HitTag.AREA) or area_damage_reduction<=0.0:
		return damage
	return maxi(0,roundi(damage*(1.0-clampf(area_damage_reduction,0.0,1.0))))
