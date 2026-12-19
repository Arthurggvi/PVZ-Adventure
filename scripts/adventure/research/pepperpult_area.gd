## 辣椒的落点与传导范围。格子溅射遵循棋盘拓扑，地火、火豆和陨石使用真实受击形状。
extends RefCounted

## 溅射、死亡传导和爆炸均复核当前阵营与受击资格。
const Query = preload("res://scripts/battle/plant_target_query.gd")
## 普通辣椒可命中的地面、跳跃及空中目标。
const TARGET_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm | Zombie000Base.E_BeAttackStatusZombie.IsJump | Zombie000Base.E_BeAttackStatusZombie.IsSky
## 陨石爆炸半径，以落点实际列距为单位。
const METEOR_RADIUS: float = 1.3
## 火种死亡和陨石落地共用原生爆炸美术，音效按被动连爆处理。
const BLAST_PROFILE: String = "res://resources/combat/jackbox_explosion_profile.tres"

## 按 [param game] 内的落点格 [param center] 和半径 [param radius] 收集 [param states] 允许的目标。
## [param excluded_id] 排除主目标或死亡源，跨行设施和僵王按真实受击框计一次。
static func grid_targets(game: MainGameManager, center: PlantCell, radius: int, states: int,
		excluded_id: int = 0) -> Array[Character000Base]:
	var result: Array[Character000Base] = [] # 扣血前冻结候选，死亡回调不会改变遍历集合。
	if not is_instance_valid(game) or not is_instance_valid(center):
		return result
	var cells: Array[PlantCell] = [] # 缺格和已关闭行不能用外包矩形补齐。
	for row: int in range(-radius, radius + 1): # 落点上下各扩展一行或两行。
		for col: int in range(-radius, radius + 1): # 保留正方形四角，稀疏地形只取存在的格子。
			var cell: PlantCell = game.board.cell_at(center.row_col + Vector2i(row, col)) # 原生投手按逻辑地址溅射。
			if is_instance_valid(cell) and game.zombie_manager.is_lane_open(cell.combat_lane):
				cells.append(cell)
	for target: Character000Base in game.plant_target_query.field_targets(game, states): # 实体已按实例去重。
		if target.get_instance_id() == excluded_id:
			continue
		if target is Zombie000Base:
			if cells.has(game.board.cell_at_ground_point(target.global_position, target.lane)):
				result.append(target)
		elif CombatExplosion.overlaps_grid_hurtbox(target, cells, true):
			result.append(target)
	return result

## [param shot] 的白磷只在直击脚点 [param foot] 和对应 [param row] 留下一格固定地火。
static func ignite(shot: RepeaterShotContext, foot: Vector2, row: int) -> void:
	var profile := CombatExplosionProfile.new() # 每跳在世界落点重新查询，离开后不再灼伤。
	var shape := RectangleShape2D.new() # 地火宽度与落点所在格距一致。
	shape.size = shot.pitch_at(foot, row)
	profile.shape = shape
	profile.hit_offset = Vector2(0.0, -shape.size.y * 0.5)
	profile.lane_radius = 0
	profile.collision_mask = RepeaterFieldQueries.ENEMY_HURT_MASK
	var zone := AdventureCherryBurnZone.new() # 共用原生地火时钟和火焰表现。
	zone.ignite(shot.game, foot, row, profile, 50, 0.5, 2.0, [], 0, shot)

## 在 [param shot] 的真实落点 [param foot] 以 [param row] 的格距查询圆形爆炸。
## [param chain] 延续本弹的传播限制，爆炸的实际承伤资格独立于直击与溅射。
static func meteorite(shot: RepeaterShotContext, foot: Vector2, row: int, chain: CombatHitScope.Propagation) -> void:
	var pitch: Vector2 = shot.pitch_at(foot, row) # 真实世界单位的格距。
	var circle := CircleShape2D.new() # 避免把圆形爆炸扩成整片九宫格。
	circle.radius = METEOR_RADIUS * pitch.x
	var center: Vector2 = foot - Vector2(0.0, pitch.y * 0.5) # 对准落点所在行的受击高度。
	var areas: Array[Area2D] = CombatExplosion.query_shape(shot.game.get_world_2d().direct_space_state,
		circle, Transform2D(0.0, center), RepeaterFieldQueries.ENEMY_HURT_MASK) # 只查询真实受击层。
	var targets: Array[Character000Base] = CombatExplosion.plant_blast_targets(areas, row, -1, TARGET_STATES) # 圆形已经限制纵向范围。
	blast(shot, foot, targets, chain, 300, true)

## 在 [param foot] 对 [param targets] 独立结算 [param damage] 点爆炸。
## [param shot] 保留击杀来源，[param chain] 只共用传播记录。[param launch] 使陨石抛飞存活的实际承伤者。
static func blast(shot: RepeaterShotContext, foot: Vector2, targets: Array[Character000Base],
		chain: CombatHitScope.Propagation, damage: int, launch: bool = false) -> void:
	var scope := CombatHitScope.for_cause(CombatHitScope.DeathCause.FIRE) # 同一爆点的护卫代伤去重。
	scope.attacker_id = shot.source_id
	scope.propagation = chain
	scope.hit_tags = CombatHitScope.HitTag.AREA | CombatHitScope.HitTag.EXPLOSION
	for target: Character000Base in targets: # 前一击可能结束战局或改变后续角色的阵营。
		if not shot.is_active():
			return
		if not Query.eligible(target, TARGET_STATES):
			continue
		var receipt: Variant = {} if launch else null # 只为抛飞读取真实承伤者。
		var context: PlantAttackContext = shot.attack_context # 固定爆炸不再乘直击倍率，保留实际击杀的奖励资格。
		var frame: int = context.reward_frame_for_hit(damage) if context != null else -1 # 嵌套伤害不会消费外层的奖励。
		var casualty: Character000Base = CombatExplosion.hit_plant_blast_target(target, damage, true, 1.0, scope, receipt) # 保留防具和僵王抗性。
		if context != null:
			context.resolve_hit_kill(casualty, frame)
		if launch and int(receipt.get("actual_loss", 0)) > 0 and shot.is_active():
			_launch(shot, receipt.get("recipient") as Zombie000Base)
	if shot.is_same_battle():
		var template := load(BLAST_PROFILE) as CombatExplosionProfile # 原模板仍供小丑爆炸使用。
		if template != null:
			var profile := template.duplicate(false) as CombatExplosionProfile # 共享场景和形状，不修改公用音效。
			profile.sound = &"Detonation"
			CombatExplosion.emit_visuals(shot.game.bombs, profile, foot)

## [param target] 的半格位移使用 [param shot] 所属棋盘的当地格距，免控和韧性由原生运动组件处理。
static func _launch(shot: RepeaterShotContext, target: Zombie000Base) -> void:
	if not is_instance_valid(target) or target.is_death or not is_instance_valid(target.move_component):
		return
	var pitch: Vector2 = shot.pitch_at(target.global_position, target.lane) # 位移以实际承伤者所在格为准。
	target.move_component.apply_forced_displacement(Vector2(pitch.x * 0.5, 0.0), 0.3, pitch.y * 0.35)
