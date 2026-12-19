## 电能伤害的几何稳定性证明。只证明本次原生结算不会触发未知同步回调，
## 绝不跳过命中、护甲、伤害信号或死亡规则。不能证明时必须失效。
extends RefCounted

const NATIVE_ZOMBIE = preload("res://scripts/character/zombie/zombie_001_norm.gd")
const NATIVE_HP = preload("res://scripts/character/components/hp_component/component_hp_zombie.gd")
const NATIVE_BODY = preload("res://scripts/character/components/body_character.gd")
const NATIVE_STAGE = preload("res://scripts/character/components/hp_component/component_hp_stage_change.gd")
const NATIVE_TRANSFER = preload("res://scripts/character/components/damage_transfer_effect.gd")
const NATIVE_BLOCK = preload("res://scripts/character/components/damage_block_effect.gd")
const NATIVE_REDUCTION = preload("res://scripts/character/components/damage_reduction_effect.gd")

enum Flag { BASE = 1, BODY = 2, ARMOR = 4 }

## 同一同步区间内，同一原生角色对相同基础场伤的结算证明。
## 只缓存不依赖当前血量的计算。每一击仍须确认不跨血线、不触发刷新并走生命组件。
class DamageWindow:
	## 此区间内未更换的原生生命组件。
	var hp: HpComponentZombie
	## 产生缓存的基础伤害，不同星级或修饰不能共用。
	var base_damage: int
	## 原生本体减伤后的伤害。命中防具时它是本击消耗的保守上限。
	var loss: int
	## 仅命中一类防具时为真。防具破坏前不可能跨入本体。
	var armor: bool
	## 当前对应血池必须保持在此值之上，不能跨越防具破坏、死亡和外观边界。
	var floor_hp: int
	## 只有正式伤害会更新当前自然波时才需要重复检查刷新边界。
	var watch_wave: bool

## 只在一轮矩阵脉冲中存活，任何未审计的命中都会清空全部槽位。
class State:
	## 按候选顺序记录已核对的原生信号。
	var flags := PackedByteArray()
	## 与 [member flags] 同序。没有稳定证明的角色继续逐击走完整入口。
	var windows: Array[DamageWindow] = []

	## 为 [param count] 个候选建立空表。
	func prepare(count: int) -> void:
		flags.resize(count)
		windows.resize(count)

	## 失效后允许下一段重新核验，不跨越任何未知回调。
	func invalidate() -> void:
		flags.fill(0)
		windows.fill(null)


## [param audit] 的 [param slot] 已通过本次原生审计。[param hp] 的 [param base_damage] 对应 [param loss]。
## 只允许不会溢出的普通一类防具或普通本体。忽略损血减伤与视口外对象。
## [param scope] 仅限普通矩阵新建的独立份额。若本击可直接交付给生命组件则返回真。
static func try_open_window(audit: State, slot: int, hp: HpComponentZombie, base_damage: int, loss: int,
		scope: CombatHitScope) -> bool:
	if not scope.can_claim(hp.owner_character) or hp.missing_health_reduction_per_percent > 0.0 \
			or not hp._can_receive_battle_view_hit() or slot >= audit.windows.size():
		return false
	var window := DamageWindow.new() # 首击已逐项核验减伤、监听、阶段与波次状态。
	window.hp = hp
	window.base_damage = base_damage
	window.loss = loss
	window.armor = hp.curr_hp_armor1 > 0
	window.watch_wave = (hp.owner_character as Zombie000Base).signal_zombie_hp_loss.has_connections()
	var stage: HpStageChangeComponent = hp.owner_character.hp_stage_change_component # 监听及脚本已由 resolve 核验。
	var thresholds: Array[int] = stage.boundary_value_hp_armor1 if window.armor else stage.boundary_value_hp # 当前目标血池的全部换装线。
	var current: int = stage.curr_hp_armor1_stage if window.armor else stage.curr_hp_stage # 已完成的最后阶段。
	window.floor_hp = 0 if window.armor else maxi(maxi(0, hp.death_hp), hp.combat_minimum_hp)
	for index: int in range(maxi(0, current + 1), thresholds.size()): # 不要求阈值有序。
		window.floor_hp = maxi(window.floor_hp, thresholds[index])
	if (hp.curr_hp_armor1 if window.armor else hp.curr_hp) - loss <= window.floor_hp:
		return false
	audit.windows[slot] = window
	hp.apply_verified_real_hit(loss, scope)
	return true


## [param window] 属于 [param game] 内 [param zombie] 当前的无回调区间。
## 对本株的 [param scope] 逐击消费承伤资格。可能跨阶段或刷新时返回失败，交还完整结算。
static func try_window(window: DamageWindow, game: MainGameManager, zombie: Zombie000Base, scope: CombatHitScope) -> bool:
	var remaining: int = window.hp.curr_hp_armor1 if window.armor else window.hp.curr_hp # 本段未触发任何破甲、掉落或护甲授予。
	if remaining - window.loss <= window.floor_hp or (window.watch_wave and not _wave_stable(game, zombie, window.loss)):
		return false
	window.hp.apply_verified_real_hit(window.loss, scope)
	return true

## 在 [param game] 内核验 [param zombie]、[param hp] 和 [param scope] 的普通伤害路径。
## [param base_damage] 按正式减伤计算，[param audit] 可在 [param slot] 复用监听检查。
## 返回非负预结算伤害表示可继续使用当前几何，-1 表示正式路径重新计算。
static func resolve(game: MainGameManager, zombie: Zombie000Base, hp: HpComponentZombie,
		scope: CombatHitScope, base_damage: int, audit: State = null, slot: int = 0) -> int:
	if not is_instance_valid(hp) or hp.is_death or hp.bonus_armor != 0 \
			or hp._bypass_damage_block or hp._resolving_hit or hp._handling_transferred_hit \
			or hp.armor1_fixed_damage_per_hit != 0 or hp.hit_barrier_charges != 0 \
			or hp.body_hit_cap_fraction > 0.0 or hp.combat_body_filter.is_valid() or not _plain_scope(scope):
		return -1
	var checked: int = audit.flags[slot] if audit != null else 0
	var stage: HpStageChangeComponent = zombie.hp_stage_change_component
	if not (checked & Flag.BASE):
		if not _native_observers(game,zombie,hp,stage):
			return -1
		checked |= Flag.BASE
	if hp.damage_transfer.has_sources():
		return -1
	var damage: int = hp.resolve_damage(base_damage)
	# 自然刷新的同步边界可能产生新角色或改变其它角色，必须使用原路径。
	if not _wave_stable(game,zombie,damage):
		return -1
	if damage > 0:
		if hp.curr_hp_armor1 > 0:
			if not hp._gear_vulnerability_sources.is_empty() \
					or hp.curr_hp_armor1 <= damage \
					or not _stays_in_stage(hp.curr_hp_armor1-damage,stage.curr_hp_armor1_stage,stage.boundary_value_hp_armor1):
				return -1
			if not (checked & Flag.ARMOR):
				if hp.armor_1_control.is_visible_in_tree() and not _plain_display(hp.label_hp_armor_1, hp.progress_bar_hp_armor_1):
					return -1
				if hp.armor1_reduction == null or hp.armor1_reduction.get_script() != NATIVE_REDUCTION \
						or not _only_listener(hp.signal_hp_armor1_loss,stage.judge_body_change_armor.bind(true)):
					return -1
				checked |= Flag.ARMOR
		else:
			if hp.curr_hp-damage <= maxi(0,hp.death_hp) \
					or not _stays_in_stage(hp.curr_hp-damage,stage.curr_hp_stage,stage.boundary_value_hp):
				return -1
			if not (checked & Flag.BODY):
				if hp.is_visible_in_tree() and not _plain_display(hp.label_hp, hp.progress_bar_hp):
					return -1
				if not _only_listener(hp.signal_hp_loss,stage.judge_body_change):
					return -1
				checked |= Flag.BODY
	if audit != null:
		audit.flags[slot]=checked
	return damage


## 生命值属性仍在每次命中时同步写入 [param label] 和 [param bar]。原生文本的重排在空闲帧执行，
## 读条的值变化可同步调用外部监听。自定义控件及存在监听的血条必须走完整结算和几何失效。
static func _plain_display(label: Label, bar: ProgressBar) -> bool:
	return is_instance_valid(label) and label.get_script() == null and label.get_class() == &"Label" \
		and is_instance_valid(bar) and bar.get_script() == null and bar.get_class() == &"ProgressBar" \
		and not bar.value_changed.has_connections() and not bar.changed.has_connections() \
		and not label.minimum_size_changed.has_connections() and not label.item_rect_changed.has_connections() \
		and not bar.minimum_size_changed.has_connections() and not bar.item_rect_changed.has_connections()


static func _plain_scope(scope: CombatHitScope) -> bool:
	return scope == null or (scope.get_script() == CombatHitScope \
		and not scope.before_death.is_valid() and not scope.adjust_damage.is_valid() \
		and not scope.direct_health_loss and not scope.ignore_equipment \
		and not scope.maximum_health_loss and scope.execute_fraction <= 0.0)

## 只允许已审计的原生组件与监听链。包括新增的 combat_damage_resolved 信号。
static func _native_observers(game: MainGameManager, zombie: Zombie000Base,
		hp: HpComponentZombie, stage: HpStageChangeComponent) -> bool:
	if zombie.get_script() != NATIVE_ZOMBIE or hp.get_script() != NATIVE_HP \
			or hp.owner_character != zombie or hp.owner != zombie \
			or hp.received_attack.has_connections() or hp.combat_health_lost.has_connections() \
			or hp.combat_damage_resolved.has_connections():
		return false
	if hp.damage_transfer == null or hp.damage_transfer.get_script() != NATIVE_TRANSFER \
			or hp.damage_block == null or hp.damage_block.get_script() != NATIVE_BLOCK \
			or hp.damage_reduction == null or hp.damage_reduction.get_script() != NATIVE_REDUCTION:
		return false
	if not is_instance_valid(stage) or stage.get_script() != NATIVE_STAGE:
		return false
	if not _only_listener(hp.signal_zombie_hp_loss,zombie._relay_zombie_hp_loss):
		return false
	if not zombie.signal_zombie_hp_loss.has_connections():
		return true
	var manager: ZombieWaveRefreshManager = _wave_manager(game)
	return is_instance_valid(manager) and _only_listener(zombie.signal_zombie_hp_loss,manager.judge_half_refresh)

static func _wave_manager(game: MainGameManager) -> ZombieWaveRefreshManager:
	if not is_instance_valid(game):
		return null
	var roster: ZombieManager = game.zombie_manager
	if not is_instance_valid(roster) or not is_instance_valid(roster.zombie_wave_manager) \
			or roster.get_script().resource_path != "res://scripts/manager/zombie_manager/zombie_manager.gd":
		return null
	var manager: ZombieWaveRefreshManager=roster.zombie_wave_manager.zombie_wave_refresh_manager
	if not is_instance_valid(manager) or manager.zombie_manager != roster \
			or manager.get_script().resource_path != "res://scripts/manager/zombie_manager/zm_zombie_wave_refresh_manager.gd":
		return null
	return manager

## 同源血量通知仍会完整执行，只在可能引发同步刷新时弃用稳定证明。
static func _wave_stable(game: MainGameManager,zombie: Zombie000Base,damage: int) -> bool:
	if not zombie.signal_zombie_hp_loss.has_connections():
		return true
	var manager: ZombieWaveRefreshManager=_wave_manager(game)
	if not is_instance_valid(manager):
		return false
	if manager._classic_spawn_timing or zombie.curr_wave != manager.curr_wave \
			or manager.curr_can_refresh_type != ZombieWaveRefreshManager.E_RefreshType.HalfRefresh:
		return true
	return manager.wave_current_health-damage > manager.refresh_health \
		and manager.zombie_manager.natural_refresh_zombie_count > 0

static func _stays_in_stage(remaining: int, stage_index: int, thresholds: Array[int]) -> bool:
	for index: int in range(maxi(0,stage_index+1),thresholds.size()):
		if remaining <= thresholds[index]:
			return false
	return true

static func _only_listener(hook: Signal, listener: Callable) -> bool:
	for connection: Dictionary in hook.get_connections():
		if connection["callable"] != listener:
			return false
	return true
