## 蒲公英爆炸、状态结算与分裂的独立逻辑；每次直接接触使用独立去重账本。
extends RefCounted

## 独立冻结规则的脚本类型。
const Rules = preload("res://scripts/adventure/research/dandelion_promotion_rules.gd")

## [param rules] 和 [param shot] 是冻结来源；[param receipt] 仅给实际承伤者施加共享状态。
static func apply_status(rules: Rules, shot: RepeaterShotContext, receipt: Dictionary) -> void:
	if not shot.is_active() or receipt.is_empty() or receipt.get("duplicate_hit", false):
		return
	var recipient: Character000Base = receipt.get("recipient") as Character000Base # 保护者代伤时使用真实承伤者。
	if not is_instance_valid(recipient) or recipient.is_death or recipient.is_hypno:
		return
	if rules.burn:
		AdventurePlantNegativeEffects.apply(recipient, AdventurePlantNegativeEffects.Kind.BURN, shot.source_id, 3.0, 0.0,
			{"on_kill": shot.on_kill, "source_active": shot.is_active})
	if rules.stun:
		AdventurePlantNegativeEffects.apply(recipient, AdventurePlantNegativeEffects.Kind.STUN, shot.source_id, 1.0)

## [param shot] 的棋盘、[param row] 和实际脚点 [param foot] 共同确定本次爆炸地块。
## 允许坡面脚线与格底微小偏移，但绝不把盘外横坐标吸附到远处格子。
static func center_cell(shot: RepeaterShotContext, row: int, foot: Vector2) -> PlantCell:
	if row < 0 or not shot.is_active():
		return null
	var board: BoardRuntime = shot.board # 仅使用来源冻结的实际棋盘。
	var center: PlantCell = board.cell_at_ground_point(foot, row) # 优先真实地块命中。
	if center == null:
		var candidate: PlantCell = board.nearest_cell(foot, row) # 兼容坡面脚线。
		if candidate != null:
			var rect: Rect2 = candidate.get_global_rect() # 不跨越盘外及水平空洞。
			if foot.x >= rect.position.x and foot.x < rect.end.x:
				center = candidate
	return center

## [param seed] 为触发爆炸的投射物；[param direct] 已由直接命中结算。
## [param row]、[param center] 为扣血前冻结的同一命中空间，供爆炸与表现共同使用。
static func splash(seed: Bullet000NormBase, rules: Rules, shot: RepeaterShotContext,
		direct: Character000Base, row: int, center: PlantCell, damage: int, excluded: Dictionary) -> void:
	if not shot.is_active() or not is_instance_valid(center):
		return
	var board: BoardRuntime = shot.board # 不重新按制导行选择爆炸地块。
	if not board.contains_cell(center):
		return
	var radius: int = 1 if rules.wide else 0 # 邻格拓扑；普通爆炸仅所在格。
	var cells: Array[PlantCell] = board.neighbors(center, radius) # 规则地图为完整方形，稀疏图不补假格。
	var bounds: Rect2 = BoardQueries.bounds(cells) # 粗筛实际地块覆盖区域。
	var shape := RectangleShape2D.new() # 每次爆炸才分配，不常驻额外Area。
	shape.size = bounds.size + Vector2(0.0, board.local_pitch(center).y * 2.0) # 包含上方空中受击框，随后精确筛格。
	var areas: Array[Area2D] = CombatExplosion.query_shape(seed.get_world_2d().direct_space_state, shape, Transform2D(0.0, bounds.get_center()), 512, true) # 真正承伤层。
	var candidates: Array[Character000Base] = CombatExplosion.plant_blast_targets(areas, row, radius, seed.can_attack_zombie_status) # 按实例去重。
	for target: Character000Base in candidates: # 同步伤害可能结束战斗，逐次复查。
		if not shot.is_active():
			return
		if not is_instance_valid(target) or target == direct or excluded.has(target.get_instance_id()):
			continue
		if not CombatExplosion.can_hit_plant_blast(target, row, radius, seed.can_attack_zombie_status):
			continue
		var overlaps: bool = CombatExplosion.overlaps_grid_hurtbox(target, cells, true) # 大体型敌人使用真实受击框。
		if not overlaps and target is Zombie000Base:
			var foot_cell: PlantCell = board.cell_at_ground_point(target.global_position, target.lane) # 空中单位按其脚线所在格判定。
			overlaps = cells.has(foot_cell)
		if not overlaps:
			continue
		var amount: int = roundi(float(damage) * CharacterSkillRuntime.cold_projectile_scale_for(seed)) # 不继承直击目标特有的修正。
		if shot.attack_context != null:
			amount = shot.attack_context.modify_damage(amount, target)
		var armor: float = shot.attack_context.armor_multiplier if shot.attack_context != null else 1.0 # 沿用防具倍率。
		var receipt: Dictionary = {} # 同击保护者与直击共享命中身份。
		var casualty: Character000Base = CombatExplosion.hit_plant_blast_target(target, amount, false, armor, seed.hit_scope, receipt) # 真实爆炸伤害。
		shot.on_kill(casualty)
		apply_status(rules, shot, receipt)
		seed.note_torchwood_receipt(receipt, true)


## [param seed] 的当前场景工厂；[param shot] 和 [param rules] 保持冻结。
## 在 [param point] 向 [param row] 的开放相邻行各发一颗半伤弹；[param blocked] 排除母接触者。
## [param damage] 是母弹离手基础伤害，含已经获得的弹体倍率。
static func spawn_children(seed: Bullet000NormBase, shot: RepeaterShotContext, rules: Rules,
		point: Vector2, row: int, blocked: Dictionary[int, bool], damage: int) -> void:
	if not seed.is_attack_active() or not shot.game.zombie_manager.is_lane_open(row):
		return
	var scene: PackedScene = load(seed.scene_file_path) as PackedScene # 复用当前已经加载的原弹场景。
	var host: Node2D = shot.game.bullets # 原战局的弹体容器。
	if scene == null or not is_instance_valid(host):
		return
	for target_row: int in [row - 1, row + 1]: # 缺失或关闭行不制造越界弹。
		if not shot.game.zombie_manager.is_lane_open(target_row):
			continue
		var child: Bullet000NormBase = scene.instantiate() as Bullet000NormBase # 独立弹体及命中账本。
		child.init_bullet({
			Bullet000NormBase.E_InitParasAttr.BulletLane: target_row,
			Bullet000NormBase.E_InitParasAttr.Position: host.to_local(point),
			Bullet000NormBase.E_InitParasAttr.Direction: seed.direction,
			Bullet000NormBase.E_InitParasAttr.AttackContext: seed.attack_context,
			Bullet000NormBase.E_InitParasAttr.CanAttackZombieState: seed.can_attack_zombie_status,
		})
		child.call(&"configure", shot, roundi(damage * 0.5), false, rules, 0, true, row, blocked)
		child.inherit_torchwood(seed) # 伤害已经包含母弹修正；不重复放大。
		child.morph_source_multiplier = seed.morph_damage_multiplier() * 0.5 # 派生比例与实际发射规则一致。
		ProjectileRuntime.attach(host, child)
