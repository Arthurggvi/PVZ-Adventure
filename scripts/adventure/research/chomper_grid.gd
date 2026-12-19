## 大嘴花群体词条的实际棋盘范围与原生抛飞落地结算。
extends RefCounted

## 大嘴花原生关节之外的短寿命命中画布。
const BiteVisual = preload("res://scripts/adventure/research/chomper_bite_visual.gd")

## [param shot] 为当前战局，[param cells] 为真实格集合，[param statuses] 为允许受击状态。
static func zombies(shot: RepeaterShotContext, cells: Array[PlantCell], statuses: int) -> Array[Zombie000Base]:
	var targets: Array[Zombie000Base] = [] # 只保留本次范围内的活体敌方。
	var rows: Dictionary[int, Array] = {} # 每行仅扫描一次，避免多格重复命中。
	for cell: PlantCell in cells:
		if not rows.has(cell.combat_lane):
			rows[cell.combat_lane] = [] as Array[PlantCell]
		rows[cell.combat_lane].append(cell)
	var seen: Dictionary[int, bool] = {} # 大型跨行单位按实例去重。
	var manager: ZombieManager = shot.game.zombie_manager # 使用权威敌方登记。
	for lane: int in rows:
		if lane < 0 or lane >= manager.all_zombies_2d.size():
			continue
		for zombie: Zombie000Base in manager.all_zombies_2d[lane].duplicate():
			if not CombatExplosion.can_hit_plant_blast(zombie, lane, 0, statuses) or zombie.retiring_from_battle:
				continue
			var identity: int = zombie.get_instance_id() # 当前目标唯一身份。
			if not seen.has(identity) and BoardQueries.ground_cell_from(shot.board, zombie.global_position, lane, rows[lane]) != null:
				seen[identity] = true
				targets.append(zombie)
	return targets

## [param origin] 前方三列、上下各一行的九格内抛飞；[param rule] 指定格距和落地伤害。
## [param damage] 是来源归因的真实穿透结算回调，免控/死亡未落地的单位不会凭空承伤。
static func launch(shot: RepeaterShotContext, origin: PlantCell, statuses: int, rule: Dictionary, damage: Callable, source: RefCounted, launched: Dictionary[int, bool]) -> void:
	var cells: Array[PlantCell] = [] # 只枚举实际存在的前方格，边界自然裁切。
	var front: PlantCell = origin # 沿棋盘正式右邻接依次取三列。
	for column: int in range(3): # 三列皆位于植株前方，不覆盖背后。
		front = shot.board.right_of(front)
		if front == null:
			break
		for row: int in range(-1, 2): # 上下相邻攻击行。
			var cell: PlantCell = shot.board.cell_at(front.row_col + Vector2i(row, 0)) # 逻辑格映射到实际平台。
			if CharacterSkillTargetQuery.is_live_grid_cell(shot.board, cell):
				cells.append(cell)
	for zombie: Zombie000Base in zombies(shot, cells, statuses):
		var identity: int = zombie.get_instance_id() # 同一咬合的重叠残影区域仅消费一次位移。
		if launched.has(identity) or not is_instance_valid(zombie.move_component):
			continue
		var pitch: Vector2 = shot.pitch_at(zombie.global_position, zombie.lane) # 按真实格宽换算两格。
		var show_dust: bool = launched.size() < 8 # 大规模抛飞限制每轮接触尘量。
		var landed: Callable = _on_landed.bind(shot, weakref(zombie), int(rule.damage), damage, source, show_dust) # 伤害在原生位移完成后结算。
		if zombie.move_component.apply_forced_displacement(Vector2(pitch.x * float(rule.distance), 0.0),
			0.45, maxf(18.0, pitch.y * 0.55), landed):
			launched[identity] = true
			if show_dust and DisplayServer.get_name() != "headless":
				LargeFusionDust.emit_ground(zombie.get_parent() as Node2D, zombie.global_position, 0.48, LargeFusionDust.Kind.IMPACT)

## [param shot] 保留战场身份，[param victim] 是被抛飞单位的弱引用；死亡/换场取消落地伤害。
## [param _source] 强持本次结算控制器，母株离场后已经发起的抛飞仍能正常落地。
static func _on_landed(shot: RepeaterShotContext, victim: WeakRef, amount: int, damage: Callable, _source: RefCounted, show_dust: bool) -> void:
	var zombie := victim.get_ref() as Zombie000Base # 不强持已离场角色。
	if shot.is_active() and is_instance_valid(zombie) and not zombie.is_death \
			and not zombie.is_hypno and not zombie.retiring_from_battle and not zombie.is_queued_for_deletion():
		if show_dust and DisplayServer.get_name() != "headless":
			LargeFusionDust.emit_ground(zombie.get_parent() as Node2D, zombie.global_position, 0.8, LargeFusionDust.Kind.LANDING)
		damage.call(shot, zombie, amount)

## [param origins] 为成功消化的来源格；为每个前方真实格内的存活植株恢复 [param amount] 点生命。
static func heal_front(board: BoardRuntime, origins: Array[PlantCell], amount: int) -> void:
	var seen: Dictionary[int, bool] = {} # 同一多格植物仅获得本轮一次治疗。
	for origin: PlantCell in origins:
		if not CharacterSkillTargetQuery.is_live_grid_cell(board, origin):
			continue
		var front: PlantCell = board.right_of(origin) # 实际前方一格。
		if front == null:
			continue
		for target: Plant000Base in front.living_plants():
			var identity: int = target.get_instance_id() # 去除跨格重复登记。
			if not seen.has(identity):
				seen[identity] = true
				if target.hp_component.heal(amount) > 0:
					BiteVisual.emit(target, target.global_position, PackedVector2Array(), &"heal", front.combat_lane * 50 + 38)

## [param targets] 是此轮真实目标快照，在吞噬删除角色前冻结少量视觉接触点。
static func bite_flash(shot: RepeaterShotContext, origin: PlantCell, targets: Array[Character000Base], giant: bool, steel: bool) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(origin):
		return
	var points := PackedVector2Array() # 只保留有限的真实敌人受击位置。
	for target: Character000Base in targets:
		if is_instance_valid(target) and not target.is_death and not target.is_queued_for_deletion():
			points.append(target.hurt_box_component.global_position)
			if points.size() >= 8:
				break
	if not points.is_empty():
		var start: Vector2 = origin.get_spawn_global_position() + Vector2(24.0, -48.0) # 原生口部位置。
		BiteVisual.emit(shot.game, start, points, &"steel" if steel else (&"giant" if giant else &"bite"), origin.combat_lane * 50 + 39, shot)
