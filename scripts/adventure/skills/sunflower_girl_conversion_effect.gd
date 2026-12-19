## 光能转换锁定最靠近屋子的敌方落点，接触时原子结算阳光费用和三乘三爆炸。
extends CharacterSkillEffect

## 向日葵娘短时战场演出层。
const Visual = preload("res://scripts/adventure/skills/sunflower_girl_field_visual.gd")
## 爆炸允许一般行动状态；已被拖走的敌人由原技能接管。
const BLAST_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm \
	| Zombie000Base.E_BeAttackStatusZombie.IsJump | Zombie000Base.E_BeAttackStatusZombie.IsDownPool \
	| Zombie000Base.E_BeAttackStatusZombie.IsSky | Zombie000Base.E_BeAttackStatusZombie.IsDownGround \
	| Zombie000Base.E_BeAttackStatusZombie.IsJumpInPool

## 返回 [param rank] 级的费用、范围与基础伤害。
func rank_description(rank: int) -> String:
	return "消耗 %d 点阳光，以最靠近屋子的敌方单位所在格为中心，在 3×3 内造成 %d 点爆炸基础伤害。僵王承受一半。开战即可使用。" % [sun_cost(rank), _damage(rank)]

## 返回 [param rank] 的费用和基础伤害，供研究所同屏对比。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"阳光消耗": str(sun_cost(rank)), "伤害": str(_damage(rank))}

## 返回 [param rank] 的阳光消耗，按钮与触地结算使用同一档位。
func sun_cost(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(180.0, 100.0, rank))

## [param context] 仍有效时允许锁定目标；运行时另外校验可用余额。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active()

## 为 [param context] 锁定一个实际入场的敌方格，交给 [param resolve] 在光爆接触帧复核。
func begin(context: CharacterSkillContext, resolve: Callable) -> bool:
	var center: PlantCell = _front_cell(context) # 优先按脚点或真实受击框确认场上最前方单位。
	if center == null:
		return false
	var centers: Array[PlantCell] = [center] # 爆心和演出共用同一个格引用。
	return Visual.play_impact(context.state_source(), Visual.Motif.CONVERSION, centers,
		resolve.bind(_detonate.bind(context, weakref(center))), resolve.bind(Callable()))

## 查找 [param context] 内最靠近屋子的合法敌方单位所在格。
static func _front_cell(context: CharacterSkillContext) -> PlantCell:
	var center: PlantCell # 无可落点时取消施放。
	var front_x: float = INF # 越小越靠近屋子。
	for target: Character000Base in context.hostile_targets(true, true): # 僵王和可破坏设施也可成为爆心。
		if not CombatExplosion.can_hit_plant_blast(target, target.lane, -1, BLAST_STATES):
			continue
		var x: float = CharacterSkillTargetQuery.grid_target_point(target).x # 使用索敌真正采用的位置。
		if x >= front_x:
			continue
		var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(context.board, target) # 盘外单位不消费落点。
		if cell != null:
			center = cell
			front_x = x
	return center

## 在 [param center_ref] 的格上结算 [param context] 的爆炸；地块消失或实伤为零时撤销本次费用。
func _detonate(context: CharacterSkillContext, center_ref: WeakRef) -> bool:
	var center: PlantCell = center_ref.get_ref() as PlantCell # 过场中被拆除的地块不会阻止运行时释放在途预约。
	var cells: Array[PlantCell] = CharacterSkillTargetQuery.grid_footprint(context.board, center) # 按触地时仍有效的实际格。
	var slots: CardSlotBattle = context.sun_slots() # 连同费用重新核验起手期间发生的变动。
	if slots == null or cells.is_empty():
		return false
	var targets: Array[Character000Base] = [] # 先验证范围内有人，再尝试扣费。
	for target: Character000Base in context.hostile_targets(true, true): # 承伤方在同一事先快照上去重。
		if not CombatExplosion.can_hit_plant_blast(target, target.lane, -1, BLAST_STATES):
			continue
		var inside: bool = cells.has(CharacterSkillTargetQuery.grid_target_cell(context.board, target)) # 首先检查本体落格。
		if inside or (target is ZB000Base and CombatExplosion.overlaps_grid_hurtbox(target, cells)):
			targets.append(target)
	if targets.is_empty():
		return false
	var paid: int = slots.try_spend_sun(sun_cost(context.rank)) # 在同步爆炸前保留余额；-1 表示涨落后不够。
	if paid < 0:
		return false
	var scope: CombatHitScope = CombatHitScope.for_area() # 同一爆心只结算真实承伤者一次。
	scope.hit_tags |= CombatHitScope.HitTag.EXPLOSION
	var receipt: Dictionary = {} # 收集实际防具、本体与转伤结果。
	var applied: bool = false # 入账成功需要至少一笔实际战斗损失。
	var damage: int = _damage(context.rank) # 用等级基础值，僵王按一半进入各自的原生防御。
	for target: Character000Base in targets: # 前一击可能同步结束或移除后续敌人。
		if not CharacterSkillTargetQuery.is_valid_hostile(context, target):
			continue
		receipt.clear()
		CombatExplosion.hit_plant_blast_target(target, roundi(damage * 0.5) if target is ZB000Base else damage,
			false, 1.0, scope, receipt)
		applied = CombatHitScope.receipt_loss(receipt) > 0 or applied
	if not applied and paid > 0 and is_instance_valid(slots):
		slots.sun_value += paid
	return applied

## 返回 [param rank] 的爆炸基础伤害。
static func _damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(1500.0, 2800.0, rank))
