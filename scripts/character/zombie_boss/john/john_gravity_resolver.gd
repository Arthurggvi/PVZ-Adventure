## 约翰重力落点分配和碾压结算。转场与常规技能使用同一批真实地块。
extends RefCounted

## 主线熔炉数值表；非主线保持原生技能。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")
const Context=preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
## Independent earthbreaker contact budget; gravity balance changes do not affect it.
const EARTHBREAKER_CONTACT_DAMAGE: int = 2000

## 从 [param context] 选择落点，避开 [param excluded] 中的格子和 [param selected_plants] 中的植物。
## [param prefer_dense] 仅用于主线常规砸击的本体，残影和转场保持随机选点。
static func choose(context: Context, excluded: Dictionary, selected_plants: Dictionary = {}, prefer_dense: bool = false) -> PlantCell:
	var board: BoardRuntime = context.game.board # 角色当前所在的战场。
	var preferred: Array[PlantCell] = [] # 尚未被本次砸击或残影占用的植物格。
	var other: Array[PlantCell] = [] # 没有植物可选时的合法空位。
	var fallback: Array[PlantCell] = [] # 没有植物时优先从前三列选点。
	for plant: Plant000Base in context.plants(board.cells()): # 只统计真实可受击的植物。
		var cell: PlantCell = plant.plant_cell # 同格多株仅提供一个候选中心。
		if not is_instance_valid(cell) or cell.board!=board:continue
		if not excluded.has(cell.get_instance_id()) and not selected_plants.has(plant.get_instance_id()) and not preferred.has(cell):
			preferred.append(cell)
	if not preferred.is_empty():
		if prefer_dense and MainlineBalance.active(context.game):
			return _densest(context, preferred)
		return preferred[randi_range(0,preferred.size()-1)]
	for cell: PlantCell in board.cells(): # 仅在没有可用植物格时收集空位。
		if not excluded.has(cell.get_instance_id()):
			other.append(cell)
			if cell.row_col.y<3:fallback.append(cell)
	if not fallback.is_empty():return fallback[randi_range(0,fallback.size()-1)]
	if not other.is_empty():return other[randi_range(0,other.size()-1)]
	for cell: PlantCell in board.cells(): # 可选地块全部用尽时才允许复用。
		return cell
	return null

## 按 [param context] 中实际受击的植物数比较 [param candidates] 的 3×3 范围，并列时随机选一格。
static func _densest(context: Context, candidates: Array[PlantCell]) -> PlantCell:
	var best: Array[PlantCell] = [] # 覆盖植物最多的全部合法中心格。
	var peak: int = -1 # 当前最大可命中株数，格内多株按原生受击身份计数。
	for cell: PlantCell in candidates: # 只以有植物的真实地块为中心。
		var count: int = context.plants(square(context, cell, 1)).size() # 与落地伤害共用同一范围和去重规则。
		if count > peak:
			best.clear()
			peak = count
		if count == peak:
			best.append(cell)
	return best[randi_range(0, best.size() - 1)]

static func reserve(cell:PlantCell,cells:Dictionary,plants:Dictionary)->void:
	if not is_instance_valid(cell):return
	cells[cell.get_instance_id()]=true
	for plant:Plant000Base in cell.living_plants():plants[plant.get_instance_id()]=true

static func move(context:Context,cell:PlantCell)->void:
	if not context.is_active() or not is_instance_valid(cell):return
	var boss:ZB000Base=context.boss
	boss.global_position=cell.get_spawn_global_position()
	boss.lane=cell.combat_lane;boss.boss_target_lane=-1
	boss.set_boss_depth(boss.lane);boss.signal_status_update.emit()

static func square(context:Context,center:PlantCell,radius:int)->Array[PlantCell]:
	var cells:Array[PlantCell]=[]
	for row:int in range(-radius,radius+1):
		for col:int in range(-radius,radius+1):
			var cell:PlantCell=context.game.board.cell_at(center.row_col+Vector2i(row,col))
			if cell!=null:cells.append(cell)
	return cells

## A reused falling animation strikes the actual occupied spawn cell without targeting or relocation.
static func landing_impact(context: Context) -> void:
	if context == null or not context.is_active():
		return
	var boss: ZB000Base = context.boss
	var center: PlantCell = context.game.board.cell_at_ground_point(boss.global_position, boss.lane)
	if is_instance_valid(center):
		impact(context, center)

## Earthbreaker uses the actual left-foot anchor plus the root ground cell.
## Project foot art onto the body's ground baseline, never snap across holes or to another lane.
static func foot_cells(context: Context, contacts: PackedVector2Array) -> Array[PlantCell]:
	var result: Array[PlantCell] = []
	if context == null or not context.is_active():
		return result
	var boss: ZB000Base = context.boss
	var board: BoardRuntime = context.game.board
	var root: Vector2 = boss.global_position
	var center: PlantCell = board.cell_at_ground_point(root, boss.lane)
	if is_instance_valid(center):
		result.append(center)
	for contact: Vector2 in contacts:
		if not contact.is_finite():
			continue
		var cell: PlantCell = board.cell_at_ground_point(Vector2(contact.x, root.y), boss.lane)
		if is_instance_valid(cell) and not result.has(cell):
			result.append(cell)
	return result

## Earthbreaker ground contact: local finite crush, not a second global instant kill.
## Reuses the existing gravity splash damage budget and native defensive receipts.
static func earthbreaker_impact(context: Context, foot: Vector2) -> void:
	if context == null or not context.is_active() or not foot.is_finite():
		return
	var cells: Array[PlantCell] = foot_cells(context, PackedVector2Array([foot]))
	for plant: Plant000Base in context.plants(cells):
		if not context.is_active():
			return
		plant.be_hit_from(EARTHBREAKER_CONTACT_DAMAGE, context.boss, BulletRegistry.AttackMode.Penetration, true, false, CombatHitScope.PlantImpact.CRUSH)

## Exact original crush, 3x3 damage and 5x5 stun rules. No visual proxies as attackers.
static func impact(context:Context,center:PlantCell)->void:
	if context==null or not context.is_active() or not is_instance_valid(center):return
	var central:Array[PlantCell]=[center]
	var inner:Array[PlantCell]=square(context,center,1)
	var outer:Array[PlantCell]=square(context,center,2)
	var consumed:Dictionary[int,bool]={}
	for plant:Plant000Base in context.plants(central):
		if not context.is_active():return
		consumed[plant.get_instance_id()]=true
		plant.be_flattened_from_enemy(context.boss)
	if not context.is_active():return
	for plant:Plant000Base in context.plants(inner):
		if not context.is_active():return
		if not consumed.has(plant.get_instance_id()):
			plant.be_hit_from(MainlineBalance.GRAVITY_SPLASH_DAMAGE if MainlineBalance.active(context.game) else 2000,context.boss,BulletRegistry.AttackMode.Penetration,true,false,CombatHitScope.PlantImpact.CRUSH)
	if not context.is_active():return
	for plant:Plant000Base in context.plants(outer):
		if not context.is_active():return
		AdventurePlantNegativeEffects.apply(plant,AdventurePlantNegativeEffects.Kind.STUN,context.boss.get_instance_id(),1.0)

