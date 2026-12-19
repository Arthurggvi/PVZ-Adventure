## 每枚电球的半秒放电结算及独立电弧表现。
extends RefCounted
class_name ElectricPeaBolt

## 独立的分段电弧、分叉与命中画布，按出手等阶配色且不参与结算。
const ArcVisual = preload("res://scripts/fx/electric_pea_arc_visual.gd")
## 过火引爆的统一权重与真实扣血资格。
const TorchCharge = preload("res://scripts/adventure/research/torchwood_charge_ledger.gd")
## 未改写跨行覆盖的普僵脚本。派生脚本仍按自己的覆盖方法逐次核对。
const NATIVE_ZOMBIE = preload("res://scripts/character/zombie/zombie_001_norm.gd")
## 每次放电的半径，以棋盘实际横向格宽为单位。
const RANGE_CELLS: float = 2.0
## 折射比原始放电稍晚显示的游戏秒数；实际伤害仍在同一轮同步完成。
const JUMP_VISUAL_DELAY: float = 0.045
## 放电提示音；同一轮多道弧只播一次。
const SOUND: AudioStream = preload("res://assets/adventure/plants/electric_peashooter/audio/bolt_fire.tres")

## 判断 [param game] 内的 [param target] 是否覆盖 [param lane] 及相邻行，兼容多行目标。
static func covers_discharge_lane(game: MainGameManager,target: Character000Base,lane: int) -> bool:
	if target is ZB000Base or absi(target.lane-lane)<=1:
		return true
	if not target is Zombie000Base:
		return false
	var edge: int=lane+signi(target.lane-lane) # 只需检查朝目标方向最近的相邻行。
	return game.zombie_manager.is_lane_open(edge) and target.covers_attack_lane(edge)


## 从 [param origin] 向 [param lane] 附近放电。[param shot] 提供战斗来源，[param damage] 已计入弹体伤害比例。
## [param infusion] 和 [param ledger] 传递火炬附魔及其预算。[param cohort] 只在当前连续单段扫掠中有效。
static func discharge(shot: ElectricPeaShotContext, origin: Vector2, lane: int, damage: int,
		infusion: RefCounted = null, ledger: RefCounted = null, cohort: ElectricPeaFlightQuery.FlightCohort = null) -> void:
	var can_jump: bool = shot.promotions.jump_cells > 0.0 # 跳跃可够到原范围外的目标，仍在首击前冻结全体资格。
	var roster := ElectricPeaFlightQuery.raw_targets(shot.game) # 与单段飞行共用本步的只读名册。
	var positions := PackedVector2Array() # 同一次连续飞行内的中心，任何同步命中可使其失效。
	if cohort != null and cohort.sampled and is_same(roster, cohort.targets):
		positions = cohort.bolt_positions()
	var zombies: Array[Character000Base] = [] # 优先随机选僵尸。
	var structures: Array[Character000Base] = [] # 设施补足原始电弧名额。
	var radius_squared: float = pow(RANGE_CELLS * shot.cell_pitch.x, 2.0) # 格宽按发射位置换算。
	for index: int in roster.size(): # 先找原弧。空放电无须为从未触发的跳跃审查全场。
		if not positions.is_empty() and origin.distance_squared_to(positions[index]) > radius_squared:
			continue
		var reference: Variant = roster[index] # 距离初筛后仍按正式规则检查资格、行号和命中半径。
		if not is_instance_valid(reference) or not ElectricPeaFlightQuery.can_hit(reference):
			continue
		var target: Character000Base = reference # 按名册原序进入洗牌前的数组。
		if not covers_discharge_lane(shot.game, target, lane):
			continue
		if positions.is_empty() and origin.distance_squared_to(ElectricPeaFlightQuery.target_position(target)) > radius_squared:
			continue
		if target is EnemyStructureBase:
			structures.append(target)
		else:
			zombies.append(target)
	if zombies.is_empty() and structures.is_empty():
		return
	# 只在可能发生折射时建立额外名单。在洗牌和首次受击前，仍保留原圈外的合格目标。
	var candidates := ElectricPeaFlightQuery.all_targets(shot.game) if can_jump else roster # 无折射时仅引用现有名册。
	zombies.shuffle()
	structures.shuffle()
	zombies.append_array(structures)
	var visited: Dictionary[int, bool] = {} # 原始命中后才进入跳跃，避免抢占同轮主目标。
	var scope := CombatHitScope.new() # 防止不同电弧经保护者转移后重复扣同一实体。
	var impacts: Array[Vector2] = [] # 有实伤的原始电弧落点。
	var lanes: Array[int] = [] # 各个落点对应的攻击行。
	var strikes: int = 0 # 无敌碰撞仍保持原生放电名额与表现。
	var receipt: Dictionary = {} # 重用同一份回执，跳跃额外排除实际承伤的保护者。
	for reference: Variant in zombies: # 受击回调可能同步释放后续候选。
		if strikes >= shot.promotions.bolt_targets or not shot.is_active():
			break
		if not is_instance_valid(reference) or not ElectricPeaFlightQuery.can_hit(reference):
			continue
		var target: Character000Base = reference # 此时目标尚可读取落点和身份。
		var impact: Vector2 = ElectricPeaFlightQuery.target_position(target) # 扣血前保存，兼容致死命中。
		var impact_lane: int = shot.target_lane(target, impact) if can_jump else lane # 需要折射时保留扣血前的受击行。
		if can_jump:
			visited[target.get_instance_id()] = true
		if strikes == 0:
			SoundManager.play_sfx_with_pool(SOUND, -18.0)
		strikes += 1
		_show(shot, origin, impact)
		if shot.hit(target, damage, ElectricPeaShotContext.HitKind.ARC, scope, receipt, infusion == null) > 0:
			var recipient: Variant = receipt.get("recipient") # 转伤对象也不能在此轮被跳跃重复击中。
			if is_instance_valid(recipient):
				if can_jump:
					visited[recipient.get_instance_id()] = true
				if infusion != null:
					_apply_infusion(infusion, ledger, receipt)
			if can_jump:
				impacts.append(impact)
				lanes.append(impact_lane)
	for index: int in range(impacts.size()): # 每段原始实伤电弧最多折射一次，派生弧不再进入此列表。
		_jump(shot, impacts[index], lanes[index], damage, candidates, visited, scope, infusion, ledger)


## 从 [param origin] 所在 [param lane] 向最近的候选折射。
## [param shot] 和 [param damage] 沿用原弧；[param candidates]、[param visited] 与 [param scope] 共用本轮结算。
static func _jump(shot: ElectricPeaShotContext, origin: Vector2, lane: int, damage: int,
		candidates: Array[Character000Base], visited: Dictionary[int, bool], scope: CombatHitScope, infusion: RefCounted, ledger: RefCounted) -> void:
	var nearby: Array[int] = [] # 保留入选次序和原排序的等距行为。
	var distances := PackedFloat64Array() # 本次折射初筛后到结算前没有回调，每个目标只需读取一次落点。
	distances.resize(candidates.size())
	var reach: float = shot.promotions.jump_cells * shot.cell_pitch.x # 横向范围仍由发射格宽决定。
	for index: int in candidates.size(): # 本轮原弧和已承伤的保护者均不能重复折射。
		var reference: Variant = candidates[index] # 上一段放电可能释放目标。
		if not is_instance_valid(reference) or visited.has(reference.get_instance_id()):
			continue
		var target: Character000Base = reference # 每次原弧都可能改变目标行或命中中心。
		var single_lane: bool = target.get_script() == NATIVE_ZOMBIE # 原生单行僵尸的覆盖只由行号确定。
		if single_lane:
			if absi(target.lane - lane) > 1 or not is_instance_valid(target.hurt_box_component) \
					or not is_instance_valid(target.hurt_box_component.hurt_box_real):
				continue
		elif not ElectricPeaFlightQuery.can_hit(target) or (not target is ZB000Base and not covers_discharge_lane(shot.game, target, lane)):
			continue
		var impact: Vector2 = ElectricPeaFlightQuery.target_position(target) # 当前折射的真实落点。
		if absf(impact.x - origin.x) > reach or (target is ZB000Base and absi(shot.target_lane(target, impact) - lane) > 1):
			continue
		if single_lane and not ElectricPeaFlightQuery.can_hit(target):
			continue
		distances[index] = impact.distance_squared_to(origin)
		nearby.append(index)
	nearby.sort_custom(func(a: int, b: int) -> bool: # 仍按原来的严格小于比较，不更换等距目标的次序。
		return distances[a] < distances[b])
	for index: int in nearby: # 免疫或被护卫接走时继续检查后续候选。
		var reference: Variant = candidates[index] # 实扣可能改变下一目标，仍逐击重新核验资格和命中位置。
		if not shot.is_active():
			return
		if not is_instance_valid(reference) or not ElectricPeaFlightQuery.can_hit(reference):
			continue
		var target: Character000Base = reference # 回调后重新确认候选仍有效。
		var target_id: int = target.get_instance_id() # 致死后仍需登记原目标。
		var impact: Vector2 = ElectricPeaFlightQuery.target_position(target) # 致死命中也保留电弧终点。
		var receipt: Dictionary = {}
		if shot.hit(target, damage, ElectricPeaShotContext.HitKind.JUMP, scope, receipt, infusion == null) <= 0:
			continue
		visited[target_id] = true
		if infusion != null and is_instance_valid(receipt.get("recipient")):
			_apply_infusion(infusion, ledger, receipt)
		if shot.is_active():
			_show(shot, origin, impact, JUMP_VISUAL_DELAY)
		return


## [param infusion] 为冻结附魔；[param ledger] 属于原电球，电弧及折射按范围命中计权。
static func _apply_infusion(infusion: RefCounted, ledger: RefCounted, receipt: Dictionary) -> void:
	if not TorchCharge.valid_receipt(receipt):
		return
	var recipient := receipt.get("recipient") as Character000Base # 实际承伤者。
	if not is_instance_valid(recipient):
		return
	var weight: float = ledger.consume(recipient.get_instance_id(), TorchCharge.SPLASH_WEIGHT) if ledger != null else TorchCharge.SPLASH_WEIGHT
	infusion.after_hit(recipient, weight)


## 用 [param shot] 的配色从 [param origin] 到 [param impact] 绘制电弧与命中碎光。
## [param delay] 仅用于折射的表现接力，不改变本函数之外的同步结算。
static func _show(shot: ElectricPeaShotContext, origin: Vector2, impact: Vector2, delay: float = 0.0) -> void:
	ArcVisual.spawn(shot, origin, impact, delay)
