## 植物专用生命组件：独立冰壳、可消耗临时护甲与单次有效伤害上限。
## 减伤后依次消耗冰壳和技能护甲；脚本强制死亡仍绕过二者。
extends HpComponent
class_name HpComponentPlant

## 临时护甲池；所有植物均可被守护技能授予护甲。
var bonus_armor: int = 0
## 独立战斗实例的脆体规则：减伤/免疫后仍有有效伤害时消耗全部真实血池。
## 已部署保护伞的实际范围减伤，独立于其他原生减伤。
var area_damage_reduction: float=0.0
## 独立场景范围承伤倍率，原生默认1。
var area_damage_taken_factor: float=1.0
var combat_fragile: bool = false
## 单次实际战斗伤害上限占最大生命的比例；0 表示不限制。
var max_single_hit_fraction: float = 0.0
## 独立非碾压单次上限；在实际范围承伤修饰后结算，原生秒杀/强制调整不受限。
var non_crush_hit_cap_fraction: float = 0.0
## 该株可以承接身后一格的战斗伤害。
var guards_rear_cell: bool = false
## 独立的原始伤害分担比例；原生全额守护优先，默认0不改变原版行为。
var share_rear_fraction: float=0.0
## 可选即时致死保护资格；已经消费的保护不能再把原生必杀变成普通伤害。
var combat_lethal_available: Callable
## 免疫直接爆炸并承接附近其他植物的爆炸伤害。
var intercepts_explosions: bool = false
## 原生即死碾压转为该比例的本体最大生命伤害；0 沿用原来规则。
var crush_health_fraction: float = 0.0
## 可选有限数值碾压伤害上限；仅主动声明该能力的物种启用。
var scoped_crush_cap_fraction: float = 0.0
## Shell-only protection and final per-hit cap; normal plants keep zero defaults.
var shell_transfer_multiplier: float = 0.0
var shell_negative_immunity: bool = false
var shell_hit_cap_fraction: float = 0.0

## Resolve the live same-cell shell for its actual normal-slot host only.
static func shell_guard_for(victim: Plant000Base) -> HpComponentPlant:
	if not is_instance_valid(victim) or not is_instance_valid(victim.plant_cell):
		return null
	var cell: PlantCell=victim.plant_cell
	if cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm)!=victim or victim.is_floor_companion():
		return null
	var shell: Variant=cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Shell)
	if not is_instance_valid(shell) or shell.is_death or shell.is_queued_for_deletion() or shell.is_being_relocated:
		return null
	return shell.hp_component as HpComponentPlant
## 将实际消耗的血池反击给来源。
var reflects_damage: bool = false
## 独立反伤比例，原生反伤默认一倍。
var reflect_damage_fraction: float = 1.0
## 护甲变化信号；与生命损失分开，不触发坚果破损外观。
signal bonus_armor_changed(amount: int)
## 护甲数值指示，仅存在护甲时显示，跟随生命值显示设置。
var _armor_label: Label
## 普通冻结的独立冰壳；只有本株生命组件持有，持久性由冰壳自身维护。
var _ice_shell: PlantIceShell = PlantIceShell.new()
## 当前可消耗的冰壳耐久；未冻结、死亡及退场时为零，不混入本体生命。
var ice_shell_hp: int:
	get:
		return _ice_shell.current_hp()

## 复用生命面板显示独立护甲，并显式绑定本株冰壳的生命周期。
func _ready() -> void:
	super()
	_armor_label = Label.new()
	_armor_label.name = "BonusArmorLabel"
	_armor_label.position = Vector2(-30.0, 14.0)
	_armor_label.add_theme_color_override("font_color", Color(0.48, 0.94, 1.0))
	_armor_label.add_theme_font_size_override("font_size", 12)
	_armor_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(%HpControl as Control).add_child(_armor_label)
	_update_armor_label()
	_ice_shell.setup(owner_character as Plant000Base, %HpControl as Control)

## 返回本株是否仍有普通冻结冰壳；不按剩余本体生命推算耐久。
func has_ice_shell() -> bool:
	return _ice_shell.is_active()

## 返回是否由猎人维持当前冻结，避免定时冻结覆盖持久性。
func has_persistent_ice_shell() -> bool:
	return _ice_shell.is_persistent()

## 在植物完成资格检查后准备持久冰壳，返回是否首次授予；不会补满已有壳。
func begin_persistent_ice_shell(durability: int=PlantIceShell.MAX_HP) -> bool:
	return _ice_shell.begin_persistent(durability)

## 热源消融普通冰壳的 [param fraction] 最大耐久比例；不对本体、临时护甲或深寒造成伤害。
## 返回本次实际消耗的冰壳耐久。破壳继续由唯一冰壳对象负责。
func melt_ice_shell(fraction: float) -> int:
	if not is_finite(fraction) or fraction <= 0.0 or not _ice_shell.is_active():
		return 0
	var amount: int = maxi(1, roundi(_ice_shell.capacity() * minf(1.0, fraction))) # 使用本壳实际容量，而非固定耐久。
	return amount - _ice_shell.absorb(amount)

## 植物原实例换格时同步冰壳代理的行与几何，不重新生成或恢复冰壳。
func sync_ice_shell_target() -> void:
	_ice_shell.sync_target_placement()

## [param amount] 正数表示新授护甲；[param maximum] 可选总护甲上限，-1 无限。
## 返回实际增加的护甲，护甲上限不影响今后其他来源的授予规则。
func grant_bonus_armor(amount: int, maximum: int = -1) -> int:
	if amount <= 0 or is_death or owner_character.is_death:
		return 0
	var granted: int = amount if maximum < 0 else mini(amount, maxi(0, maximum - bonus_armor)) # 仅记录未超过本次上限的新增护甲。
	if granted <= 0:
		return 0
	bonus_armor += granted
	bonus_armor_changed.emit(bonus_armor)
	_update_armor_label()
	return granted

## [param damage] 已完成原版减伤；先消耗冰壳，再消耗技能护甲，余量进入本体生命。
func absorb_temporary_armor(damage: int) -> int:
	damage = _ice_shell.absorb(damage)
	if damage <= 0 or bonus_armor <= 0:
		return maxi(0, damage)
	var absorbed: int = mini(damage, bonus_armor) # 冰壳之后仅消耗实际存在的技能护甲。
	bonus_armor -= absorbed
	bonus_armor_changed.emit(bonus_armor)
	_update_armor_label()
	return damage - absorbed

## 冰壳和技能护甲均不参与生命百分比与自动回复，仅加入总可消耗血量查询。
func get_all_hp() -> int:
	return curr_hp + bonus_armor + ice_shell_hp

## [param attack_value] 和 [param bonus_damage] 是同次命中；[param bonus_cap] 保留原附伤限制。
## [param mode]、[param drop]、[param sfx] 和 [param extra_drop] 沿用伤害表现设置。
## [param receipt] 记录真实承伤者，[param hit_scope] 保存伤害来源和实际受击资格。返回原目标是否死亡。
func Hp_loss(attack_value: int, mode: BulletRegistry.AttackMode = BulletRegistry.AttackMode.Norm,
		drop = true, sfx: bool = true, extra_drop: bool = true, bonus_damage: int = 0,
		bonus_cap: int = -1, receipt: Variant = null, hit_scope: CombatHitScope = null):
	if _bypass_damage_block or is_death or attack_value + maxi(0, bonus_damage) <= 0:
		return super.Hp_loss(attack_value, mode, drop, sfx, extra_drop, bonus_damage, bonus_cap, receipt, hit_scope)
	var impact: CombatHitScope.PlantImpact = hit_scope.plant_impact if hit_scope != null else CombatHitScope.PlantImpact.DIRECT # 历史调用默认为普通伤害。
	PlantDamageDistribution.apply(self,attack_value,mode,drop,sfx,extra_drop,bonus_damage,bonus_cap,receipt,hit_scope)
	if impact == CombatHitScope.PlantImpact.CRUSH and is_instance_valid(owner_character) and not is_death:
		(owner_character as Plant000Base).show_crush_contact()
	return is_death

## 不凋花只限制本体损失，保留实际物种死亡阈值和最大生命；低于下限不倒扣或回血。
func effective_combat_minimum_hp() -> int:
	var minimum: int = CharacterSkillRuntime.plant_health_floor_for(owner_character as Plant000Base)
	if minimum <= 0:
		return combat_minimum_hp
	return maxi(combat_minimum_hp, mini(max_hp, maxi(death_hp + 1, minimum)))

## 返回实际战局已有的光照守护运行时；无路灯花词条时不创建额外对象。
func _plantern_runtime() -> Node:
	var game: MainGameManager = Global.main_game # 仅在本体属于该场战斗时读取。
	return game.get_node_or_null(^"PlanternPromotionRuntime") if is_instance_valid(game) and game.is_ancestor_of(owner_character) else null

## [param scope] 为原攻击归因；只有真实爆炸进入独立保护账本。
func try_plantern_blast(scope: CombatHitScope) -> bool:
	if scope == null or scope.plant_impact != CombatHitScope.PlantImpact.EXPLOSION:
		return false
	var runtime: Node = _plantern_runtime() # 无灯时保留原生高坚果与保护伞路径。
	return runtime != null and runtime.intercept_explosion(owner_character as Plant000Base, scope)

## [param perform] 仅查询或实际消费一盏灯，明确的非战斗强制移除不走此接口。
func try_plantern_sacrifice(perform: bool, notify: bool = true) -> bool:
	var runtime: Node = _plantern_runtime() # 濒死才查询来源，不在普通伤害中轮询。
	return runtime != null and runtime.sacrifice(owner_character as Plant000Base, perform, notify)

## [param amount] 是经过减伤和单击限制后、尚未消耗护甲的伤害。
## [param direct_loss] 为 true 时护甲不参与；献祭必须完全免除本击而非事后复活。
func intercept_fatal_combat_damage(amount: int, direct_loss: bool) -> bool:
	if amount <= 0 or effective_combat_minimum_hp() > death_hp:
		return false
	var lethal_amount: int = (curr_hp if direct_loss else get_all_hp()) - death_hp # 含有效护甲的死亡门槛。
	return amount >= lethal_amount and try_plantern_sacrifice(true, false)

## 尝试用当前防护处理 [param scope] 所描述的原生必杀。返回 true 时调用者无需执行原生即死。
func intercept_lethal_plant_hit(scope: CombatHitScope) -> bool:
	if is_damage_immune() or Plant038UmbrellaLeaf.absorb_blast(owner_character as Plant000Base, scope) or try_plantern_blast(scope):
		return true
	if PlantDamageDistribution.transfer_shell(self,get_all_hp(),BulletRegistry.AttackMode.Penetration,false,false,true,0,-1,null,scope.with_added_tags(CombatHitScope.HitTag.PLANT_INSTANT_LETHAL)):
		return true
	var recipient: HpComponentPlant = _impact_recipient(scope.plant_impact) # 先确定实际承伤者。
	if recipient == null:
		return true
	var crush: bool = scope.plant_impact == CombatHitScope.PlantImpact.CRUSH # 只有碾压可用监牢转换。
	var protection: bool=bool(combat_lethal_available.call(scope)) if combat_lethal_available.is_valid() else combat_damage_filter.is_valid() or combat_body_filter.is_valid()
	if recipient == self and not protection and effective_combat_minimum_hp() <= death_hp and (not crush or crush_health_fraction<=0.0) and PlantDamageDistribution.share_guard(self,scope)==null:
		return try_plantern_sacrifice(true)
	var amount: int=get_all_hp()
	if crush and recipient.crush_health_fraction>0.0:
		amount=floori(recipient.max_hp*recipient.crush_health_fraction)
	var lethal_scope:CombatHitScope=scope.with_added_tags(CombatHitScope.HitTag.PLANT_INSTANT_LETHAL) # 与同击去重账本共享，但不污染其它伤害的归因。
	if recipient==self:
		PlantDamageDistribution.apply(self,amount,BulletRegistry.AttackMode.Penetration,false,false,true,0,-1,null,lethal_scope)
	else:
		recipient._receive_plant_hit(amount,BulletRegistry.AttackMode.Penetration,false,false,true,0,-1,null,lethal_scope)
	return true

## 已经路由的 [param amount] 与同击 [param bonus] 从这里进入原生生命，绕过再次选择护卫。
## [param mode]、[param drop]、[param sfx]、[param extra_drop]、[param bonus_cap] 沿用原生选项。
## [param receipt] 可接收结果，[param scope] 保留攻击者和死因，反伤读取原生确认的实际损失。
func _receive_plant_hit(amount: int, mode: BulletRegistry.AttackMode, drop: bool, sfx: bool,
		extra_drop: bool, bonus: int, bonus_cap: int, receipt: Variant, scope: CombatHitScope) -> void:
	var result: Variant = receipt # 仅当需要反伤且调用者未请求回执时才创建。
	var reflect: bool = reflects_damage and scope != null and scope.attacker_id != 0
	if reflect and not result is Dictionary:
		result = {}
	super.Hp_loss(amount, mode, drop, sfx, extra_drop, bonus, bonus_cap, result, scope)
	if reflect:
		reflect_plant_loss(int(result.get("actual_loss", 0)), scope)

## 把 [param loss] 点实际损失还给 [param scope] 记录的活体来源；僵王反伤比例为十分之一。
func reflect_plant_loss(loss: int, scope: CombatHitScope) -> void:
	if not reflects_damage or loss <= 0 or scope == null or not is_instance_id_valid(scope.attacker_id):
		return
	var attacker := instance_from_id(scope.attacker_id) as Character000Base # 延迟弹体允许来源已经离场。
	if not is_instance_valid(attacker) or attacker.is_death or attacker.is_queued_for_deletion() \
			or not attacker.is_inside_tree() or not (attacker is Zombie000Base or attacker is ZB000Base or attacker is EnemyStructureBase):
		return
	var damage: int = floori(loss * reflect_damage_fraction * (0.1 if attacker is ZB000Base else 1.0)) # 护甲及僵王阶段门禁仍由攻击者本身结算。
	if damage > 0:
		var scope_now := CombatHitScope.for_plant_attack(owner_character)
		if scope_now.permits_target(attacker):
			attacker.be_attacked_bullet(damage, BulletRegistry.AttackMode.Norm, true, false, 0, -1, null, scope_now)

## 为 [param impact] 选一个真实承伤组件。null 表示直接爆炸被铁铠免疫。
func _impact_recipient(impact: CombatHitScope.PlantImpact) -> HpComponentPlant:
	var victim := owner_character as Plant000Base # 用原目标的正式占格确定守护范围。
	if victim == null or not victim.is_inside_tree() or victim.is_queued_for_deletion():
		return self
	if impact == CombatHitScope.PlantImpact.EXPLOSION:
		if intercepts_explosions:
			return null
		var iron: HpComponentPlant = _closest_explosion_guard(victim) # 专用范围守护优先承接爆炸。
		if iron != null:
			return iron
	for occupied: PlantCell in victim.battle_placement_cells: # 多格植物可由任一实际占格前方的高坚果承伤。
		if not is_instance_valid(occupied) or occupied.board == null:
			continue
		var guard: HpComponentPlant = _guard_in(occupied.board.right_of(occupied), victim) # 向右是正面；沿棋盘拓扑匹配同平台一格。
		if guard != null and guard.guards_rear_cell:
			return guard
	return self

## 为 [param victim] 找周围一格范围内最近的铁铠。同距离优先较早的植物实例。
func _closest_explosion_guard(victim: Plant000Base) -> HpComponentPlant:
	var chosen: HpComponentPlant = null # 当前最合适的承伤者。
	var closest: int = 0 # 最短逻辑格距。
	var chosen_id: int = 0 # 平手时稳定选择。
	for origin: PlantCell in victim.battle_placement_cells: # 每个真实占格至多检查 3×3 个规则地址。
		if not is_instance_valid(origin) or origin.board == null or origin.board_definition == null:
			continue
		for candidate: PlantCell in _explosion_cells(origin): # 显式布局只沿一步邻接查询。
			var iron: HpComponentPlant = _guard_in(candidate, victim) # 同格其他种植层也可由铁铠保护。
			if iron == null or not iron.intercepts_explosions:
				continue
			var difference: Vector2i = candidate.row_col - origin.row_col # 按拓扑格距决定优先级。
			var distance: int = absi(difference.x) + absi(difference.y)
			var identity: int = iron.owner_character.get_instance_id() # 平手只接受较早的真实实体。
			if chosen == null or distance < closest or (distance == closest and identity < chosen_id):
				chosen = iron
				closest = distance
				chosen_id = identity
	return chosen

## 返回 [param origin] 同平台 3×3 的现存格子；稀疏棋盘跳过空地址。
static func _explosion_cells(origin: PlantCell) -> Array[PlantCell]:
	var board: BoardRuntime = origin.board # 使用此刻的棋盘及平台状态。
	if origin.board_definition.explicit_neighbors:
		return board.neighbors(origin)
	var cells: Array[PlantCell] = [] # 普通棋盘至多九次字典查找。
	for row: int in range(-1, 2): # 上一行、当前行、下一行。
		for column: int in range(-1, 2): # 前后只取一步。
			var cell: PlantCell = board.cell_at(origin.row_col + Vector2i(row, column))
			if cell != null and cell.board_definition.surface_id == origin.board_definition.surface_id:
				cells.append(cell)
	return cells

## 检查 [param cell] 普通层的活体守护者；[param victim] 永远不会被视为自己的护卫。
static func _guard_in(cell: PlantCell, victim: Plant000Base) -> HpComponentPlant:
	if cell == null:
		return null
	var entry: Variant = cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm) # 高坚果登记在普通占位层。
	if not is_instance_valid(entry) or entry == victim or entry.is_death or entry.is_queued_for_deletion() \
			or not entry.is_inside_tree() or entry.is_being_relocated:
		return null
	return entry.hp_component as HpComponentPlant

## 所有前置减伤先结算，再施加单次上限，最后进入可消耗护甲。
## [param damage] 主伤；[param bonus_damage] 同击附伤；[param bonus_cap] 为附伤上限，-1 不限制。
func resolve_damage(damage: int, bonus_damage: int = 0, bonus_cap: int = -1) -> int:
	var resolved: int = super.resolve_damage(damage, bonus_damage, bonus_cap) # 主伤与附伤共用植物单次上限。
	if combat_fragile and not _bypass_damage_block and resolved > 0:
		return maxi(resolved, get_all_hp()) # 原生护甲吸收、生命路由和死亡信号照常完成。
	if _bypass_damage_block or max_single_hit_fraction <= 0.0:
		return resolved
	if crush_health_fraction > 0.0:
		return mini(resolved, floori(float(max_hp) * max_single_hit_fraction))
	return mini(resolved, maxi(1, ceili(float(max_hp) * max_single_hit_fraction)))

## 处决与铲除无视护甲池；当生命被强制清空时一并清除幽灵护甲。
## [param amount] 为强制损失；[param mode]、[param drop]、[param sfx]、[param extra_drop] 沿用基类表现参数。
## [param hit_scope] 只传递本次命中资格和死因，普通铲除无需提供。
func apply_unblocked_loss(amount: int,
		mode: BulletRegistry.AttackMode = BulletRegistry.AttackMode.Norm,
		drop: bool = true, sfx: bool = true, extra_drop: bool = true, hit_scope: CombatHitScope = null) -> void:
	if amount >= curr_hp and bonus_armor > 0:
		bonus_armor = 0
		bonus_armor_changed.emit(0)
		_update_armor_label()
	super.apply_unblocked_loss(amount, mode, drop, sfx, extra_drop, hit_scope)

## 仅在独立技能护甲存在时显示第二行，不改写冰壳或本体标签。
func _update_armor_label() -> void:
	if is_instance_valid(_armor_label):
		_armor_label.visible = bonus_armor > 0
		_armor_label.text = "护甲 %d" % bonus_armor

## [param damage] 原生结算结果；[param scope] 实际范围伤害归因。强制损血和单体伤害不受保护伞影响。
func resolve_scoped_damage(damage: int,scope: CombatHitScope) -> int:
	if _bypass_damage_block:
		return damage
	var resolved:int=damage # 保留已有范围承伤和无归因的普通伤害。
	if scope!=null and (scope.plant_impact==CombatHitScope.PlantImpact.EXPLOSION or (scope.hit_tags&CombatHitScope.HitTag.AREA)!=0):
		resolved=roundi(damage*(1.0-clampf(area_damage_reduction,0.0,1.0))*area_damage_taken_factor)
	if non_crush_hit_cap_fraction>0.0 and (scope==null or (scope.plant_impact!=CombatHitScope.PlantImpact.CRUSH and (scope.hit_tags&CombatHitScope.HitTag.PLANT_INSTANT_LETHAL)==0)):
		# 最大生命的2%使用向下取整，不能在后续范围倍率中再次超出上限。
		resolved=mini(resolved,maxi(1,floori(float(max_hp)*non_crush_hit_cap_fraction)))
	if scoped_crush_cap_fraction>0.0 and scope!=null and scope.plant_impact==CombatHitScope.PlantImpact.CRUSH:
		resolved=mini(resolved,maxi(1,floori(max_hp*scoped_crush_cap_fraction)))
	if shell_hit_cap_fraction>0.0:
		var fraction: float=crush_health_fraction if scope!=null and scope.plant_impact==CombatHitScope.PlantImpact.CRUSH else shell_hit_cap_fraction
		resolved=mini(resolved,maxi(1,floori(max_hp*fraction)))
	return resolved
