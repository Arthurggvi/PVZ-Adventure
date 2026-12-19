## 生产飞艇的范围扩展回归。复用第一轮真实关卡、隔离存档与生怪夹具。
extends "res://tests/adventure/test_plant_target_scope.gd"

func _run() -> void:
	seed(20261206)
	if not await _open():
		get_tree().quit(2)
		return
	var cell: PlantCell = _game.board.cell_at(Vector2i(0,0))
	var platform := cell.get_parent() as BoardSurface
	platform.move_to(platform.definition.origin, 0.0)
	await _check_puff()
	await _check_fume()
	await _check_boomerang()
	await _check_airraid()
	await _check_reed()
	print("TARGET_EXTENSIONS_RESULT ", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 每种武器使用独立植株与靶子；清理上一轮的真实弹体，防止将旧伤害归为下一株。
func _clear(plant: Plant000Base, targets: Array[Zombie000Base]) -> void:
	if is_instance_valid(plant):
		plant.be_shovel_kill()
	for target: Zombie000Base in targets:
		if is_instance_valid(target):
			target.queue_free()
	for child: Node in _game.bullets.get_children():
		if child is Bullet000Base:
			child.queue_free()
	await _steps(12)

func _check_puff() -> void:
	var plant: Plant000Base = _plant(9, Vector2i(0,0), _profile(9, ["promotion_puff_day_patience"]))
	if not is_instance_valid(plant):
		_check(false, "native range puff created")
		return
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletBase
	var far: Zombie000Base = _spawn(1, plant.lane, plant.global_position.x + 620.0)
	await _steps(12)
	_check(not weapon.is_attack_res, "short puff rejects distant target")
	await _clear(plant, [far])
	plant = _plant(9, Vector2i(0,0), _profile(9, ["promotion_puff_day_patience", "promotion_puff_nozzle"]))
	if not is_instance_valid(plant):
		_check(false, "full row puff created")
		return
	weapon = plant.get_node("AttackComponent") as AttackComponentBulletBase
	far = _spawn(1, plant.lane, plant.global_position.x + 620.0)
	await _steps(12)
	_check(weapon.detect_component.active_reach < 0.0 and weapon.is_attack_res, "nozzle extends open-fire range")
	var hp: int = far.hp_component.curr_hp
	await _steps(360)
	_check(far.hp_component.curr_hp < hp, "nozzle actual long-range damage")
	await _clear(plant, [far])

func _check_fume() -> void:
	var plant: Plant000Base = _plant(11, Vector2i(0,0), _profile(11, [
		"promotion_fume_day_patience", "promotion_fume_surge", "promotion_fume_ice_touch", "promotion_fume_poseidon"]))
	if not is_instance_valid(plant):
		_check(false, "surge poseidon created")
		return
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletBase
	var far: Zombie000Base = _spawn(1, plant.lane, plant.global_position.x + 660.0)
	var near: Zombie000Base = _spawn(1, plant.lane, plant.global_position.x + 120.0)
	var wrong: Zombie000Base = _spawn(1, plant.lane + 1, plant.global_position.x + 420.0)
	await _steps(12)
	_check(weapon.is_attack_res and weapon.detect_component.active_candidates().has(far), "surge admits remote same-row")
	_check(not weapon.detect_component.active_candidates().has(wrong), "surge rejects other row")
	var far_hp: int = far.hp_component.curr_hp
	var near_hp: int = near.hp_component.curr_hp
	var wrong_hp: int = wrong.hp_component.curr_hp
	await _steps(180)
	_check(far.hp_component.curr_hp < far_hp and near.hp_component.curr_hp < near_hp, "poseidon hits near and remote")
	_check(wrong.hp_component.curr_hp == wrong_hp, "poseidon does not expand to neighbor")
	far.queue_free()
	near.queue_free()
	await _steps(12)
	_check(not weapon.is_attack_res, "poseidon stops with only wrong-row enemy")
	await _clear(plant, [wrong])

func _check_boomerang() -> void:
	var plant: Plant000Base = _plant(51, Vector2i(0,1), _profile(51, ["promotion_bloomerang_crescent","promotion_bloomerang_sweep"]))
	if not is_instance_valid(plant):
		_check(false, "sweep boomerang created")
		return
	var rear: Zombie000Base = _spawn(1, plant.lane, plant.global_position.x - 65.0)
	var detector: DetectComponent = plant.get_node("DetectComponent")
	var muzzle: Marker2D = plant.get_node("Body/BodyCorrect/Launch")
	var edges: Vector2 = BloomerangEmitter.battle_edges(plant)
	await _steps(10)
	_check(not BloomerangEmitter.has_target(plant, detector, false, edges, muzzle.global_position), "normal boomerang refuses rear-only")
	_check(BloomerangEmitter.has_target(plant, detector, true, edges, muzzle.global_position), "sweep boomerang rear path")
	var hp: int = rear.hp_component.curr_hp
	await _steps(240)
	_check(rear.hp_component.curr_hp < hp, "sweep rear actual damage")
	await _clear(plant, [rear])

func _check_airraid() -> void:
	var plant: Plant000Base = _plant(35, Vector2i(0,0), _profile(35, [
		"promotion_corn_popcap","promotion_corn_airraid","promotion_corn_poison","promotion_corn_green"]))
	if not is_instance_valid(plant):
		_check(false, "airraid corn created")
		return
	var target_cell: PlantCell = _game.board.cell_at(Vector2i(3,16))
	var point: Vector2 = target_cell.get_spawn_global_position()
	var distant: Zombie000Base = _spawn(1, target_cell.combat_lane, point.x)
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletCorn
	await _steps(12)
	_check(weapon.is_attack_res and weapon.detect_component.active_candidates().has(distant), "airraid remote-only open fire")
	var hp: int = distant.hp_component.curr_hp
	await _steps(300)
	_check(distant.hp_component.curr_hp < hp, "airraid remote-only actual damage")
	_check(not weapon.can_throw_butter(), "remote-only raid cannot throw ordinary butter")
	await _clear(plant,[distant])

## 跃迁首击允许身后远行，普通芦苇没有该主动攻击资格。
func _check_reed() -> void:
	var cell: PlantCell = _game.board.cell_at(Vector2i(3,6))
	var platform := cell.get_parent() as BoardSurface
	platform.move_to(platform.definition.origin, 0.0)
	var plant: Plant000Base = _plant(50, Vector2i(3,6))
	if not is_instance_valid(plant):
		_check(false, "normal reed created")
		return
	var rear: Zombie000Base = _spawn(1,0,plant.global_position.x-160.0)
	var hp: int = rear.hp_component.curr_hp
	await _steps(150)
	_check(rear.hp_component.curr_hp == hp, "normal reed refuses remote rear target")
	await _clear(plant,[rear])
	plant = _plant(50, Vector2i(3,6), _profile(50,[
		"promotion_lightning_reed_quick_burst","promotion_lightning_reed_paralysis","promotion_lightning_reed_warp"]))
	if not is_instance_valid(plant):
		_check(false, "warp reed created")
		return
	rear = _spawn(1,0,plant.global_position.x-160.0)
	hp = rear.hp_component.curr_hp
	await _steps(150)
	_check(rear.hp_component.curr_hp < hp, "warp reed actual remote rear damage")
	await _clear(plant,[rear])
