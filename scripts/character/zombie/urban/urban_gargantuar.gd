## 都市巨人。招牌落地后，霓虹激荡沿实际棋盘覆盖落点周围的九格。
extends Zombie024Gargantuar

## 霓虹喷泉只接收命中瞬间的几何，后续光波不再造成伤害。
const NeonSurge := preload("res://scripts/character/zombie/urban/urban_electric_arc.gd")
## 其他僵尸随第一道波峰腾空，到第二道波纹散开时落地，单位为战斗秒。
const TOSS_SECONDS := 0.34
## 都市招牌自发光的挂接工具。
const Art = preload("res://scripts/character/zombie/urban/urban_visual_fx.gd")
## 招牌原画上的霓虹发光层。
const BILLBOARD_EMISSION = preload("res://assets/adventure/zombies/urban/fx/billboard_emission.png")
## 尚未成功投出小鬼的首个血量档。
var _next_threshold := 0
## 三次投掷分别对应的剩余生命比例。
const THRESHOLDS: Array[float] = [0.7, 0.4, 0.1]
## 防止一次投掷动画重复起手。
var _throwing := false

## 使招牌的霓虹随原生手臂动画移动，缺少贴图节点时跳过。
func _ready() -> void:
	super._ready()
	var sign := get_node_or_null("Body/BodyCorrect/Zombie_gargantuar_telephonepole") as Sprite2D # 持握的招牌。
	if is_instance_valid(sign):
		Art.bind_emission(sign, BILLBOARD_EMISSION, 1.7)

## 只在实战监听原生落锤，中心先按普通巨人规则结算。
func ready_norm() -> void:
	super.ready_norm()
	(attack_component as AttackComponentZombieGargantuar).signal_smash_completed.connect(_electric_smash)

## 血量抵达下一档且有实际投掷空间时返回真。
func can_start_imp_throw() -> bool:
	if _throwing or _next_threshold >= THRESHOLDS.size() or is_death:
		return false
	return float(hp_component.curr_hp) <= hp_component.max_hp * THRESHOLDS[_next_threshold] and _can_release_imps(Global.main_game) and ImpThrowPlanner.can_throw(Global.main_game, self)

## [param anim_name] 为原生动画名，只在存活时锁定投掷。
func _on_throw_animation_started(anim_name: StringName) -> void:
	super._on_throw_animation_started(anim_name)
	if anim_name == THROW_ANIMATION and not is_death:
		_throwing = true

## [param anim_name] 对应的投掷结束后释放起手限制。
func _on_throw_animation_finished(anim_name: StringName) -> void:
	super._on_throw_animation_finished(anim_name)
	if anim_name == THROW_ANIMATION:
		_throwing = false

## 在出手帧投出一只小鬼，阵营变化或生成失败时保留当前档位。
func throw_out_imp() -> void:
	if not _throwing or _throw_revision != faction_revision or _next_threshold >= THRESHOLDS.size():
		return
	var plans: Array[ImpThrowPlan] = _plan_imp_volley(1, false) # 当前出手帧的可行落点。
	if plans.is_empty():
		return
	if _spawn_imp_volley(plans) > 0:
		_next_threshold += 1
		SoundManager.play_other_SFX(&"swing")
		if _next_threshold == THRESHOLDS.size():
			for part: Node2D in body_imp: # 最后一只小鬼离手后隐藏背负部件。
				part.hide()

## 优先用 [param target] 的真实种植格，其他目标按 [param game] 的本行脚线投影。
## 目标被铲走时沿朝向空砸一格，落到棋盘外不吸附到边缘。
func _smash_center(game: MainGameManager, target: Character000Base) -> PlantCell:
	if target is Plant000Base and game.board.contains_cell(target.plant_cell):
		return target.plant_cell
	var foot: Vector2 = game.zombie_manager.all_zombie_rows[lane].zombie_create_position.global_position # 当前行脚线。
	if is_instance_valid(target):
		foot.x = target.global_position.x
	else:
		var width: float = game.board.cell_width_at(global_position, lane) # 本行实际格宽。
		if width <= 0.0:
			return null
		foot.x = global_position.x + (width if is_hypno else -width)
	return game.board.cell_at_ground_point(foot, lane)

## [param target] 已受过原生攻击。一次取得 3×3 范围，边缘和缺格只裁掉无效位置。
func _electric_smash(target: Character000Base) -> void:
	var game: MainGameManager = Global.main_game # 本次落锤所属的战局。
	if not is_instance_valid(game) or not game.is_ancestor_of(self) or is_death or game.board == null \
			or not game.zombie_manager.is_lane_open(lane):
		return
	var center := _smash_center(game, target) # 实际落点，始终保留在光波中心。
	var cells: Array[PlantCell] = [] # 光效与攻击共用同一组有效格。
	for cell: PlantCell in CharacterSkillTargetQuery.grid_footprint(game.board, center): # 以逻辑行列处理透视偏移。
		if game.zombie_manager.is_lane_open(cell.combat_lane) and cell.board_definition.surface_id == center.board_definition.surface_id:
			cells.append(cell)
	if not cells.has(center):
		return
	if DisplayServer.get_name() != "headless":
		var effect := NeonSurge.new() # 只创建一组喷泉，跟随战局暂停及释放。
		game.add_child(effect)
		effect.play(center, cells)
	var impacted: Dictionary[int, bool] = {} # 整次下砸共用一份已命中名单，跨格植物也只结算一次。
	if is_instance_valid(target):
		impacted[target.get_instance_id()] = true
	if target is Plant000Base:
		for plant: Plant000Base in center.living_plants(): # 中心格的伴生与护盾已由原生落锤处理。
			impacted[plant.get_instance_id()] = true
	for cell: PlantCell in cells: # 沿用都市巨人的原生碾压、魅惑伤害和反伤归属。
		if (cell == center and target is Plant000Base) or not game.board.contains_cell(cell):
			continue
		var cell_x := cell.get_global_rect().get_center().x # 每格独立投影，不从中间行沿用固定像素宽度。
		AdventureZombieLaneImpact.hit_plants(cell.combat_lane, cell_x, cell_x, 1800, true, impacted, self)
	_toss_neighbors(game, cells)

## 把 [param game] 中脚点落在 [param cells] 内的其他僵尸沿各自前进方向抛出半格。
## 每个实体只按所属行取一次，载具、免控和已有原生飞行由移动组件处理。
func _toss_neighbors(game: MainGameManager, cells: Array[PlantCell]) -> void:
	var pitches: Dictionary[PlantCell, Vector2] = {} # 同格僵尸共享本次落锤的透视格距。
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d: # 管理器按实例登记，包含魅惑僵尸。
		if not is_instance_valid(zombie) or zombie == self or zombie.is_death or zombie.retiring_from_battle \
				or zombie.is_queued_for_deletion() or not is_instance_valid(zombie.move_component):
			continue
		var foot := BoardQueries.ground_cell_from(game.board, zombie.global_position, zombie.lane, cells) # 身体探入范围不算脚点入格。
		if foot == null:
			continue
		if not pitches.has(foot):
			pitches[foot] = game.board.local_pitch(foot)
		var pitch := pitches[foot] # 横向取半格，纵向只抬身体，不改变所属行。
		var forward := -signf(zombie.direction_x_root) # 原生朝向以向左为正，世界坐标则向右为正。
		zombie.move_component.apply_forced_displacement(Vector2(forward * pitch.x * 0.5, 0.0), TOSS_SECONDS, pitch.y * 0.48)
