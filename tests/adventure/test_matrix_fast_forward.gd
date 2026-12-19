## 第三轮专项：真实受击框、矩阵脉冲、倍速切换与棋盘几何失效。
extends "res://tests/adventure/test_fast_forward_collision.gd"

var _matrix: ElectricPeaMatrix
var _balls: Array[ElectricPeaProjectile] = []
var _target: Zombie000Base
var _other: Zombie000Base

func _run() -> void:
	if not _check(OS.get_user_data_dir().to_lower().contains("matrix-audit"),"isolated profile"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="matrix-audit-"+str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"profile setup"):
		get_tree().quit(2)
		return
	seed(20261206)
	if await _open_board():
		await _lane_audit()
		await _matrix_audit()
		_game._reset_battle_speed()
		Engine.max_fps=60
	print("MATRIX_FAST_FORWARD_RESULT ", "PASS" if _failures==0 else "FAIL", " failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _lane_compare(points: PackedVector2Array, tag: String) -> void:
	for point: Vector2 in points:
		var native: int=ElectricPeaFlightQuery.nearest_lane(_game.board,point,null,-1)
		var cached: int=_game.board.nearest_flat_lane(point,-1)
		if native!=cached:
			_check(false,tag+" at "+str(point)+" got "+str(cached)+" expected "+str(native))
			return
	_check(true,tag)

func _lane_audit() -> void:
	await get_tree().physics_frame
	var samples:=PackedVector2Array()
	var rng:=RandomNumberGenerator.new()
	rng.seed=61206
	for index: int in 300:
		samples.append(Vector2(rng.randf_range(-200.0,1500.0),rng.randf_range(-100.0,900.0)))
	for row: int in range(_game.board.lanes.size()-1):
		var a: Vector2=_game.board.cell_at(Vector2i(row,2)).get_global_rect().get_center()
		var b: Vector2=_game.board.cell_at(Vector2i(row+1,2)).get_global_rect().get_center()
		samples.append(a.lerp(b,0.5))
	_lane_compare(samples,"native row projection")
	var cell: PlantCell=_game.board.cell_at(Vector2i(0,2))
	var original: Vector2=cell.position
	cell.position+=Vector2(0,223)
	samples.append(cell.get_global_rect().get_center())
	_lane_compare(samples,"same-step cell movement")
	cell.hide()
	_lane_compare(samples,"same-step cell visibility")
	cell.position=original
	cell.show()
	_lane_compare(samples,"restored cell geometry")
	var parent:=cell.get_parent() as Node2D
	if is_instance_valid(parent):
		var old: Vector2=parent.position
		parent.position+=Vector2(18,37)
		_lane_compare(samples,"same-step parent transform")
		parent.position=old
		_lane_compare(samples,"restored parent transform")
	print("MATRIX_LANE_AUDIT samples_per_case=",samples.size()," failures=",_failures)

func _source(row: int,col: int) -> ElectricPeaShotContext:
	var plant: Plant000Base=_game.board.cell_at(Vector2i(row,col)).create_plant(52,false,false)
	if not _check(plant is Plant052ElectricPeashooter,"actual electric plant"):
		return null
	plant.set_physics_process(false)
	var events: Array[Dictionary]=[{"kind":"electric_pea_matrix","damage":5}]
	return ElectricPeaShotContext.capture(plant,ElectricPeaPromotions.new(events))

func _add_ball(shot: ElectricPeaShotContext, point: Vector2) -> void:
	var ball:=ElectricPeaProjectile.new()
	ball.shot=shot
	ball.position=_game.bullets.to_local(point)
	_game.bullets.add_child(ball)
	# 此夹具隔离矩阵伤害：保留真实电球与登记，只关闭飞行、接触和放电。
	ball.set_physics_process(false)
	_balls.append(ball)
	_matrix=_game.bullets.get_node_or_null(NodePath(ElectricPeaMatrix.NODE_NAME)) as ElectricPeaMatrix

func _network(shot: ElectricPeaShotContext,center: Vector2) -> void:
	for offset: float in [-70.0,0.0,70.0]:
		_add_ball(shot,center+Vector2(offset,0))

func _matrix_audit() -> void:
	_target=_zombie(NORM,0,5)
	_other=_zombie(NORM,2,5)
	var first: ElectricPeaShotContext=_source(0,0)
	var second: ElectricPeaShotContext=_source(0,1)
	if not _check(first!=null and second!=null,"native contexts"):
		return
	await _ticks(12)
	var center: Vector2=ElectricPeaFlightQuery.target_position(_target)
	_network(first,center)
	_network(second,center)
	if not _check(is_instance_valid(_matrix),"matrix registration"):
		return
	_matrix.set_physics_process(false)
	var other_hp: int=_other.hp_component.get_all_hp()
	var before: int=_target.hp_component.get_all_hp()
	# Manual fixed-step clock: switches change both physics Hz and time_scale.
	for block: int in 4:
		if block>0:
			_check(_game._toggle_battle_speed(),"switch "+str(block))
		for step: int in 15:
			_matrix._physics_process(Engine.time_scale/Engine.physics_ticks_per_second)
	_matrix._process(0.0)
	var expected: int=10*(first.matrix_damage+second.matrix_damage)
	_check(before-_target.hp_component.get_all_hp()==expected,"each source hits once per 0.1s, no duplicate edge")
	_check(_other.hp_component.get_all_hp()==other_hp,"off-lane real geometry not hit")
	_check(_matrix._presentation._line_ranks.size()==4,"all four visual links retained")
	var held: float=_matrix._elapsed
	before=_target.hp_component.get_all_hp()
	get_tree().paused=true
	_matrix._physics_process(1.0)
	get_tree().paused=false
	_check(_matrix._elapsed==held and _target.hp_component.get_all_hp()==before,"pause does not consume damage clock")
	print("MATRIX_SWITCH_DAMAGE ",expected," links=4")
	# Real engine physical steps at each speed; not a manually emitted attack.
	_game._reset_battle_speed()
	Engine.max_fps=60
	await get_tree().process_frame
	await get_tree().physics_frame
	_matrix.set_physics_process(true)
	before=_target.hp_component.get_all_hp()
	await _ticks(60)
	_check(before-_target.hp_component.get_all_hp()==expected,"real 1x clock")
	_check(_game._toggle_battle_speed(),"real 3x toggle")
	Engine.max_fps=10
	await get_tree().process_frame
	await get_tree().physics_frame
	before=_target.hp_component.get_all_hp()
	await _ticks(60)
	_check(before-_target.hp_component.get_all_hp()==expected,"real 3x 10fps clock")
	_matrix.set_physics_process(false)
	# Last old ball retires and a new network registers before the next render.
	var identity: int=_matrix.get_instance_id()
	for ball: ElectricPeaProjectile in _balls:
		ball._retire()
		_check(not ball.is_physics_processing() and ball.is_queued_for_deletion(),"retirement immediate")
	_balls.clear()
	_matrix._physics_process(1.0/60.0)
	_check(_matrix._groups.is_empty() and not _matrix.is_physics_processing() and not _matrix.is_queued_for_deletion(),"empty matrix dormant")
	_network(first,center)
	_check(_matrix.get_instance_id()==identity and _matrix.is_physics_processing(),"same-frame re-registration retains owner")
	_matrix.set_physics_process(false)
	before=_target.hp_component.get_all_hp()
	for step: int in 6:
		_matrix._physics_process(1.0/60.0)
	_check(before-_target.hp_component.get_all_hp()==first.matrix_damage,"new network starts with clean clock")
	_matrix._process(0.0)
	_check(_matrix._presentation._line_ranks.size()==2,"no stale visual links")
	print("MATRIX_LIFECYCLE failures=",_failures)
