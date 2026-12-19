## 真实移动甲板：双向跨行、惊雷兑现、已失效格引用、固定与临时障碍隔离。
extends "res://tests/adventure/test_plant_target_scope.gd"

const Cactus = preload("res://scripts/adventure/research/cactus_battle_effects.gd")
const Magnet = preload("res://scripts/adventure/research/magnet_target_selection.gd")
const Ice = preload("res://scenes/item/game_scenes_item/ice_road.tscn")

func _run() -> void:
	seed(20261208)
	if not await _open():
		get_tree().quit(2)
		return
	var board: BoardRuntime = _game.board
	var cell: PlantCell = board.cell_at(Vector2i(0,0))
	var surface := cell.get_parent() as BoardSurface
	surface.move_to(surface.definition.origin + Vector2(0,162),0.0)
	var plant: Plant000Base = _plant(27,Vector2i(0,0))
	if not is_instance_valid(plant):
		get_tree().quit(2)
		return
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletBase
	weapon.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await _steps(5)
	_check(board.uses_projected_combat_lanes() and cell.combat_lane != cell.row_col.x,"projected lane differs from address")
	_check(board.logical_rows()[cell.row_col.x].has(cell) and board.row_cells(cell.combat_lane).has(cell),"separate row views")
	_check(not board.row_cells(cell.row_col.x).has(cell),"combat row excludes moved cell")
	_check_sweep(cell,plant)
	await _check_thunder(cell,plant)
	surface.move_to(surface.definition.origin,0.0)
	await _steps(3)
	_check(cell.combat_lane == cell.row_col.x,"platform returns to original lane")
	_check_sweep(cell,plant)
	await _check_thunder(cell,plant)
	await _check_ice(cell,surface)
	await _check_magnet(cell,surface)
	_check_doctor_grid(cell,surface)
	_check_obstacles()
	var orphan := PlantCell.new()
	_check(not board.contains_cell(orphan) and board.neighbors(orphan).is_empty() and board.right_of(orphan) == null,"reject unregistered cell")
	orphan.free()
	print("BOARD_CONTRACT_AIR failures=",_failures)
	get_tree().quit(int(_failures > 0))

func _check_sweep(cell: PlantCell, plant: Plant000Base) -> void:
	var lane: int = cell.combat_lane
	var x: float = cell.get_global_rect().get_center().x
	var wrong: int = (lane + 1) % _game.board.extent.x
	if cell.row_col.x != lane:
		wrong = cell.row_col.x
	var hp: int = plant.hp_component.curr_hp
	var hit: Dictionary[int,bool] = {}
	var wrong_count: int = AdventureZombieLaneImpact.hit_plants(wrong,x-5,x+5,10,false,hit)
	var wrong_loss: int = hp-plant.hp_component.curr_hp
	hit.clear()
	hp = plant.hp_component.curr_hp
	var real_count: int = AdventureZombieLaneImpact.hit_plants(lane,x-5,x+5,10,false,hit)
	var real_loss: int = hp-plant.hp_component.curr_hp
	_check(real_count == 1 and real_loss == 10 and wrong_loss == 0,"sweep real lane and no wrong-lane damage")
	print("BOARD_SWEEP logical=",cell.row_col.x," combat=",lane," real_count=",real_count," real_loss=",real_loss," wrong_count=",wrong_count," wrong_loss=",wrong_loss)

func _check_thunder(cell: PlantCell, plant: Plant000Base) -> void:
	var shot := RepeaterShotContext.from_plant(plant)
	var runtime: Node = _game.bullets.get_node_or_null(^"CactusBattleEffects")
	if runtime == null:
		runtime = Cactus.new(_game)
		_game.bullets.add_child(runtime)
	var target: Zombie000Base = _spawn(1,cell.combat_lane,cell.get_global_rect().get_center().x)
	await _steps(3)
	var found: PlantCell = _game.board.cell_at_ground_point(target.global_position,target.lane)
	var before: int = target.hp_component.curr_hp
	var applied: bool = runtime.apply_status(target,AdventurePlantNegativeEffects.Kind.CACTUS_THUNDER,5,shot)
	var queued: int = runtime._areas.size()-runtime._area_head
	await _steps(3)
	var loss: int = before-target.hp_component.curr_hp
	_check(found==cell and applied and queued==1 and loss==60,"five layers resolve native 60 damage")
	print("BOARD_THUNDER logical=",cell.row_col.x," combat=",cell.combat_lane," located=",found==cell," loss=",loss)
	target.queue_free()
	await _steps(3)

## 固定轮廓更换不得保留旧轮廓，也不能清掉独立临时技能屏障。
func _check_obstacles() -> void:
	var board := BoardRuntime.new()
	var shape := PackedVector2Array([Vector2(10,-10),Vector2(20,-10),Vector2(20,10),Vector2(10,10)])
	board.definition = BoardDefinition.new()
	board.definition.linear_projectile_obstacles.append(shape)
	board.configure_linear_projectile_obstacles(Transform2D.IDENTITY)
	_check(board.first_attack_obstacle(Vector2.ZERO,Vector2(40,0)).is_equal_approx(Vector2(10,0)),"initial fixed obstacle")
	var temporary := PackedVector2Array([Vector2(30,-10),Vector2(35,-10),Vector2(35,10),Vector2(30,10)])
	_check(board.set_projectile_obstacle_source(1,temporary),"temporary source")
	board.definition = BoardDefinition.new()
	board.configure_linear_projectile_obstacles(Transform2D.IDENTITY)
	_check(board.first_attack_obstacle(Vector2.ZERO,Vector2(40,0)).is_equal_approx(Vector2(30,0)),"rebuild replaces fixed geometry only")
	board.clear_projectile_obstacle_source(1)
	_check(not board.has_linear_projectile_obstacles(),"clear leaves no stale geometry")

## 冰道留在攻击行，移动格驶出/驶入范围时撤销/重新登记。两条重叠冰道独立撤销。
func _check_ice(cell: PlantCell, surface: BoardSurface) -> void:
	surface.move_to(surface.definition.origin+Vector2(0,162),0.0)
	var row: int = cell.combat_lane
	var a: IceRoad = _new_road(cell)
	var b: IceRoad = _new_road(cell)
	_check(cell.curr_ice_roads.has(a) and cell.curr_ice_roads.has(b),"two ice roads cover projected cell")
	surface.move_to(surface.definition.origin,0.0)
	_check(cell.curr_ice_roads.is_empty(),"moving out of ice lane releases cell")
	surface.move_to(surface.definition.origin+Vector2(0,162),0.0)
	_check(cell.curr_ice_roads.has(a) and cell.curr_ice_roads.has(b) and cell.curr_ice_roads.size()==2,"moving back attaches exactly once")
	a.ice_road_disappear()
	_check(cell.curr_ice_roads.size()==1 and cell.curr_ice_roads.has(b),"melting one road preserves other")
	b.queue_free()
	await _steps(3)
	_check(cell.curr_ice_roads.is_empty() and _game.zombie_manager.all_ice_roads[row].is_empty(),"direct road retirement clears remaining source")
	surface.move_to(surface.definition.origin,0.0)

func _new_road(cell: PlantCell) -> IceRoad:
	var road: IceRoad = Ice.instantiate() as IceRoad
	_game.background_manager.background.add_child(road)
	road.global_position = cell.get_global_rect().get_center()+Vector2(500,0)
	road.ice_road_init(cell.combat_lane)
	road.extend_to(cell.get_global_rect().position.x-10.0)
	return road

## 扶梯物理距离相同但平台跨行后才进入局部搜索范围。
func _check_magnet(cell: PlantCell, surface: BoardSurface) -> void:
	var target: PlantCell = _game.board.cell_at(Vector2i(3,2))
	_check(target != null,"ladder test cell")
	if target == null:
		return
	var deck := target.get_parent() as BoardSurface
	deck.move_to(deck.definition.origin,0.0)
	var ladder: Ladder = target.be_ladder()
	_check(is_instance_valid(ladder),"native ladder")
	if not is_instance_valid(ladder):
		return
	_check(not Magnet.collect(_game,cell,false,1).has(ladder),"local magnet rejects distant attack lane")
	surface.move_to(surface.definition.origin+Vector2(0,162),0.0)
	_check(Magnet.collect(_game,cell,false,1).has(ladder),"local magnet finds projected nearby ladder")
	surface.move_to(surface.definition.origin,0.0)
	ladder.ladder_death()
	await _steps(3)

## 稀疏棋盘不能把缺格压缩成相邻列，也不能用原始行代替投影行。
func _check_doctor_grid(cell: PlantCell,surface: BoardSurface) -> void:
	surface.move_to(surface.definition.origin+Vector2(0,162),0.0)
	var grid: Array[Array] = ZB001DoctorCellQuery.get_visual_grid(_game.plant_cell_manager)
	_check(grid.size()==_game.board.extent.x and grid[cell.combat_lane][cell.row_col.y]==cell,"doctor grid uses actual combat lane")
	_check(grid[cell.row_col.x][cell.row_col.y]==null,"doctor grid preserves missing address")
	var absent := ZB001DoctorCellQuery.get_region(grid,Vector2i(cell.row_col.x+1,cell.row_col.y+1),Vector2i.ONE)
	_check(absent.is_empty(),"doctor region rejects hole")
	surface.move_to(surface.definition.origin,0.0)
