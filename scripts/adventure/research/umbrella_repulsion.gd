## 禁止入内/退后：统一按当前棋盘与真实地面脚点选择敌人。
extends RefCounted
class_name UmbrellaRepulsion

const AIR_KEY: StringName = &"umbrella_air_blocked"
const Visual = preload("res://scripts/adventure/research/umbrella_promotion_visual.gd")

static func _cell(zombie: Zombie000Base) -> PlantCell:
	if not is_instance_valid(zombie) or zombie.is_death or zombie.is_hypno or zombie.is_queued_for_deletion():
		return null
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or game.board == null or not game.is_ancestor_of(zombie):
		return null
	return game.board.cell_at_ground_point(zombie.global_position, zombie.lane)

## 原生飞行器接管回抛，普通强制抛飞由现有轨迹合并。
static func _launch(zombie: Zombie000Base, cells: float) -> bool:
	var game: MainGameManager = Global.main_game
	var pitch: float = game.board.cell_width_at(zombie.global_position, zombie.lane)
	if pitch <= 0.0:
		return false
	if zombie is Zombie033Ski and zombie.is_native_airborne():
		return zombie.flight_component.redirect_umbrella(cells)
	if zombie is Zombie025Imp and zombie.is_native_airborne():
		return zombie.redirect_umbrella(cells * pitch)
	if zombie is Zombie019Pogo and zombie.is_pogo:
		return zombie.redirect_umbrella(cells*pitch)
	if not is_instance_valid(zombie.move_component):
		return false
	return zombie.move_component.apply_forced_displacement(Vector2(cells*pitch, 0.0), 0.45, 85.0)

## [param zombie] 在真实抛飞推进或原生跳跃落地时调用。无技能时O(1)退出。
static func intercept_air(zombie: Zombie000Base) -> bool:
	if not is_instance_valid(zombie) or zombie.has_meta(AIR_KEY) or not zombie.is_inside_tree() \
			or not zombie.get_tree().has_group(&"umbrella_air_guards"):
		return false
	var cell := _cell(zombie)
	var guard := Plant038UmbrellaLeaf.covering_rule(cell, "umbrella_no_entry")
	if guard == null:
		return false
	var rule: Dictionary = guard.promotion_rules["umbrella_no_entry"]
	zombie.set_meta(AIR_KEY, true)
	guard.trigger_guard()
	Visual.emit_at(guard,zombie.global_position+Vector2(0,-36),&"air")
	var launched: bool = _launch(zombie, float(rule.cells))
	zombie.be_attacked_bullet(int(rule.damage), BulletRegistry.AttackMode.Norm, true, false)
	return launched

## 只在整段腾空结束后撤销本次拦截标记，防止一株保护伞反复抛飞同一敌人。
static func clear_air(zombie: Zombie000Base) -> void:
	if is_instance_valid(zombie) and zombie.has_meta(AIR_KEY):
		zombie.remove_meta(AIR_KEY)

## [param victim] 为本次实际啃咬的活植物。触发和伤害范围分别按转职冻结。
static func on_bite(victim: Plant000Base, attacker: Zombie000Base) -> void:
	if not is_instance_valid(victim) or not is_instance_valid(attacker) or attacker.is_hypno \
			or not victim.is_inside_tree() or not victim.get_tree().has_group(&"promoted_umbrella"):
		return
	for node: Node in victim.get_tree().get_nodes_in_group(&"promoted_umbrella"):
		var guard := node as Plant038UmbrellaLeaf
		if not Plant038UmbrellaLeaf.active_guard(guard) or not guard.has_rule("umbrella_back_off"):
			continue
		var eligible: bool = guard == victim
		if guard.has_rule("umbrella_trap"):
			for cell: PlantCell in victim.battle_placement_cells:
				if guard.covers_cell(cell):
					eligible = true
					break
		if eligible:
			_back_off(guard)

static func _back_off(guard: Plant038UmbrellaLeaf) -> void:
	var rule: Dictionary = guard.promotion_rules["umbrella_back_off"]
	var radius: int = int(guard.promotion_rules.get("umbrella_trap", {}).get("radius", rule.radius))
	var cells: Array[PlantCell] = guard.plant_cell.board.neighbors(guard.plant_cell, radius)
	var game: MainGameManager = Global.main_game
	guard.trigger_guard()
	Visual.emit_at(guard,guard.global_position+Vector2(0,-38),&"repel")
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d.duplicate():
		if _cell(zombie) not in cells:
			continue
		_launch(zombie, float(rule.cells))
		zombie.be_attacked_bullet(int(rule.damage), BulletRegistry.AttackMode.Norm, true, false)
	guard.pay_health(float(rule.health_cost))
