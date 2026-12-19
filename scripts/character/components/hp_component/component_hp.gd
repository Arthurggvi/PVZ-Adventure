extends Node2D
class_name HpComponent

## 单次伤害的通用固定格挡，普通生命与僵尸护甲共用同一入口。
var damage_block := DamageBlockEffect.new()
## Applied after fixed block and before all armor/HP routing.
var damage_reduction := DamageReductionEffect.new()
## 原有不可叠加劣化的最强强度；永久保留，0.05 表示增伤及减攻各 5%。
var degradation_fraction: float = 0.0
## 可叠加劣化的独立累计强度；不改写或被原有不可叠加通道覆盖。
var stacked_degradation_fraction: float = 0.0
## 有独立上限的具名劣化；同族来源共用上限，不截断旧的无限叠加通道。
var _capped_degradation: Dictionary[StringName, float] = {}
## 来源独立的临时非叠加劣化；与原永久非叠加通道取最大值，离开光照仅撤销对应来源。
var _temporary_degradation_sources: Dictionary[int, float] = {}
## 独立只增承伤的可叠加易伤；不消耗攻击力，也不借用有100层上限的脆弱通道。
var stacked_vulnerability_fraction: float = 0.0
## Temporary incoming-only vulnerability. Independent sources take the strongest value.
var _temporary_vulnerability_sources: Dictionary[int, float] = {}

## Zero removes only the specified source; negative status suppression is checked at damage resolution.
func set_temporary_vulnerability_source(source_id: int, fraction: float) -> void:
	if not is_finite(fraction) or fraction < 0.0:
		return
	if fraction > 0.0:
		_temporary_vulnerability_sources[source_id] = fraction
	else:
		_temporary_vulnerability_sources.erase(source_id)

func temporary_vulnerability_fraction() -> float:
	var strongest: float = 0.0
	for source_id: int in _temporary_vulnerability_sources:
		strongest = maxf(strongest, _temporary_vulnerability_sources[source_id])
	return strongest

## [param source_id] 是光环实例；[param fraction] 为正时登记，零时撤销，不影响永久状态。
func set_temporary_degradation_source(source_id: int, fraction: float) -> void:
	if not is_finite(fraction):
		return
	if fraction > 0.0:
		if _temporary_degradation_sources.get(source_id, 0.0) == fraction:
			return
		_temporary_degradation_sources[source_id] = fraction
	elif not _temporary_degradation_sources.erase(source_id):
		return
	refresh_degradation_visual()

## [param fraction] 为本次叠加的易伤百分点比例；永久保留至该单位结束。
func add_stacked_vulnerability(fraction: float) -> void:
	if fraction > 0.0 and is_finite(fraction) and owner_character.can_receive_negative_effects():
		stacked_vulnerability_fraction += fraction

## 染色反映真实生效的劣化；受净化时只停止表现，不清除来源。
func refresh_degradation_visual() -> void:
	if is_instance_valid(owner_character) and is_instance_valid(owner_character.body):
		owner_character.body.set_other_color(BodyCharacter.E_ChangeColors.Degradation,
			Color(0.55, 0.57, 0.58) if effective_degradation_fraction() > 0.0 else Color.WHITE)

## 返回当前实际生效的劣化比例；原始总比例仍供状态与净化查询。
func effective_degradation_fraction() -> float:
	return 0.0 if is_instance_valid(owner_character) and owner_character.negative_effects_suppressed() else total_degradation_fraction()

## [param fraction] 本次非负劣化比例；非有限值与非正数不生效。
## [param stackable] 为 true 时仅累加独立通道，否则保持原有取最强值规则。
## 两种通道均持续至本次角色结束，最终战斗修正相加。
func apply_degradation(fraction: float, stackable: bool = false) -> void:
	if not is_finite(fraction) or fraction <= 0.0 \
			or (is_instance_valid(owner_character) and not owner_character.can_receive_negative_effects()):
		return
	# 当前请求只读取所选通道，旧劣化与叠加劣化不会互相吞掉。
	var current: float = stacked_degradation_fraction if stackable else degradation_fraction
	# 叠加按百分点相加；不可叠加效果仍只接受更强的来源。
	var next_value: float = current + fraction if stackable else maxf(current, fraction)
	if not is_finite(next_value) or is_equal_approx(next_value, current):
		return
	if stackable:
		stacked_degradation_fraction = next_value
	else:
		degradation_fraction = next_value
	refresh_degradation_visual()

## 为 [param family] 累加 [param fraction] 点比例，并仅把本族限制在 [param cap]。
## 家族名与正有限数值必须有效；既有不可叠加和无限叠加通道保持原值。
func apply_capped_degradation(fraction: float, cap: float, family: StringName) -> void:
	if family.is_empty() or not is_finite(fraction) or fraction <= 0.0 \
			or not is_finite(cap) or cap <= 0.0 \
			or (is_instance_valid(owner_character) and not owner_character.can_receive_negative_effects()):
		return
	var current: float = _capped_degradation.get(family, 0.0) # 只累计本效果族的贡献。
	_capped_degradation[family] = maxf(current, minf(cap, current + fraction))
	refresh_degradation_visual()

## 清除所有劣化通道和对应染色，保留其他承伤修正及颜色层。
func clear_degradation() -> void:
	degradation_fraction = 0.0
	stacked_degradation_fraction = 0.0
	_capped_degradation.clear()
	refresh_degradation_visual()

## 脆弱的最大层数；每层只增加一个百分点的承伤。
const MAX_BRITTLENESS_STACKS: int = 100
## 当前脆弱层数；按实际承伤者结算，任何输出计算都不读取它。
var brittleness_stacks: int = 0
## 多株与死亡传播共用的目标创伤上限，避免长战斗无限成长。
const MAX_CACTUS_WOUND_STACKS: int = 50
## 每层提供一点附伤，但单次附伤最多为原始伤害的两倍；默认没有创伤。
var cactus_wound_stacks: int = 0:
	set(value): # 统一覆盖直接施加、继承与角色换形恢复，旧快照也不能突破上限。
		cactus_wound_stacks = clampi(value, 0, MAX_CACTUS_WOUND_STACKS)

## 增加 [param stacks] 层脆弱。免疫负面状态的角色保持原层数，多个来源共用目标上限。
func add_brittleness(stacks: int) -> void:
	if is_instance_valid(owner_character) and not owner_character.can_receive_negative_effects():
		return
	brittleness_stacks = mini(MAX_BRITTLENESS_STACKS, brittleness_stacks + maxi(0, stacks))

## 返回各独立劣化通道的总比例，仅用于结算和表现，不反写任一通道。
func total_degradation_fraction() -> float:
	var strongest: float = degradation_fraction # 永久与临时非叠加效果共同取最强值。
	for source_id: int in _temporary_degradation_sources: # 无光环时无额外分配或计算。
		strongest = maxf(strongest, _temporary_degradation_sources[source_id])
	var total: float = strongest + stacked_degradation_fraction # 独立叠加通道保持原语义。
	for family: StringName in _capped_degradation: # 按效果族累计，避免为每次承伤创建值数组。
		total += _capped_degradation[family]
	return total

## 读取 [param receipt] 中通过命中资格和护卫分流的接收者。拒绝、重复或失效命中返回空。
## 格挡与伤害免疫可以令实际扣血为零，是否免疫附带控制由目标独立决定。
static func hit_recipient(receipt: Variant) -> Character000Base:
	if not receipt is Dictionary or receipt.get("duplicate_hit", false):
		return null
	var recipient: Variant = receipt.get("recipient") # 同步伤害或死亡回调可能已经移除实体。
	return recipient if is_instance_valid(recipient) and recipient is Character000Base else null

## 清空显式传入的 [param receipt]，并以 [param recipient] 初始化本次命中的回执。
## 省略或传非字典时不保存状态；拒绝伤害也必须返回零，不能沿用调用方的旧值。
static func reset_hit_receipt(receipt: Variant, recipient: Character000Base) -> void:
	if receipt is Dictionary:
		receipt.clear()
		receipt.merge({"recipient": recipient, "actual_loss": 0, "body_loss": 0, "casualty": null})

## 每缺少一个完整的本体生命百分点时的伤害加成；0 保留普通角色的输出。
var missing_health_damage_per_percent: float = 0.0
## 每缺少一个完整的本体生命百分点时的独立免伤与它自身的上限。
var missing_health_reduction_per_percent: float = 0.0
var missing_health_reduction_cap: float = 0.0

## 返回以本体最大生命为基准的完整缺失百分点；防具和额外护甲不计入。
func missing_health_percent() -> int:
	return clampi(floori(100.0 * (max_hp - curr_hp) / max_hp), 0, 100) if max_hp > 0 else 0

## [param amount] 为出手基础伤害。缺失生命只读当前血池，治疗会即时影响下次出手。
func outgoing_damage(amount: int) -> int:
	var multiplier: float = maxf(0.0, 1.0 - effective_degradation_fraction()) # 各类劣化依照原有加算顺序。
	if missing_health_damage_per_percent > 0.0:
		multiplier *= 1.0 + missing_health_percent() * missing_health_damage_per_percent
	return maxi(0, roundi(float(amount) * multiplier))

## 返回用于复制的持久战斗效果，避免新实例持有旧实例的可变字典。
func copy_persistent_health_effects() -> Dictionary:
	return {"degradation": degradation_fraction, "stacked": stacked_degradation_fraction,
		"capped": _capped_degradation.duplicate(), "brittleness": brittleness_stacks, "cactus_wound": cactus_wound_stacks,
		"vulnerability": stacked_vulnerability_fraction}

## 恢复 [param effects] 中已在旧个体结算的持久效果；不会施加新的伤害。
func restore_persistent_health_effects(effects: Dictionary) -> void:
	cactus_wound_stacks = int(effects.get("cactus_wound", 0))
	stacked_vulnerability_fraction = float(effects.get("vulnerability", 0.0))
	degradation_fraction = float(effects["degradation"])
	stacked_degradation_fraction = float(effects["stacked"])
	_capped_degradation = effects["capped"].duplicate()
	brittleness_stacks = int(effects["brittleness"])
	refresh_degradation_visual()
## 当前生效的限时无敌来源，按来源 ID 记录，可与脚本无敌叠加。
var _immunity_sources: Dictionary[int, bool] = {}
## 角色控制的无敌窗口；直接生命调整仍可通过专用旁路执行。
var damage_immune: bool = false:
	set(value): # value 为脚本设置的无敌开关。
		damage_immune = value
		_update_damage_immunity_tint()
## 直接处决/存档恢复等非战斗扣血绕过格挡，避免改变原有语义。
var _bypass_damage_block: bool = false

## 所属角色引用，用于按角色类型和初始化模式决定血条显示规则。
@onready var owner_character: Character000Base = owner

## 血量比例进度条；当前值按 curr_hp / max_hp 更新。
@onready var progress_bar_hp: ProgressBar = %ProgressBarHp
## 数字血量标签，仅在血条可见时更新。
@onready var label_hp: Label = %LabelHp
## 隐藏血条期间收到的本体数值变化，重新显示时刷新。
var _body_display_dirty: bool = false

## 角色满血值，也是初始化血量和血条比例的分母，场景需配置为正数。
@export var max_hp:int
## 本体受击音效
@export var sfx_be_attack_body :SoundManagerClass.TypeBeAttackSFX= SoundManagerClass.TypeBeAttackSFX.Null

## 是否可以查看血条(norm正常出战角色可以)
var is_can_look_hp:=true
## 角色是否死亡，判断是否发射死亡信号
var is_death := false
## 只在同步本体扣血期间设置；嵌套扣血结束后恢复，非致死命中不留下死因。
var _body_loss_cause: CombatHitScope.DeathCause = CombatHitScope.DeathCause.NORMAL
## 第一次达到死亡阈值时冻结的死因，尸体后续扣血不能改写。
var death_cause: CombatHitScope.DeathCause = CombatHitScope.DeathCause.NORMAL
## 本体实际扣血时的攻击语义；嵌套命中使用局部保存/恢复。
var _body_loss_tags: int = 0
## 第一次死亡时冻结本击标签，供已有附着状态观察致死电伤、爆炸。
var death_hit_tags: int = 0
## 可选治疗转移入口；由实际状态拥有者安装和撤销，默认空。
var healing_redirect: Callable
## 可选单次有效伤害和本体损失过滤，缺省原生行为不变。
var combat_damage_filter: Callable
var combat_body_filter: Callable
## 在同步扣血与死亡信号期间公开当前伤害事件；僵尸实伤通知沿用同一事务，支持嵌套结算。
var active_body_hit_scope: CombatHitScope
## 实际治疗无法填入本体时的独立观察入口。
var heal_overflow: Callable

## 死亡判定阈值；当前血量不高于该值时首次触发死亡信号，默认 0。
var death_hp:int = 0
## 魅惑升阶是否同比缩放死亡阈值；固定生命点数的物种可以关闭。
var scale_death_hp_on_promotion: bool = true
## 战斗攻击不能把本体生命降到此值以下；直接处决和存档恢复不受限。
var combat_minimum_hp: int = 0
## 当前生命值；写入时限制为非负数、刷新可见血条，并在达到阈值时触发死亡。
var curr_hp:int:
	# value 是调用方写入该属性的新值，需经过下方处理再更新内部状态。
	set(value):
		value = max(value, 0)
		curr_hp = value
		_body_display_dirty = true
		if is_visible_in_tree():
			_flush_body_display()

		## 如果血量小于死亡血量临界值,并且角色还未死亡时
		if value <= death_hp and not is_death:
			is_death = true
			death_cause = _body_loss_cause
			death_hit_tags = _body_loss_tags
			# 致死攻击的亡语资格在任何死亡观察者前冻结；保留生命周期与掉落通知。
			if not death_effects_allowed() and is_instance_valid(owner_character):
				owner_character.is_can_death_language = false
			before_death.emit(death_cause)
			## 角色死亡
			signal_hp_component_death.emit()


## 返回本次死亡是否允许派生亡语；活体的受击能力及正常死亡清理不受影响。
func death_effects_allowed() -> bool:
	return not is_death or (death_hit_tags & CombatHitScope.HitTag.SUPPRESS_DEATH_EFFECTS) == 0

## 血量损失信号(curr_hp:当前血量值),给血量变化组件(僵尸\坚果\南瓜)使用
signal signal_hp_loss(curr_hp:int, is_drop:bool)
## 血量组件检测到死亡信号
signal signal_hp_component_death
## 第一次确认死亡后、角色死亡与掉落信号前的只读观察口；[param cause] 是冻结的真实伤害来源。
signal before_death(cause: CombatHitScope.DeathCause)
## 本次确实收到的战斗攻击，含被护甲吸收部分；不包括脚本强制处决。
signal combat_attack_received(raw_damage: int)
## 本次真实损失的本体生命，已扣除减伤、护甲和单次伤害上限。
signal combat_hp_damaged(amount: int)
## 本次真实战斗损失的全部可消耗血池，含临时护甲；排除过量伤害与脚本强制操作。
signal combat_health_lost(amount: int)
## [param amount] 通过原生治疗入口实际恢复的本体生命，不包括存档或出生赋值。
signal combat_healed(amount: int)

func _ready() -> void:
	damage_block.changed.connect(_on_damage_block_changed)
	# 所属角色就绪后才能使用其 Body 引用，补同步入树前设置的无敌状态。
	owner_character.ready.connect(_update_damage_immunity_tint, CONNECT_ONE_SHOT)
	owner_character.signal_character_death.connect(_update_damage_immunity_tint)
	visibility_changed.connect(_flush_body_display)
	curr_hp = max_hp
	## 出战角色连接信号，显示血量
	if owner_character.character_init_type == Character000Base.E_CharacterInitType.IsNorm:
		if owner_character is Plant000Base:
			visible = Global.config_service.display_plant_HP_label
			Global.config_service.signal_change_display_plant_HP_label.connect(change_display_HP_label)

		elif owner_character is Zombie000Base or owner_character is ZB000Base:
			visible = Global.config_service.display_zombie_HP_label
			Global.config_service.signal_change_display_zombie_HP_label.connect(change_display_HP_label)

		#if self is HpComponentZombie:
			#visible = Global.config_service.display_zombie_HP_label
			#Global.config_service.signal_change_display_zombie_HP_label.connect(change_display_HP_label)
#
		#else:
			#visible = Global.config_service.display_plant_HP_label
			#Global.config_service.signal_change_display_plant_HP_label.connect(change_display_HP_label)
	else:
		is_can_look_hp = false
		visible = false

## 同步可见血条的本体数值。隐藏期间保留脏标记，公开血量与战斗信号仍同步更新。
func _flush_body_display() -> void:
	if _body_display_dirty and is_visible_in_tree():
		_body_display_dirty = false
		label_hp.text = str(curr_hp)
		progress_bar_hp.value = float(curr_hp) / max_hp


## [param value] 用户配置中的血条可见开关；角色允许显示血量时才应用。
func change_display_HP_label(value:bool):
	if is_can_look_hp:
		visible = value

## [param new_death_hp] 新的死亡血量阈值，达到或低于该值时触发死亡判定。
func set_death_hp(new_death_hp:int):
	self.death_hp = new_death_hp

## 返回 [param amount] 点本体伤害是否跨越真实死亡阈值；可转换的生命壳可覆写观察资格。
## 只供伤害前观察使用，不接管实际扣血、死亡信号或掉落。
func would_die_from_damage(amount: int) -> bool:
	return amount > 0 and curr_hp > death_hp and curr_hp - amount <= death_hp

## Fresh combat-instance maximum health; does not change persistent plant data.
func set_spawn_max_health(new_max: int) -> void:
	if new_max <= 0:
		push_error("Combat health maximum must be positive")
		return
	max_hp = new_max
	# Before scene-tree entry, _ready initializes current HP and its UI.
	if is_node_ready():
		curr_hp = new_max

func get_all_hp():
	return curr_hp

## 返回距原生死亡阈值的剩余生命比例，范围0至1；不含防具或临时护甲。
## 默认零阈值与普通生命比例一致，头部掉落即判死的僵尸仍拥有可达的处决区间。
func living_health_fraction() -> float:
	var living_max: int = maxi(0, max_hp - death_hp) # 扣除不能继续存活的原生保留血量。
	return clampf(float(curr_hp - death_hp) / float(living_max), 0.0, 1.0) if living_max > 0 else 0.0

## Reusable HP restoration: clamp to the active combat maximum and notify
## observers without inventing damage or allowing resurrection.
## 独立治疗倍率，缺省维持原生。只在真实治疗入口应用一次。
var incoming_heal_factor: float=1.0
## 真实战斗承伤的独立倍率，缺省为 1，只结算一次，不放大脚本扣血。
var incoming_damage_factor: float = 1.0
## 默认魅惑后免受遭遇易伤，明确覆盖全场僵尸的效果才开启此项。
var incoming_damage_includes_hypno := false

func heal(amount: int) -> int:
	amount=roundi(float(amount)*incoming_heal_factor)
	if amount <= 0 or is_death or owner_character.is_death:
		return 0
	var available: int = mini(amount, maxi(0, max_hp - curr_hp)) # 只转移本应实际恢复的生命。
	if available > 0 and healing_redirect.is_valid() and bool(healing_redirect.call(available)):
		return 0 # 状态已经接管该次治疗，不重复恢复原目标。
	if heal_overflow.is_valid() and amount > available:
		heal_overflow.call(amount - available)
	if available <= 0:
		return 0
	var before: int = curr_hp # 原生本体实际治疗。
	curr_hp = mini(max_hp, curr_hp + available)
	var restored: int = curr_hp - before
	if restored > 0:
		signal_hp_loss.emit(curr_hp, false)
		if combat_healed.has_connections():
			combat_healed.emit(restored)
	return restored

## attack_value(int): 掉血的值
## bullet_mode(AttackMode): 伤害类型
## trigger_be_attack_SFX:=true:是否触发受击音效
## [is_drop_on_death:bool] 死亡时是否有掉落
## [is_drop_2:bool] 是否有掉落额外条件
## return bool: 返回是否死亡
## [param attack_value] 本次攻击扣除的生命值，具体伤害规则由生命组件处理。
## [param _bullet_mode] 攻击类型参数；当前基础生命组件直接扣血，未按类型分支处理。
## [param is_drop_on_death] 本次伤害导致死亡时是否允许掉落表现。
## [param trigger_be_attack_SFX] 是否播放本次受击音效，false 时只处理扣血及相关信号。
## [param is_drop_2] 掉落的额外允许条件，需与死亡掉落选项同时满足。
## [param bonus_damage] 同一次命中的非负附伤；[param bonus_cap] 限制劣化放大后的附伤，-1 不限制。
## [param receipt] 可选字典，报告本次实际受击者、全部血池/本体损失和实际死者；默认不记录。
## [param hit_scope] 可选群组命中资格；同一实际受击者重复命中在伤害事件前拒绝。
func Hp_loss(attack_value:int, _bullet_mode:BulletRegistry.AttackMode =BulletRegistry.AttackMode.Norm,
		is_drop_on_death=true, trigger_be_attack_SFX:=true, is_drop_2:=true,
		bonus_damage: int = 0, bonus_cap: int = -1, receipt: Variant = null,
		hit_scope: CombatHitScope = null):
	if not _can_receive_battle_view_hit():
		reset_hit_receipt(receipt, null)
		return false
	reset_hit_receipt(receipt, owner_character)
	if hit_scope != null and not hit_scope.try_claim(owner_character):
		return false
	if hit_scope != null and hit_scope.adjust_damage.is_valid() and not _bypass_damage_block:
		var adjusted: Vector2i=hit_scope.adjust_damage.call(attack_value,bonus_damage,owner_character)
		attack_value=adjusted.x
		bonus_damage=adjusted.y
	var actual_loss: int = 0 # 只记录本次攻击真实消耗的血池，脚本生命调整不计入。
	var body_loss: int = 0 # 在扣血前采样，后续死亡/治疗回调不能改写本击损失。
	var floor_intercepted: bool = false # 只记录被植物生命下限实际限制的本体伤害。
	var was_alive: bool = not is_death # 尸体后续扣血不能重复触发战斗损失收益。
	var raw_damage: int = attack_value + maxi(0, bonus_damage) # 主伤与附伤只发出一次原始攻击事件。
	# 保留原始攻击事件，护甲和格挡不能将“正在被攻击”伪装成脱战。
	var combat: bool = raw_damage > 0 and not _bypass_damage_block and not is_damage_immune()
	if combat:
		combat_attack_received.emit(raw_damage)
	var direct_loss: bool = hit_scope != null and hit_scope.direct_health_loss and not _bypass_damage_block
	attack_value = resolve_scoped_damage((0 if is_damage_immune() else maxi(0,attack_value)) if direct_loss else resolve_damage(attack_value, bonus_damage, bonus_cap),hit_scope)
	if hit_scope != null and hit_scope.boss_damage_cap >= 0 and owner_character is ZB000Base:
		attack_value = mini(attack_value, hit_scope.boss_damage_cap)
	if combat:
		if combat_damage_filter.is_valid():
			attack_value = clampi(int(combat_damage_filter.call(attack_value)), 0, attack_value)
		if intercept_fatal_combat_damage(attack_value, direct_loss):
			attack_value = 0 # 本击完全被献祭抵消，不能继续消耗护甲。
		var before_armor: int = attack_value # 已减伤但尚未被临时护甲吸收的本次容量。
		if not direct_loss:
			attack_value = absorb_temporary_armor(attack_value)
		var armor_loss: int = maxi(0, before_armor - attack_value) # 只计算真正消耗的护甲，不把免死拦截算成实伤。
		var minimum: int = effective_combat_minimum_hp() # 原生Boss阈值及独立植物保护共用本体损失门禁。
		if minimum > 0:
			var capped: int = mini(attack_value, maxi(0, curr_hp - minimum)) # 保持原本体下限公式。
			floor_intercepted = capped < attack_value and minimum > combat_minimum_hp and owner_character is Plant000Base
			attack_value = capped
		if combat_body_filter.is_valid():
			attack_value = clampi(int(combat_body_filter.call(attack_value,hit_scope,receipt)),0,attack_value)
		body_loss = mini(attack_value, curr_hp) if was_alive else 0
		if attack_value > 0:
			combat_hp_damaged.emit(mini(attack_value, curr_hp))
		actual_loss = armor_loss + mini(attack_value, curr_hp) if was_alive else 0
		if was_alive and actual_loss > 0:
			combat_health_lost.emit(actual_loss)
	var previous_scope: CombatHitScope = active_body_hit_scope # 保存外层结算身份。
	active_body_hit_scope = hit_scope
	apply_body_loss(attack_value, hit_scope.death_cause if hit_scope != null else CombatHitScope.DeathCause.NORMAL)
	active_body_hit_scope = previous_scope
	if floor_intercepted and not is_death:
		CharacterSkillRuntime.report_plant_floor_intercept(owner_character as Plant000Base)
	if receipt is Dictionary:
		receipt["actual_loss"] = actual_loss
		receipt["body_loss"] = body_loss
		receipt["casualty"] = owner_character if was_alive and is_death else null
	# 本次血量变化是否允许触发掉落表现，由死亡掉落选项和额外条件共同决定。
	var is_drop = not (owner.is_death and not is_drop_on_death) and is_drop_2
	signal_hp_loss.emit(curr_hp, is_drop)

	## 如果有受击音效并且触发受击音效
	if sfx_be_attack_body != SoundManager.TypeBeAttackSFX.Null and trigger_be_attack_SFX:
		_play_hit_sound(sfx_be_attack_body)

	return curr_hp == 0

## 延迟命中也按当前视口复核；退场、存档恢复等强制生命调整照常执行。
func _can_receive_battle_view_hit() -> bool:
	if not is_instance_valid(owner_character):
		return true
	# 强制退场必须完成原生死亡通知；战斗处决和卸甲不能借旁路攻击迷雾。
	if _bypass_damage_block and owner_character.phase_allows_forced_loss():
		return true
	if not owner_character.phase_allows_hit():
		return false
	var hurt_box: HurtBoxComponent = owner_character.hurt_box_component # 正式战斗的敌方角色才主动启用视口限制。
	return not is_instance_valid(hurt_box) or hurt_box.is_in_battle_view()

## 播放 [param kind] 的受击声，锚定本体真实受击框。原版战场仍使用同一音效池。
func _play_hit_sound(kind: SoundManagerClass.TypeBeAttackSFX) -> void:
	var anchor: Node = owner_character.hurt_box_component if is_instance_valid(owner_character) else self # 命中组件代表可见接触面。
	SoundManager.play_be_attack_SFX(kind, anchor)

## 掉血死亡
##[is_drop:bool]是否有掉落body
## [param is_drop] 是否允许本次伤害触发掉落表现。
func Hp_loss_death(is_drop:=true):
	apply_unblocked_loss(get_all_hp(), BulletRegistry.AttackMode.Norm, is_drop, false)


## 非战斗生命调整，供卸甲、处决和存档恢复使用；保留护甲分流及原有死亡/掉落信号。
## [param amount] 调整量；[param mode] 分流类型；[param drop] 致死掉落；[param sfx] 音效；[param extra_drop] 额外掉落开关。
## [param hit_scope] 供明确的处决来源携带死因，缺省保持普通强制死亡。
func apply_unblocked_loss(amount: int, mode: BulletRegistry.AttackMode = BulletRegistry.AttackMode.Norm,
		drop: bool = true, sfx: bool = true, extra_drop: bool = true, hit_scope: CombatHitScope = null) -> void:
	var previous: bool = _bypass_damage_block # 保存嵌套调用前的状态，避免回调覆盖外层上下文。
	_bypass_damage_block = true
	Hp_loss(amount, mode, drop, sfx, extra_drop, 0, -1, null, hit_scope)
	_bypass_damage_block = previous

## 扣除 [param amount] 点本体生命，并仅在本次同步写入期间携带 [param cause]。
## 不替换死亡判定、掉落或受击信号；直接脚本写血仍默认普通死亡。
func apply_body_loss(amount: int, cause: CombatHitScope.DeathCause = CombatHitScope.DeathCause.NORMAL) -> void:
	var previous: CombatHitScope.DeathCause = _body_loss_cause # 死亡观察可能嵌套另一笔伤害，退出时恢复外层来源。
	_body_loss_cause = cause
	curr_hp -= amount
	_body_loss_cause = previous


## 可消耗临时护甲的扩展入口；没有护甲的角色保持原伤害数值。
## [param damage] 已完成减伤结算的非负伤害，返回进入本体生命的剩余量。
func absorb_temporary_armor(damage: int) -> int:
	return damage

## [param damage] 主伤害；[param bonus_damage] 同击附伤，负值按零处理。
## [param bonus_cap] 为易伤放大后的附伤上限，-1 不限制；随后统一结算一次格挡和减伤。
## 用总伤与主伤的整数差限制附伤，保留原有取整；后续减伤、护甲只会继续降低伤害。
func resolve_damage(damage: int, bonus_damage: int = 0, bonus_cap: int = -1) -> int:
	var bonus: int = maxi(0, bonus_damage) # 附伤不能抵消主伤或产生治疗。
	if _bypass_damage_block:
		return maxi(0, damage + (mini(bonus, bonus_cap) if bonus_cap >= 0 else bonus))
	if is_damage_immune():
		return 0
	var suppressed: bool = is_instance_valid(owner_character) and owner_character.negative_effects_suppressed() # 只抑制负面增伤，不改变正向防御。
	var degradation: float = 0.0 if suppressed else total_degradation_fraction() # 临时来源与永久劣化共用有效值。
	var amplification: float = 1.0 + degradation + (0.0 if suppressed else brittleness_stacks * 0.01 + stacked_vulnerability_fraction + temporary_vulnerability_fraction())
	amplification *= 1.0 + CharacterSkillRuntime.cold_vulnerability_for(owner_character)
	amplification *= 1.0 + CharacterSkillRuntime.armor_vulnerability_for(owner_character)
	amplification *= 1.0 + CharacterSkillRuntime.boss_vulnerability_for(owner_character)
	var amplified: int = maxi(0, roundi(float(damage + bonus) * amplification)) # 无附伤时逐值沿用旧计算。
	if bonus > 0 and bonus_cap >= 0:
		var primary: int = maxi(0, roundi(float(damage) * amplification)) # 本次主伤独立保留，不受附伤上限削减。
		amplified = primary + mini(bonus_cap, maxi(0, amplified - primary))
	if not suppressed and cactus_wound_stacks > 0 and (damage > 0 or bonus > 0):
		amplified += mini(cactus_wound_stacks, maxi(0, damage + bonus) * 2) # 微量高频伤害按本击封顶，不另发受击。
	var unblocked: int = damage_block.reduce(amplified) if damage_block.value != 0 else amplified # 零格挡保留非负伤害。
	if unblocked <= 0:
		return 0
	var independent_reduction: float = 0.0 # 没入疯狂按本次受击前的生命独立计算，80% 时保留实际两成承伤。
	if missing_health_reduction_per_percent > 0.0:
		independent_reduction = minf(missing_health_reduction_cap,
			missing_health_percent() * missing_health_reduction_per_percent)
	var resolved: int = damage_reduction.reduce(unblocked, independent_reduction) # 普通命中、护甲分流和预解析矩阵共用同一结果。
	# 原生免疫、强制调整与减伤之后只结算一次；保留后续护甲、硬上限及受击回执。
	if incoming_damage_factor != 1.0 and (incoming_damage_includes_hypno or not (owner_character is Zombie000Base and owner_character.is_hypno)):
		resolved = maxi(0, roundi(float(resolved) * incoming_damage_factor))
	# 余香独立乘入常规伤害，只在真正承伤者完成原减伤后结算一次。
	var friendly_scale: float = CharacterSkillRuntime.friendly_damage_scale_for(owner_character)
	return resolved if friendly_scale == 1.0 else roundi(float(resolved) * friendly_scale)

## 植物子类可在真实致死前完整拦截本击；普通生命、僵尸和僵王不改变原行为。
func intercept_fatal_combat_damage(_amount: int, _direct_loss: bool) -> bool:
	return false

## 当前有效的本体生命下限；植物子类可以合成限时来源，不覆盖Boss原字段。
func effective_combat_minimum_hp() -> int:
	return combat_minimum_hp

## [param source_id] 无敌效果的来源 ID；[param enabled] 为 true 时添加该来源，为 false 时移除。
func set_immunity_source(source_id: int, enabled: bool) -> void:
	if enabled:
		_immunity_sources[source_id] = true
	else:
		_immunity_sources.erase(source_id)
	_update_damage_immunity_tint()

## 原生无敌与战斗相位受击资格是不同的规则；只有原生无敌拥有红色状态表现。
func has_native_damage_immunity() -> bool:
	return damage_immune or not _immunity_sources.is_empty()

func is_damage_immune() -> bool:
	return has_native_damage_immunity() \
		or (is_instance_valid(owner_character) and not owner_character.phase_allows_hit())


## 按角色的实际无敌状态同步本体滤镜，死亡时移除滤镜。
func _update_damage_immunity_tint() -> void:
	if not is_instance_valid(owner_character) or not is_instance_valid(owner_character.body):
		return
	owner_character.body.set_damage_immunity_tint(has_native_damage_immunity() and not owner_character.is_death)


## [param amount] 有效格挡；独立染色通道避免与冰冻、受击和阶段颜色互相覆盖。
func _on_damage_block_changed(amount: int) -> void:
	if is_instance_valid(owner_character) and is_instance_valid(owner_character.body):
		owner_character.body.set_other_color(BodyCharacter.E_ChangeColors.DamageBlock,
			Color(0.72, 1.0, 0.96) if amount > 0 else Color.WHITE)

## [param amount] 主动生命成本；只扣本体，不能被护甲/减伤抵消，至少保留死亡阈值以上1生命。
## 返回实际消耗量；不制造受击/反伤事件。
func pay_health_cost(amount: int) -> int:
	if amount <= 0 or is_death:
		return 0
	var paid: int = mini(amount, maxi(0, curr_hp - death_hp - 1))
	if paid > 0:
		apply_body_loss(paid)
		signal_hp_loss.emit(curr_hp, false)
	return paid

## [param new_max] 存活单位的新上限。保留已损失生命点数；增加上限等额增加当前生命。
## 不发受击或治疗事件，不能用上限改变复活尸体。
func resize_combat_health(new_max: int) -> void:
	if is_death or new_max<=death_hp or max_hp==new_max:
		return
	var missing: int=maxi(0,max_hp-curr_hp)
	max_hp=new_max
	curr_hp=clampi(new_max-missing,death_hp+1,new_max)
	signal_hp_loss.emit(curr_hp,false)

## [param damage] 已结算原生防御的伤害；[param _scope] 可选真实伤害类别。默认不增加减伤。
func resolve_scoped_damage(damage: int,_scope: CombatHitScope) -> int:
	return damage
