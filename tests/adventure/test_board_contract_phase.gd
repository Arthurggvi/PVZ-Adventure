## 正式致幻洋流棋盘的阶段提交契约：固定障碍替换，独立临时障碍保持，植物与格子身份不重建。
extends "res://tests/adventure/test_plant_target_scope.gd"

const NEXT = preload("res://resources/adventure/stages/boards/wonderland_psychedelic_current_nightmare.tres")

func _run() -> void:
	seed(20261208)
	if not await _open_stage(AdventureStageRegistry.PSYCHEDELIC_CURRENT):
		get_tree().quit(2)
		return
	var board: BoardRuntime = _game.board
	var cell: PlantCell = board.cell_at(Vector2i(0,1))
	var plant: Plant000Base = _plant(1,Vector2i(0,1))
	if not is_instance_valid(plant) or cell == null:
		get_tree().quit(2)
		return
	await _steps(3)
	var id: StringName = cell.cell_id
	var target := NEXT.duplicate(true) as BoardDefinition
	var old_shape := PackedVector2Array([Vector2(10,-10),Vector2(20,-10),Vector2(20,10),Vector2(10,10)])
	var next_shape := PackedVector2Array([Vector2(30,-10),Vector2(40,-10),Vector2(40,10),Vector2(30,10)])
	var temporary := PackedVector2Array([Vector2(50,-10),Vector2(60,-10),Vector2(60,10),Vector2(50,10)])
	board.definition.linear_projectile_obstacles.append(old_shape)
	board.configure_linear_projectile_obstacles(_game.get_global_transform())
	target.linear_projectile_obstacles.append(next_shape)
	var world_temporary := _game.get_global_transform() * temporary
	_check(board.set_projectile_obstacle_source(1,world_temporary),"register independent temporary barrier")
	_check(board.first_attack_obstacle(_game.to_global(Vector2.ZERO),_game.to_global(Vector2(70,0))).is_equal_approx(_game.to_global(Vector2(10,0))),"normal phase fixed geometry")
	var plan := BoardPhaseLayout.prepare(board,target)
	_check(plan != null,"prepare real nightmare layout")
	if plan == null:
		get_tree().quit(1)
		return
	get_tree().paused = true
	plan.commit()
	get_tree().paused = false
	_check(board.board_id == target.board_id and board.cell_by_id(id) == cell and is_instance_valid(plant),"phase preserves cell and plant identities")
	_check(board.first_attack_obstacle(_game.to_global(Vector2.ZERO),_game.to_global(Vector2(70,0))).is_equal_approx(_game.to_global(Vector2(30,0))),"commit replaces old fixed obstacle")
	_check(board.first_attack_obstacle(_game.to_global(Vector2(45,0)),_game.to_global(Vector2(70,0))).is_equal_approx(_game.to_global(Vector2(50,0))),"commit retains temporary barrier")
	board.clear_projectile_obstacle_source(1)
	_check(not board.first_attack_obstacle(_game.to_global(Vector2(45,0)),_game.to_global(Vector2(70,0))).is_finite(),"temporary barrier retires independently")
	await _steps(3)
	print("BOARD_CONTRACT_PHASE failures=",_failures)
	get_tree().quit(int(_failures > 0))
